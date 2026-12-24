// SPDX-License-Identifier: GPL-3.0-only
//
// 有线（USB）链路的原生诊断尾巴。
//
// 为什么需要单独一个通道：Core 的 logging::write() 落在一个**沙箱内的文件**里
// （temp_directory_path()/iPhoneMirror-capture.log），应用进程以外读不到，
// 界面也够不着。结果就是"有线采集失败"时，用户屏幕上只剩一句概括性的异常文案，
// 而真正决定成败的几步——认领接口成没成、厂商 0x52 请求返回什么、设备重枚举后
// 有没有带出 0x2A 接口、哪个配置被选中——全写在那个读不到的文件里。
//
// 这与 AirPlay 侧的处理方式一致（见 OhosAirPlayReceiver.cpp 的 StoreLog）：把
// 关键判断的**原话**留在进程内，由 C ABI 交给界面显示。区别是这里刻意不用
// "只留最后一条"——有线这条链路上连续几步都可能是失败点，覆盖式存储会把前一步
// 的失败原因冲掉，所以留一个固定长度的窗口。
//
// 纪律：这里只记录**已经发生的事实**（请求发出去了、返回值是多少、看到的描述符
// 是什么），不写"应该没问题"这类推断。诊断串本身不能假成功，否则它就是在
// 制造下一个"已应答 18 次"。

#pragma once

#include <chrono>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <mutex>
#include <string>
#include <string_view>

namespace iPhoneMirror::ohos_usb_diag {
namespace detail {

// 与 AppleUsbIdentityCache.h 同一手法：函数内静态变量，避开静态初始化顺序问题。
inline std::mutex& usb_diag_mutex() {
    static std::mutex value;
    return value;
}

inline std::deque<std::string>& usb_diag_lines() {
    static std::deque<std::string> value;
    return value;
}

// 保留条数：原 20 条按 iPhone fd 配对链路估的；实测一轮配对（含接口
// 发现、握手、隧道、lockdown 对话）就能刷掉十几条，提到 60 才装得下
// 一整轮现场。
inline constexpr std::size_t UsbDiagCapacity = 60;

// ★ 周期性重复抑制 ★
// 轮询类诊断每轮都会写同一批行（真机现场：DDK 枚举固定三条），2 秒一轮，
// 几十轮就能把 60 条容量占满，把配对失败/成功、认领候选失败这些真正决定
// 成败的事件挤出窗口 —— 23:42 截图里独立窗口被上百行重复日志淹没就是这么来的。
// 只折叠「最近窗口内出现过完全相同的一行」，并如实累计次数，不假装没发生。
// 窗口取 16：足够覆盖一组循环（3~5 条）外加夹杂的其它轮询行，又不会把
// 相隔较远的两次真实同类事件误折叠。
inline constexpr std::size_t UsbDiagDedupWindow = 16;

inline std::size_t& usb_diag_suppressed() {
    static std::size_t value = 0;
    return value;
}

// ★ 进程内单调时钟基准 ★
// 为什么不用 wall_clock：系统时间会被用户改、也会被 NTP 校时跳变，
// 拿来算"这一步花了多久"会算出负数或几十小时的荒谬值。steady_clock 单调递增，
// 只关心时间差，正是这里要的。
//
// 为什么用函数内静态而不是全局变量：避免跨翻译单元的静态初始化顺序问题，
// 与本文件里另外两个静态量的处理方式一致。
inline std::chrono::steady_clock::time_point& usb_diag_epoch() {
    static std::chrono::steady_clock::time_point value = std::chrono::steady_clock::now();
    return value;
}

// 进程级相对毫秒（相对首次调用时的基准）。用于跨模块对齐同一轮的时间轴。
inline long long usb_diag_elapsed_ms() noexcept {
    const auto delta = std::chrono::steady_clock::now() - detail::usb_diag_epoch();
    return std::chrono::duration_cast<std::chrono::milliseconds>(delta).count();
}

} // namespace detail

// 追加一条事实。空串忽略；永不抛（诊断不能改变产品行为）。
// 周期性重复（见 UsbDiagDedupWindow）折叠为计数，避免轮询刷屏。
inline void note(std::string_view line) noexcept {
    if (line.empty()) return;
    try {
        std::scoped_lock lock(detail::usb_diag_mutex());
        auto& lines = detail::usb_diag_lines();
        const std::size_t begin = lines.size() > detail::UsbDiagDedupWindow
            ? lines.size() - detail::UsbDiagDedupWindow : 0;
        for (std::size_t i = begin; i < lines.size(); ++i) {
            if (std::string_view(lines[i]) == line) {
                ++detail::usb_diag_suppressed();
                return;
            }
        }
        lines.emplace_back(line);
        while (lines.size() > detail::UsbDiagCapacity) lines.pop_front();
    } catch (...) {
    }
}

// ★ 一轮操作的时序记录器 ★
//
// 用途：把"iPhone 信任弹窗弹出得太慢"这种主观描述，变成可以指到具体某一步的
// 客观数字。每一步记一行，行首带 [+Nms]，N 是从本记录器诞生起算的毫秒数。
//
// 为什么单独一个类而不是给 note() 加个时间戳参数：note() 是全局滚动窗口，
// 里面可能混着别的模块（比如 AFC、截图）的记录，时间基准不统一；
// 而配对这一轮必须有自己的零点，才能直接读出"Pair 请求是在第几毫秒发出的"
// ——那正是弹窗出现时刻的决定因素。
class Timeline {
public:
    Timeline() noexcept : origin_(std::chrono::steady_clock::now()) {}

    // 记录一步：自动前缀 "[+Nms] "。N 为距本记录器零点的毫秒数。
    void step(std::string_view line) noexcept {
        if (line.empty()) return;
        try {
            note("[" + std::to_string(elapsed_ms()) + "ms] " + std::string(line));
        } catch (...) {
        }
    }

    // 距本记录器零点的毫秒数。
    [[nodiscard]] long long elapsed_ms() const noexcept {
        const auto delta = std::chrono::steady_clock::now() - origin_;
        return std::chrono::duration_cast<std::chrono::milliseconds>(delta).count();
    }

private:
    std::chrono::steady_clock::time_point origin_;
};

// 按时间顺序拼成多行（每条一行）。没有记录时返回空串——界面据此决定是否显示。
//
// ★ 为什么用换行而不是 " | " ★：fd 配对链路一步一条、一条比一条关键，单行
// 拼接 + 定长截断会把最早被推出来、但往往正是失败发生处的条目整个吞掉。
// 换行后 UI 按行显示，截断也按行丢，每条记录的完整性有保障。
[[nodiscard]] inline std::string tail() {
    try {
        std::scoped_lock lock(detail::usb_diag_mutex());
        const auto& lines = detail::usb_diag_lines();
        std::string result;
        for (const auto& line : lines) {
            if (!result.empty()) result += '\n';
            result += line;
        }
        const std::size_t suppressed = detail::usb_diag_suppressed();
        if (suppressed > 0) {
            if (!result.empty()) result += '\n';
            result += "（另有 " + std::to_string(suppressed) + " 条重复诊断已折叠）";
        }
        return result;
    } catch (...) {
        return {};
    }
}

// 采集重新开始时清空，避免上一轮的失败记录被当成这一轮的结果。
inline void clear() noexcept {
    try {
        std::scoped_lock lock(detail::usb_diag_mutex());
        detail::usb_diag_lines().clear();
        detail::usb_diag_suppressed() = 0;
    } catch (...) {
    }
}

} // namespace iPhoneMirror::ohos_usb_diag

// ─────────────── 设备注册表（fd 通道 UDID 为权威身份）───────────────
//
// 为什么和诊断放一起：这里本来就是"有线链路上已经发生的事实"的进程内状态。
// header-only，不需要改 CMake。
//
// 背景（2026-11-08 真机）：系统 USB / DDK / 驱动绑定 / 配置描述符 / 配对全绿，
// 但界面恒为"0 个来源"。原因是设备列表走 QtUsbContext::enumerate()，它必须
// OH_Usb_ClaimInterface 才能读序列号；接口被占用时 serial 为空，
// OhosDeviceManager::refresh 就把设备丢弃。而 fd 通道（usbfs 控制读）本来就
// 拿到了完整 UDID。
//
// 2026-11-09 起把它从"一个兜底字符串"升级为**设备注册表**，对齐
// libimobiledevice/usbmuxd 的 device record：UDID 由 fd 通道提供（权威身份），
// DDK 只回填采集相关的旁路信息（deviceId / QuickTime 配置），配对结果单独记。
// 设备列表、配对记录、采集都读同一份 UDID；AFC 本就走 fd 通道独立取 UDID。
//
// 换设备防护：fd 通道每次连接都会写 UDID；一旦 UDID 变化，立即清空所有与旧
// 设备绑定的派生状态（deviceId / paired / quicktime / ddkSeen），防止串味。
namespace iPhoneMirror::ohos_known_device {

struct Snapshot {
    std::string udid;          // fd 通道读到的 UDID（权威）
    std::uint64_t deviceId{0}; // DDK 枚举看到的 Apple 设备 ID，0 = 未知
    bool paired{false};        // 已完成「信任」配对
    bool quicktime{false};     // DDK 看到 QuickTime 采集配置
    bool ddkSeen{false};       // DDK 枚举确实看到过这台设备
    // ArkTS 侧 usbManager 打开并缓存的 usbfs fd。native **不接管所有权、不 close**。
    // 采集侧 DDK claim 失败时用它绕开 USB DDK（-1 = 尚未登记或已失效）。
    int usbFd{-1};

    // ── lockdown 元数据（只读 GetValue 探测结果）──
    // 未开 StartSession(+SSL) 时 DeviceName 属受保护域，可能缺席；
    // 缺席就保持空串，如实反映「能不能读」，不要用 UDID 冒充设备名。
    std::string deviceName;
    std::string productType;
    std::string osVersion;
    std::string deviceClass;
    // ★ 语义是「**已经拿到过至少一个字段**」，不是「试过了」★
    //   写成「试过了」的话，一次失败就把后续所有重试堵死（探测只在
    //   配对成功的分支里被调用，而那之后 paired 门控又不再触发配对），
    //   设备信息会永远停在「—」。失败必须允许再试。
    bool metadataProbed{false};
    // 探测尝试次数。设备一直不应答时用它封顶，避免无限次 USB 往返；
    // 换设备由 set_udid 清零。
    int metadataAttempts{0};
};

namespace detail {
inline std::mutex& mutex() {
    static std::mutex value;
    return value;
}
inline Snapshot& snapshot() {
    static Snapshot value;
    return value;
}
} // namespace detail

// 只在 UDID 真的变化时重置派生状态；同一台设备重复写不清空 paired/deviceId。
inline void set_udid(std::string_view serial) noexcept {
    // USB string descriptor 常带尾部 NUL / 空白。不清掉的话，
    // im_usb_diagnostics() 返回 c_str()，NAPI 又用 NAPI_AUTO_LENGTH
    //（= strlen），会在 NUL 处把整段摘要截断 —— 真机浮层只显示
    //「设备注册表：UDID=…」，后面的 来源/已信任/DDK可见 全看不见。
    std::size_t end = serial.size();
    while (end > 0) {
        const char ch = serial[end - 1];
        if (ch != '\0' && ch != ' ' && ch != '\t' && ch != '\r' && ch != '\n') break;
        --end;
    }
    serial = serial.substr(0, end);
    if (serial.empty()) return;
    try {
        std::scoped_lock lock(detail::mutex());
        auto& s = detail::snapshot();
        if (!s.udid.empty() && s.udid != serial) {
            s.deviceId = 0;
            s.paired = false;
            s.quicktime = false;
            s.ddkSeen = false;
            s.usbFd = -1;   // 旧 fd 绑定旧设备，换设备必须作废
            s.deviceName.clear();
            s.productType.clear();
            s.osVersion.clear();
            s.deviceClass.clear();
            s.metadataProbed = false;
            s.metadataAttempts = 0;
        }
        s.udid.assign(serial);
    } catch (...) {
    }
}

inline void set_paired(bool value) noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        detail::snapshot().paired = value;
    } catch (...) {
    }
}

// 登记 ArkTS 侧已打开的 usbfs fd；换设备由 set_udid 自动作废。
// 采集期间设备若重枚举（0x52 会触发），调用方须先 probe_usb_fd_alive，
// 失效时置 -1 并让 ArkTS 重开通道。
inline void set_usb_fd(int fd) noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        detail::snapshot().usbFd = fd;
    } catch (...) {
    }
}

[[nodiscard]] inline int get_usb_fd() noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        return detail::snapshot().usbFd;
    } catch (...) {
        return -1;
    }
}

// 记录一次只读 GetValue 探测读到的字段。
//
// ★ 空串 = 这一次没读到 ★：不清空已有值。
//   这样可以分多次、逐字段地回填（先填型号、后填系统版本），
//   而不是要求一次探测把所有字段都拿到。
//
// ★ metadataProbed 只在拿到**型号**（ProductType）时置位 ★
//   它是「不必再探了」的判据。不能用 DeviceName 当判据 ——
//   DeviceName 属受保护域（需 StartSession+SSL），本工程未实现，
//   永远读不到，拿它当判据会导致每轮心跳都白探一次。
//   也不能拿 ProductVersion 当判据：它可能在配对**之前**就由 preflight
//   读到并回填（见 OhosPairing.cpp），那时型号还没探到。
inline void set_device_metadata(std::string_view name,
    std::string_view productType, std::string_view osVersion,
    std::string_view deviceClass) noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        auto& s = detail::snapshot();
        if (!name.empty()) s.deviceName.assign(name);
        if (!productType.empty()) s.productType.assign(productType);
        if (!osVersion.empty()) s.osVersion.assign(osVersion);
        if (!deviceClass.empty()) s.deviceClass.assign(deviceClass);
        if (!s.productType.empty()) s.metadataProbed = true;
    } catch (...) {
    }
}

// 探测尝试次数上限。超过后不再自动重试（换设备由 set_udid 清零）。
inline constexpr int MaxMetadataAttempts = 8;

// 记一次探测尝试（无论成败）。返回累计次数。
//
// 为什么需要计数：设备不应答时不能无限探下去（每轮心跳都发一轮 USB
// 往返只会拖慢别的链路）。封顶后停止自动重试，换设备由 set_udid 清零。
inline int note_metadata_attempt() noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        return ++detail::snapshot().metadataAttempts;
    } catch (...) {
        return 0;
    }
}

// DDK 枚举回填：只记录「看到过什么」，绝不改写 UDID。
// deviceId == 0 表示本次没看到 Apple 设备（拔线 / DDK 会话失效），清掉
// ddkSeen / quicktime，避免浮层显示过期的「DDK可见=是」。
inline void set_ddk(std::uint64_t deviceId, bool quicktime) noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        auto& s = detail::snapshot();
        s.ddkSeen = deviceId != 0;
        s.deviceId = deviceId;
        s.quicktime = deviceId != 0 && quicktime;
    } catch (...) {
    }
}

[[nodiscard]] inline Snapshot get() noexcept {
    try {
        std::scoped_lock lock(detail::mutex());
        return detail::snapshot();
    } catch (...) {
        return {};
    }
}

// 兼容旧调用点；新代码请用 get() 拿完整快照。
[[nodiscard]] inline std::string get_udid() noexcept {
    return get().udid;
}

// 给界面诊断用的一行摘要，避免每处各自拼字符串。
[[nodiscard]] inline std::string summary() noexcept {
    const Snapshot s = get();
    if (s.udid.empty()) return "设备注册表：空（fd 通道尚未读到 UDID）";
    try {
        return "设备注册表：UDID=" + s.udid
            + " 来源=fd/usbfs 已信任=" + (s.paired ? "是" : "否")
            + " DDK可见=" + (s.ddkSeen ? "是" : "否")
            + " deviceId=" + std::to_string(s.deviceId)
            + " QuickTime=" + (s.quicktime ? "是" : "否")
            + " usbfsFd=" + std::to_string(s.usbFd);
    } catch (...) {
        return "设备注册表：UDID 已取得";
    }
}
} // namespace iPhoneMirror::ohos_known_device

extern "C" {

// 有线链路的诊断尾巴。返回进程内静态缓冲，调用方**不要**释放，也不要跨线程长期持有。
// 没有记录时返回空串。
const char *im_usb_diagnostics(void);

}
