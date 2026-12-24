extern "C" void ohos_logging_set_path(const char* path);
// SPDX-License-Identifier: GPL-3.0-only
//
// 鸿蒙版 Core C ABI 实现。
//
// 与上游 Linux 版 src/LinuxCoreApi.cpp 同构：**新写一个文件**，而不是去改
// CoreApi.cpp —— 后者整体是围绕 Windows 的会话、预览 HWND、虚拟摄像头与
// AirPlay 管线写的。
//
// 诚实性规则（沿用上游 Linux 版写死在注释里的那条）：
// **任何导出都不会在没做事的情况下返回 Ok**。调用方拿到 im_start_capture 的
// Ok 就会一直等帧，所以没实现的入口一律返回明确失败，并在错误串里点名原因。
//
// 本文件里"真实现"的范围：初始化/日志、环境报告、设备枚举、有线采集会话的
// 启停与状态、最新帧时间戳、预览挂载（surfaceId → NativeWindow）、BGRA 帧拷贝、
// 渲染偏好与音频开关，以及预览侧的图像调节/圆角裁剪/旋转（直接推给 GLES 预览
// 渲染器）。其余（多设备会话、AirPlay/URL 接收端）返回明确失败。

#include "iPhoneMirror/CoreApi.h"

#include "Capture/CaptureSession.h"
#include "Device/DeviceManager.h"
#include "Logging.h"
#include "Media/VideoFormats.h"
#include "OhosCaptureBridge.h"
#include "OhosInputBridge.h"
#include "OhosPreviewRenderer.h"
#include "OhosUsbDiagnostics.h"
#include "Text/Utf.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <format>
#include <memory>
#include <mutex>
#include <string>
#include <vector>


namespace {

std::mutex state_mutex;
bool initialized{};
std::mutex capture_mutex;
std::condition_variable capture_frame_cv;
/**
 * 帧可用标志**单独一把锁**。
 *
 * ★ 为什么不能借用 capture_mutex：解码线程在输出回调里调 notify_frame_available()，
 *   而 im_stop_capture() 的锁序是「持 capture_mutex → 析构会话 → 析构解码器 →
 *   OH_VideoDecoder_Destroy（等在途回调返回）」。回调卡在 capture_mutex 上、
 *   Destroy 等回调返回 ⇒ 教科书式 ABBA 死锁（点"停止投屏"时正好有一帧在跑就中）。
 *   帧标志与"会话句柄"没有任何数据关系，本就该分开。
 */
std::mutex capture_frame_mutex;
bool capture_frame_available{false};
std::unique_ptr<iPhoneMirror::capture::CaptureSession> capture_session;
std::wstring last_error;
iPhoneMirror::device::DeviceManager device_manager;

std::int32_t fail(iPhoneMirror::Result result, std::wstring message) {
    last_error = std::move(message);
    return static_cast<std::int32_t>(result);
}

// 报一个鸿蒙版尚未实现的导出，消息里点明由谁负责，避免调用方只看到一个
// 光秃秃的错误码。
std::int32_t not_implemented(std::wstring_view feature, std::wstring_view owner) {
    last_error = std::wstring(feature) + L" 在鸿蒙版尚未实现（归属：" +
        std::wstring(owner) + L"）";
    return static_cast<std::int32_t>(iPhoneMirror::Result::CaptureBackendUnavailable);
}

template <std::size_t Capacity>
void copy_text(wchar_t (&destination)[Capacity], std::wstring_view source) {
    const auto length = std::min(source.size(), Capacity - 1);
    std::copy_n(source.begin(), length, destination);
    destination[length] = L'\0';
}

// 与上游 Core/src/CoreApi.cpp 的校验/映射逐条对齐（那不是本工程编译单元，
// 这里把它在鸿蒙侧需要的那份语义原样补上，避免两处口径漂移）。
bool valid_video_preferences(std::uint32_t width, std::uint32_t height,
    std::uint32_t target_fps) noexcept {
    if ((width == 0) != (height == 0)) return false;
    if (width != 0 && (width < 16 || height < 16 || width > 8192 || height > 8192)) {
        return false;
    }
    return target_fps <= 120;
}

bool valid_capture_option_extensions(
    const iPhoneMirror::CaptureOptions& options) noexcept {
    return options.reserved[2] <= 2 && options.reserved[3] <= 2 &&
        options.reserved[4] <= 2 &&
        valid_video_preferences(options.reserved[0], options.reserved[1], 0);
}

iPhoneMirror::capture::CapturePreferences preferences_from_options(
    const iPhoneMirror::CaptureOptions& options) noexcept {
    return {
        .render_max_width = options.requested_width,
        .render_max_height = options.requested_height,
        .target_fps = options.target_fps,
        .play_audio = options.play_audio != 0,
        .audio_volume = options.audio_volume,
        .usb_requested_width = options.reserved[0],
        .usb_requested_height = options.reserved[1],
        .usb_projection_mode =
            static_cast<iPhoneMirror::capture::UsbProjectionMode>(options.reserved[2]),
        .decoder_preference =
            static_cast<iPhoneMirror::media::DecoderPreference>(options.reserved[3]),
        .color_output_preference =
            static_cast<iPhoneMirror::media::ColorOutputPreference>(options.reserved[4]),
    };
}

std::int32_t refresh_devices_locked(iPhoneMirror::DeviceInfo* devices,
    std::uint32_t* count, bool refresh_metadata) {
    if (!count) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"count 不能为空");
    }
    std::scoped_lock lock(state_mutex);
    if (!initialized) {
        return fail(iPhoneMirror::Result::NotInitialized, L"核心尚未初始化");
    }
    try {
        const auto records = device_manager.refresh(refresh_metadata);
        const auto capacity = *count;
        *count = static_cast<std::uint32_t>(records.size());
        if (!devices) {
            last_error.clear();
            return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
        }
        if (capacity < records.size()) {
            return fail(iPhoneMirror::Result::BufferTooSmall,
                L"DeviceInfo 缓冲区容量不足");
        }
        for (std::size_t index = 0; index < records.size(); ++index) {
            const auto& record = records[index];
            auto& info = devices[index];
            info.struct_size = sizeof(iPhoneMirror::DeviceInfo);
            info.api_version = iPhoneMirror::ApiVersion;
            info.device_id = record.device_id;
            info.mux_port = record.mux_port;
            info.state = record.state;
            info.usb_connected = record.usb_connected ? 1 : 0;
            info.pair_record_present = record.pair_record_present ? 1 : 0;
            info.lockdown_accessible = record.lockdown_accessible ? 1 : 0;
            copy_text(info.udid, record.udid);
            copy_text(info.name, record.name);
            copy_text(info.product_type, record.product_type);
            copy_text(info.os_version, record.os_version);
            copy_text(info.connection_type, record.connection_type);
            copy_text(info.status, record.status);
        }
        last_error.clear();
        return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
    } catch (const std::exception& error) {
        return fail(iPhoneMirror::Result::InternalError,
            L"枚举设备失败：" + iPhoneMirror::text::utf8_to_wide(error.what()));
    } catch (...) {
        return fail(iPhoneMirror::Result::InternalError, L"枚举设备时发生异常");
    }
}

// NV12 → 紧致 BGRA8，与上游 VideoFormats.h 里那份 CPU 色彩数学同一套
// （convert_yuv_to_sdr），所以预览窗口与导出帧看起来是一致的。
bool copy_bgra_from_nv12(const iPhoneMirror::media::DecodedFrame& frame,
    std::uint8_t* destination, std::uint32_t destination_stride,
    std::uint32_t output_width, std::uint32_t output_height) {
    if (frame.pixel_format != iPhoneMirror::media::PixelFormat::Nv12) return false;
    if (frame.width == 0 || frame.height == 0) return false;
    const std::size_t luma_bytes =
        static_cast<std::size_t>(frame.width) * frame.height;
    if (frame.nv12.size() < luma_bytes + luma_bytes / 2) return false;

    // 等比缩放采样：把输出像素均匀映射回源帧（最近邻，覆盖整幅画面），而不是
    // 只取左上角一块。修复前 source_x/source_y 直接用 column/row，等于裁剪。
    for (std::uint32_t row = 0; row < output_height; ++row) {
        const std::uint32_t source_y = output_height <= 1
            ? 0U
            : static_cast<std::uint32_t>(
                (static_cast<std::uint64_t>(row) * (frame.height - 1)) /
                (output_height - 1));
        const std::uint32_t chroma_row = source_y / 2;
        for (std::uint32_t column = 0; column < output_width; ++column) {
            const std::uint32_t source_x = output_width <= 1
                ? 0U
                : static_cast<std::uint32_t>(
                    (static_cast<std::uint64_t>(column) * (frame.width - 1)) /
                    (output_width - 1));
            const std::size_t luma_index = static_cast<std::size_t>(source_y) * frame.width + source_x;
            const std::size_t chroma_index = luma_bytes +
                static_cast<std::size_t>(chroma_row) * frame.width + (source_x / 2) * 2;
            const double y = frame.nv12[luma_index] / 255.0;
            const double cb = frame.nv12[chroma_index] / 255.0;
            const double cr = frame.nv12[chroma_index + 1] / 255.0;
            const auto rgb = iPhoneMirror::media::detail::convert_yuv_to_sdr(
                y, cb, cr, frame.color, frame.pixel_format);
            const std::size_t offset =
                static_cast<std::size_t>(row) * destination_stride + column * 4;
            destination[offset + 0] = static_cast<std::uint8_t>(
                std::clamp(rgb.blue, 0.0, 1.0) * 255.0);
            destination[offset + 1] = static_cast<std::uint8_t>(
                std::clamp(rgb.green, 0.0, 1.0) * 255.0);
            destination[offset + 2] = static_cast<std::uint8_t>(
                std::clamp(rgb.red, 0.0, 1.0) * 255.0);
            destination[offset + 3] = 255;
        }
    }
    return true;
}

// 把最新解码帧按给定上限等比缩放到 BGRA 画布并写入调用方缓冲。
std::int32_t copy_latest_frame_locked(iPhoneMirror::VideoFrameInfo* info,
    std::uint8_t* buffer, std::uint32_t* buffer_size, std::uint32_t max_width,
    std::uint32_t max_height) {
    if (!info || !buffer_size) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"info / buffer_size 不能为空");
    }
    std::scoped_lock lock(capture_mutex);
    if (!capture_session) {
        return fail(iPhoneMirror::Result::CaptureBackendUnavailable, L"没有正在运行的采集会话");
    }
    const auto frame = capture_session->latest_frame();
    if (!frame) {
        return fail(iPhoneMirror::Result::CaptureBackendUnavailable, L"尚未收到解码帧");
    }

    std::uint32_t output_width = frame->width;
    std::uint32_t output_height = frame->height;
    if (max_width != 0 && max_height != 0 && output_width != 0 && output_height != 0) {
        // 等比缩放，且不放大：与上游 im_copy_latest_video_frame_scaled 的约定一致。
        const double width_ratio = static_cast<double>(max_width) / output_width;
        const double height_ratio = static_cast<double>(max_height) / output_height;
        const double ratio = std::min({width_ratio, height_ratio, 1.0});
        output_width = std::max<std::uint32_t>(1, static_cast<std::uint32_t>(output_width * ratio));
        output_height = std::max<std::uint32_t>(1, static_cast<std::uint32_t>(output_height * ratio));
    }
    const std::uint32_t stride = output_width * 4;
    const std::uint32_t required = stride * output_height;
    if (*buffer_size < required) {
        *buffer_size = required;
        return fail(iPhoneMirror::Result::BufferTooSmall, L"BGRA 缓冲区容量不足");
    }

    info->struct_size = sizeof(iPhoneMirror::VideoFrameInfo);
    info->api_version = iPhoneMirror::ApiVersion;
    info->width = output_width;
    info->height = output_height;
    info->stride = stride;
    info->pixel_format = 1; // 1 = BGRA8
    info->timestamp_100ns = frame->timestamp_100ns;
    if (buffer == nullptr) {
        *buffer_size = required;
        last_error.clear();
        return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
    }
    if (!copy_bgra_from_nv12(*frame, buffer, stride, output_width, output_height)) {
        return fail(iPhoneMirror::Result::InternalError,
            L"帧不是 NV12 / 数据不完整，无法转成 BGRA8");
    }
    *buffer_size = required;
    last_error.clear();
    return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
}

} // namespace









extern "C"
std::int32_t IM_CALL im_set_log_file(const char* path) {
    if (!path || !*path) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"日志路径不能为空");
    }
    // 把原生诊断日志重定向进应用沙箱（filesDir/iPhoneMirror/Logs/startup.log），
    // 否则默认写系统 temp 目录，ArkTS 的「实时日志」因沙箱隔离读不到、永远空白。
    ohos_logging_set_path(path);
    last_error.clear();
    return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
}









// 有线 USB 采集。共享状态机、USB DDK 传输、AVCodec 解码器与 OHAudio 播放器
// 在鸿蒙这一侧都已就位，所以这里跑的是真链路。use_usbdk 恒为 false：UsbDk 是
// Windows 后端，CaptureSession 在鸿蒙上只会选到 LibUsb1 那一支。
std::int32_t start_capture_locked(const wchar_t* serial,
    const iPhoneMirror::capture::CapturePreferences& preferences) {
    if (serial == nullptr || *serial == L'\0') {
        return fail(iPhoneMirror::Result::InvalidArgument, L"serial 不能为空");
    }
    std::scoped_lock lock(capture_mutex);
    if (capture_session) {
        return fail(iPhoneMirror::Result::SessionAlreadyExists, L"已有采集会话在运行");
    }
    // 清掉上一轮的有线诊断尾巴。不清的话，这一轮还没来得及记录时，界面会把
    // 上一次失败的记录当作本次结果显示——那正是这个通道最不该犯的错。
    iPhoneMirror::ohos_usb_diag::clear();
    try {
        auto session = std::make_unique<iPhoneMirror::capture::CaptureSession>(
            iPhoneMirror::text::wide_to_utf8(serial), preferences);
        session->start(false);
        capture_session = std::move(session);
        last_error.clear();
        return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
    } catch (const std::exception& error) {
        capture_session.reset();
        last_error = iPhoneMirror::text::utf8_to_wide(error.what());
        return static_cast<std::int32_t>(
            iPhoneMirror::Result::CaptureBackendUnavailable);
    } catch (...) {
        capture_session.reset();
        return fail(iPhoneMirror::Result::CaptureBackendUnavailable,
            L"启动采集时发生未知异常");
    }
}

std::int32_t start_capture_locked(const wchar_t* serial, bool play_audio) {
    iPhoneMirror::capture::CapturePreferences preferences;
    preferences.play_audio = play_audio;
    return start_capture_locked(serial, preferences);
}




































































































 // namespace iPhoneMirror::ohos_bridge

namespace {
std::mutex input_bridge_mutex;
std::unique_ptr<iPhoneMirror::ohos::OhosInputBridge> input_bridge;
}

extern "C"
std::int32_t IM_CALL im_start_reverse_control(const wchar_t* udid) {
    if (udid == nullptr || *udid == L'\0') {
        return fail(iPhoneMirror::Result::InvalidArgument, L"udid 不能为空");
    }
    std::scoped_lock lock(input_bridge_mutex);
    if (input_bridge) {
        return fail(iPhoneMirror::Result::SessionAlreadyExists, L"反向控制通道已在运行");
    }
    input_bridge = std::make_unique<iPhoneMirror::ohos::OhosInputBridge>();
    const auto result = input_bridge->start(udid);
    if (result != static_cast<std::int32_t>(iPhoneMirror::Result::Ok)) {
        input_bridge.reset();
    }
    return result;
}

extern "C"
std::int32_t IM_CALL im_stop_reverse_control() {
    std::scoped_lock lock(input_bridge_mutex);
    if (!input_bridge) {
        return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
    }
    const auto result = input_bridge->stop();
    input_bridge.reset();
    return result;
}

extern "C"
std::int32_t IM_CALL im_get_reverse_control_status(iPhoneMirror::ReverseControlStatus* status) {
    if (status == nullptr) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"status 不能为空");
    }
    if (status->struct_size != sizeof(iPhoneMirror::ReverseControlStatus)) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"ReverseControlStatus 结构版本不匹配");
    }
    std::scoped_lock lock(input_bridge_mutex);
    if (!input_bridge) {
        status->api_version = iPhoneMirror::ApiVersion;
        status->state = static_cast<std::int32_t>(iPhoneMirror::ReverseControlState::Idle);
        status->lastErrorCode[0] = L'\0';
        status->lastErrorMessage[0] = L'\0';
        return static_cast<std::int32_t>(iPhoneMirror::Result::Ok);
    }
    return input_bridge->getStatus(status);
}

extern "C"
std::int32_t IM_CALL im_send_touch(const iPhoneMirror::TouchPoint* points, std::uint32_t count) {
    if (points == nullptr || count == 0 || count > iPhoneMirror::MaxTouchSlots) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"触摸参数无效");
    }
    std::scoped_lock lock(input_bridge_mutex);
    if (!input_bridge) {
        return static_cast<std::int32_t>(iPhoneMirror::Result::CaptureBackendUnavailable);
    }
    return input_bridge->sendTouch(points, count);
}

extern "C"
std::int32_t IM_CALL im_send_keyboard(const std::uint8_t* usages, std::uint32_t count,
    std::int32_t release_all) {
    // ★ release_all 的语义是"松开所有键"，此时根本没有 usage 数组可传。但
    //   判据不能写成 `usages == nullptr && release_all == 0`：那样
    //   `nullptr + release_all != 0` 会被放行，而 count 仍可以是任意值，
    //   一路传到 formatKeyboardBatch 的 `usages[i]` 就是空指针解引用。
    //   正确的判据是"没给数组 ⇒ count 必须是 0"。
    if (usages == nullptr && count != 0) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"键盘参数无效");
    }
    if (count > iPhoneMirror::MaxKeyboardUsages) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"键盘 usage 数量超限");
    }
    std::scoped_lock lock(input_bridge_mutex);
    if (!input_bridge) {
        return static_cast<std::int32_t>(iPhoneMirror::Result::CaptureBackendUnavailable);
    }
    return input_bridge->sendKeyboard(usages, count, release_all);
}

extern "C"
std::int32_t IM_CALL im_send_button(std::uint16_t usage_page, std::uint16_t usage_code,
    const char* state) {
    if (state == nullptr) {
        return fail(iPhoneMirror::Result::InvalidArgument, L"按钮状态不能为空");
    }
    std::scoped_lock lock(input_bridge_mutex);
    if (!input_bridge) {
        return static_cast<std::int32_t>(iPhoneMirror::Result::CaptureBackendUnavailable);
    }
    return input_bridge->sendButton(usage_page, usage_code, state);
}

