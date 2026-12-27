// SPDX-License-Identifier: GPL-3.0-only
//
#include "Audio/WasapiRenderer.h"
#include <algorithm>
#include <cmath>
#include <limits>

extern "C" {
void* ohos_audio_create(const void* fmt, int enabled, float vol);
void ohos_audio_enqueue(void* h, const std::uint8_t* d, std::size_t n);
void ohos_audio_set_enabled(void* h, int on);
void ohos_audio_set_volume(void* h, float v);
void ohos_audio_stop(void* h);
void ohos_audio_destroy(void* h);
void ohos_audio_stats(void* h, std::uint64_t* out4);
}

namespace iPhoneMirror::audio {
namespace {
constexpr std::uint32_t LinearPcm = 0x6c70636dU; // 'lpcm'
constexpr std::uint32_t PcmIsFloat = 1U << 0U;
constexpr std::uint32_t PcmIsBigEndian = 1U << 1U;
constexpr std::uint32_t PcmIsSignedInteger = 1U << 2U;
constexpr std::uint32_t PcmIsNonInterleaved = 1U << 5U;
// Older devices normally submit 1024-frame PCM packets. Newer devices can use
}

namespace detail {
std::optional<WasapiBufferLayout> checked_wasapi_buffer_layout(
    const coremedia::AudioStreamBasicDescription& format,
    std::size_t minimum_capacity_frames) noexcept {
    const bool pcm16_interleaved = format.format_id == LinearPcm &&
        (format.format_flags & PcmIsFloat) == 0 &&
        (format.format_flags & PcmIsBigEndian) == 0 &&
        (format.format_flags & PcmIsSignedInteger) != 0 &&
        (format.format_flags & PcmIsNonInterleaved) == 0 &&
        std::isfinite(format.sample_rate) &&
        format.sample_rate >= 8000.0 && format.sample_rate <= 192000.0 &&
        format.channels_per_frame >= 1 && format.channels_per_frame <= 8 &&
        format.bits_per_channel == 16 &&
        format.bytes_per_frame == format.channels_per_frame * 2U;
    if (!pcm16_interleaved) return std::nullopt;
    const auto frames = std::max({std::size_t{8192}, minimum_capacity_frames,
        static_cast<std::size_t>(format.sample_rate / 6.0)});
    const auto align = static_cast<std::size_t>(format.bytes_per_frame);
    if (frames > std::numeric_limits<std::size_t>::max() / align) return std::nullopt;
    return WasapiBufferLayout{format.bytes_per_frame, frames, frames * align};
}
WasapiQueueThresholds wasapi_queue_thresholds(
    std::size_t maximum_packet_frames, std::size_t capacity_frames,
    std::size_t endpoint_buffer_frames, std::size_t base_startup_frames,
    std::size_t base_high_water_frames) noexcept {
    if (capacity_frames == 0) return {};
    const auto packet = std::min(maximum_packet_frames, capacity_frames);
    const auto endpoint = std::min(endpoint_buffer_frames, capacity_frames);
    auto startup = std::max(std::min(base_startup_frames, capacity_frames), packet);
    auto high_water = std::max(std::min(base_high_water_frames, capacity_frames), std::min(capacity_frames, startup + packet));
    return {startup, std::max(startup, high_water)};
}
WasapiEnqueuePlan plan_wasapi_enqueue(
    std::size_t queued_frames, std::size_t incoming_frames,
    std::size_t capacity_frames, WasapiQueueThresholds thresholds) noexcept {
    if (capacity_frames == 0) return {};
    auto queued = std::min(queued_frames, capacity_frames);
    const auto incoming = std::min(incoming_frames, capacity_frames);
    const auto high_water = std::max({std::min(thresholds.startup_frames, capacity_frames), incoming,
        std::min(thresholds.high_water_frames, capacity_frames)});
    std::size_t dropped{};
    const auto permitted = high_water > incoming ? high_water - incoming : 0;
    if (queued > permitted) { dropped = queued - permitted; queued = permitted; }
    return {dropped, queued + incoming};
}
} // namespace detail

WasapiRenderer::WasapiRenderer(const coremedia::AudioStreamBasicDescription& format,
    bool playback_enabled, float volume, WasapiBufferingMode mode, PlaybackBuffer buffer)
    : format_(format), buffering_mode_(mode), playback_enabled_(playback_enabled),
      volume_units_(static_cast<std::uint32_t>(std::clamp(volume, 0.0F, 4.0F) * 10000.0F)), buffer_(buffer) {
    if (auto layout = detail::checked_wasapi_buffer_layout(format)) {
        block_align_ = layout->block_align;
        capacity_frames_ = layout->capacity_frames;
    }
    try {
        data_event_ = ohos_audio_create(&format_, playback_enabled ? 1 : 0, volume);
        active_ = data_event_ != nullptr;
    } catch (...) {
        data_event_ = nullptr;
        active_ = false;
    }
}
WasapiRenderer::~WasapiRenderer() { stop(); if (data_event_) { ohos_audio_destroy(data_event_); data_event_ = nullptr; } }
void WasapiRenderer::enqueue(std::span<const std::uint8_t> pcm) {
    if (!data_event_ || !active_.load()) return;
    if (!playback_enabled_.load()) return;
    ohos_audio_enqueue(data_event_, pcm.data(), pcm.size());
}
void WasapiRenderer::set_enabled(bool enabled) noexcept {
    playback_enabled_.store(enabled);
    if (data_event_) ohos_audio_set_enabled(data_event_, enabled ? 1 : 0);
}
void WasapiRenderer::set_volume(float volume) noexcept {
    volume_units_.store(static_cast<std::uint32_t>(std::clamp(volume, 0.0F, 4.0F) * 10000.0F));
    if (data_event_) ohos_audio_set_volume(data_event_, volume);
}
void WasapiRenderer::set_buffer(PlaybackBuffer buffer) noexcept { buffer_ = buffer; buffer_revision_.fetch_add(1); }
std::uint32_t WasapiRenderer::preview_delay_ms() const noexcept { return preview_delay_ms_.load(); }
void WasapiRenderer::stop() noexcept {
    active_.store(false);
    if (data_event_) ohos_audio_stop(data_event_);
}
PlaybackStats WasapiRenderer::stats() const {
    PlaybackStats s;
    s.active = active_.load();
    if (data_event_) {
        std::uint64_t out4[4]{};
        ohos_audio_stats(data_event_, out4);
        s.active = out4[0] != 0;
        s.queued_frames = out4[1];
        s.rendered_frames = out4[2];
        s.dropped_frames = out4[3];
    }
    return s;
}
std::size_t WasapiRenderer::dequeue(std::uint8_t*, std::size_t) { return 0; }
std::size_t WasapiRenderer::queued_frames() const { std::lock_guard lock(queue_mutex_); return queued_frames_; }
void WasapiRenderer::close_events() noexcept {}
void WasapiRenderer::run(std::stop_token) noexcept {}
void WasapiRenderer::run_endpoint(std::stop_token) {}

} // namespace iPhoneMirror::audio
