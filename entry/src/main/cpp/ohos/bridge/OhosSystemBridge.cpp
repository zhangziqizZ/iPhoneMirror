// SPDX-License-Identifier: GPL-3.0-only
//
#include "iPhoneMirror/CoreApi.h"
#include <algorithm>
#include <utility>
namespace { template<class... Args> auto ohos_find_if(Args&&... args) -> decltype(std::find_if(std::forward<Args>(args)...)) { return std::find_if(std::forward<Args>(args)...); } }
#include "Logging.h"
#include "Device/AppleUsbDiscovery.h"
#include "Capture/UsbOrientationMonitor.h"
#include "Capture/WirelessReceiverHub.h"
#include "Transport/QtUsbTransport.h"
#include "Audio/WasapiRenderer.h"
#include <cwctype>
#include <cwchar>

#include <hilog/log.h>
#include <openssl/sha.h>
#include <chrono>
#include <cctype>
#include <cstdio>
#include <mutex>
#include <random>
#include <stdexcept>

namespace iPhoneMirror::logging {
namespace {
std::mutex g_log_mu;
std::string g_log_path;
std::string g_salt;
unsigned level_to_log(Level l) {
    switch (l) {
        case Level::Trace: case Level::Debug: return LOG_DEBUG;
        case Level::Info: return LOG_INFO;
        case Level::Warning: return LOG_WARN;
        case Level::Error: return LOG_ERROR;
    }
    return LOG_INFO;
}
void write_file_line(const std::string& line) {
    std::lock_guard lock(g_log_mu);
    if (g_log_path.empty()) return;
    if (FILE* f = std::fopen(g_log_path.c_str(), "ab")) {
        std::fwrite(line.data(), 1, line.size(), f);
        std::fputc('\n', f);
        std::fclose(f);
    }
}
void set_path_impl(const std::string& p) { std::lock_guard lock(g_log_mu); g_log_path = p; }
}
void initialize() {
    std::lock_guard lock(g_log_mu);
    if (g_salt.empty()) {
        std::random_device rd;
        char buf[33];
        for (int i = 0; i < 16; ++i) std::snprintf(buf + i * 2, 3, "%02x", rd() & 0xff);
        g_salt = buf;
    }
}
void write(std::string_view message) noexcept {
    std::string msg(message);
    OH_LOG_Print(LOG_APP, LOG_INFO, 0xD001, "IMCore", "%{public}s", msg.c_str());
    write_file_line(msg);
}
void write(Level level, std::string_view category, std::string_view message) noexcept {
    std::string line = std::string("[") + std::string(category) + "] " + std::string(message);
    OH_LOG_Print(LOG_APP, static_cast<LogLevel>(level_to_log(level)), 0xD001, "IMCore", "%{public}s", line.c_str());
    write_file_line(line);
}
void write_event(Level level, std::string_view category, std::string_view event, std::string_view details) noexcept {
    write(level, category, details.empty() ? event : std::string(event) + " " + std::string(details));
}
std::string fingerprint(std::string_view value) noexcept {
    if (g_salt.empty()) initialize();
    std::string data = g_salt + std::string(value);
    unsigned char digest[SHA256_DIGEST_LENGTH];
    SHA256(reinterpret_cast<const unsigned char*>(data.data()), data.size(), digest);
    char hex[17]; std::snprintf(hex, sizeof(hex), "%02x%02x%02x%02x", digest[0], digest[1], digest[2], digest[3]);
    return hex;
}
void shutdown() {}
} // namespace iPhoneMirror::logging

extern "C" void ohos_logging_set_path(const char* path) {
    iPhoneMirror::logging::set_path_impl(path ? path : "");
}

namespace iPhoneMirror::device {
bool is_unsafe_apple_usb_filter_combination(std::span<const std::wstring>, std::span<const std::wstring>) noexcept { return false; }
ServiceState apple_mobile_device_service_state() noexcept { return {true, true}; }
std::vector<PhysicalAppleDevice> discover_physical_apple_usb_devices() {
    std::vector<PhysicalAppleDevice> out;
    try {
        transport::QtUsbContext ctx(false);
        for (const auto& d : ctx.enumerate()) {
            if (d.vendor_id != 0x05AC) continue;
            PhysicalAppleDevice p;
            p.description = L"Apple Mobile Device USB Device";
            p.instance_id = std::wstring(d.serial.begin(), d.serial.end());
            out.push_back(std::move(p));
        }
    } catch (...) {}
    return out;
}
bool is_apple_usb_parent_instance_id(std::wstring_view instance_id) noexcept { return instance_id.find(L"VID_05AC") != std::wstring_view::npos; }
bool is_apple_mobile_capture_parent_instance_id(std::wstring_view instance_id) noexcept {
    if (instance_id.find(L"VID_05AC") == std::wstring_view::npos) return false;
    return instance_id.find(L"PID_11") == std::wstring_view::npos;
}
bool apple_usb_parent_instance_matches_serial(std::wstring_view instance_id, std::string_view serial) noexcept {
    if (serial.empty()) return false;
    std::wstring ws(serial.begin(), serial.end());
    return instance_id.find(ws) != std::wstring_view::npos;
}
bool libusb0_apple_interface_path_matches(std::wstring_view link, std::uint16_t product_id, std::string_view serial) noexcept {
    std::wstring s(link); for (auto& c : s) c = (wchar_t)std::towlower(c);
    wchar_t pidbuf[16]; std::swprintf(pidbuf, 16, L"pid_%04x", (unsigned)product_id);
    if (s.find(L"vid_05ac") == std::wstring::npos || s.find(pidbuf) == std::wstring::npos) return false;
    if (!serial.empty()) {
        std::wstring ser(serial.begin(), serial.end());
        for (auto& c : ser) c = (wchar_t)std::towlower(c);
        return s.find(ser) != std::wstring::npos;
    }
    return true;
}
AppleNormalUsbStackEvidence inspect_apple_normal_usb_stack(std::string_view) noexcept {
    return {true, true, true};
}
std::optional<std::uint8_t> inspect_apple_usb_configuration(std::string_view) noexcept { return std::nullopt; }
bool is_apple_normal_usb_stack_present(std::string_view) noexcept { return true; }
} // namespace iPhoneMirror::device

namespace iPhoneMirror::capture {
void detail::OrientationTimeline::observe(unsigned orientation, Clock::time_point at) {
    std::lock_guard lock(mutex_);
    if (auto turns = detail::springboard_rotation_turns(orientation)) {
        samples_.emplace_back(at, *turns);
        consecutive_failures_ = 0;
        while (!samples_.empty() && at - samples_.front().first > FreshnessLimit * 2) samples_.pop_front();
    } else {
        record_failure();
    }
}
void detail::OrientationTimeline::record_failure() noexcept {
    std::lock_guard lock(mutex_);
    ++consecutive_failures_;
}
bool detail::OrientationTimeline::retries_exhausted() const noexcept {
    std::lock_guard lock(mutex_);
    return consecutive_failures_ >= RetryLimit;
}
void detail::OrientationTimeline::clear() noexcept {
    std::lock_guard lock(mutex_);
    samples_.clear(); consecutive_failures_ = 0;
}
std::optional<unsigned> detail::OrientationTimeline::at(Clock::time_point time) const {
    std::lock_guard lock(mutex_);
    std::optional<unsigned> best;
    for (auto it = samples_.rbegin(); it != samples_.rend(); ++it) {
        if (it->first <= time && time - it->first <= FreshnessLimit) { best = it->second; break; }
        if (it->first <= time) break;
    }
    return best;
}

struct UsbOrientationMonitor::Impl { detail::OrientationTimeline timeline; };
UsbOrientationMonitor::UsbOrientationMonitor() : impl_(std::make_unique<Impl>()) {}
UsbOrientationMonitor::~UsbOrientationMonitor() = default;
bool UsbOrientationMonitor::start(std::string_view, std::stop_token, bool) {
    // Windows SpringBoard 方向子进程在鸿蒙不支持；CaptureSession 在 demo 模式自动回退视频帧方向
    return false;
}
void UsbOrientationMonitor::stop() noexcept { impl_->timeline.clear(); }
std::optional<unsigned> UsbOrientationMonitor::at(detail::OrientationTimeline::Clock::time_point t) const { return impl_->timeline.at(t); }
bool UsbOrientationMonitor::retries_exhausted() const noexcept { return impl_->timeline.retries_exhausted(); }

void HandleDeleter::operator()(void*) const noexcept {}

// WirelessClientStream：如实最小实现（不伪造视频帧，返回真实成员状态）
WirelessClientStream::WirelessClientStream(std::wstring id, std::wstring name) : id_(std::move(id)), name_(std::move(name)) {}
WirelessClientStream::~WirelessClientStream() = default;
void WirelessClientStream::set_identity(std::wstring name, bool connected) { std::lock_guard lock(mutex_); name_ = std::move(name); connected_ = connected; }
void WirelessClientStream::set_metadata(std::wstring product_type, std::wstring os_version) { std::lock_guard lock(mutex_); product_type_ = std::move(product_type); os_version_ = std::move(os_version); }
WirelessDeviceSnapshot WirelessClientStream::device() const { std::lock_guard lock(mutex_); return {id_, name_, product_type_, os_version_}; }
bool WirelessClientStream::connected() const { std::lock_guard lock(mutex_); return connected_; }
void WirelessClientStream::attach(CapturePreferences) { std::lock_guard lock(mutex_); ++attachments_; }
void WirelessClientStream::detach() noexcept { std::lock_guard lock(mutex_); if (attachments_) --attachments_; }
Snapshot WirelessClientStream::snapshot() const { std::lock_guard lock(mutex_); return snapshot_; }
Snapshot WirelessClientStream::snapshot_at(std::chrono::steady_clock::time_point) const { std::lock_guard lock(mutex_); return snapshot_; }
std::int64_t WirelessClientStream::latest_frame_timestamp() const { auto f = latest_frame(); return f ? f->timestamp_100ns : 0; }
std::shared_ptr<const media::DecodedFrame> WirelessClientStream::latest_frame() const { std::lock_guard lock(mutex_); return latest_frame_; }
std::shared_ptr<const media::DecodedFrame> WirelessClientStream::next_render_frame() { return latest_frame(); }
std::shared_ptr<const AudioPacket> WirelessClientStream::next_audio_packet(std::uint64_t after_sequence) const {
    std::lock_guard lock(audio_mutex_);
    (void)after_sequence; if (!audio_output_queue_.empty()) return audio_output_queue_.front();
    return nullptr;
}
void WirelessClientStream::set_audio_enabled(bool enabled) noexcept { play_audio_.store(enabled); if (audio_renderer_) audio_renderer_->set_enabled(enabled); }
void WirelessClientStream::set_audio_volume(float volume) noexcept { local_audio_volume_.store(volume); }
void WirelessClientStream::set_audio_playback_preferences(std::uint32_t buffer, bool sync) { audio_buffer_ = buffer; sync_audio_preview_.store(sync); }
void WirelessClientStream::set_remote_audio_volume(float volume) noexcept { remote_audio_volume_.store(volume); }
void WirelessClientStream::set_target_fps(std::uint32_t fps) noexcept { target_fps_.store(fps ? fps : 60); }
std::uint32_t WirelessClientStream::target_fps() const noexcept { return target_fps_.load(); }
void WirelessClientStream::publish_video(const wireless::MessageHeader&, std::span<const std::uint8_t>, bool, std::optional<unsigned>) {}
void WirelessClientStream::publish_audio(const wireless::MessageHeader&, std::span<const std::uint8_t>) {}
void WirelessClientStream::set_mirror_state(wireless::MirrorSenderState state) { mirror_state_ = state; }
void WirelessClientStream::set_mirror_geometry(const wireless::MessageHeader&) {}
void WirelessClientStream::clear_media() noexcept { latest_frame_.reset(); }
void WirelessClientStream::reset_video_for_attach() noexcept { latest_frame_.reset(); }
void WirelessClientStream::stop_audio_renderer() noexcept { audio_renderer_.reset(); }
float WirelessClientStream::effective_audio_volume() const noexcept { return local_audio_volume_.load() * remote_audio_volume_.load(); }

WirelessReceiverHub::~WirelessReceiverHub() { stop(); }
void WirelessReceiverHub::start(std::wstring, std::wstring, std::uint32_t, std::uint32_t, std::uint32_t, std::uint32_t, bool, std::wstring) {
    ready_.store(false);
    dlna_failed_.store(false);
    throw std::runtime_error("External WirelessHost subprocess is not supported on HarmonyOS");
}
void WirelessReceiverHub::stop() noexcept { std::lock_guard lock(lifecycle_mutex_); stop_locked(); }
void WirelessReceiverHub::stop_locked() noexcept { ready_.store(false); clients_.clear(); }
bool WirelessReceiverHub::running() const noexcept { return ready_.load(); }
bool WirelessReceiverHub::ready() const noexcept { return ready_.load(); }
std::vector<WirelessDeviceSnapshot> WirelessReceiverHub::devices() const { std::lock_guard lock(mutex_); std::vector<WirelessDeviceSnapshot> out; for (const auto& kv : clients_) out.push_back(kv.second->device()); return out; }
std::shared_ptr<WirelessClientStream> WirelessReceiverHub::attach(std::wstring_view device_id, CapturePreferences preferences) {
    std::lock_guard lock(mutex_);
    auto it = clients_.find(std::wstring(device_id));
    if (it == clients_.end()) return nullptr;
    it->second->attach(preferences);
    return it->second;
}
MediaCastCommand WirelessReceiverHub::take_media_command() { return media_commands_.pop(); }
bool WirelessReceiverHub::update_media_playback(std::uint64_t, double, double, double, wireless::MediaPlaybackState) noexcept { return false; }
bool WirelessReceiverHub::request_media_stop() noexcept { return false; }
std::shared_ptr<const WirelessMusicSnapshot> WirelessReceiverHub::music(std::wstring_view) const { return nullptr; }
bool WirelessReceiverHub::request_music_control(std::wstring_view, std::uint64_t, wireless::MusicControlCommand) { return false; }
void WirelessReceiverHub::run(std::stop_token) noexcept {}
void WirelessReceiverHub::run_playback_writer(std::stop_token) noexcept {}
void WirelessReceiverHub::handle_message(const wireless::MessageHeader&, const std::vector<std::uint8_t>&) {}
std::shared_ptr<WirelessClientStream> WirelessReceiverHub::get_or_create(const wireless::MessageHeader&, bool) { return nullptr; }
std::shared_ptr<WirelessClientStream> WirelessReceiverHub::find_connected(const wireless::MessageHeader&) const { return nullptr; }
void WirelessReceiverHub::mark_all_disconnected() noexcept {}
void WirelessReceiverHub::update_music(const wireless::MessageHeader&, const std::vector<std::uint8_t>&) {}

} // namespace iPhoneMirror::capture

#include "Capture/WirelessReceiverHub.h"
namespace iPhoneMirror::capture::detail {
void MediaCommandQueue::reset() noexcept {
    commands_.clear();
    latest_id_ = 0;
}

bool MediaCommandQueue::push(MediaCastCommand command) {
    if (command.id == 0 || command.id <= latest_id_) return false;
    latest_id_ = command.id;
    if (command.type == MediaCastCommandType::Volume) {
        auto coalesce_begin = commands_.begin();
        const auto boundary = ohos_find_if(
            commands_.rbegin(), commands_.rend(), [](const auto& queued) {
                return queued.type == MediaCastCommandType::Play ||
                    queued.type == MediaCastCommandType::Stop;
            });
        if (boundary != commands_.rend()) coalesce_begin = boundary.base();
        for (auto position = coalesce_begin; position != commands_.end();) {
            if (position->type == MediaCastCommandType::Volume) {
                if ((command.flags & static_cast<std::uint32_t>(
                        iPhoneMirror::MediaCastFlags::MuteSpecified)) == 0 &&
                    (position->flags & static_cast<std::uint32_t>(
                        iPhoneMirror::MediaCastFlags::MuteSpecified)) != 0) {
                    command.flags |= position->flags &
                        (static_cast<std::uint32_t>(
                            iPhoneMirror::MediaCastFlags::MuteSpecified) |
                         static_cast<std::uint32_t>(
                            iPhoneMirror::MediaCastFlags::Muted));
                }
                position = commands_.erase(position);
            } else {
                ++position;
            }
        }
    }
    if (commands_.size() >= MaxPendingCommands) {
        const auto expendable = std::find_if(commands_.begin(), commands_.end(), [](const auto& queued) {
            return queued.type == MediaCastCommandType::Pause ||
                queued.type == MediaCastCommandType::Resume ||
                queued.type == MediaCastCommandType::Seek ||
                queued.type == MediaCastCommandType::Volume;
        });
        if (expendable != commands_.end()) commands_.erase(expendable);
        else commands_.pop_front();
    }
    commands_.push_back(std::move(command));
    return true;
}

MediaCastCommand MediaCommandQueue::pop() {
    if (commands_.empty()) return {};
    auto command = std::move(commands_.front());
    commands_.pop_front();
    return command;
}

std::uint64_t MediaCommandQueue::latest_id() const noexcept { return latest_id_; }

std::size_t MediaCommandQueue::size() const noexcept { return commands_.size(); }
}

#include <codecvt>
namespace iPhoneMirror::text {
std::wstring utf8_to_wide(std::string_view input) {
    std::wstring out;
    out.reserve(input.size());
    std::size_t i = 0;
    while (i < input.size()) {
        unsigned char c = static_cast<unsigned char>(input[i++]);
        char32_t cp = 0;
        int extra = 0;
        if (c < 0x80) { cp = c; }
        else if ((c & 0xE0) == 0xC0) { cp = c & 0x1F; extra = 1; }
        else if ((c & 0xF0) == 0xE0) { cp = c & 0x0F; extra = 2; }
        else if ((c & 0xF8) == 0xF0) { cp = c & 0x07; extra = 3; }
        else { out.push_back(L'\uFFFD'); continue; }
        bool ok = true;
        for (int k = 0; k < extra; ++k) {
            if (i >= input.size() || (static_cast<unsigned char>(input[i]) & 0xC0) != 0x80) { ok = false; break; }
            cp = (cp << 6) | (static_cast<unsigned char>(input[i++]) & 0x3F);
        }
        if (!ok || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) { out.push_back(L'\uFFFD'); continue; }
        if (cp <= 0xFFFF) out.push_back(static_cast<wchar_t>(cp));
        else { cp -= 0x10000; out.push_back(static_cast<wchar_t>(0xD800 + (cp >> 10))); out.push_back(static_cast<wchar_t>(0xDC00 + (cp & 0x3FF))); }
    }
    return out;
}
std::string wide_to_utf8(std::wstring_view input) {
    std::string out;
    for (std::size_t i = 0; i < input.size(); ++i) {
        char32_t cp = input[i];
        if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < input.size() && input[i+1] >= 0xDC00 && input[i+1] <= 0xDFFF) {
            cp = 0x10000 + ((cp - 0xD800) << 10) + (input[i+1] - 0xDC00); ++i;
        }
        if (cp < 0x80) out.push_back(static_cast<char>(cp));
        else if (cp < 0x800) { out.push_back(static_cast<char>(0xC0 | (cp >> 6))); out.push_back(static_cast<char>(0x80 | (cp & 0x3F))); }
        else if (cp < 0x10000) { out.push_back(static_cast<char>(0xE0 | (cp >> 12))); out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F))); out.push_back(static_cast<char>(0x80 | (cp & 0x3F))); }
        else { out.push_back(static_cast<char>(0xF0 | (cp >> 18))); out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F))); out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F))); out.push_back(static_cast<char>(0x80 | (cp & 0x3F))); }
    }
    return out;
}
}
