# 更新日志

## 1.8.6（对齐上游 v1.8.6-pre3 · 2026-12-27）

### 上游同步与 UI 对齐

- **协议栈与解码核心**：`entry/src/main/cpp/Core` 整棵同步上游 `v1.8.6-pre3`（109 个文件 sha256 逐字节一致）。
- **界面与文案**：主窗口、投屏/反控/应用设置抽屉、设备管理（DeviceHubPanel）、关于页与独立子窗口 UI 对齐 Windows 原版（`MainWindow.xaml`），界面文案与 6 语词典逐键对应上游；设置与关于页签下划线样式改为官方 `SegmentButton` 胶囊滑块；移除自加调试卡片、版本更新功能与光晕/液态玻璃风格元素（保留原版跳转 Releases）。
- **品牌与署名**：主标题保留原版 `Mirract`，主界面副标题改为 `HarmonyPC USB 低延迟与 AirPlay 无线投屏`（6 语同步）；HarmonyOS 应用开发者（`vendor`）设为 `FantasyZZQ`；关于页保留本仓库原有 GitHub / Releases / License 链接，并单独列出上游作者 `RayrenSX` 与上游项目地址 `https://github.com/RayrenSX/iPhoneMirror`。
- **图标**：应用图标改为标准鸿蒙分层图标（`app_icon.json` + 背景层 + 前景层），前景去除内嵌白圆角底板后纯图案放大居中铺满安全区，`EntryAbility` 改挂 `$media:app_icon`。

### 窗口与交互

- 去除华为系统窗口三键，保留原版自绘最小化 / 最大化还原 / 关闭三键；最大化铺满工作区但保留任务栏（非全屏），放大后按钮切换为还原图标。
- 最小窗口尺寸限制按上游 `MainWindow.xaml` 修正为 480×700vp（受屏幕工作区 85% 上限夹取保护）。
- 修复「无线控制」Fluent 图标（`Wifi120`）SVG 路径坐标越界导致的乱线显示问题。

### 设置实时同步与稳定性修复

- 修复语言下拉显示下标与内部档位下标混用导致「选日语显示成西班牙语」的问题。
- 设置项持久化改为同步 `putSync` + `flushSync` 立即落盘并增加首帧只读一次保护，开关勾选改为单一点击入口，修复「切换浅色/深色模式后设置被旧值覆盖、副标题被关闭」与部分设置改动不同步的问题；补齐鼠标反转、隐藏应用、日志跟随等开关的持久化。
- 修复设置抽屉切换语言后当前页文本不实时刷新（需手动切页签才变）的问题。
- 治理界面运行卡顿与投屏延迟（主线程阻塞与重渲染放大治理），修复 AirPlay 未产出像素的解码与收包链路问题。

### 工程与仓库治理

- `versionName` 改为符合鸿蒙官方 schema 的 `1.8.6`（界面仍显示 `v1.8.6-pre3`），消除 DevEco Studio 项目结构中的版本号正则报错。
- 补齐自有源文件 SPDX `GPL-3.0-only` 许可头；从 Git 索引清理历史遗留 `__pycache__` 字节码缓存（不删除本机文件），补全 `.gitignore` 对 `build_tmp/`、`.codeartsdoer/` 等目录的忽略。
- 修复 `tools/check_arkts_types.py` 默认误选旧版 homebrew SDK 导致 `uiMaterial` / `statusBarManager` 误报的问题：优先定位新版 `commandline-tools` SDK，并自动合并 `openharmony` 与 `hms` 的类型声明视图（实测 0 个错误）。

## 1.1.2（2026-11-07）

### 🐛 修复：AirPlay 应答已发出、iPhone 仍搜不到（2026-12-09）

真机诊断：宣告 18/18 成功、`_airplay` 查询 8/8 已答、A 记录=192.168.3.82、
查询来源 192.168.3.168（iPhone）——发现层完全通。按 `OhosMdnsResponder.cpp`
自己的判读规则，这就把故障锁在**应答内容**上。

对照能工作的参照物（上游 Windows `DnsSdAdvertisementPolicy.h`、UxPlay 的
`lib/dnssd.c`）发现本工程 `_airplay._tcp` 的 TXT 少了两项：`pw=false`
与 `pi=2e388006-13ba-4041-9a67-25dd4a43d536`；`_raop._tcp` 少了 `rhd`。
本工程此前是照搬 RPiPlay 的精简 TXT，而上游 Windows 与 UxPlay 都已补齐。

- `third_party/airplayserver/dnssd_ohos.c`（平台侧新增文件）
  · `_airplay` 增 `pw=false` + `pi`（与上游/UxPlay 同值）。
  · `_raop` 增 `rhd=5.6.0.0`。
- `ohos/OhosMdnsResponder.cpp`：「已公告服务」诊断行增 `keys=...`，
  把每条服务 TXT 的键名摊出来。下次截图一眼可分辨「字段没编码进去」与
  「iPhone 不认字段值」。
- 未改 vendored 的 `lib/lib/*`。若补齐后仍不显示，下一步才需要让
  `/info` 与 TXT 用同一把 Ed25519 公钥（`pk`）——那要改 vendored 库，
  需单独确认。

### 🐛 修复：读不到设备信息（名称 / 型号 / 系统版本恒为空）（2026-11-18）

用户反馈「读取不到设备信息了」：设备清单里 `名称=— 型号=— 系统=iOS`（空），
插线、弹窗、信任都正常，就是这台 iPhone 的信息读不出来。

**根因链（三处叠加，缺一不可）**

1. **协议形状换了，但没验证过**：2026-11-11 的提速把元数据探测从
   「逐个带 Key 的 `GetValue`」改成「不带 Key 的整字典 `GetValue`」
   （libimobiledevice `lockdownd_get_value(NULL,NULL)` 同款），省 3 次 USB 往返。
   但整字典请求**从未在本工程真机验证过** —— CHANGELOG 2026-11-10 逐字记着
   当时的取舍理由：「带 Key 的 GetValue 在本工程**已验证可用**
   （`DevicePublicKey`、`ProductVersion` 都成功），整字典请求没验证过」。
   真机上整字典请求要么被拒、要么回的 `Value` 不是字典、要么超时 ——
   三种情况都让 probe 直接 return，设备信息永远停在「—」。
2. **探测被「配对成功」锁死**：探测的唯一入口挂在 `run_device_trust()` 的
   Pair 成功分支末尾，而 2026-11-12 的 `paired` 早退门控
   （`OhosDeviceManager.cpp::maybe_start_pairing` 与
   `napi_bridge.cpp::JsPairViaUsbFd`）让「配对成功 ⇒ 不再发起配对」。
   ⇒ **配对成功一次 ⇒ 探测永远不会再跑**。即使第一次探测失败，也没有任何
   重试机会。
3. **`metadataProbed` 语义写反了**：原语义是「**试过了**」，一次失败就把
   后续所有重试堵死；而且判据用的是 `DeviceName` —— 它属受保护域
   （需 `StartSession`+SSL，本工程未实现），永远读不到，等于每轮心跳
   都白探一次。
4. **preflight 已读到的版本号被扔掉**：`GetValue("ProductVersion")` 是
   **已验证可用**的（真机日志一直能读对 iOS 版本），但它的值原先只用来
   选签名算法，用完就扔 ⇒ 「系统=iOS …」这一项零成本可得，却一直为空。

**修复**

- `OhosPairing.cpp::probe_lockdown_metadata()`：**主路径改回逐个带 Key**
  （`ProductType` → `ProductVersion` → `DeviceClass` → `DeviceName`，
  `DeviceName` 放最后 —— 它被拒后设备可能关连接，放前面会把已读到的值
  一起赔掉）。每个字段用**独立 buffer**，短超时留下的迟到残帧随函数返回
  销毁，不污染后续请求（真机「配不上、投不了屏」就栽在共用 buffer 上）。
  整字典请求**降级成兜底**：单键没拿到型号时再试一次，`Value` 是字典就用
  —— 两种协议形状都覆盖，把「赌哪一种能通」变成「总有一种能通」。
- `OhosPairing.cpp`：preflight 的 `GetValue("ProductVersion")` 结果**直接回填
  设备注册表**，零额外往返就能显示「系统=iOS x.y」。
- `OhosPairing.cpp::probe_device_metadata_fd()`（新增）+ `OhosPairing.h`：
  「已信任但没读到设备信息」的**独立补探通道**。走**独立的** mux 实例
  （不复用配对那条隧道 —— 复用会让两条请求互相偷报文），已被探测占用 /
  fd 配对在跑时让路，同一时刻只允许一轮。
- `OhosUsbDiagnostics.h`：`metadataProbed` 语义改为「**已经拿到过型号**」
  （不再是「试过了」），新增 `metadataAttempts` 计数与
  `MaxMetadataAttempts = 8` 封顶 —— **失败允许重试**，又不无限刷 USB 往返。
  `set_device_metadata()` 改为「空串 = 不覆盖」，支持分多次逐字段回填。
- `napi_bridge.cpp::JsPairViaUsbFd()`：`paired == true` 时不再无条件早退 ——
  若 `metadataProbed == false`，起后台线程调 `probe_device_metadata_fd(fd)`，
  打破「配对成功 ⇒ 永不再探测」的闭环。

**预期**：型号（`ProductType`）、系统版本（`ProductVersion`）、设备类
（`DeviceClass`）属公开域，未配对也能读到；**名称（`DeviceName`）属受保护域**，
需要 `StartSession`+SSL，本工程未实现 ⇒ 大概率仍显示「—」（不拿 UDID
冒充设备名）。真机跑一次，从诊断行 `设备元数据探测(第 N 轮)：…` 确认每个
字段是「可读」还是「被拒（原因）」。

### 🐛 修复：配对循环刷屏挤掉采集日志（2026-11-12）

真机 06:51 / 06:57 两张截图对比：折叠计数 115 → 166，驱动 `onConnect`
`06:50:53` → `06:56:06`，设备在反复重连；配对流程一轮接一轮，但**诊断里
始终没有任何采集链路日志**（0x52 / 采集端点 / 进入采集配置）。

原因：`ohos_usb_diag` 的 tail 只留 60 条，去重只折叠「最近 16 条内的重复行」，
而两条配对路径每轮各写十几条，几十秒就把窗口填满，把点「开始投屏」后
产生的采集日志挤出窗口 —— 排查时看不到任何采集侧证据。

修复（两处，已配对即静默）：
- `OhosDeviceManager.cpp::maybe_start_pairing()`：注册表 `paired=true` 时
  直接返回，不再发起 DDK 自动配对。此前设备重连会让 `deviceId` 变化，
  `pairing_attempted` 的按-id 去重失效，而 DDK claim 恒定 27400002 必然失败。
- `napi_bridge.cpp::JsPairViaUsbFd()`：登记 fd **之后**，若 `paired=true`
  则不再起后台配对线程（fd 仍登记好供采集侧使用），并复位
  `fd_pairing_in_flight`。

换设备由 `set_udid` 清 `paired`，新机照常发起配对。配对记录按 UDID 持久化，
设备重连无需重新弹窗。

### 🔧 SDK 兼容：`OH_NativeBuffer_Config.size`（2026-11-12）

用户合并改动后 `OhosVideoDecoder.cpp` 新增的「6.3-3A」校验用了
`config.size`（物理容量）约束 native stride 读取上界；本机 SDK 的
`OH_NativeBuffer_Config` 只有 `width/height/format/usage/stride`，
且 `native_buffer.h` 无任何容量 API ⇒ `assembleHap` 编译失败。

修复：加 SFINAE helper `native_buffer_capacity(config, 0)`，有 `size`
成员则取、无则返回 0；调用点改用 `config_size`。返回 0 时走原本写好的
「API 不支持 → 记录诊断并放行」分支，**不删 6.3-3A 逻辑**。
（`if constexpr(requires…)` 在非模板上下文里丢弃分支仍会被语义检查，
不能用于此兼容。）

注意：本机 SDK 上该容量校验退化为「不校验」，仅保留
`stride <= 4*width` 野值防护；在带 `size` 成员的较新 SDK 上完整生效。

### 🐛 修复：短超时导致 lockdown 响应错位（配不上、投不了屏）+ 插线即时弹窗（2026-11-11）

**回应两个真机反馈**：「还是不能投屏」与「插线就有弹窗」。

**问题一：协议错位（很可能就是「还是不能投屏」的直接原因）**
上一轮为提速给元数据探测加了 800ms 短超时，但 `lockdown_exchange()` 超时
返回时 **`buffer` 里会残留半帧 / 迟到响应**；下一个请求
（`ProductVersion` / `WiFiAddress` / `Pair`）的 `take_lockdown_frame` 会把
它误当成自己的响应 → 整条 preflight 与 Pair 错位 → 配对失败。

修复（`OhosPairing.cpp`）：
- `lockdown_exchange()` **每次请求开头 `buffer.clear()`**，通用防御所有调用点；
- `probe_lockdown_metadata()` 改用**独立局部 buffer**（超时残留随函数返回销毁），
  并从 preflight **移到配对成功之后** —— 既少一个「插线 → 弹窗」关键路径上的
  往返，也彻底隔离污染。元数据仍会在配对完成后读到并回填设备列表。

**问题二：插线后弹窗慢**
零 USB 插入事件监听，全靠 500ms 心跳 × 4 = **2 秒**才 `refresh()` 一次；
且 `USB_FD_RETRY_MS=25000`，插线瞬间第一次尝试若失败（设备尚未就绪）要
白等 **25 秒**。

修复：
- `UsbManagerHost.ets` 新增 `detect_apple_device_now()`：只读 `getDevices()`，
  不授权、不连设备、不弹窗。
- `Index.ets` 在 **500ms 心跳**里调用，检测到 Apple 设备「从无到有」时清掉
  冷却并立刻 `attempt_usb_fd_channel()`；`refresh()` 里 2 秒那次保留作兜底，
  两者由 `usbFdAttemptBusy` / `usbFdRetryAt` / native `fd_pairing_in_flight`
  去重，不会叠开。
- `USB_FD_RETRY_MS` 25000 → **4000**（原「怕诊断被冲掉」的理由已由重复折叠
  机制解决；4 秒足够设备就绪）。授权被拒仍用 `USB_FD_RETRY_DENIED_MS=60000`。
- `DEVICE_POLL_TICKS` / 500ms 心跳周期不变，避免 `refresh()` 里的 DDK 枚举
  变成 2Hz 重负载。

净效果：插线到发出首个 Pair 从「最多 2 秒 + 25 秒冷却」降到「≤500ms，
失败 4 秒后重试」；同时消除配对协议错位。

### ⚡ 性能：缩短「插线 → 信任弹窗」链路（2026-11-11）

用户反馈「读取设备信息和发送信任弹窗太慢」。实测串行链路：
`open_port` → `QueryType` → `GetValue(DevicePublicKey)` →
**元数据探测 4 次 GetValue** → `GetValue(ProductVersion)` →
`GetValue(WiFiAddress)` → **2 次 RSA-2048 生成 + 证书签发** →
`SetValue(UntrustedHostBUID)` → `Pair`。共 **9 次 USB 往返 + 2 次 RSA 生成**，
且心跳每 2 秒发起一轮配对，未命中缓存时每轮重来。

三处优化（全部在 `OhosPairing.cpp`）：

1. **元数据探测 4 次往返 → 1 次**：改用不带 Key 的 `GetValue` 取整字典
   （libimobiledevice 的 `lockdownd_get_value(NULL,NULL)` 同款），一次拿
   `ProductType/ProductVersion/DeviceClass/DeviceName`。删除
   `read_lockdown_value()`。
2. **只探测一次**：`metadataProbed` 门控，换设备由 `set_udid` 自动清空。
   后续轮次 0 次额外往返。
3. **配对材料进程级缓存**：以 `device_public_key` 原文为键缓存
   `PairingMaterial` + 三张证书，跳过 `generate_pairing_material` 的
   2 次 RSA-2048 `Generate` 与 `issue_pairing_certificates`；占位证书不缓存。

配套：`lockdown_exchange()` 增加可选 `timeout_ms`（默认 5000，其余调用点
行为不变）。元数据探测传 **800ms** —— 整字典请求未在真机验证过，若设备
不答复，不能让它拖满 5 秒才放弃，那样反而比逐个探测更慢。

**不动** `PairRetryInterval=1200ms`：这是用户点「信任」后的轮询节奏
（iosctl 1.2s / pymobiledevice3 1s），再快会刷设备，且不影响弹窗出现时间。
`WiFiAddress` 必须在 Pair 之前取（iOS 7 之后再取会失败并重连），保留。

净效果：首次配对少 3 次往返 + 2 次 RSA 生成；后续轮次少 4 次往返 + 全部 RSA。

### 🔍 新增：lockdown 元数据只读探测（设备名称 / 型号 / 系统版本，2026-11-10）

用户发现真机日志里 `GetValue(ProductVersion)` 读对了 iOS 版本号，但设备列表
`【设备清单】` 仍是 `名称=UDID / 型号=— / 系统=iOS`（空）。查下来是：
`DeviceRecord` 有 `name / product_type / os_version` 字段，`OhosCoreApi.cpp:150-152`
也已经在把它们拷进 `DeviceInfo`，**只是 `DeviceManager::refresh()` 从未填值**，
`:212` 还留着「Lockdown 元数据尚未实现」的旧文案。

实现（一次只读探测，不改设备状态、不影响配对）：

- `OhosPairing.cpp`：配对流程在「lockdownd 应答正常」后调用
  `probe_lockdown_metadata()`，用**逐个带 Key 的 `GetValue`** 依次问
  `ProductType` / `ProductVersion` / `DeviceClass` / `DeviceName`。
  选逐个而不是「不带 Key 的整字典」请求，是因为带 Key 的 GetValue 在本工程
  已验证可用（`DevicePublicKey`、`ProductVersion` 都成功），整字典请求没验证过；
  逐个问还能精确报告每个字段「可读」还是「被拒」。把最可能失败的
  `DeviceName` 放最后，避免它被拒后设备关闭连接导致前面的值也拿不到。
- `OhosUsbDiagnostics.h`：注册表 `Snapshot` 加 `deviceName / productType /
  osVersion / deviceClass / metadataProbed` 与 `set_device_metadata()`；
  换设备自动清空。
- `OhosDeviceManager.cpp::refresh()`：按**归一化 UDID 匹配**把探测结果回填到
  `DeviceRecord`，避免把 A 机的名字串给 B 机；界面 `【设备清单】` 与主界面
  设备卡片会显示真实值（`developer_device_lines()` 本来就显示这三个字段）。
- 每一步写进原生诊断：`设备元数据探测：型号=…(可读) 系统=…(可读) 名称=…(不可读)`。

**预期与边界**：`ProductType` / `ProductVersion` / `DeviceClass` 属公开域，
未配对也能读到 —— 型号应该能读出来。`DeviceName` 属受保护域，需要
`StartSession` + SSL 会话（响应带 `EnableSessionSSL`），本工程没有这层封装，
**大概率读不到**；读不到时保持空串、界面显示「—」，不拿 UDID 冒充设备名。
真机跑一次即可从诊断行确认「能不能读」以及被拒的具体原因。

### ♻️ 结构性改造：采集链路绕开 USB DDK claim，降级到 fd/usbfs（2026-11-09）

**背景**：真机日志证明 fd 通道全链路可用 —— `lockdown GetValue(ProductVersion)`
读对 iOS 版本（`OhosPairing.cpp:471-484`）、`usbmux 握手完成（协议 v2.0）`、
`iPhone 已接受配对（本机已被信任）`、`配对记录已保存`。但采集始终起不来：
`OH_Usb_ClaimInterface` 恒定返回 **27400002**（`USB_DDK_INVALID_OPERATION`，
调用方不在 DriverExtensionAbility 生命周期内），且采集的**控制面
（`enable_quicktime_configuration` 发 0x52）与数据面（`open_quicktime` 开
bulk 端点）都绑死在这个 claim 上**。这就是「已信任但不能投屏」的最终根因：
配对与采集互不共享通道。

**为什么 Core 一行不用改**：`QtUsbTransport.h` 把 `libusb_context` /
`libusb_device_handle` 做成不透明指针，`CaptureSession` 通过
`CaptureConnection` 纯虚适配层调用；全部实现本来就在 `ohos/OhosUsbTransport.cpp`。

**阶段 a — 0x52 探针（同时也是真实路径兜底）**：

- `OhosUsbDiagnostics.h`：注册表 `Snapshot` 加 `usbFsFd`，`set_usb_fd` /
  `get_usb_fd`；换设备自动作废。`summary()` 输出 `usbfsFd=…`
- `napi_bridge.cpp::JsPairViaUsbFd`：探活通过后登记 fd；探活失败置 -1
  （native **不接管所有权、不 close**）
- `OhosUsbFdDevice.h/.cpp`：新增 `OhosUsbFdQuickTimeInfo`、
  `discover_usb_fd_quicktime()`（精确匹配 class 0xFF + subclass **0x2A**，
  遍历所有 altsetting、IN/OUT 包长分存；区别于 usbmux 的 OR 口径）、
  `send_usb_fd_quicktime_enable()`（发 `0x40/0x52 wIndex=2`）
- `OhosUsbTransport.cpp::enable_quicktime_configuration()`：DDK claim 失败时
  先扫一次 0x2A 基线、再用 fd 发 0x52、逐步写进诊断，然后照常交给
  `wait_for_quicktime_configuration` 判定重枚举结果

**阶段 b — 数据面 fd 后端（与 DDK 并存、自动降级）**：

- `OhosDeviceState` 加 `use_fd / fd / fd_packet_size`
- `open_quicktime()`：claim 失败 → 用已由 DDK 枚举填好的
  `quicktime_endpoints` 走 fd：`set_interface(alt)` + `clear_halt(in/out)`，
  **不创建 memmap、不 claim、不 close fd**
- `read()`：fd 分支按 `bulk_in_packet_size` 分块请求（URB 超时会 kill 并
  丢弃已收数据，不能沿用 DDK 的 1 MiB 语义）
- `write()`：短写检测 + 整数倍包长补 ZLP（照 `OhosUsbMux::write_bulk`）
- `clear_halt` / `recover_handshake` / `request_normal_configuration` /
  `close` 全部按 `use_fd` 分派；`close()` 绝不 close fd
- `wait_for_quicktime_configuration()`：DDK claim 失败时改用 fd
  `set_configuration()`（标准 device 请求，免认领）；0x52 会让设备重连、
  旧 fd 失效，故每轮重新探活，等心跳重开并登记新 fd

**零回归设计**：DDK claim 成功时所有分支行为逐字不变，只有失败才降级。

**已知未验证风险（本机 `hdc list targets` 为空，未实装）**：
① `USBDEVFS_CONTROL` 写方向是否在 SELinux 白名单内（读方向已验证）；
② 0x52 后设备重连导致 fd 失效，依赖 ArkTS 心跳重开并在 8 秒轮询窗口内
重新登记；③ 采集与 usbmux/AFC 若共用同一 fd，`REAPURBNDELAY` 可能互窃
URB 完成事件（建议后续改独立 fd 或加 per-fd 串行锁）；④ `27400002` 的根因
若能用正确的 DDK 调用上下文解决，整套 fd 降级即为可选优化而非必需。

### 🐛 修复：开发者详细信息被重复诊断刷屏（2026-11-09）

真机截图显示独立窗口被上百行重复日志淹没，结构化五段被挤到屏幕外。根因是
`OhosUsbDiagnostics.h::note()` 不去重、`UsbDiagCapacity` 只有 60 条，而
`QtUsbContext::enumerate()` 每轮轮询固定写三条（`OH_Usb_ClaimInterface 失败` /
`序列号由 fd 通道 UDID 兜底` / `DDK 枚举结果：Apple 设备 1 台`），2 秒一轮，
几十轮就把窗口占满，把配对成败、`认领候选失败` 这些真正决定成败的事件挤出。

修复：`note()` 增加 `UsbDiagDedupWindow = 16`，折叠「最近 16 条内出现过完全相同
的一行」并累计次数；`tail()` 末尾如实加「（另有 N 条重复诊断已折叠）」，
`clear()` 重置计数。不假装没发生、不丢信息，且只动诊断旁路、不影响产品行为。
这是上一轮加枚举诊断时引入的回归。

`assembleHap BUILD SUCCESSFUL`，HAP 内 `libim_core.so` 含折叠提示串。
**本机无设备，未实装验证。**

### 🐛 修复：CaptureStatus struct_size 漏填导致采集状态恒为 -1（2026-11-09）

独立窗口真机复验时，浮层「最近原生错误」暴露出一直被遮住的硬错误：
`CaptureStatus 结构版本不匹配`。根因在 NAPI 桥：

- `napi_bridge.cpp::JsGetCaptureStatus` 用 `CaptureStatus status{}` 零初始化后
  直接调 `im_get_capture_status(&status)`，**漏设 `struct_size`**，而 C ABI 第一行
  就是 `status->struct_size != sizeof(CaptureStatus)` 的版本校验
  （`OhosCoreApi.cpp:457`）。对照 `JsGetEnvironment:351`、
  `JsStartCaptureWithOptions:475`、`JsGetReverseControlStatus:1111` 都填了，
  4 个零初始化结构里唯独这一个漏。
- 于是**每轮** `getCaptureStatus()` 都返回 `InvalidArgument`，NAPI 如实给
  `{state:-1}`。连带后果：`has_capture_session()`（`Index.ets:2341`）恒 false
  ⇒ 开始/停止按钮不切换、状态跃迁 `poll_status:1992` 直接 return、
  预览/托盘/解码器分支全判「无会话」；`lastError()` 被每轮轮询刷成这句，
  盖掉「开始投屏失败」的真实原因；浮层 `等待设备(-1)`、读数全 `—`、
  `界面提示：未发现设备` 四个现象同源。

修复：`JsGetCaptureStatus` 补 `status.struct_size = sizeof(CaptureStatus)`。
成功路径 `OhosCoreApi.cpp:497` 会 `last_error.clear()`，`lastError()` 不再被刷屏。

顺带修一处诊断截断：`im_usb_diagnostics()`（`OhosUsbTransport.cpp:1102`）
返回前剔除嵌入的 `\0`。`JsUsbDiagnostics` 用 `NAPI_AUTO_LENGTH`（= strlen）
建串，USB string descriptor / 各处 note 夹带的任一 NUL 都会把后半段整段吞掉 ——
真机「身份：」只剩 `设备注册表：UDID=…`，来源/已信任/DDK可见/deviceId/QuickTime
全看不见。此前只清了 `set_udid` 的**尾部** NUL，嵌入的没管，这里做统一兜底。

改动落在 `napi_bridge.cpp` 与 `OhosUsbTransport.cpp` 两个文件，不改版本号。
**本机无设备，未实装验证，需真机复验。**

### ♻️ 修正：两个窗口改为独立 UIAbility，可脱离主窗口（2026-11-09）

用户纠正：「不是弹窗，是正常的窗口，可以独立于主窗口的，参考投屏的独立窗口」。
上一版用 `SubWindowHost.open` 建的是**子窗口**（且 `modal: true`），生命周期挂在
主窗口上 —— 主窗口最小化/切后台就跟着不显示，这不算独立窗口。照
`StandalonePreviewAbility` 的同一套机制改造：

- 新增 `entryability/DeviceTrustAbility.ets` / `DeveloperDetailsAbility.ets`
  两个专属 UIAbility：`onWindowStageCreate` 里 `loadContent` + `resizeAsync`
  设初始尺寸；**刻意不声明 `process`**，跑默认进程以便与主窗口共享 AppStorage
  （信任答案回传、诊断文本实时刷新都靠它）。
- `module.json5` 注册两个 ability（`supportWindowMode: ["floating"]`、
  `launchType: "singleton"`、`excludeFromMissions: false` ⇒ 任务栏独立入口），
  `string.json` 补 4 条 desc/label，`WindowServices.ets` 补 4 个页面/Ability 常量。
- `open_device_trust()` / `open_developer_details()` 从 `SubWindowHost.open` 改成
  `UIAbilityContext.startAbility(want)`；失败写 `SUBWINDOW_ERROR_KEY`，让主窗口
  轮询显示原因而不是只留在 hilog。
- 两个页面去掉 `SubWindowShell`（那是子窗口的自绘标题栏 + `findWindow` 关闭），
  改成正常窗口布局；关闭走 `terminateSelf()`，系统三键负责关窗。信任窗口保留
  原版橙卡 / 蓝主按钮 / 描边次按钮 / 红色「尚未处理」/ 右上 × 的布局。
- 浮层标题栏入口、`start()` 失败自动拉起、`@Watch` 答案回传均不变。

不改版本号（仍为 `1.1.2` / `1001002`）。本机无设备，未实装验证。

### ✨ 新增：确认设备信任状态弹窗 + 开发者详细信息独立窗口（2026-11-09）

按 Windows 原版 `DriverInstaller/Windows/DeviceTrustWindow.xaml` 的布局补上此前
缺失的人工确认闸门，并把开发者详细信息从小浮层升级成可独立放大查看：

- `DeviceTrustWindow.ets`（新建）：橙色提示卡「请解锁 iPhone 或 iPad，并查看
  设备屏幕」+「设备上出现了什么情况？」+ 蓝色主按钮「出现了提示，我已点击信任」
  + 描边次按钮「没有出现提示（此前已信任此电脑）」+ 右下红色「尚未处理」+ 右上 ×。
  文案按鸿蒙语境改写（USB 驱动扩展绑定后的重新识别），配色用工程语义色。
  触发：点「开始投屏」失败时自动弹出（窗口已开则前置，不堆叠），浮层标题栏也有
  「信任」入口。用户回答写进 AppStorage，主窗口 `@Watch` 消费后立刻 `refresh()`
  重新枚举设备。
- `DeveloperDetailsWindow.ets`（新建）：820×640 可缩放独立窗口，`@StorageLink`
  实时读主窗口 `poll_status()` 写出的同一份文本，完整展示五段诊断，不挡预览。
- `Index.ets`：浮层由 `370×260` 拉长到 `430×380`；标题栏加「独立窗口 / 信任 /
  收起」三个入口（点击只挂在各自 Text 上，避免点按钮时误折叠）。
- `main_pages.json`：注册两个新页面。

不改版本号（仍为 `1.1.2` / `1001002`）。本机无设备，未实装验证。

### 🐛 修复：开始投屏卡在 target_not_openable（can_open 语义偏差，2026-11-09）

真机复验（22:15）：重复设备已消失（1 个来源、UDID 唯一），注册表身份行出现，
点「开始投屏」后浮层给出决定性错误：

```
开始投屏失败：libusb sees the iPhone but cannot open it; check the USB
filter backend; backend_attempts=libusb1:begin;
```

链路诊断另有 `libusb1:target_not_openable`。

定位：`Core/src/Capture/CaptureSession.cpp:914` 的 preflight 检查
`if (!device->can_open)`。上游 Core 里 `can_open` 的语义是「设备身份可读、
可打开」—— `QtUsbTransport.cpp:287` / `LibUsb0Transport.cpp:399` 都是
`can_open = !serial.empty()`；**只有本移植**把它绑到了
`OH_Usb_ClaimInterface` 的成败（`OhosUsbTransport.cpp:636/647`）。驱动扩展
已绑定或 fd 通道占用接口时 claim 失败 ⇒ `can_open=false`，即便上一轮已经用
注册表 UDID 补好了 `serial`，preflight 仍把设备判成「看得见但打不开」。

修复（`OhosUsbTransport.cpp::enumerate()` 循环末）：统一按上游语义
`item.can_open = !item.serial.empty()`；claim 失败的事实仍保留在原生诊断里，
不丢信息。另修三处显示问题：

- `OhosUsbDiagnostics.h::set_udid()`：清掉 USB string descriptor 尾部的 NUL /
  空白。此前 `im_usb_diagnostics()` 的 `c_str()` 遇到 NUL 被
  `NAPI_AUTO_LENGTH`（strlen）截断，浮层「身份：」只剩 `UDID=…`。
- `Index.ets`：采集状态为 -1（未开始）时读数统一显示 `—`，不再出现
  `undefined×undefined`；采集状态机文案不再重复打印数值。

本机无设备，**未实装验证**。放行后若仍卡在 `OH_Usb_ClaimInterface`，原生诊断
会给出「启用采集配置失败：认领接口 0 被拒」，届时需改用 fd 通道发 0x52 厂商
请求绕开 DDK claim。
不改版本号（仍为 `1.1.2` / `1001002`）。

### 🐛 修复：注册表改造引入的重复设备与拔线残留（2026-11-09）

真机反馈：插线后同一 UDID `000081100001048A11E8401E` 在「投屏来源」出现
**2 个来源**（一条文案「设备 USB 可见…」、一条「设备已由 fd 通道识别…」），
拔线后列表仍留设备。两个都是上一节基准记录改造的回归：

- **重复**：`normalize_apple_usb_serial()` 会给 24 位 UDID 在第 8 位插 `-` 并转
  小写；基准记录却用 fd 通道的**原始 UDID** 当 `std::map` 的 key。DDK 枚举用
  归一化 serial 去 `find` 查不到，于是又 `emplace` 一条 —— 同一台设备被插成两条。
  现基准记录也用归一化 UDID 作 key（`record.udid` 仍保留原始值供显示）。
- **拔线残留**：注册表是进程级缓存、永不自动清除，而基准记录此前无条件放置。
  现只在 `enumerate_apple_usb_devices()` 确实返回设备时才放；同时枚举为空时调
  `set_ddk(0, false)` 清掉 `ddkSeen/quicktime`，浮层「身份：」不再显示过期的
  「DDK可见=是」。

`OhosUsbDiagnostics.h::set_ddk` 语义同步调整：`deviceId == 0` 表示本次没看到
Apple 设备。另在 `Index.ets::refresh()` 加一道保险：系统 USB 查询成功且可见
Apple 设备数为 0 时，过滤掉列表里的 USB 项，覆盖「拔线后 DDK 枚举仍有缓存」
的情况（查询失败时不介入，避免误清正常设备）。
改动落在 `OhosDeviceManager.cpp`、`OhosUsbDiagnostics.h`、`Index.ets` 三个文件。
本机无设备，**未实装验证**，需真机复验。
不改版本号（仍为 `1.1.2` / `1001002`）。

### ♻️ 重构：fd 通道 UDID 升级为统一设备注册表（2026-11-09）

参考 libimobiledevice/usbmuxd 事实标准、iDescriptor 与爱思助手 Linux 版
（i4Tools 9.03.003）后确认：标准/商业实现都把**用户态 USB 直连读到的 UDID**
当作设备身份，而不是让「驱动扩展 claim 接口读序列号」决定设备在不在列表里。
爱思助手 Linux 版自带 `libimobiledevice.so` / `libusbmuxd.so` / `libusb-1.0.so` /
`libudev.so.1`，走的正是 libusb 用户态直连，等价于本工程的 fd/usbfs 通道。

把上一轮的 `ohos_known_device` 从「一个兜底字符串」升级为**设备注册表**
（`OhosUsbDiagnostics.h`，header-only，无需改 CMake）：

- `Snapshot { udid, deviceId, paired, quicktime, ddkSeen }`：UDID 由 fd 通道
  提供（权威身份），DDK 只回填采集侧旁路信息，配对结果单独记。
- **换设备防护**：`set_udid()` 发现 UDID 变化即清空 deviceId / paired /
  quicktime / ddkSeen，防止把上一台设备的身份串到新设备。

各模块读写分工：

- `OhosUsbMux.cpp`：`connect_fd` 读到 serial → `set_udid`（fd 权威来源）。
- `OhosPairing.cpp`：「iPhone 已信任本机」→ `set_paired(true)`。
- `OhosUsbTransport.cpp`：单台 Apple 设备 → `set_ddk(deviceId, quicktime)`；
  DDK 读不到 serial 时才用注册表 UDID 兜底；`im_usb_diagnostics()` 首行输出
  注册表摘要。
- `OhosDeviceManager.cpp`：**先按注册表 UDID 放一条基准记录**，DDK 枚举结果
  只做合并、不再决定设备「在不在」，列表不再被枚举抖动清零。
- `OhosIosAfc.cpp`：不改 —— 本来就走 fd 通道、`udid_ = mux_->fd_serial()`，
  已是同一身份来源。
- `Index.ets`：浮层「连接链路」首行显示注册表摘要（UDID / 已信任 / DDK 可见 /
  deviceId / QuickTime）。

效果：基准记录按 `paired / quicktime` 给出准确状态文案；采集
`select_apple_usb_device` 拿到与列表一致的 UDID，可走 serial 精确匹配（优先于
topology 回退）。正常路径不变：DDK 能读到 serial 时不启用兜底；多设备不回填
deviceId / UDID，避免错配。

本机 `hdc list targets` 为空，**未做实装验证**，需真机复验。
不改版本号（仍为 `1.1.2` / `1001002`）。

### 🐛 修复：「已信任」却 0 个来源（设备列表为空，2026-11-08）

真机开发者详细信息浮层回报：`DDK 原始读数：init=0 设备总数=1 Apple=1
config可读=是(结果=0 索引=0)`、`驱动扩展 已拉起=是 已绑定=是`、
`fd 通道定位完成：UDID=000081100001048A11E8401E`、`iPhone 已信任本机`，
但界面恒为「0 个来源 / 未选择设备 / 等待设备连接」，采集状态机空闲、会话=无，
点开始投屏无从下手。

**推翻上一轮假设**：`OH_Usb_GetConfigDescriptor` 在真机可读（结果=0），采集链路
的 DDK 前置条件其实都满足；断点在更前面一步 —— 设备根本没进 `this.devices`。

根因（代码级）：

- 设备列表走 `QtUsbContext::enumerate()`（`OhosUsbTransport.cpp:626`），读序列号
  必须先 `OH_Usb_ClaimInterface`。驱动扩展已绑定、fd 通道已开通道时 claim 可能
  失败，`serial` 为空；
- `OhosDeviceManager.cpp:218` 的 `if (serial.empty()) continue;` 把该设备**丢弃**；
- 环境探测 / 系统 USB / fd 配对这三条「绿」指标都不读序列号，所以全绿并不代表
  列表能填出设备；
- fd 通道通过 usbfs 控制读拿到的完整 UDID 此前只用于 `pairing_store::save_record`，
  从不回流到设备列表；配对成功也不触发重新枚举。

修复（4 个 C++ 文件 + 1 个 ArkTS 文件）：

- `OhosUsbDiagnostics.h` 新增进程级 `ohos_known_device` 缓存（header-only，无需改
  CMake）：保存「最近一次 fd 通道读到的 UDID」；`OhosUsbMux.cpp` 在 `connect_fd`
  读到 serial 时写入。
- `OhosUsbTransport.cpp::enumerate()`：仅在「恰好 1 台 Apple 设备且 serial 为空」
  时用该 UDID 兜底填入 `serial`（多设备不兜底，避免身份串台）；会话无效、
  `GetDevices` 失败、claim 失败、枚举汇总全部写进原生诊断。
- `OhosDeviceManager.cpp::refresh()`：枚举返回空且列表本就为空时，用同一 UDID
  兜底构造一条 `DeviceRecord`，让已信任设备至少能出现在列表里。
- `Index.ets`：删掉误导性的「需要启动 Apple 设备服务并连接 iPhone 或 iPad」
  （鸿蒙根本没有这个服务，是上游 WPF 逐字搬来的），改为如实区分「看得到但
  枚举不到 / 真的没插线」；浮层补 `lastError()`，越界采集状态（-1）的显示口径
  对齐 `decode_status_text()`。

正常路径行为不变：DDK 能读到序列号时不启用任何兜底。若真机仍不能投屏，新增的
「DDK 枚举结果：Apple 设备 N 台，序列号有效 M 台」「OH_Usb_ClaimInterface 失败」
「设备列表：DDK 枚举为空」等诊断行会直接指出卡点。
本机 `hdc list targets` 为空，**未做实装验证**，需真机复验。
不改版本号（仍为 `1.1.2` / `1001002`）。

### 🐛 修复：插线后 SIGSEGV（USB DDK 描述符路径，2026-11-08）

真机（MatePad Edge / HarmonyOS 7.0.0.111）报
`SIGSEGV(SEGV_MAPERR)@0x006b47bd90d60694`，故障线程为主线程，触发条件是插线。
本机 hdc 无设备、未拿到 cppcrash 完整堆栈，故按代码路径**加固**而非宣称确诊。

背景：ACL 放行前 `OH_Usb_Init()` 返回 201 直接短路，USB DDK 的深层枚举/描述符
代码在真机上**从未被执行过**；ACL 放行后插线第一次走到这些路径就暴露问题。

加固两类野指针风险（4 个文件）：

- `OhosUsbTransport.cpp` / `OhosUsbMux.cpp`：遍历配置描述符时直接索引 SDK 填充的
  裸指针 `config->interface` / `interface.altsetting` / `descriptor.endPoint`，
  零校验。现逐层判 nullptr + 计数上限（接口≤32 / altsetting≤32 / 端点≤16），
  异常时记一条诊断。
- `OhosEnvironmentProbe.cpp` / 上述两文件：`OH_Usb_GetConfigDescriptor` **失败时
  仍 `OH_Usb_FreeConfigDescriptor(config)`**。真机日志出现过该调用返回 -1；
  失败时出参不可信，free 它就是野指针释放。现统一只认「返回码成功 + 出参非空」，
  失败分支不碰出参。

正常路径行为不变；最坏情况降级为「读不到配置/端点」，不再杀进程。
若加固后仍崩，需要 cppcrash 完整堆栈才能继续定位。

### ✨ 新增：开发者模式下主界面常驻「开发者详细信息」（2026-11-08）

此前开发者模式（关于页连点版本号 7 次开启）的有线链路诊断**只挂在「等待设备连接」
空状态**里：设备一连上（走 `preview_ready_to_mirror`）或开始投屏，整段诊断就从界面
消失 —— 恰恰漏掉了最需要看链路状态的时刻。

现在把诊断抽成 `Index.ets` 预览区右下角的**可折叠浮层**，`devMode` 时常驻，
等待设备 / 已连接 / 投屏中 / 独立预览窗口占位四种状态都可见。内容三段：

- **设备**：UDID、名称、型号、系统、连接状态、通道（USB 有线 / AirPlay 无线）、投屏状态
- **投屏**：解码器状态、分辨率、帧率、延迟、音频、目标分辨率/帧率、核心 API 版本
- **链路诊断**：原生、系统 USB、fd 通道、USB 权限、环境诊断、驱动绑定、USB 驱动、窗口错误
  （原空状态那 8 条，有内容才显示）

浮层默认展开、点标题可收起；空白区域用 `HitTestMode.Transparent` 放行给下层画布，
不抢反向控制的输入事件。同步更新 `Index.ets` / `AboutWindow.ets` 的 devMode 注释
（含「非持久化」这一过时说法 —— 2026-10-31 起已持久化）。

不改版本号（仍为 `1.1.2` / `1001002`）。

### ✨ 扩展：开发者详细信息补齐「连接」链路详情（2026-11-08）

在上面浮层的基础上，把原三段（设备 / 投屏 / 链路诊断）扩成五段，把「iPhone 已信任
却仍不能投屏」所需的连接侧读数按排查顺序摊开：

- **设备清单**：逐台列出 `DeviceInfo` 全字段（UDID / 名称 / 型号 / 系统 / state /
  connectionType / usbConnected / deviceId / muxPort / 状态文案），外加选中项、
  当前通道（USB 有线 / AirPlay 无线）与 `usbMode`。
- **连接链路（六道闸门）**：配对提示 → ① 系统 USB 查询成败与 Apple 设备数 →
  ② DDK 权限查询与授予 → ③ 驱动扩展拉起与绑定 → ④ 环境探测 status 与 DDK 可见
  Apple 数 → ⑤ fd 备用通道在飞状态与剩余冷却 → ⑥ 采集状态机（`STATE_NAMES` /
  会话有无 / 状态消息）；并附驱动状态、界面提示。
- **无线 AirPlay**：接收端运行/端口、mDNS 响应器、注册/待广播/失败计数、已应答查询、
  最近来源、本机 IP、出向网卡、宣告成败、启动错误。
- **投屏读数**：在解码/分辨率/帧率/延迟/音频之外，补 `CaptureStatus` 实测
  宽×高、fps、延迟、视频帧、音频包计数。
- **链路诊断**：保持原 8 条（原生 / 系统 USB / fd 通道 / USB 权限 / 环境诊断 /
  驱动绑定 / USB 驱动 / 窗口错误）。

浮层随内容加高加宽：`320×220 → 370×260`。为避免 ArkTS 严格模式拒绝
`number + string`，数字拼接统一改成模板字符串并预转 `string`。

定位用途：「已信任」来自 fd 备用通道配对成功，与 USB DDK 采集链路互不共享；投屏起不来
时，用这六道闸门逐段判断卡在权限、驱动绑定、DDK 配置描述符还是采集状态机。
不改版本号（仍为 `1.1.2` / `1001002`）。

### 📌 状态更正：`ACCESS_DDK_USB` 的签名 ACL 已就位（2026-11-08）

**本工程此前多处文档写的「ACL 拿不到 ⇒ 带声明的 HAP 装不上（9568289）⇒ 请用
AirPlay」已作废。** 核实结果：

- [`build-profile.json5`](build-profile.json5) 的 `signingConfigs` 指向
  `~/.ohos/config/default_iPhoneMirror-ohos*.p7b`，该 profile 的 `acls.allowed-acls`
  已含 `ohos.permission.ACCESS_DDK_USB`（`issuer: app_gallery`，含本机 UDID）；
- 当前 `entry-default-signed.hap` 的 `module.json` 也带着该权限声明；

⇒ 带该声明的 HAP **可以直接安装**，`OH_Usb_Init()` 不再因权限返回 `201`。
`9568289` 是 2026-10-01 用旧 p7b 时的历史故障，不是当前状态。

已同步修正 `README.md`、`SUPPORT.md`、`SECURITY.md`、`module.json5` 注释、
`FirstRunSetupWindow.ets`（含 i18n）、`UsbManagerHost.ets`、
`OhosUsbFdTransport.h`、`Index.ets` 中的过时表述。

**仍需真机复验的不是签名，而是链路**：驱动扩展 bind（`22900001`）、设备枚举与
「信任此电脑」弹窗，状态见 [`docs/有线连接实施方案.md`](docs/有线连接实施方案.md) §0.2。
usbManager fd 备用通道已能绕开 bind 闸门。另外 `WRITE_IMAGEVIDEO` 的 ACL 当前
profile **没有**，截图仍写应用私有目录，未改回系统相册。

> 说明：下方 1.1.2 及更早条目里出现「装不上 / 临时移出声明」等描述，仅对应**当时**
> 的签名材料与版本，属历史记录，不代表当前状态，故未逐条篡改。本次为文档状态更正，
> 不改版本号（仍为 `1.1.2` / `1001002`）。

### 🔧 修复：GPL-3.0 分发合规缺口（9 项）

按 GPL-3.0-only 与各第三方组件许可的原文逐条核对后，发现并修掉 9 处缺口。
其中前 5 项属于「一分发就违规」，后 4 项是声明精度问题。

**① 许可证全文此前根本没随 HAP 分发（§4）**

`LICENSE` 只躺在仓库根目录，打出来的 HAP 里 14 个条目一个许可文件都没有。
现在七份文本全部打进包内 `entry/src/main/resources/rawfile/licenses/`：

| 文件 | 来源 |
|---|---|
| `gpl-3.0.txt` | 仓库根 `LICENSE` |
| `third-party-notices.md` | 仓库根 `THIRD_PARTY_NOTICES.md` |
| `openssl-apache-2.0.txt` | `cpp/third_party/openssl/LICENSE` |
| `fdk-aac.txt` | AirPlayServer 的 `fdk-aac/NOTICE` |
| `airplayserver-mit.txt` | AirPlayServer 的 `LICENSE-airplayserver` |
| `playfair-gpl-3.0.txt` | PlayFair 的 `LICENSE.md` |
| `fluent-icons-mit.txt` | `tools/fluent-icons/LICENSE` |

配套 `tools/sync_license_files.py` 做同步，带 `--check` 模式 —— 副本与源码树里的
权威副本漂了就直接报非零退出码，提交前跑一次就知道有没有漏同步。**② 第三方声明里的三条路径指向不存在的目录**

声明里写的是 `vendored/...`，工程里压根没有 `vendored/` 目录（真实位置在
`entry/src/main/cpp/third_party/airplayserver/`）。照着声明去找许可文件会一头雾水，
已全部改成真实路径。

**③ FDK AAC 的许可指向了一个 0 字节空文件**

`MODULE_LICENSE_FRAUNHOFER` 是 AOSP 留下的占位空文件，而 FDK 许可 §2 要求
"retain the complete text" —— 空文件不构成完整文本。声明改指 `NOTICE`（4447 字节
完整版），并在声明里写明为什么不是那个空文件。

**④ OpenSSL 缺 Apache-2.0 全文（§4(a)）**

`cpp/third_party/openssl/` 此前只有头文件，一份许可文本都没有。补上官方
`LICENSE-2.0.txt` 原文（11358 字节，含 APPENDIX 段，比 OpenSSL 自带的
`LICENSE.txt` 更完整）。

**⑤ Fluent System Icons 缺 MIT 全文（MIT §"substantial portions"）**

界面图标用的 32 个 Microsoft Fluent System Icons（MIT）SVG 被**逐字**搬进
`tools/fluent-icons/`，并由 `tools/gen_fluent_icons.py` 编译进
`FluentIcon.ets` 随 HAP 分发 —— 路径数据与 viewBox 一个字符没改，属于
「substantial portions」。MIT 要求版权与许可声明随分发保留，而仓库里此前
**一份 Fluent 的 MIT 文本都没有**（第三方声明里只有一条上游链接）。

现在补上 `tools/fluent-icons/LICENSE`（上游 MIT 原文），随包分发为
`rawfile/licenses/fluent-icons-mit.txt`。

### 📄 新增：应用内可读的「许可全文」窗口（§5(d)）

「关于 → 许可全文」现在能直接读，不用跳 GitHub。左侧列表、右侧等宽字体全文滚动，
**七份**文档都在里面。

在此之前第三方声明在应用内**完全不可达** —— 只有个跳仓库的链接，§5(d) 的
「适当法律声明」无从满足。

> ✅ **已在真实 HAP 上验证**：`hvigor assembleHap` BUILD SUCCESSFUL，解包
> `entry-default-signed.hap` 确认七份文本都在 `resources/rawfile/licenses/` 下，
> 且与源码树里的权威副本**逐字节一致**（md5 全部吻合）。包内 `module.json`
> 版本号 1.1.2 / 1001002，`main_pages.json` 含 `pages/windows/LicenseWindow`，
> 页面已编译进 `modules.abc`。

### 📋 改进：About 页补齐版权与无担保声明（§5(d)）

「关于」页新增「许可与版权」区块：

```
© 2026 iPhoneMirror contributors · 衍生自 RayrenSX/iPhoneMirror
本作品以 GPL-3.0-only 发布；第三方组件各自保留其原始许可。
本程序按「现状」提供，不附带任何明示或默示的担保，包括适销性与特定用途适用性的担保。
```

原按钮（跳 GitHub 看 `LICENSE`）保留 —— 一个看仓库，一个看包内全文，两条路都通。

### 🔧 修复：修改声明缺日期（§5(a)）

GPL §5(a) 要求衍生作品「显著标注修改并给出**相关日期**」，原来的 modification
notice 只有改动描述没有日期。README 现补为：

> _修改日期：2026-11-07（鸿蒙移植；首次在 GPL-3.0-only 下发布）。_

### 📝 改进：第三方声明补齐 FDK 的三条硬约束

FDK AAC 许可有三条容易被忽略的硬约束，逐条写进 `THIRD_PARTY_NOTICES.md`：

| 条款 | 约束 | 本工程的应对 |
|---|---|---|
| §3 | **无专利授权** | GPL §11 只覆盖贡献者贡献的专利，AAC 专利须另经 Via Licensing 取得 —— 声明里明说本项目未持有 AAC 专利授权 |
| §2 | 不得收取 copyright license fees | 本项目不收费 |
| §2 | Fraunhofer 不得为其背书 + 修改版须标注 | `compat/fdk-aac/` 是本工程新增的 ARM 架构补齐文件，属 *modifications thereto*，须显著标注改动与日期 |

FDK §2 要求的「免费提供完整源码给二进制接收者」靠公开 GitHub 仓库满足
（417 个 FDK 源文件全部 git 跟踪）。

### 🏷️ 改进：补全 SPDX 许可头

自有源文件共 108 个（`cpp/ohos/` 6 个 + `ets/` 52 个，含新增的 `LicenseWindow.ets`），
此前只有 50 处 SPDX 标注，现在逐文件补上 `SPDX-License-Identifier: GPL-3.0-only`，
覆盖 108/108。配套 `tools/add_spdx_headers.py` 可重复执行，
`--check` 模式只报缺失不改。

`ets/common/FluentIcon.ets` 是生成文件（`tools/gen_fluent_icons.py` 产出），脚本不改它 ——
生成器已改为输出 SPDX 头，文件本身也手工补齐了。

> `cpp/Core/**` 的 48 个上游拷贝文件**刻意不补** —— CONTRIBUTING § 1.1「上游文件零改动」，
> 插一行注释就破坏「逐字节一致」这条可校验的不变式；上游本身是 GPL-3.0-only，
> 由仓库根 `LICENSE` 覆盖。

### 🔧 修复：SPDX 脚本把 10 个文件的 CRLF 行尾改写成了 LF

补 SPDX 头时用了 Python 的文本模式读写：读的时候 universal newlines 吃掉 `\r`，
写的时候 `newline=None` 又按 `os.linesep` 落盘 —— 一来一回，**整个文件的行尾
被改写**。git diff 随后把每个文件都报成几百行改动，真正的两行 SPDX 头被淹没
在噪声里。

现在改成**二进制读写**并按原文件的首个换行符生成前缀。已恢复的 10 个文件
（`OhosHidMessage.cpp` / `OhosInputBridge.cpp` / `GlowLayer.ets` 等）内容与
HEAD 逐字节相同，只多了两行 SPDX 头。`tools/gen_fluent_icons.py` 的输出也
改成沿用目标文件的行尾符 —— 否则同一份生成器在不同机器上产出的行尾不一样。

### 🌍 改进：新增文案补齐英/繁中语言档

新增的 23 条文案同步进 `ZH2EN` 与 `ZH2HK` 两张表（两表均 334 key，无重复键）。

### 🔧 修复：配对链路此前不在编译自检范围内

`tools/try_compile.sh` 的源文件列表停在 `OhosUsbTransport.cpp` / `OhosVideoDecoder.cpp`，
**有线配对链路一个文件都没覆盖** —— `OhosUsbMux` / `OhosPairing` / `OhosPairingPki` /
`OhosPairingStore` / `OhosCoreDeviceTunnel` / `OhosHidMessage` / `OhosInputBridge` /
`OhosIosAfc` 全在自检之外，改了也不报错。而这些正是「iPhone 信任弹窗慢」这条链路的
全部实现。现在补进列表（38 个翻译单元，NDK 逐个 `-c` 全过）。

顺带补上 `third_party/openssl/include` 的 include 路径 —— 与
`CMakeLists.txt` 的 `target_include_directories` 对齐，此前 `OhosIosAfc.cpp`
连编译都过不了（`openssl/bio.h` 找不到）。

## 1.1.1（2026-11-07）

### 🎨 改进：关于页只展示最新版本的更新内容

应用内**不再展示历史更新**。「关于 → 版本更新」现在只铺开当前版本的更新条目，
不再按版本分组、也不再有「之前的更新」这类历史折叠块 —— 每天连续迭代出十几个
版本号是开发节奏，不是用户关心的功能边界，摊成一长列表只会让人看不清"今天
到底改了什么"。

- 历史逐版记录完整保留在仓库的 `CHANGELOG.md` 与 `docs/CHANGELOG-archive.md`，
  关于页页脚的「更新日志」按钮跳 GitHub Releases，那里本来就是按版本分的档案。
- 应用内的内嵌常量从「版本数组 + 折叠分组」收敛成单个 `LATEST_RELEASE`；
  发新版本时整体替换这一个常量即可，旧版条目不再往里堆。

### ✨ 新增：iOS 有线文件浏览（AFC）

主界面侧边栏新增「文件」入口，走 **AFC（Apple File Conduit）** 直连 iPhone 内部存储：
面包屑路径、目录进退、文件下载到沙箱 `Downloads`、删除、新建目录、重命名。

链路是完整自己实现的（上游 Windows 版没有这条，它走 Apple AMDS 的本地 socket）：

```
lockdown StartSession ──TLS──▶ lockdownd
    └─ StartService(com.apple.afc) ──▶ 新 mux 实例开 AFC 隧道 ──TLS──▶ AFC 帧
```

- 主机侧证书/私钥由 `CryptoArchitectureKit` 生成，ECDSA + SHA-256，与 iOS 配对记录同规格。
- 配对记录落盘复用，第二次连接不再重新握手。
- AFC 帧按 iOS 协议实现：magic `CFA6LPAA` + 40 字节小端头，支持 READ_DIR / FILE_INFO /
  OPEN / READ / WRITE / REMOVE / MAKEDIR / RENAME。

### 🔧 修复：usbmux 隧道被设备 RST（`th_off` 编码错误）

自研裸 USB mux 开隧道时，设备直接回 RST（"设备拒绝连接端口 62078"），换源端口无效。
对照上游新版 `tools/iostouch/qt/usbmux_usb.py` 找到根因：

| 字段 | 修复前 | 修复后 |
|---|---|---|
| `th_off` | `0x05` | `0x50` |

`th_off` 是 4 bit 数据偏移，占 tcphdr **高 4 位**（低 4 位是保留位）。20 字节头的正确
编码是 `0x50`；写 `0x05` 会让设备按高 4 位算出「头长 = 0」，整条 SYN 报文错位被判为
坏包 ⇒ 直接 RST。已加 `static_assert` 把这条不变量钉死，改错直接编译不过。

顺带对齐上游的两处序号语义：

- 收到 SYN|ACK 时 `tx_ack = 设备 seq + 1`（设备 seq 可能不是 0，不能用 `+= 1`）。
- 收到数据后 `tx_ack = seg.seq + len(payload)`。

以及三项健壮性：

- 收包按设备报的 `th_off` 切载荷（不再写死 20 字节），越界回退。
- 按 `(sport, dport)` 校验连接配对 —— 设备可能同时开着别的连接，串台的报文不再被
  误判成「本隧道被重置」。
- `OhosUsbFdTransport` 新增 `clear_halt`（USBDEVFS_CLEAR_HALT），认领接口后重置
  主机侧 DATA toggle，避免重开链路时第一个包被静默丢弃。

### 🔧 新增：USB 第二通道（usbManager 授权路径）

USB DDK 通道要求 `ACCESS_DDK_USB` 进签名 profile 的 ACL，外部安装拿不到。
新增 **usbManager 备用通道**：`usbManager.requestRight` 弹一次设备级授权窗
（不查签名 ACL），`getFileDescriptor` 拿到标准 usbfs 节点的 fd，native 直接在 fd
上做 bulk / 控制传输。授权一次长期有效。

配套：`ACCESS_DDK_USB` 权限放回 `requestPermissions`（`usedScene.abilities` 写
`EntryAbility` —— 真正调 `OH_Usb_*` 的就是它），USB 设备 PID 白名单补全。

### 🧹 移除：安卓相关代码与本地终端

- 删除 ADB 探测（`OhosUsbFdAdbInfo` / `discover_usb_fd_adb` / `collect_usb_candidates`），
  HAP 内 `ADB` / `android` / `DeX` / `Miracast` / `三星` 关键字 0 命中。
- 删除三星 DeX 提示文案、侧边栏的「终端」入口、`TerminalWindow` 页面与
  `JsLocalShell*` 六个 native 导出（含 `localShell*` 类型声明）。
- 保留「文件」入口（iOS AFC）。

### 🐞 修复：子窗口创建 401（首启向导打不开）

真机上点首启向导弹出 `401` 创建失败。根因不是 `createSubWindow` 参数，而是
**页面没有注册进 `main_pages.json`** —— `setUIContent` 在 LoadContent 阶段找不到
路由，直接失败。补注册 4 个此前漏掉的页面：`FirstRunSetupWindow` /
`KeyboardMappingEditorWindow` / `KeyboardMappingWindow` / `WindowStyleSettingsWindow`。

同时 `SubWindow` 增加 401 分级降级链：去 `isModal` → 去 `windowRect`，且
`windowRect` 先夹到物理屏内（`display.getDefaultDisplaySync`），避免尺寸越界。

### ✨ 新增（v1.1.0 之后的 P1/P2 批次）

- **首启向导窗口** `FirstRunSetupWindow`。
- **繁体中文（台湾）**语言档。
- **窗口风格设置窗口**：独立预览窗口透明度 + 悬停不透明。
- **键盘映射**：管理器 + 编辑器向导 + 数据模型 / 持久化（执行待绝对触控后端）。
- **独立预览窗口**：华为多屏协同风格 —— 画面铺满 + 上下毛玻璃浮层栏（反控开关 +
  键盘映射入口）。

### 🔧 其他底层

- 修复 42 个 ArkTS 编译错误（`hvigor assembleHap` 已 BUILD SUCCESSFUL）。
- 清理 i18n 表内重复键（`'取消'` 与 `'下一步'` 在 ZH2EN/ZH2HK 各重复定义，前者被
  后者静默覆盖）。
- 解码器硬解零像素针对性重试 + 策略链 / 参数集诊断。
- USB 批量读按 memmap 实际容量裁剪长度（驱动报出异常大的 `transferedLength` 时
  越界读）。
- 音频渲染器 `set_volume` / `set_enabled` 裸读句柄与 `stop()` 的 Release 并发即 UAF；
  帧可用通知与「持 capture_mutex 析构解码器」构成 ABBA —— 两处都改为锁内只摘指针、
  锁外销毁。

### 📦 依赖变更

- **OpenSSL 3**（`libssloh.so.3` / `libcryptooh.so.3`）随 HAP 分发 —— AFC 的两条
  TLS 会话需要。NDK 不带 OpenSSL，改为引入本机 hnp python 环境的 3.0.15 运行库
  + conda-forge 的 3.0.7 头文件；`compat/openssl` 垫片用 `include_next` 让路，
  头文件路径排在 compat 之后，垫片自动失效。

## 1.0.68（2026-10-12）

### 修音频回音 / 电音 / 卡顿的根因：`queued_frames_` 每包双倍计数（一行修复）

用户实测：投屏音频有**回音、电音（机器人声）、卡顿不连续**。定位为鸿蒙移植独有的
一个计数 bug，**删掉一行**解决。

**根因（`entry/src/main/cpp/ohos/OhosAudioRenderer.cpp`）**

`enqueue()` 里 `push_bytes(pcm)` 之后还有一句 `queued_frames_ += frames;`，
而 `push_bytes()` 内部（`:256`）**已经在按实际写入字节累加 `queued_frames_`**
→ 每个音频包被计成 **两倍**。

对照上游即可确认是本端独有：

| 后端 | `queued_frames_` 自增点 |
|---|---|
| 上游 `WasapiRenderer.cpp` | 只有 `:189` 一处（无 `push_bytes` 助手） |
| `LinuxPipeWireAudioRenderer.cpp` | 只有 `:126` 一处 |
| **`OhosAudioRenderer.cpp`（修复前）** | **两处**：`:176` + `:256` |

鸿蒙移植抽出 `push_bytes()` 助手时，把原来那句自增留下了 → 只有本端是双倍。

**三个症状如何由它产生**
1. **回音**：计数器虚高 ⇒ `pull()` 的 `min(frames_wanted, queued_frames_)` 许可复制
   超过环内真实数据量的帧 ⇒ 读到 `read_frame_` 之后**已播过的旧 PCM** ⇒ 听感重复/回声。
2. **电音**：读到的是陈旧/未初始化数据 ⇒ 机器人声、失真。
3. **卡顿**：虚高越过 `permitted_existing` ⇒ `plan_wasapi_enqueue` 误判积压、丢旧帧
   并把 `read_frame_` 推进到无效位置 ⇒ 真实音频被成段丢弃 ⇒ 断续。

**附带澄清一段历史悬案**：日志 v1.0.54 记有「欠载 362 次/26s」，之后预缓冲被反复调整
（4→8→16→再撤回 4 包，见本文件 `:87-102` 的注释）。那个"欠载"极可能就是这个双倍计数
造成的**假象**（计数器虚高引发持续误丢包），调缓冲是在跟影子打架。
本次**不动**缓冲阈值（起播 4 包 / 高水位 6 包），先修计数，再看真实欠载还剩多少。

**改动范围**：仅 `OhosAudioRenderer.cpp` 一处删除 + 说明注释。
未动 `PcmBufferPolicy`（三端共用）、未动上游、未动视频链路、未改缓冲阈值。

## 1.0.67（2026-10-12）

### 打通构建链：SDK 23→26 + hmos-clt 兼容（首次真机可装）

此前所有版本（v1.0.62/63/65/66）**从未真正装上过真机**——构建链一直是断的，
这次连修三处后 HAP 终于能在设备上安装运行（真机截图已证实）。

1. **SDK 23→26**（`88484cc`）：`build-profile.json5` 三处版本 `6.1.0(23)` → 26，
   匹配 DevEco 已装工具链（此前 23 已不在支持范围，Sync 直接拒）。
   与早前驳回 DeepSeek「23→26」的情形正好反转：当时 23 能构建，现在 23 构建失败。
2. **移除手填 `compileSdkVersion`**（`173c06e`）：DevEco 对手填 SDK 串的比对 bug
   （`26.0.0(26) is not within the supported range of 26.0.0(26)`，值等于范围却被拒），
   按其提示"Use the default value"交还默认解析。
3. **SDK 版本改纯点分写法 `26.0.0`**（`9a9de04`）：hmos-clt 构建服务报
   `00308018 api version parameter is illegal`。读其源码确认根因——
   `@ohos/sdkmanager-common` 的 `ApiVersion` 不认 `X.Y.Z(API)` 括号写法，且
   `oldVersionReg` 只匹配单数字主版本（`6.1.0(23)` 能过、`26.0.0(26)` 必炸），
   双数字主版本只有 `newDotSeparatedVersion` 能接、但要求**纯 `26.0.0` 无括号**。
   三处版本统一改纯点分，hmos-clt 与 DevEco 双端兼容。

**真机验证收获**：App 跑起来后，v1.0.65 的状态行诊断首次真实生效——
连接 iPhone 后状态行报「AirPlay 解码器未产出图像：已推 1 帧 callB=0 … IDR 0」，
**这正是 no-IDR（配置包不发 IDR）场景的实锤**，与 v1.0.66 更正后的判断一致：
"不显示"是解码侧问题，不是 v1.0.62 着色器回归。

## 1.0.66（2026-10-12）

### 更正 1.0.65 对「不显示」根因的归因（纯文档，零代码改动）

1.0.65 的日志把"改 v1.0.62 着色器后画面根本不显示"当成渲染侧回归的判定位。
**静态核查着色器源码后，这个结论站不住，特此更正**（诊断代码本身保留、仍正确）。

**证据（`entry/src/main/cpp/ohos/OhosPreviewRenderer.cpp`）**：
- 片元着色器是 `#version 300 es`（line 95），`texelFetch` / `textureSize` / `ivec2`
  全是 ES 3.0 合法语法 → **能编译、能链接**，不会因 v1.0.62 改动而编译失败。
- 两个采样器是普通 `sampler2D`（`y_texture` / `uv_texture`，line 98-99），**不是**
  `samplerExternalOES` → `texelFetch` 在普通 `sampler2D` 上合法，外部纹理禁 `texelFetch`
  的坑也不存在。
- v1.0.62 的改动**只重算了 `cb` / `cr`（色度）**；亮度 `y` 仍走原 `texture(y_texture, uv)`
  （line 113，未动）。色度算错最多是偏色/彩边，**不可能让整屏变黑**——亮度通道一直在画。
- 纹理分配也印证：luma 是 `GL_R8` 全分辨率、chroma 是 `GL_RG8` 半分辨率
  （`ensure_textures`，line 371-381），上传路径各自独立。

⇒ **v1.0.62 着色器改动不可能是"根本不显示"的成因。** 1.0.65 日志里"后者即 v1.0.62
着色器回归判定位"一句是误判，撤掉。

**那"不显示"到底断在哪？**（1.0.65 的诊断分支仍能一键区分，只是判定位要换）：
- 解码器 0 帧输出 → 状态行报"解码链未通"。**最可能是 no-IDR（配置包不发 IDR）这类
  解码侧问题**，正是 v1.0.63 入队侧自愈的靶子；
- 解码出帧但 `previewDiag.drawOk == 0` → 渲染器/EGL 侧（surface 未挂 / swap 失败 /
  makeCurrent 失败）。这才是 1.0.65 新分支真正能抓到的渲染侧故障。

下一次真机实测，看状态行这一行即可：报"解码链未通"就走 no-IDR 重连路径（v1.0.63 自愈
或 App 内「应用/停止」），报"解码出帧但预览 0 上屏"才是真正的渲染侧问题。

## 1.0.65（2026-10-12）

### 让"不显示"根因可一键判定（纯诊断增强，零 ABI 风险）

起因：v1.0.62 改完着色器后报"画面根本不显示"，v1.0.63 按"无 IDR 流"做了入队侧自愈，
但**根因从未被真机确认**。状态行只能看到解码侧，看不到渲染侧 —— 于是一直分不清是
"解码器没出帧"还是"解码出了、但渲染器/着色器没上屏"。后者恰恰是 v1.0.62 着色器怀疑的
判定位。

排查发现渲染链诊断（`PreviewRendererDiag`：`attached` / `drawOk` / `swapFailures` /
`makeCurrentFailures` / `dropNoDisplay` 等）早在 NAPI 层就已发出（`previewDiag` 对象）、
`.d.ts` 也已声明，但 `Index.ets` 从未读取它 —— 数据在传输线上却没人用。

**本版把 `ap.previewDiag` 接进状态判定**：

1. 解码器出帧（`decodedFrames > 0`）但 `previewDiag.drawOk == 0` 时，状态行不再谎报
   "实时镜像中"，而是明确报 **"解码器在出帧但预览 0 次上屏（渲染器/着色器问题）"** ——
   这正是"改了着色器后直接不显示"那类回归的判定位，以前会被 happy-path 当成假成功。
2. 解码链未通的旧分支末尾追加渲染侧现场（`预览未挂载` / `解码有帧但预览0次上屏(…)`）。
3. no-IDR 提示补上 App 内重连指引：可点「应用/停止」按钮在 App 内重连，不必非去 iPhone
   控制中心。

下一次真机实测，状态行这一行就能直接告诉我们断点落在解码器还是渲染器，不再两头猜。

## 1.0.64（2026-10-11）

### 对外文档的诚实性收紧（**纯文档，不含任何代码改动**）

起因：外部审计（DeepSeek）对三方对照工作区跑了一份 `Core` 层差异报告。我逐条复核后，
采纳其中**零风险且与事实一致**的两条，驳回其余。**本版不碰任何源码**。

**修的两件事**：

1. **README 不再宣称 USB 有线投屏可用**。
   `module.json5` 里 `ACCESS_DDK_USB` 已被注释移出（该权限 `availableLevel` 是 `system_basic`，
   必须进 AGC 签名 profile 的 `acls.allowed-acls`，带上安装直接报 `9568289`）。
   但 README 功能清单仍白纸黑字写着 `✅ USB 有线投屏` —— 用户按文档插线必然失败，
   还会以为是自己的线或手机坏了。已改为 `⚠️` 并在「请先读」段写明原因与替代方案（用 AirPlay）。

2. **第三方许可声明不再失实**。
   `THIRD_PARTY_NOTICES.md` 整份是从上游 Windows 版搬来的：FFmpeg 8.1.2 的 `ffmpeg.exe`、
   PowerShell 脚本 `*.ps1`/`*.psd1`、WPF-UI、Markdig……这些在鸿蒙移植里**都不存在**。
   更关键的是 AirPlayServer 一节那句 *"the application does not link to the receiver"*
   描写的是 Windows 版的进程隔离架构（外部 DLL + named pipe），而鸿蒙版
   `CMakeLists.txt` 里明写 `target_link_libraries(im_core ... airplay_receiver)`
   —— 是**真的静态链接**。据该句判断许可义务会得出错误结论。
   已在文件头加醒目章节：列明鸿蒙版实际链进 `libim_core.so` 的**三个**第三方组件
   （AirPlayServer / MIT、PlayFair / GPL-3.0、FDK AAC / Fraunhofer）及真实路径，
   并注明后文 Windows 条目仅作溯源。

**记一笔但暂不改（已在 SECURITY.md §五写明理由）**：
vendored `plist.c` 的 `bplist_parse_object` 自身递归、**无深度上限**，理论上可被超深嵌套
plist 耗尽调用栈。暂不修的两个理由：① 攻击者须先在同一局域网连上你的 AirPlay 会话；
② 修补点在第三方源码内，本地 fork 会失去「Core 层与上游逐文件可比对」这条最值钱的资产
（三方刚验证过：与 Linux 分支仅 4 个文件差异、纯新增、零删除零改写）。

**驳回的一条**：审计建议把 `build-profile.json5` 的 SDK 从 23 提到 26 并对 `Index.ets`
补 2 个类型导入。不采纳 —— 现有 SDK 23 在你机器上**构建成功过多次**（v1.0.60/61/62 均已实机验证），
而改到 26 会强制要求 DevEco 26.0.0+，有把「能构建」变成「不能构建」的风险；
且主仓 `Index.ets` 内 `DecoderDiag` / `PreviewRendererDiag` 两个标识符 grep 零命中，
报告的 6 处类型错误落点未能复核到。**若你的 DevEco 确为 26.0.0+，告我一声，我再单独处理。**

自检：纯 Markdown 改动，不涉及 ArkTS / C++，`try_compile.sh` 与 `check_arkts_types.py` 不适用。

## 1.0.63（2026-10-11）

### 「iPhone 给的配置包后没 IDR」边界自愈 + 状态行明确提示

**上版诊断回顾**：用户装 v1.0.62 后画面黑屏，截图右下角的状态行自带断点读数（`已推 661 帧、callback=0、IDR0、slice667` + `★ 收包已停滞 29.9s`）。
v1.0.62 那次改动只在 shader 上做手动 chroma 上采样，**没改解码链**——`callback=0` 不可能由 shader 引起。
真正撞上的：iPhone 启动镜像后那条流里**只有 SPS+PPS，紧跟的全是 P 帧 slice 没有 IDR**。iOS 这种状态是偶发的（一周 1–2 次），
vendor 协议库也没暴露 /feedback flush 接口让我们主动让 iPhone 重新发 IDR，所以 OH_VideoDecoder 没 IDR 不会出帧、
解码链 0 回调 → 没有 `present()` → 画面停在初始清屏态（`OhosPreviewRenderer.cpp:477` 的 `glClear(0,0,0,0)`）。

### 本版改的事

**1. 入队侧截短非 IDR 帧（`OhosAirPlayReceiver.cpp`）**

- 新加 4 个状态量：`g_demand_idr_after_reconfig`、`g_no_idr_dropped`、`g_no_idr_reconfigures`、阈值 `kNoIdrFrameThreshold=60`。
- 触发条件：参数集已就绪（`g_param_sps.size() > 0 && g_param_pps.size() > 0`）+ 累计入队 ≥ 60 帧 + `g_nal_idr == 0` 且不在已有"等 IDR"状态。
- 触发后：进入 `demand_idr_after_reconfig` 模式 —— 非 IDR 数据帧直接丢，直到下次带 IDR slice 的包入队才退出。
- 跨会话清零防误伤。

### 为什么入队侧就够

- 解码器是 OH_VideoDecoder 黑盒，stateful 实例即便 pending_input_ 排空也要等 IDR 重新激活；
  而我们不能销毁它（必须走策略链，已经走到末档 `strategySwitches=3`）。
  解码器策略链不是问题 —— 问题是流端没 IDR。
- vendor 库 (`raop_rtp_mirror.c`) 没有暴露请求 IDR 重新发送的接口；
  RTSP 端虽有 `/feedback` 但只是 **iPhone → 接收端** 的单向反馈。
- iPhone 系统不会主动补 IDR：实测那台 iPhone 在配置包后发了 667 个非 IDR slice 后停发，
  没有 RTSP RE-INVITE、没有自动 IDR 重新协商。

### 2. 状态行加了明确的恢复指引（`Index.ets`）

- 在"已连但解码链未通"分支末尾追加："⚠️ 配置包无 IDR，请在 iPhone 控制中心重新点一次屏幕镜像"
- 解码链零输出时这是一眼能看见的指引，不再要靠猜"为什么黑屏"。

### 3. 导出三字段（`OhosAirPlayReceiver.h` / `napi_bridge.cpp` / `Index.d.ts`）

- `videoNoIdrDropped`：截短掉的非 IDR 数据帧数
- `videoNoIdrReconfigures`：已发起截短 + 请求解码器重建的次数
- `videoDemandIdrAfterReconfig`：当前是否还卡在截短模式

### 老实交代边界

本版 v1.0.63 **无法让 iPhone 在不重连的情况下拿到 IDR** —— 那需要 iOS 端修或 vendor 库加 /feedback。
本版能做的是：**让用户从"画面黑屏、不知道为啥"变成"立即明白是要在 iPhone 端重连"**。

---

## 1.0.62（2026-10-11）

### 画面"色边糊"修复：shader 手动 chroma 上采样（替代 GL_LINEAR 默认）

**用户报**：「画面有些地方是糊的」（v1.0.61 装机实测）。

**根因**：NV12 的 UV 平面是 **4:2:0**（W/2×H/2），每 2×2 个 Y 像素共享一个 cb/cr。Y 是全
分辨率（文字/图标清晰），UV 只有 1/2 像素（**色度边缘糊一倍**）。旧 shader 直接
`texture(uv_texture, uv)` + `GL_LINEAR` 默认滤波，在 chroma 锐利边界（按钮彩色边框 / 皮肤
色调 / UI 渐变）上做简单双线性平均 → 色边糊。

**改法**：用 `texelFetch` + 4 邻居手动双线性，按 4:2:0 chroma 真实中心对齐重新上采样，比
GL_LINEAR 在 chroma 上更准确。

**老实交代物理上限**：iPhone AirPlay 镜像源端 H.264 编码就是 4:2:0 采样，色度物理上限只
有 1/4 —— shader 改得再好，色度也不会比源端更清晰。本次修的是**算法叠加上去的糊**，
不是源端物理糊。

**自测方法**：iPhone 切到一张**纯色图**（红/蓝/绿），看屏幕镜像：
- 纯色也糊 ⇒ 算法糊（这版应已修）
- 纯色清晰、操作界面糊 ⇒ 源端物理糊（修不动）

自检：宿主 28/28。

## 1.0.61（2026-10-11）

### 视频诊断：加收包率（videoRxRate），区分"源端 30 fps"和"我们丢了一半"

**用户反馈**：「视频并没修好，延时太高，帧率太低」。28.2 fps + 76 ms 这两个数对日常用
不算好，但**它们的成因不一样**：

- **28.2 fps**：可能是 iPhone 源端就是 30 fps（iOS AirPlay 镜像默认 30 fps，需要长按
  控制中心镜像才能切 60 fps），也可能是 iPhone 源端 60 fps 但我们丢了 50%+（v1.0.55
  队列上限 2 + 软解跟不上）。
- **76 ms**：iPhone 编码 + 打包 ~50 ms + WiFi ~10–20 ms + 我们侧 ~10 ms —— 我们侧
  只占约 1/7。

**改法**：只加诊断读数，**不动队列上限也不动算法**。

- `videoRxRate` 状态字段（基于 `videoFrames` 差分 = iPhone 实际发来多少）
- 状态行追加 `· 收包 N fps/解码 N fps（已拿满 / ★丢 N fps）`
- airplayFps 是解码器真出帧率；两者相等 = 已拿满；差很多 = 我们侧丢帧

下次截图看一眼就能分清：

- `已拿满` ⇒ iPhone 源端就是 30 fps，我们已接近拿满，**视频这条线到这了**
- `★丢 N fps` ⇒ iPhone 源端 60 fps，我们侧丢帧，**立刻把队列上限 2 → 5–6 修**

C++ 零改动；ArkTS 0 错 4 警告；alias 0。

## 1.0.60（2026-10-05）

### 撤回 v1.0.58 的 PCM 增益 ramp + 收紧音频缓冲到 v1.0.50 的口径

**用户报**：「有回音 / 持续电音 / 嗡嗡底噪 / 延迟大 / 和画面错位」。核完症状对应的
机制后做了两件事：

**撤回 v1.0.58 的 PCM ramp**：那条改的方向错了。PCM ramp 是上游用来消除"音量滑杆/
启停时的硬切咔咔"（WasapiRenderer.cpp:314-335），但用户的核心症状是"持续电音/底噪/
延迟/错位"，PCM ramp 对这几条**没有因果**。撤回到系统级音量（`OH_AudioRenderer_SetVolume`）。

**收紧音频缓冲**：v1.0.54/57 把起播预缓冲 4 包涨到 16 包、积压 6 包涨到 32 包，
当时为了"对照上游无线档"。但**鸿蒙侧没有音画同步**（上游也搜不到 audio-video sync
逻辑），音频延迟 570ms 与视频延迟 250ms 必然错位 ~280ms —— 嘴对不上嘴。回到
v1.0.50 的口径：起播 4 包（≈87ms）+ 积压 6 包（≈130ms）→ 音频总延迟 ~220ms，与
视频更接近。

**保留**：v1.0.54 的「重传等待窗 16 包」（修电音的真东西）、v1.0.55 的「非阻塞取帧」、
v1.0.59 的「低延迟开关关闭」（色对优先）。

### 剩下的症状需要你给更多信号

撤回 ramp / 收紧缓冲这两条是**我能从代码侧确定的修法**。剩下「回音 / 持续电音 /
嗡嗡底噪」从代码看不出确定根因，需要你给：
1. 准确听感（开头爆音？中段电音？单声道？左右反？）
3. 状态行：`AAC解码错误 N`、起播延迟 (从开始连接到出声间隔)、`underruns N`

## 1.0.59（2026-10-05）

### 撤回：颜色变差的根因是 v1.0.55 开的低延迟开关

用户报「颜色越来越差，最开始那版颜色至少正确」。核 v1.0.55 的改动：开了
`OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY=1`。本机发现开它之后**硬件解码器的输出缓冲布局
变了** —— 紧致（stride==width）变成带字节对齐（stride>width），而 `attr.size` 报的是
逻辑大小（== w*h*3/2），下面那条 stride 反推的判据 `attr.size != *needed` 根本不成立，
`stride_bytes` 默认取 width ⇒ UV 拷到 Y 平面尾部，**色彩全错**。

v1.0.57 的 chroma 全零判据救不到这种 —— UV 不是恰好全零（填充区有残留），判据放行；
所以用户看到的不是「绿屏」而是「色彩全错」。两者本质同源：低延迟开关引起的 stride
错位。

撤回：`low_latency_{true}` → `low_latency_{false}`，永久关闭。
保留：v1.0.55 的非阻塞取帧（独立改动，关低延迟不影响它）。
代价：v1.0.55 兑现的 ≈233ms 周期性滞后恢复，延迟回到 250-300ms 量级。

> **★ 沉淀**：上游文档（D3D11_RENDERING.md）里写"禁止无必要的 frame ordering 后，
> MFT 输入与输出 PTS 逐帧相等" —— 它的"假设"是**解码器输出缓冲布局不变**。鸿蒙侧
> 的 `OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY` 把这条假设打破了。先验颜色再验延迟。

## 1.0.58（2026-10-05）

### 修复：音频"咔咔"爆音（启停/音量变化时的硬切）

对照上游 `WasapiRenderer.cpp:314-335`，它在 `dequeue` 里对每帧 PCM 样本做**线性增益
ramp** —— 从上一次 dequeue 末尾的实时增益，平滑过渡到当前的目标增益（音量/启停）。
这一步消除所有硬切，因为音量从 0 走到目标值（或反过来）永远是在一个 endpoint buffer
内完成的，听感就是淡入淡出，不会"咔"。

之前我们调 `OH_AudioRenderer_SetVolume` 是系统级瞬时切换 —— 硬件层听到的就是
硬切，所以在每次启播/暂停/调音量时都有可闻的咔咔声。这版把音量入口改成"只改
`volume_units_`"（PCM ramp 的目标），系统级音量固定 1.0f，让所有幅度变化都在
PCM 上做 ramp。

副作用：启播时从 0 ramp 到目标音量，避免了首帧爆音；停止时衰减到 0 不咔；任何
音量调整也是 1 个 endpoint buffer（~10ms）内平滑过渡。

> 如果音频电音/炸仍然存在，多半不是这一类源头。请顺手看状态行的 `AAC解码错误 N`
> （>0 且在涨 = FDK 解码失败，是 RAOP 包侧的问题），以及是否仍有规律的可闻噪声
> （那种基本是采样率/通道数不匹配）。

> 鸿蒙移植版的变更说明。**每次改动都要**：① 递增 `AppScope/app.json5` 的
> `versionName`（以及 `versionCode`）；② 在本文件顶部加一节，写清新增功能或
> 修复的 bug；③ 同步更新 `entry/src/main/ets/pages/windows/AboutWindow.ets`
> 里的 `CHANGELOG_RELEASES` 常量（关于页「版本更新」区块按版本分组折叠读取它，
> 因为打包进 App 的资源无法随包读取本文件）。
>
> 版本号规则：`主.次.修订`（semver）。功能/修复 → 修订位 +1；较大功能 → 次位 +1。
> `versionCode` = 主*1000000 + 次*1000 + 修订。

## 1.0.57（2026-10-05）

### 修复：画面全绿（NV12 的 UV 平面全零）

NV12 里 chroma 的中性值是 **128**（哪怕是纯黑白画面），真实内容几乎不可能出现
UV 全零 —— 它一旦出现，只有一个解释：**我们没拷到 chroma**。

链路是这样的：

- `OnNewOutputBuffer` 拿不到真正的 stride，只能从 `attr.size` 反推：
  `attr.size == width*height*3/2` 时认为布局紧致（stride == width）；
- 1.0.55 给解码器开了低延迟（`OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY`）。若本机实现
  在这个模式下给的是**带字节对齐的输出缓冲、而 attr.size 报的是逻辑大小**，
  上面那条假设就失效了：`src_uv` 会指到 Y 平面后面的对齐填充区（通常被清零）；
- YUV(0,0,0) 转 RGB = RGB(0,135,0) —— **纯绿**。Y 是好的所以画面"有东西"，
  这也是它最容易被误读成"渲染/着色器坏了"的原因。

这一版加的不是又一个猜测，而是**一条能把猜测证伪的判据**：出帧前抽样 chroma 平面，
全零就判废帧。配套三条，缺一不可：

1. **废帧不上屏**（不用混淆的画面糊过去）；
2. **废帧不算"出过像素"** —— 原来策略链只问"回调有没有像素"，一个只会吐绿屏帧的
   档位会被当成可用档、链永远停在它上面；现在它会照常往下试档 2/3/4；
3. **低延迟可自愈**：连续 3 帧废帧且当前开着低延迟 ⇒ 关掉它并按**同一档**重建
   解码器。重建放在解码线程（`decode_common`）里执行 —— 绝不在解码器自己的回调
   栈里销毁解码器。

读数：`decoderDiag.chromaEmptyFrames`（废帧数）、`decoderDiag.lowLatencyDisabled`
（自动关闭次数）；状态行显示 `★绿屏废帧 N` 与 `已自动关低延迟 N 次`。

### 音频：对照上游重做抖动与缓冲策略

依据上游 `src/Core/src/Audio/WasapiRenderer.cpp` 的 NetworkJitter 档与
`third_party/airplay-server/patches/Apply-AudioCodecPatch.ps1`：

| 项 | 上游 | 我们（改前） | 现在 |
|---|---|---|---|
| 重传等待窗 `buflen < N` | **16** | 4（≈44ms） | **16（≈175ms）** |
| 起播预缓冲 | 180 ms | 8 包 ≈ 87 ms | **16 包 ≈ 190 ms** |
| 积压上限 | 400 ms | 16 包 ≈ 208 ms | **32 包 ≈ 380 ms** |
| 环形容量 | 500 ms | 16384 帧 ≈ 371 ms | **24576 帧 ≈ 500 ms** |

最要紧的是第一条：`raop_buffer_dequeue` 里那个 `buflen < N` 是**重传等待窗** ——
排到的包还没到时，只要积压没超过它就返回 NULL 等重传递上来，超过了才拿静音顶替。
窗口只有 44ms 时，Wi-Fi 上几十毫秒的抖动就让大量包被静音顶掉，听感正是用户说的
「电音、很炸」。放到 16 包能覆盖一次重传往返，而且它自我限流（后续包持续到达 ⇒
`buflen` 迟早 ≥ 16 ⇒ 真丢了也会在 ~175ms 内换成静音，不会永久卡住）。

**代价如实说清**：音频起播延迟从 ~90ms 涨到 ~190ms。我们和上游一样没做音画同步，
这是用约 100ms 的音画偏移换"能听"。

## 1.0.56（2026-10-05）

### 修复：延迟读数会骗人（系统性偏低一整个帧间隔）

**自造的假象，必须自己拆穿。** 1.0.55 把"喂一帧 → 阻塞等这一帧吐出来"改成了
非阻塞取帧（照上游 `decode_once`）。副作用：出帧实际发生在**下一个**包被推入时
（`decode_common` 结尾一次取走当时所有可读输出），也就是说一次调用里拿到的像素
属于**上一个**包。

旧代码算延迟用的是 `packet.arrive_ms` —— 本次调用那个包的到达时刻：

```cpp
const std::int64_t latency_ms = SteadyNowMs() - packet.arrive_ms;
```

分子（出帧时刻）属于上一包，分母（到达时刻）属于本包 ⇒ 每帧凭空少算一个帧间隔。
60fps 下少 16ms，8fps 下少 125ms。**帧率越低，这个数越显得"延迟已经好了"**，
正好是"不许假成功"要盯的那类读数。

改法：入队时记下「PTS ↔ 到达时刻」，出帧时按 PTS 反查**这一帧自己**的输入包。
配对口径两侧同构（推入 `attr.pts = pts / 10`，出帧 `timestamp_100ns = attr.pts * 10`，
故出帧侧取 `timestamp_100ns / 10` 与入队侧 `pts / 10` 严格相等，整除掉位不会错配）。
弹队时先把"PTS 早于本帧且不会再出画面"的条目（被丢帧/解不出的）剔掉再取队首。

### 诊断：新增「延迟未归因 N」

对不上输入包的帧**跳过**，不凑进平均数 —— 拿错分母凑出一个"看着有值"的平均数
比直接不给更糟。配套记账：

- `videoLatencyUnmatched > 0` 且延迟格恒为「—」 ⇒ 归因口径失效（解码器没回传
  PTS 或顺序异常），此时 `videoLatencyMs` 不可信，UI 会一并标 `★延迟读数不可信`；
- `> 0` 但延迟有值 ⇒ 只是偶发丢帧/参数集帧，正常。

## 1.0.55（2026-10-05）

### 修复：帧率低、延迟高 —— 对照上游 v1.8.3 补齐三条关键差异

对照物是本机 `Desktop/iPhoneMirror-main` 的上游源码及其 `docs/D3D11_RENDERING.md`。
上游"关键修复"里有两条正对着我们这两项抱怨：

**① 开低延迟（禁解码器重排）**
上游给解码器设 `MF_MT_VIDEO_NO_FRAME_ORDERING`，文档记："禁止无必要的 frame
ordering 后，MFT 输入与输出 PTS 逐帧相等，不再出现约 14 帧（≈233 ms）的周期性
滞后"。鸿蒙侧对应项是 `OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY`（@since 12，值 0/1，
configure 时给）——官方口径同样是"解码器不按标准多持有输入输出数据"。投屏是
实时流，为重排多攥几帧毫无收益。我们此前没设。

**② 不再每帧阻塞等输出（最关键的一条）**
上游 `MediaFoundationVideoDecoder::decode_once` 的做法是：`ProcessInput` 之后只把
**当时所有可读的输出一次取走**（`while (auto output = receive_output()) …`），
**一次都不等**；并且明确"返回所有即时可用输出，不能只保留最后一帧"。
我们此前是"喂一帧 → 阻塞等这一帧吐出来"（1.0.49 起按 EMA 自适应放宽到 50–400ms）。
这笔等待有三笔账：

- 帧率被钉死在 1/等待（解码慢于等待时长的档位每帧都把等待等满）；
- 每帧凭空多等一轮 ⇒ 端到端延迟直接 += 等待时长；
- 解码线程被占住 ⇒ 收包侧跟着堆积 ⇒ 反过来触发 pending 溢出 / 等 IDR。

现在改为非阻塞：有就把全部取走，没有就返回空。背压交给队列长度，而不是等待。

**③ 两处队列上界从 3 收到 2**
上游文档写"视频队列 1–2 帧上界"，我们是 3（收包侧与解码器内部各 3）。实时流里
队列每多一帧就是多一帧延迟；非阻塞取帧后解码线程不再空等，余量可以更小。

### 诊断：「解码耗时」改口径为「出帧间隔」

改成非阻塞后没有"等待时长"可量（那个数含等待上限，本来就不等于解码耗时）。现在
量的是两次真出像素之间的间隔 EMA —— 即"解码器多久吐一帧"。UI 文案同步改为
「出帧间隔 N ms」，>16667µs 标注"慢于一帧"。

### 尚未对齐的一条（下一步）

上游的终局是**零拷贝**：解码器 / 视频处理器 / 呈现面共用设备，解码结果直接进呈现
（文档写明不得再 `ConvertToContiguousBuffer` / `Lock` / `Marshal.Copy`）。我们仍是
buffer 模式：解码出 NV12 → CPU 拷贝 → EGL 上传纹理 → 绘制，每帧多一趟全画幅内存。
鸿蒙侧对应能力是 `OH_VideoDecoder_SetSurface`（解码器直出到 OHNativeWindow，须在
Prepare 前调用），而预览渲染器已经能从 surfaceId 建 OHNativeWindow，条件是齐的。
这条改动面大（渲染链路要重写），本轮先不动，等上面三条的实测读数确认收益后再做。

## 1.0.54（2026-10-04）

### 修复：音频「电音、很炸」—— 三处叠加的根因（AAC 解码链）

现场读数（1.0.53 截图）：音频已播 587346 帧、**丢旧帧 582894（≈已播帧数）**、
欠载 362 次 —— 即约一半音频被"丢最旧"扔掉，且供给经常断。逐条修：

1. **解码失败的包把缓冲里的旧内容当 PCM 播**（听感=周期性电音/炸）。
   `raop_buffer.c` 原来无论 `aacDecoder_DecodeFrame` 返回什么都写
   `audio_buffer_len`（失败时退回 1920 字节），把上一包残留/未初始化内存当
   当前帧播出去。现在 `IS_OUTPUT_VALID` 不成立 ⇒ 按最近一次真实帧长补**静音**
   （时间轴不塌），并新增计数器 `audioDecodeErrors`（诊断行可见）。

2. **FDK 输出缓冲把"字节"当"元素"用 ⇒ 越界写**。`aacDecoder_DecodeFrame` 的
   长度参数单位是 INT_PCM 元素（FDK 源码末尾的检查是
   `timeDataSize < numChannels*frameSize`），原来传 1920（=旧缓冲**字节数**）。
   frameSize=512 的 ELD 包每帧要写 2048 字节，FDK 末尾整块 memcpy 越过
   1920 字节边界写坏下一个 entry；decode 出错时的 memclear（1920 元素 =
   3840 字节）越界清得更远。现缓冲放大到 4096 字节（可容纳 frameSize=1024）
   并按元素数传参，两条越界路径一起消除。

3. **永远不向 iPhone 请求重传 ⇒ UDP 丢包全部变成永久空档**。收包路径被上游
   改成硬编码 `no_resend=1`（"ULTRA-LOW LATENCY"），缺包只能补静音、解码器
   状态断链、时间轴压缩。恢复上游判据 `no_resend = (control_rport == 0)`：
   有控制端口就允许等 ≈44ms 抖动窗再出帧并请求重传。

4. **抖动容忍带过窄**：起播预缓冲 4 包（43ms）→ 8 包（87ms）；积压上限
   6 包（65ms）→ 16 包（208ms）；环形缓冲 4096 帧 → 16384 帧。43ms 的
   预缓冲在 Wi-Fi 抖动下不够（欠载 362 次），65ms 容忍带跟突发到达的包
   相撞就是持续丢旧帧。

5. **UDP 内核接收缓冲加大到 256KB**（尽力而为）：收包线程逐包就地解密+解码，
   内核队列一满就静默丢包，这部分连重传都救不回来。

### 修复：链接失败（`undefined symbol: raop_audio_decode_errors_total`）

上一节新增的 AAC 解码错误计数定义在 C 文件里（`raop_buffer.c`），而 C++ 侧
（`OhosAirPlayReceiver.cpp`）包含它的头文件时没有 `extern "C"` ⇒ C++ 按名字
修饰去找符号，编译期不报错，**直到最终链 `libim_core.so` 才炸**（构建挂
00308018 / ld.lld: undefined symbol）。`raop_buffer.h` 现已整体包上
`extern "C"`（放在 include 之后，只为函数声明生效）。

★ 这类错误本机 `try_compile.sh` 抓不到——它只 `-c` 编译、不链接。已补一个
链接探针（`.build-check/link_probe.cpp`）：它 include 该头并调用那个函数，
与 vendored 的 `.o` 一起链一次即可证符号对得上。

### 诊断：新增「AAC解码错误 N」读数

音频诊断行新增解码失败计数（本会话差分）。判读：>0 且持续上涨 = 收到的包
损坏/乱序到解不出来（这些包补静音，听感"一下一下没声"）；恒 0 而仍有噪声
= 问题在播放链（缓冲/格式），不再混为一谈。

## 1.0.53（2026-10-04）

### 诊断：新增「收包停滞」读数 —— 「已收 N 帧」停住时，分清谁停了

「已收 N 帧」是**累计值**，它一旦停止增长，至少有两种完全相反的解读：iPhone
不再发送（锁屏/切到别的 App），或者**我们自己的收包路径死了**。这两个情况的处置
方向截然不同，但此前没有任何读数能分开它们 —— 只能靠猜。

1.0.52 那次死锁就是因为缺这一格：现场是「收到 204 帧后彻底静止」，我第一反应落在
「参数集/喂帧」上，翻了三轮才想到是收包线程卡在上游死循环里。**只要当时状态行上
写着「收包已停滞 N 秒」，一眼就该定案。**

现在状态行在已连接的两种文案里都带上这一格：

- `N ms 前收包`（正常）
- `★收包已停滞 X.Xs（iPhone 停发或收包线程卡死）`（超过 3 秒）
- `尚未收到视频包`（连上了但一个包都没到这层）

### 修复：mDNS「工作线程被冻结」告警不会自行解除

`im_mdns_responder_is_active()` 发现心跳停止时会往 `g_error` 里写一条冻结告警，但
**只写不清**。于是 App 被后台冻结一次之后，即便进程回到前台、心跳早已恢复正常，
那条过期告警仍然永久挂在 UI 上 —— 用户带着一条已经不成立的报错去排查，方向必然
是错的。

现在心跳恢复（落后不超过 5 秒）即自动解除该条告警；解除时会先确认 `g_error` 里挂
着的确实**是这条**冻结告警（按统一前缀 `kFreezeErrorPrefix` 判断），不会把别处的
真实错误（socket 失败等）顺手抹掉。

### 修复：「冻结只报一次」的闩锁既没法复位，也没在新一轮归零

承接上面这条时发现两处连带缺陷：

1. `im_mdns_responder_clear_health_warning()` 一直在复位**它自己函数内的** `static`
   变量，而真正生效的那个闩锁在 `im_mdns_responder_is_active()` 里 —— 两个互不相干
   的变量，所以「重置告警」这个动作一直是空操作。
2. `im_mdns_responder_start()` 清了 `g_error` 却没清闩锁 ⇒ 上一轮冻结过之后，新一轮
   即便再被冻结也**不会再报**（闩锁已经置位，写不进去了），表现为「界面一切正常、
   iPhone 却搜不到」，且完全没有任何提示。

两处现已统一到文件域的 `g_freeze_warned`，并在开新一轮广播时复位。

---

## 1.0.52（2026-10-04）

### 修复：收包线程死锁 —— 上游 NAL 改写循环会永久卡死

现场读数（一张截图定案）：`已收 204 帧`后再无任何进展、解码器 0 输出、
`slice 0 / IDR 0 / SPS 0 / 无NAL 0`、缺集待解 203、`cfg=0x0`、`集头=00000000`。
即：数据帧里一个可识别的 NAL 都没有，且**收包线程不再前进**。

根因在上游 `raop_rtp_mirror.c` 把AvCC 长度前缀改写成 Annex-B 起始码的循环：

```c
while (nalu_size < payloadsize) {
    int nc_len = 四字节拼出的长度;
    if (nc_len > 0) { 改写起始码; nalu_size += nc_len + 4; }
    // ★ nc_len <= 0 时既不推进也不 break ⇒ 死循环
}
```

`nc_len` 为 0（长度前缀被截断/错位，或末尾不足 4 字节读到垃圾）时**永久卡死**。
这条线程同时负责解密与回调，一旦命中，**之后所有包都进不来** —— 与"204 帧后
彻底静止"完全吻合。

修法三处缺一不可：剩余不足 4 字节即结束；`nc_len <= 0` 即结束；`nc_len` 超出剩余
字节则截到剩余长度（避免跳过 payloadsize 后越界读）。已用等价逻辑复现验证：
改前 `长度为0 → 死循环`，改后正常退出。

### 诊断：区分"配置包残缺"与"流里没带参数集"

配置包**只有 PPS 没有 SPS** 时（上游拼包时 `lengthofSPS` 解析成 0，产出的是
`00000001 00000001 PPS…`），此前只表现为"缺集待解 N"，看不出该找上游还是查自己
的丢帧策略。新增 `videoParamPpsOnly`，状态行显式提示「★配置包只有PPS没有SPS
(N次·上游参数集残缺)」。

## 1.0.51（2026-10-04）

### 诊断：分辨率不再显示来源不明的数字

状态栏「分辨率」原来在解码器未上报流尺寸时会**回落到渲染帧尺寸**，而那个值在
解码器没给尺寸时取的是 **Configure 的配置尺寸**（调用方传的是 1920×1080 提示值）。
结果是"拿不到真值"时仍然显示一个有值的数字，来源却不值一提 —— 已经因此导致过一次
方向性误判（据这格数字以为"软解扛不住某个分辨率"，实际帧率低是丢帧策略过敏）。

现在只认解码器上报的流尺寸，拿不到就显示「—」（或在已开始喂帧时显示"解码中"）。
状态行同时摊出三个口径并标注来源：`流尺寸=`（真值）/ `解码输出=` / `配置=`，
流尺寸为 0 时显式提示不要拿后两个当分辨率用。

## 1.0.50（2026-10-02）

### 修复：声音「炸」（爆音）—— AAC-ELD 的输出包长不是恒定 480

FDK 文档明写 AAC-ELD 的 `frameSize`是 **512 或 480**（`aacdecoder_lib.h:823`），
取决于 ELD downscale 因子。而上游 `raop_buffer.c` 把每包字节数**无条件**写成
`pcm_pkt_size`（= 4×480 帧 = 3840 字节）—— 解码器实际只写了 512 帧对应的字节数，
后面那段是**上一个包留在缓冲里的残留**，被当成当前音频继续播放 ⇒ 周期性爆音。
抖音这类高码率内容最容易触发：码率高 ⇒ 两种包长在同一会话里交替出现。

修法：以 `streamInfo->frameSize × numChannels × 2` 为准算真实字节数，取不到就退回
原值（不引入新的静默失败）。同一处代码里原本就用 `frameSize` 算位深，说明作者
知道它会变，只是漏了字节数本身。同步把我方 `SetFrameSizeInCallback(480)` 改为按首包
实测值，起播/高水位门限改按上限（512+余量）折算 —— 用 480 折算而实际来 512，起播
门限实际短一截，够不着就一直不起播。

### 修复：帧率 0–5fps —— 丢帧策略过敏，画面反复定住

用户报「一打开抖音这种视频，延迟就在 20–50、帧率只有 0–5fps」。

**「延迟低 + 帧率极低」这个组合本身就是「正在等 IDR（画面定住）」的指纹**：
1.0.48 定的策略是"队列满就清空 + 等下一个关键帧"，而高码率高运动内容里瞬时抖动
经常就够到队列上限（3），于是几乎每几秒冻一次、每次冻到关键帧到来为止。

改为**连续溢出 2 次才冻结**（单次只丢最旧一帧、不冻结）。理由：丢一两帧的花屏会在
下一个关键帧自我修复、期间画面仍在动，观感远好于定住；而解码真跟不上时连续溢出
必定出现，不会被漏掉。两条溢出路径（收包队列 / 解码器内部）用同一判据。

### 诊断：冻结时长上状态行

新增「★画面冻结中 N ms（在等关键帧）」与「单次丢帧 N」：冻结期间队列被清空，
延迟读数**反而很低**，不显式说出来就会被读成"延迟已经好了"，而实际画面是定住的。

## 1.0.49（2026-10-02）

### 修复：延迟高 + 帧率低 —— 解码器内部待推队列没有上限（真根因）

用户截图（1.0.48 装包后）：延迟 93ms、帧率 8.6–11.6fps。代码审查定位到真正的
堆积点，**不在** 1.0.48 加了上限的收包队列上：

`OhosVideoDecoder::pending_input_`（「解码线程 → 解码器」之间的待推队列）此前
**没有任何上限**。`pump_input_locked` 一次只推一格，且只有解码器回调交回输入
缓冲时才会推；解码慢于实时就无限堆积。而 `decode_common` 结尾 `wait_for(50ms)`
是**阻塞解码线程**等输出的——队列越长单次等越久，队列更长，形成正反馈。

这也解释了为什么 1.0.48 的丢帧策略没生效：它管的是「收包 → 解码线程」那一段
（`g_video_queue`，上限 3），而瓶颈在下一段。两段都得有上限，缺一个就白改。

改动：
- 待推队列上限 3；溢出丢**最旧**的帧（保实时）并如实记账。
- 等输出时长按实测解码耗时 EMA 自适应（原固定 50ms，其实是帧率天花板：
  解码慢于 50ms 的档位每帧都把 50ms 等满，fps 被压在 20 以下），上限放宽到 400ms。
  只在**确实等到输出**时统计耗时——把超时那次混进去会让 EMA 无限自反馈。

### 修复：解码器内部溢出时，收包侧也要进入「等 IDR」

1.0.48 的「等 IDR」只在收包队列满时触发。但解码慢 ≠ 收包慢，解码器内部溢出时
收包队列未必满——那条路径一直漏着，于是断掉参考链后继续喂 P 帧，正是花屏。
现在解码器溢出时通过 `im_video_decoder_take_needs_idr()`（消费即清的请求位）
通知宿主，宿主清队列并进入等 IDR。请求位**必须消费即清**：它是每帧都会读到的，
不清零会让宿主反复触发「清队列 + 等 IDR」，把流锁死在等待态。

### 修复：解码器身份读数会骗人

`acceleration_` 此前从 `preference_`（用户偏好）推，而不是从策略链实际选中的
档位推。策略链换到软解档后该字段仍报 Hardware，于是「组件名里的 (sw)」与
`selected_decoder_is_hardware()` 自相矛盾——1.0.48 让用户看的那个读数是不可信的。
现在真值只有一个：本次建解码器时实际请求的 `is_hw`。

### 修复：策略链判据用错了计数，卡在坏档位上

判据是 `outputs_since_create_ != 0 就停止切换`，而该计数器连**空输出回调**都自增。
一个只会吐空帧的档位因此被当成「成功」，链永远停在那里，档 2/3（软解）再也不会
被试到。判据改为只看「真正交出像素」。探帧数 30 → 8（高分辨率下 30 帧要等好几秒，
用户只看到卡住）。

### 诊断：延迟与帧率现在有直接读数

状态行新增「★解码器内堆积N次(峰值M)」「★内部溢出重同步K次」「解码耗时Xms」，
并在软解耗时超过一帧预算（16667µs）时直接给出结论「软解扛不住这个分辨率」。
不必再靠 fps 反推。全链路 C++ → napi → Index.d.ts → 状态行。

## 1.0.48（2026-10-02）

### 修复：画面「胡成一坨」（花屏）—— 丢帧策略重写

用户截图：画面碎成色块、还在动但帧率只剩 8–11 fps。根因是 1.0.43 引入的丢帧
策略：队列满时丢「最旧的非 IDR 帧」——**被丢的 P 帧是后续所有帧的参考基准**，
丢一个 = 后面解出的每一帧都拿着错误的参考。表现就是花屏 + 解码/渲染预算被
坏帧大量占据。

新策略：**丢到下一个 IDR 为止**。队列满 → 清空队列、进入"等 IDR"状态；
等待期间的数据帧不入队（计数），收到含 IDR 的包即恢复；等超 2 秒（个别会话
关键帧间隔极长）则放弃等待恢复解码——宁可暂时花屏，不把画面永久冻住。

配套读数：重同步次数 / 跳过的帧数 / 等待超时次数 / 导出瞬间的队列深度，
全链路 C++ → napi → 状态行。

### 修复：没有声音 —— RAOP 音量单位是 dB

`raop_rtp.c` 把音量钳在 [-144, 0]，**0 = 满刻度、-144 = 静音**。旧实现
`clamp(volume, 0, 1)` 把几乎所有负值钳成 0.0 增益，而 iPhone 在连接建立时
必报一次音量 ⇒ 从第一次报音量起，音频流就永远静音。画面修好后这条才暴露。

换算口径对齐上游原版（`airplay_decibels_to_linear_gain`）：iPhone 音量滑条
走 -30..0 dB，线性映射到 0..100%；-30 以下一律 0。当前增益显示在音频诊断里
（0% 时明确提示「iPhone 侧静音或音量极低」）。

### 诊断：解码器身份与队列深度上状态行

状态行新增「解码器=组件名(hw/sw)·档N换M」「队列N」：帧率低的第一分叉是
"软件解码扛不动 3440×1440"还是"硬解但丢帧策略问题"，一张截图即可定案。

## 1.0.47（2026-10-02）

### 修复：切换语言仍然卡顿（1.0.46 没修到点子上）

1.0.46 只把 `i18n.System.setAppPreferredLanguage()` **延后 50ms** 执行，卡顿于是
只是"晚 50ms 出现"——没解决。真正的性质是：官方口径写明该调用会让应用收到
`onConfigurationUpdated`，**由框架触发整个页面树 rebuild**；社区另有"调用后 App
卡死、异常捕获不到"的报告。它对我们**零收益**：界面上每一个字都来自本仓库的
`t()` 词典，没有任何一处读 `$r()` 资源，系统层语言偏好改不改，看到的字一样。

- **交互路径不再调它**：`set_language()` 现在只写内存（AppStorage + 解析缓存）；
- 系统层对齐挪到**启动时**（`EntryAbility.onCreate`，UI 还没装载，重建成本为零），
  并加三道闸：一个进程只调一次、与 `getAppPreferredLanguage()` 现值相同就不写、
  失败静默（档位 0「跟随系统」用官方规定的 `'default'` 清除偏好）。

### 修复：整窗每 500ms 无差别重建（"整个软件发闷"的底噪）

- `poll_status()` 每 500ms 把 `this.airplay` / `this.capture` 换成 napi 新对象。
  对 `@State` 来说**换了引用就等于变了**，哪怕每个字段一模一样也会重渲染整棵树
  （主窗 362 处 `t()` + 全部布局测量），空闲时也不例外。现改为**逐字段比较后再赋值**。
  用 JSON 比而不是手写字段列表：手写漏一个字段就会让某个读数**永久冻结**，那比多
  重建几次更糟（它是静默的）。
- `t()` 的生效语言现在有缓存：此前每次调用都读一次 `AppStorage`，而主窗每秒两次
  整树重渲染 × 362 处调用 ⇒ 每秒上千次全局存储读取。

### 修复：关于页「实时日志」每 500ms 整本读日志文件

`read_log_tail()` 旧实现是 `readTextSync(path)` **整本读进来**再截尾部 8000 字。
`startup.log` 无上限增长，跑一阵就是几 MB —— 每秒两次"读几 MB + 造几 MB 字符串"，
全在 JS 主线程同步跑。改为 `statSync` 取大小后按 `offset/length` **只读尾部 16KB**
（并丢掉切开的那半行）；刷新周期降到 1s，且**内容没变就不赋值**（不白重建 8000 字的 Text）。

### 可核对的读数

开发者工具里切换语言后，状态行会显示**本次切换自身耗时（ms）**：接近 0 说明卡在
ArkUI 的整树重渲染而非我们的代码；几十 ms 说明切换路径上还有重活没挖干净。

## 1.0.46（2026-10-02）

### 修复：状态栏在 AirPlay 投屏时恒显示「—」

主界面「分辨率 / 帧率 / 延迟 / 音频」四格此前只读 **USB 采集状态机**
（`CaptureStatus`），而 AirPlay 镜像完全不经过它 —— iPhone 连上、画面都出来了，
四格里前三格照样是「—」；「音频」格更是只要开关开着就恒显「48 kHz · 2 ch」的
**假数据**。本版把 AirPlay 路径接上真值：

- **分辨率** = 解码器 `OnStreamChanged` 上报的实际流尺寸（渲染帧尺寸兜底）；
- **帧率** = 相邻轮询的解码帧数差分（EMA 平滑，抗单帧抖动）；
- **延迟** = C++ 侧实测「收包入队 → 解码出帧」（EMA 平滑）。口径不含 iPhone
  编码与网络前段（那段只有发送端知道）—— 如实按接收端可控的一段展示；
- **音频** = 渲染器回读的真实格式（如 `48 kHz · 2 ch`），没在播就如实「—」。
- 四格标签接多语言（译文取自上游 Strings.xaml 的 `*Label` 键）。

### 修复：「之前的更新」无法展开

上一版把旧版本做成了**固定折叠、点击无效果**，用户实测发现「之前的更新」
根本点不开。本版改为**所有版本都可展开/收起**（默认只展开最新一版），展开
真值放在父组件的 `expandedReleases`，子组件只拿 `@Prop` 标记与回调 ——
不存在的 Prop→State 拷贝时序。「之前的更新」展开后显示按主题归并的摘要。

### 修复：语言切换卡顿

三个卡点都处理掉：`i18n.System.setAppPreferredLanguage()` 是同步系统调用，
原来排在整树重渲染的同一个回调里，现延后一拍执行（界面先切，系统层随后跟上）；
偏好落盘（`putSync`+`flushSync`，磁盘 I/O）同样延后；「跟随系统」档每次 `t()`
都调一次 `getSystemLanguage()` 的系统调用改成了缓存解析结果。

### 翻译：与原版逐条对齐

把上游 Windows 版 `src/App/Localization/Strings.{zh-CN,en-US,zh-HK}.xaml`
（905 键 × 3 语）解析成「中文原文 → 英文/繁中」映射，覆盖本移植的词典：
**222 条**译文替换为上游原文措辞，占位符（`{0}` ↔ `%d/%s`）按位置换算后匹配；
再补齐状态栏等新增键的三语词条。从此英文/繁中界面与原版用词一致。

## 1.0.45（2026-10-02）

### 新增：关于页「检查更新」真接入 GitHub Release 检查

此前这个按钮只回一句「鸿蒙版尚未接入 GitHub Release 检查」—— 不假装检查成功是
对的，但用户点它永远得不到任何结果。本版把它做成一条真链路：
打 `api.github.com/repos/zhangziqizZ/iPhoneMirror/releases/latest`，取最新 tag
与本机版本号比较，结果写到「更新状态」那一行：

- **拿到远端 tag 且比本机新** → 报版本号 / 发布日期 / 是否预览版 / 发布说明摘要，
  并提示点「更新日志」去下载；
- **拿到远端 tag 但不比本机新** → 明写「已是最新：本机 X，GitHub 最新 Y」（两侧
  版本号都给，用户自己能核对）；
- **仓库还没有 Release**（HTTP 404）→ 明写「仓库还没有发布任何 Release」，
  **绝不含糊成"已是最新"**；
- **网络不通 / 超时 / 响应不是 JSON** → 报确切原因。
- 「启动时检查更新」开关同步生效：进关于页时静默查一次，只在**确认有更新**时
  才改那行文案；自动检查失败不打扰（那是顺便做的事，把网络抖动摊到状态行会让
  用户以为按钮坏了）。

> 判据纪律：只有真拿到了远端版本号，才允许出现"最新版号"相关的结论。
> 这条是本项目反「假成功」的一贯要求。

### 修复：参数集不再只认配置包（黑屏根因之一）

10-02 的现场读数里有一格决定性证据：`首帧头 = 00000001 2801af09`。`0x28` 是
**PPS**（NAL type 8），而正常参数集应以 SPS 开头（`0x67`）—— 也就是 raop 给的
配置包里**根本没有 SPS**。而原实现把它当成唯一来源：配置包一到就 `configure`，
从此放行所有数据帧。于是整个会话都在用一份缺 SPS 的参数集解码：

- `videoFrames` 一直涨、`pushedInputs` 一直涨、`outputCallbacks` 恒 0、`OnError`
  恒 0、`SPS失败 1`、`cfg=1920x1080`（回退提示值）—— 正是"参数集缺 SPS"的形态；
- 四档策略（硬/软 × 编码/显示尺寸）全试完也一样：它们**共用同一份参数集**，
  换档从原理上就救不回来。

改法：**不再依赖配置包作为唯一来源**：

- 任何一个包进来都扫一遍 NAL，遇到 type 7/8 就收进参数集缓存；凑齐 SPS+PPS
  即重建解码器（`configure_annex_b` 原复用旧解码器实例，新参数集只写不生效 ——
  顺手修掉了这条：`codec_` 已存在时先拆掉再建）；
- 会话结束/停机清空缓存，避免拿上一台的 SPS/PPS 解这一台的流；
- 缺参数集而未解码的数据帧不再静默丢弃，计入「缺集待解」。

### 诊断：把"参数集本体"与"NAL 账本"摊到状态行

- 新增**「集头」**读数：Configure 真正用的那段参数集的前 8 字节。此前的「首帧头」
  是「参数集 + 首帧」拼好的结果，看不出 SPS 在不在；两者分开才能一眼判定。
- 新增 **NAL 账本**（`slice/IDR/SPS/PPS/无NAL`）：`slice` 涨而 `IDR` 恒 0 ⇒ 一整段
  P 帧等不到关键帧；`slice`/`IDR` 都 0 而 `无NAL` 涨 ⇒ 帧里压根没有 H.264 结构
  （多半是加密没解开或 AVCC→Annex-B 错位）。
- 新增参数集来源计数（`帧内/包内`）与「重配」次数。

### 调整：更新日志折叠

早期版本折为一条「之前的更新」（关于页），完整历史保留在
`docs/CHANGELOG-archive.md`，条目不再逐版摊开。

## 1.0.44（2026-10-02）

### 诊断：黑屏状态行携带解码链断点读数（新增「参数集包数」计数器）

现场反馈「已收 642 帧但解码器 0 帧输出」时，状态行只给了一句结论，关键判据
（真推/回调/有像素/SPS/配置尺寸）都藏在镜像面板的另一行里 —— 一张截图定位不了，
来回追问。本版把判据直接摊在黑屏状态行上：

- **新增 `videoConfigPackets` 计数器**（C++ → napi → UI 全链路）：收到的
  SPS/PPS 参数集包数。它是一格关键的静默区判据 —— `videoFrames` 涨而它为 0
  ⇒ 解码器**从未被配置**，所有数据帧在 `ProcessMirrorPacket` 里被静默丢掉
  （这条路原本没有任何错误计数，UI 完全看不见）。
- 黑屏状态行（「已收 N 帧但解码器 0 帧输出」）现在追加三段式判读：
  `参数集X · 真推A/回调B/有像素C · 太小D · SPS失败E · cfg=WxH · 档F/4换G · 丢H`。
  参数集=0 → 配置没来；真推=0 → 没拿到 input_buffer；真推>0 且回调=0/有像素=0
  → 解码器收帧不吐（档位/尺寸/喂帧方式）。

## 1.0.43（2026-10-02）

### 优化：镜像画面延迟（队列深度 + 解码输出拷贝）

对照上游 Windows 版（`D3D11PreviewRenderer` / `MediaFoundationDecoder`）逐项核对后，
把加在「收包 → 上屏」这段路上的两笔固定开销去掉：

- **视频队列上界 12 → 3**（`OhosAirPlayReceiver.cpp`）。这是**端到端延迟的直接一项**：
  队列里躺着 N 个包，解码线程就比实时落后 N 帧（60fps 下 12 帧 = 200ms，30fps 下
  = 400ms）。而直播镜像里旧帧**没有任何价值** —— iPhone 那一秒的画面早就过去了，
  早播出来才有意义。当初定 12 是为「解码慢时别丢帧」，但那种情形下正确的做法恰恰
  是丢帧（保住实时性），不是排队（把延迟攒起来）。留 3 而不是 1，是给异步解码器
  一点余量，同时避免 Wi-Fi 抖动脉冲被当成积压直接丢掉。
- **丢帧时避开关键帧**（新增 `ContainsIdr()`）。原来无脑丢最旧的数据包，若队首正好
  是 IDR，丢它等于把后面引用它的一整段 P 帧全作废（画面花掉/停住好几秒，直到下一个
  IDR）。现在从最旧开始找第一个**非 IDR** 的帧丢；全队都是 IDR 时才退让丢队首。
- **解码输出拷贝整块化**（`OhosVideoDecoder.cpp`）。`stride == width` 时（多数硬件
  解码器的实际情形）Y/UV 各**一次** `memcpy` 就够；原写法无条件逐行拷贝，1080p
  每帧要做 1080 + 540 = 1620 次调用，60fps 下每秒近十万次函数调用，纯属加在这条
  路上的税。同时绕开了 `vector::resize()` 的零初始化（每帧白白多写一趟 3MB）。

### 优化：声音清晰度（回调粒度对齐包长 + 缓冲下调）

- **回调粒度对齐一包**（`OhosAudioRenderer.cpp`）：`OH_AudioStreamBuilder_SetFrameSizeInCallback`
  设为 480 帧。上游 `raop_buffer.c` 把 AAC-ELD 解码输出固定为 N_SAMPLE = 480 样本/帧
  （立体声 16bit = 1920 字节），所以一包永远是 480 帧。若不设，OHAudio 按自己的默认
  粒度开口（通常远大于一包），而我们每 ~11ms 才攒够 480 帧 ⇒ **每次回调都差一截、
  只能在尾部补静音**。那是有规律的可闻噪声（闷、断续、发虚），不是偶发欠载 —— 正是
  用户报的形态。让「取」和「喂」同拍，这类系统性缺口就没有了。
- **起播门限 / 高水位下调**：原来沿用 WASAPI 的绝对值（3072 / 5120 帧 ≈ 70ms / 116ms），
  现在按包算 —— 起播 4 包 ≈ 43ms、高水位 6 包 ≈ 65ms。够吸收 Wi-Fi 抖动，又不至于让
  声音明显落后于画面。
- **开流后回读真值并记日志**：实际拿到的采样率、回调帧数、`AUDIOSTREAM_LATENCY_TYPE_ALL`
  全链路延迟。请求的和 granted 的常常不是一回事（设备有最小粒度、采样率可能被端点改），
  不回读就只能靠猜。

### 变更：反控接管期间默认**不再**收起本地指针

用户明确要求「反控中鼠标不要消失」。上游 Windows 版与 macOS「iPhone 镜像」都会藏本地
光标，理由是屏幕上同时出现两个指针会让人不知道该看哪个 —— 但那两个实现里 iPhone 侧的
指针**一定能动**；鸿蒙这边的蓝牙 HID 反控仍是实验性的，一旦对端没配对上或指针不动，
藏掉本地光标就等于把用户唯一的位置反馈也拿走（鼠标凭空消失、连桌面都没法正常用）。

- 默认改为 **保持可见**；想要上游那种观感的人可在「设置」里**自己打开**
  「反控接管时收起指针」（新增一项，走 `AppPreferences` 落盘，跨启动保留）。
- 关掉的那一拍**立即恢复**指针，不等下一次 500ms 轮询自愈。
- 保留原有的「每轮重算 + 自愈」逻辑：任何漏掉的退出路径仍会在 500ms 内自动纠正，
  指针不会永久停在隐藏态。

## 1.0.42（2026-10-02）

### 新增：界面语言真正可切换（简体 / 繁中香港 / 英文）

> 此前「界面语言」下拉是**没有作用的选项**：选了只改下拉自己的选中态，界面文案恒为简体中文；
> 开发者工具里甚至直接回一句「当前不支持」。本版把它做成真的多语言。

- 新增运行时多语言层（`entry/src/main/ets/common/i18n.ets`）：以**简体原文为 key** 查表，
  `t()` 在 `build()` 期间读 AppStorage 的语言档位建立联动 ⇒ 切档时整树自动重渲染，
  无需逐个组件挂 `@StorageLink`（查不到译文时原样返回中文，不会白屏）。
- 主窗与开发者工具的下拉都接到 `set_language()`，切换后**立即生效**：左侧导航（投屏/投屏来源/
  设置/设备绑定器/输出/驱动/关于）、投屏按钮（开始投屏/停止投屏）、画面工具（调节画面/独立窗口/
  刷新画面/全屏预览/录制与推流）、设置项标签（应用模式/界面语言/应用主题）、页脚按钮
  （高级设置/关于/开发者工具）以及「敬请期待」浮层。
- 四个档位：**跟随系统 / 简体中文 / 繁體中文（香港）/ English**，「跟随系统」按系统语言判定；
  下拉的选项文案本身也随当前语言变化。
- 档位**跨启动保留**：`@ohos.data.preferences` 显式 `putSync` + `flushSync` 落盘（与半透明
  同一套机制），启动时在 UI 装载**之前**读回 AppStorage。
- 同时切换系统层偏好（`i18n.System.setAppPreferredLanguage`），让 resources 里的权限/能力说明
  也跟随；该接口失败不影响运行时翻译（界面仍显示所选语言）。

### 修复：切语言不刷新的两处根因

- 主窗左侧导航的文案此前写在**模块级常量数组**里（`NAV_MAIN`），只在模块加载时求值一次 ⇒
  即使加了翻译也永远不会刷新。改为每次渲染时构造（`nav_main()` / `nav_footer()`）。
- 开发者工具的语言下拉此前写的是一个只有它自己认识的键（`PARAM_KEY_LANGUAGE`），与主窗互不
  同步；现统一走全局语言档位键，并去掉「只有 zh-CN 一档可用」的占位文案。

## 之前的更新（1.0.41 及更早）

按用户 2026-10-02 的要求收敛：对外条目只保留最近若干版，更早的一律折在一起。
版本号本身仍然逐次 +1（用来核对改动有没有进包），但**条目**不再逐版摊开 ——
每天连续迭代出十几个版本号是开发节奏，不是用户关心的功能边界。

涵盖范围：`1.0.41`、`1.0.40`、`1.0.30` … `1.0.0`（蓝牙 HID 反控各轮定位、
半透明窗口、开发者模式、权限 ACL 排错、AirPlay 黑屏的多轮渲染/解码修复、
截图与全屏预览等）。

**完整逐版记录 → [`docs/CHANGELOG-archive.md`](docs/CHANGELOG-archive.md)**。

