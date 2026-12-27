// SPDX-License-Identifier: GPL-3.0-only
//
#include "Media/MediaFoundationDecoder.h"
#include "Media/BundledH264Decoder.h"
#include "OhosVideoDecoder.h"

namespace iPhoneMirror::media {

struct MediaFoundationVideoDecoder::Impl {
    std::unique_ptr<IVideoDecoder> dec;
    DecoderPreference pref{DecoderPreference::Auto};
    explicit Impl(DecoderPreference p) : pref(p) {
        dec = make_ohos_video_decoder(p);
    }
};

MediaFoundationVideoDecoder::MediaFoundationVideoDecoder(DecoderPreference preference, bool)
    : impl_(std::make_unique<Impl>(preference)) {}
MediaFoundationVideoDecoder::~MediaFoundationVideoDecoder() = default;
void MediaFoundationVideoDecoder::prepare_h264() {}
void MediaFoundationVideoDecoder::configure(const coremedia::FormatDescription& format,
    std::uint32_t fps_numerator, std::uint32_t fps_denominator) {
    impl_->dec->configure(format, fps_numerator, fps_denominator);
}
std::vector<DecodedFrame> MediaFoundationVideoDecoder::decode(
    std::span<const std::uint8_t> length_prefixed_sample,
    std::int64_t timestamp_100ns, std::int64_t duration_100ns) {
    return impl_->dec->decode(length_prefixed_sample, timestamp_100ns, duration_100ns);
}
std::vector<DecodedFrame> MediaFoundationVideoDecoder::drain() { return impl_->dec->drain(); }
void MediaFoundationVideoDecoder::flush() { impl_->dec->flush(); }
void MediaFoundationVideoDecoder::set_bundled_h264_frame_buffer_pool(std::shared_ptr<Nv12FrameBufferPool>) noexcept {}
void MediaFoundationVideoDecoder::set_bundled_h264_output_limited(bool) noexcept {}
void MediaFoundationVideoDecoder::set_bundled_h264_preference(DecoderPreference preference) noexcept { impl_->pref = preference; }
bool MediaFoundationVideoDecoder::can_adjust_bundled_h264_buffer() const noexcept { return false; }
bool MediaFoundationVideoDecoder::can_recreate_bundled_h264() const noexcept { return false; }
std::optional<std::vector<DecodedFrame>> MediaFoundationVideoDecoder::switch_bundled_h264_at_keyframe(
    std::span<const std::uint8_t>, std::int64_t, bool) {
    return std::nullopt;
}
DecoderPreference MediaFoundationVideoDecoder::preference() const noexcept { return impl_->pref; }
std::string_view MediaFoundationVideoDecoder::selected_decoder_name() const noexcept { return impl_->dec->selected_decoder_name(); }
DecoderAcceleration MediaFoundationVideoDecoder::decoder_acceleration() const noexcept { return impl_->dec->decoder_acceleration(); }
bool MediaFoundationVideoDecoder::selected_decoder_is_hardware() const noexcept { return impl_->dec->selected_decoder_is_hardware(); }
PixelFormat MediaFoundationVideoDecoder::output_pixel_format() const noexcept { return impl_->dec->output_pixel_format(); }

std::vector<std::uint8_t> Nv12FrameBufferPool::take(std::size_t bytes) {
    std::lock_guard lock(mutex_);
    if (!spare_.empty()) {
        auto out = std::move(spare_);
        spare_.clear();
        out.resize(bytes);
        return out;
    }
    return std::vector<std::uint8_t>(bytes);
}
void Nv12FrameBufferPool::recycle(std::vector<std::uint8_t> pixels) noexcept {
    std::lock_guard lock(mutex_);
    if (spare_.empty()) spare_ = std::move(pixels);
}

bool BundledH264Decoder::available() noexcept { return false; }

} // namespace iPhoneMirror::media
