// SPDX-License-Identifier: GPL-3.0-only
//
// Pure color/layout functions verbatim from upstream MediaFoundationDecoder.cpp
#include "Media/MediaFoundationDecoder.h"
#include "Media/H264.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <emmintrin.h>

namespace iPhoneMirror::media {
std::string_view decoder_preference_name(DecoderPreference value) noexcept {
    switch (value) {
    case DecoderPreference::Auto: return "auto";
    case DecoderPreference::HardwarePreferred: return "hardware_preferred";
    case DecoderPreference::SoftwareCompatible: return "software_compatible";
    }
    return "unknown";
}

std::string_view pixel_format_name(PixelFormat value) noexcept {
    return value == PixelFormat::P010 ? "p010" : "nv12";
}

std::string_view codec_name(coremedia::VideoCodec value) noexcept {
    switch (value) {
    case coremedia::VideoCodec::H264: return "h264";
    case coremedia::VideoCodec::Hevc: return "hevc";
    default: return "unknown";
    }
}

std::string_view color_primaries_name(coremedia::ColorPrimaries value) noexcept {
    switch (value) {
    case coremedia::ColorPrimaries::Bt709: return "bt709";
    case coremedia::ColorPrimaries::Bt2020: return "bt2020";
    case coremedia::ColorPrimaries::DisplayP3: return "display_p3";
    default: return "unspecified";
    }
}

std::string_view transfer_function_name(coremedia::TransferFunction value) noexcept {
    switch (value) {
    case coremedia::TransferFunction::Bt709: return "bt709";
    case coremedia::TransferFunction::Srgb: return "srgb";
    case coremedia::TransferFunction::Pq: return "pq";
    case coremedia::TransferFunction::Hlg: return "hlg";
    default: return "unspecified";
    }
}

std::string_view matrix_coefficients_name(coremedia::MatrixCoefficients value) noexcept {
    switch (value) {
    case coremedia::MatrixCoefficients::Bt601: return "bt601";
    case coremedia::MatrixCoefficients::Bt709: return "bt709";
    case coremedia::MatrixCoefficients::Bt2020: return "bt2020";
    default: return "unspecified";
    }
}

std::string_view color_range_name(coremedia::ColorRange value) noexcept {
    switch (value) {
    case coremedia::ColorRange::Limited: return "limited";
    case coremedia::ColorRange::Full: return "full";
    default: return "unspecified";
    }
}

namespace { inline double ohos_clamp_unit_fn(double v) noexcept { return std::clamp(v, 0.0, 1.0); } }
namespace detail {
template <std::size_t SampleBytes>
void transpose_video_tile(const std::uint8_t* source, std::ptrdiff_t source_stride,
    std::uint8_t* target, std::ptrdiff_t target_stride) noexcept {
    constexpr int side = 8;
    if constexpr (SampleBytes == 1) {
        // Keep luma in byte lanes. Each register holds two transposed rows.
        __m128i pairs[4];
        for (int i = 0; i < 4; ++i) {
            const auto* row = source + (2 * i) * source_stride;
            pairs[i] = _mm_unpacklo_epi8(
                _mm_loadl_epi64(reinterpret_cast<const __m128i*>(row)),
                _mm_loadl_epi64(reinterpret_cast<const __m128i*>(row + source_stride)));
        }
        const __m128i top[] = {_mm_unpacklo_epi16(pairs[0], pairs[1]), _mm_unpackhi_epi16(pairs[0], pairs[1])};
        const __m128i bottom[] = {_mm_unpacklo_epi16(pairs[2], pairs[3]), _mm_unpackhi_epi16(pairs[2], pairs[3])};
        for (int i = 0; i < 2; ++i) {
            const auto first = _mm_unpacklo_epi32(top[i], bottom[i]);
            const auto second = _mm_unpackhi_epi32(top[i], bottom[i]);
            auto* row = target + (4 * i) * target_stride;
            _mm_storel_epi64(reinterpret_cast<__m128i*>(row), first);
            _mm_storel_epi64(reinterpret_cast<__m128i*>(row + target_stride), _mm_srli_si128(first, 8));
            _mm_storel_epi64(reinterpret_cast<__m128i*>(row + 2 * target_stride), second);
            _mm_storel_epi64(reinterpret_cast<__m128i*>(row + 3 * target_stride), _mm_srli_si128(second, 8));
        }
    } else {
        __m128i rows[side];
        for (int row = 0; row < side; ++row)
            rows[row] = _mm_loadu_si128(reinterpret_cast<const __m128i*>(source + row * source_stride));

        __m128i pairs[side];
        __m128i groups[side];
        for (int row = 0; row < side; row += 2) {
            pairs[row] = _mm_unpacklo_epi16(rows[row], rows[row + 1]);
            pairs[row + 1] = _mm_unpackhi_epi16(rows[row], rows[row + 1]);
        }
        for (int row = 0; row < side; row += 4) {
            groups[row] = _mm_unpacklo_epi32(pairs[row], pairs[row + 2]);
            groups[row + 1] = _mm_unpackhi_epi32(pairs[row], pairs[row + 2]);
            groups[row + 2] = _mm_unpacklo_epi32(pairs[row + 1], pairs[row + 3]);
            groups[row + 3] = _mm_unpackhi_epi32(pairs[row + 1], pairs[row + 3]);
        }
        for (int column = 0; column < side / 2; ++column) {
            const auto first = _mm_unpacklo_epi64(groups[column], groups[column + 4]);
            const auto second = _mm_unpackhi_epi64(groups[column], groups[column + 4]);
            auto* first_row = reinterpret_cast<__m128i*>(target + 2 * column * target_stride);
            auto* second_row = reinterpret_cast<__m128i*>(target + (2 * column + 1) * target_stride);
            _mm_storeu_si128(first_row, first);
            _mm_storeu_si128(second_row, second);
        }
    }
}

namespace {
template <std::size_t SampleBytes>
void rotate_plane(const std::uint8_t* source, std::uint8_t* target,
    std::uint32_t columns, std::uint32_t rows, std::size_t source_stride,
    std::size_t target_stride, unsigned turns) {
    if (turns == 2) {
        for (std::uint32_t y = 0; y < rows; ++y) {
            const auto* source_row = source + (rows - 1 - y) * source_stride;
            auto* target_row = target + y * target_stride;
            for (std::uint32_t x = 0; x < columns; ++x)
                std::memcpy(target_row + x * SampleBytes,
                    source_row + (columns - 1 - x) * SampleBytes, SampleBytes);
        }
        return;
    }

    // Each 8x8 transpose reads and writes contiguous rows. Blocking the
    // transpose above that size keeps nearby source and target rows cached.
    constexpr std::uint32_t tile_size = 32;
    constexpr std::uint32_t vector_side = 8;
    const auto source_step = turns == 1 ? -static_cast<std::ptrdiff_t>(source_stride)
                                        : static_cast<std::ptrdiff_t>(source_stride);
    const auto target_step = turns == 1 ? static_cast<std::ptrdiff_t>(target_stride)
                                        : -static_cast<std::ptrdiff_t>(target_stride);
    for (std::uint32_t top = 0; top < columns; top += tile_size) {
        for (std::uint32_t left = 0; left < rows; left += tile_size) {
            const auto bottom = std::min(top + tile_size, columns);
            const auto right = std::min(left + tile_size, rows);
            auto vector_bottom = top;
            auto vector_right = left;
            if constexpr (SampleBytes <= 2) {
                vector_bottom = top + (bottom - top) / vector_side * vector_side;
                vector_right = left + (right - left) / vector_side * vector_side;
                for (auto y = top; y < vector_bottom; y += vector_side) {
                    const auto source_x = turns == 1 ? y : columns - y - vector_side;
                    const auto target_y = turns == 1 ? y : y + vector_side - 1;
                    for (auto x = left; x < vector_right; x += vector_side) {
                        const auto source_y = turns == 1 ? rows - 1 - x : x;
                        transpose_video_tile<SampleBytes>(
                            source + source_y * source_stride + source_x * SampleBytes, source_step,
                            target + target_y * target_stride + x * SampleBytes, target_step);
                    }
                }
            }
            const auto rotate_tail = [=](std::uint32_t start_y, std::uint32_t end_y, std::uint32_t start_x) {
                for (auto y = start_y; y < end_y; ++y) {
                    const auto source_x = turns == 1 ? y : columns - 1 - y;
                    const auto source_y = turns == 1 ? rows - 1 - start_x : start_x;
                    const auto* source_start = source + source_y * source_stride + source_x * SampleBytes;
                    auto* target_start = target + y * target_stride + start_x * SampleBytes;
                    for (std::uint32_t offset = 0; offset < right - start_x; ++offset)
                        std::memcpy(target_start + offset * SampleBytes,
                            source_start + offset * source_step, SampleBytes);
                }
            };
            if (vector_right != right) rotate_tail(top, vector_bottom, vector_right);
            rotate_tail(vector_bottom, bottom, left);
        }
    }
}
}


namespace {
double hlg_to_nits(double value, double peak_nits) noexcept {
    constexpr double a = 0.17883277;
    constexpr double b = 0.28466892;
    constexpr double c = 0.55991073;
    value = ohos_clamp_unit_fn(value);
    const auto scene = value <= 0.5 ? value * value / 3.0
        : (std::exp((value - c) / a) + b) / 12.0;
    return std::max(peak_nits, 100.0) * std::pow(std::max(scene, 0.0), 1.2);
}



double inverse_srgb(double value) noexcept {
    value = ohos_clamp_unit_fn(value);
    return value <= 0.04045 ? value / 12.92
        : std::pow((value + 0.055) / 1.055, 2.4);
}

SdrRgb convert_primaries_to_709(SdrRgb value,
    coremedia::ColorPrimaries primaries) noexcept {
    if (primaries == coremedia::ColorPrimaries::Bt2020) {
        return {
            1.6605 * value.red - 0.5876 * value.green - 0.0728 * value.blue,
           -0.1246 * value.red + 1.1329 * value.green - 0.0083 * value.blue,
           -0.0182 * value.red - 0.1006 * value.green + 1.1187 * value.blue,
        };
    }
    if (primaries == coremedia::ColorPrimaries::DisplayP3) {
        return {
            1.224745 * value.red - 0.224904 * value.green,
           -0.042058 * value.red + 1.042081 * value.green,
           -0.019642 * value.red - 0.078655 * value.green + 1.098537 * value.blue,
        };
    }
    return value;
}

double aces_tone_map(double nits) noexcept {
    const auto value = std::max(nits / 203.0, 0.0);
    return ohos_clamp_unit_fn((value * (2.51 * value + 0.03)) /
        (value * (2.43 * value + 0.59) + 0.14));
}

double pq_to_nits(double value) noexcept {
    constexpr double m1 = 2610.0 / 16384.0;
    constexpr double m2 = 2523.0 / 32.0;
    constexpr double c1 = 3424.0 / 4096.0;
    constexpr double c2 = 2413.0 / 128.0;
    constexpr double c3 = 2392.0 / 128.0;
    const auto p = std::pow(ohos_clamp_unit_fn(value), 1.0 / m2);
    return 10000.0 * std::pow(std::max((p - c1) /
        std::max(c2 - c3 * p, 1.0e-12), 0.0), 1.0 / m1);
}

double encode_srgb(double value) noexcept {
    value = std::max(0.0, value);
    return value <= 0.0031308 ? value * 12.92
        : 1.055 * std::pow(value, 1.0 / 2.4) - 0.055;
}

}
std::optional<std::uint32_t> checked_video_buffer_size(
    std::uint32_t width, std::uint32_t height, PixelFormat format) noexcept {
    if (width == 0 || height == 0 || width > MaxDecodedVideoDimension ||
        height > MaxDecodedVideoDimension) return std::nullopt;
    const auto component_bytes = format == PixelFormat::P010 ? 2ULL : 1ULL;
    const auto stride = ((static_cast<std::uint64_t>(width) + 1U) & ~1ULL) * component_bytes;
    const auto y_bytes = stride * height;
    const auto uv_bytes = stride * ((static_cast<std::uint64_t>(height) + 1U) / 2U);
    const auto total = y_bytes + uv_bytes;
    if (total > std::numeric_limits<std::uint32_t>::max()) return std::nullopt;
    return static_cast<std::uint32_t>(total);
}

std::optional<std::uint32_t> checked_nv12_buffer_size(
    std::uint32_t width, std::uint32_t height) noexcept {
    return checked_video_buffer_size(width, height, PixelFormat::Nv12);
}

bool is_random_access_sample(const coremedia::FormatDescription& format,
    std::span<const std::uint8_t> sample) noexcept {
    if (format.nalu_length_size < 1 || format.nalu_length_size > 4) return false;
    std::size_t offset{};
    while (offset < sample.size()) {
        if (sample.size() - offset < format.nalu_length_size) return false;
        std::uint32_t length{};
        for (std::uint8_t index{}; index < format.nalu_length_size; ++index)
            length = (length << 8U) | sample[offset + index];
        offset += format.nalu_length_size;
        if (length == 0 || length > sample.size() - offset) return false;
        if (format.video_codec() == coremedia::VideoCodec::H264) {
            if ((sample[offset] & 0x1fU) == 5U) return true;
        } else if (format.video_codec() == coremedia::VideoCodec::Hevc) {
            const auto type = static_cast<std::uint8_t>((sample[offset] >> 1U) & 0x3fU);
            if (type >= 16U && type <= 21U) return true;
        }
        offset += length;
    }
    return false;
}

YuvConversionParameters yuv_conversion_parameters(PixelFormat format,
    coremedia::ColorRange range, coremedia::MatrixCoefficients matrix) noexcept {
    YuvConversionParameters result;
    const bool full_range = range == coremedia::ColorRange::Full;
    if (format == PixelFormat::P010) {
        constexpr double Denominator = 65535.0;
        result.y_offset = full_range ? 0.0 : (64.0 * 64.0) / Denominator;
        result.y_scale = full_range
            ? Denominator / (1023.0 * 64.0)
            : Denominator / (876.0 * 64.0);
        result.chroma_offset = (512.0 * 64.0) / Denominator;
        result.chroma_scale = full_range
            ? Denominator / (1023.0 * 64.0)
            : Denominator / (896.0 * 64.0);
    } else {
        result.y_offset = full_range ? 0.0 : 16.0 / 255.0;
        result.y_scale = full_range ? 1.0 : 255.0 / 219.0;
        result.chroma_offset = 128.0 / 255.0;
        result.chroma_scale = full_range ? 1.0 : 255.0 / 224.0;
    }
    if (matrix == coremedia::MatrixCoefficients::Bt601) {
        result.red_cr = 1.4020;
        result.green_cb = -0.344136;
        result.green_cr = -0.714136;
        result.blue_cb = 1.7720;
    } else if (matrix == coremedia::MatrixCoefficients::Bt2020) {
        result.red_cr = 1.4746;
        result.green_cb = -0.164553;
        result.green_cr = -0.571353;
        result.blue_cb = 1.8814;
    }
    return result;
}

SdrRgb convert_yuv_to_sdr(double y, double cb, double cr,
    const coremedia::VideoColorDescription& color, PixelFormat format) noexcept {
    return convert_yuv_to_sdr(y, cb, cr, color,
        yuv_conversion_parameters(format, color.range, color.matrix));
}
SdrRgb convert_yuv_to_sdr(double y, double cb, double cr,
    const coremedia::VideoColorDescription& color,
    const YuvConversionParameters& parameters) noexcept {
    y = std::max(0.0, y - parameters.y_offset) * parameters.y_scale;
    cb = (cb - parameters.chroma_offset) * parameters.chroma_scale;
    cr = (cr - parameters.chroma_offset) * parameters.chroma_scale;
    SdrRgb encoded{
        y + parameters.red_cr * cr,
        y + parameters.green_cb * cb + parameters.green_cr * cr,
        y + parameters.blue_cb * cb,
    };
    encoded.red = ohos_clamp_unit_fn(encoded.red);
    encoded.green = ohos_clamp_unit_fn(encoded.green);
    encoded.blue = ohos_clamp_unit_fn(encoded.blue);
    if (color.is_hdr()) {
        auto peak_nits = color.hdr.max_mastering_luminance != 0
            ? static_cast<double>(color.hdr.max_mastering_luminance)
            : color.hdr.max_content_light_level != 0
            ? static_cast<double>(color.hdr.max_content_light_level) : 1000.0;
        SdrRgb nits;
        if (color.transfer == coremedia::TransferFunction::Pq) {
            nits = {pq_to_nits(encoded.red), pq_to_nits(encoded.green),
                pq_to_nits(encoded.blue)};
        } else {
            nits = {hlg_to_nits(encoded.red, peak_nits),
                hlg_to_nits(encoded.green, peak_nits),
                hlg_to_nits(encoded.blue, peak_nits)};
        }
        nits = convert_primaries_to_709(nits, color.primaries);
        return {
            ohos_clamp_unit_fn(encode_srgb(aces_tone_map(nits.red))),
            ohos_clamp_unit_fn(encode_srgb(aces_tone_map(nits.green))),
            ohos_clamp_unit_fn(encode_srgb(aces_tone_map(nits.blue))),
        };
    }
    if (color.primaries != coremedia::ColorPrimaries::Bt709 &&
        color.primaries != coremedia::ColorPrimaries::Unspecified) {
        auto linear = convert_primaries_to_709({inverse_srgb(encoded.red),
            inverse_srgb(encoded.green), inverse_srgb(encoded.blue)}, color.primaries);
        return {ohos_clamp_unit_fn(encode_srgb(linear.red)),
            ohos_clamp_unit_fn(encode_srgb(linear.green)),
            ohos_clamp_unit_fn(encode_srgb(linear.blue))};
    }
    return encoded;
}

bool copy_nv12_frame_letterboxed(const DecodedFrame& frame,
    std::span<std::uint8_t> output, std::uint32_t output_width,
    std::uint32_t output_height, bool canonicalize_sdr) noexcept {
    if (frame.nv12.empty() && frame.gpu_frame) {
        auto materialized = frame;
        if (!materialize_gpu_frame(materialized)) return false;
        return copy_nv12_frame_letterboxed(materialized, output,
            output_width, output_height, canonicalize_sdr);
    }
    if (frame.width == 0 || frame.height == 0 || output_width == 0 ||
        output_height == 0 || (output_width & 1U) != 0 ||
        (output_height & 1U) != 0) {
        return false;
    }
    const auto required = checked_nv12_buffer_size(output_width, output_height);
    if (!required || output.size() < *required) return false;

    // std::abs on INT32_MIN is undefined behavior; widen to 64-bit first.
    const auto stride_ll = static_cast<std::int64_t>(frame.stride);
    const auto source_stride = static_cast<std::size_t>(stride_ll < 0 ? -stride_ll : stride_ll);
    const auto component_bytes = frame.pixel_format == PixelFormat::P010 ? 2U : 1U;
    const auto source_y_row_bytes = static_cast<std::size_t>(frame.width) *
        component_bytes;
    const auto source_uv_pairs = static_cast<std::size_t>(
        (frame.width + 1U) / 2U);
    const auto source_uv_row_bytes = source_uv_pairs * 2U * component_bytes;
    if (source_stride < std::max(source_y_row_bytes, source_uv_row_bytes))
        return false;

    const auto allocated_height_candidate = source_stride == 0 ? 0U :
        (frame.nv12.size() * 2U) / (source_stride * 3U);
    auto allocated_height = static_cast<std::size_t>(frame.height);
    if (allocated_height_candidate >= frame.height) {
        const auto candidate_required = source_stride * allocated_height_candidate +
            source_stride * ((allocated_height_candidate + 1U) / 2U);
        if (candidate_required <= frame.nv12.size())
            allocated_height = allocated_height_candidate;
    }
    const auto source_y_bytes = source_stride * allocated_height;
    const auto source_required = source_y_bytes + source_stride *
        ((allocated_height + 1U) / 2U);
    if (frame.nv12.size() < source_required) return false;

    const auto output_y_bytes = static_cast<std::size_t>(output_width) *
        output_height;
    const auto scale = std::min(1.0, std::min(
        static_cast<double>(output_width) / frame.width,
        static_cast<double>(output_height) / frame.height));
    const auto even_dimension = [](std::uint32_t value,
        std::uint32_t limit) noexcept {
        value = std::min(value, limit);
        if (value < 2U) return std::uint32_t{2};
        return value & ~1U;
    };
    const auto content_width = even_dimension(
        std::max<std::uint32_t>(1U, static_cast<std::uint32_t>(
            std::lround(frame.width * scale))), output_width);
    const auto content_height = even_dimension(
        std::max<std::uint32_t>(1U, static_cast<std::uint32_t>(
            std::lround(frame.height * scale))), output_height);
    // Every path below writes both planes throughout the content rectangle.
    // Initialize the background only if letterboxing exposes it.
    if (content_width != output_width || content_height != output_height) {
        const auto black_y = canonicalize_sdr ||
            frame.color.range == coremedia::ColorRange::Full
            ? std::uint8_t{0} : std::uint8_t{16};
        std::fill_n(output.data(), output_y_bytes, black_y);
        std::fill(output.begin() + static_cast<std::ptrdiff_t>(output_y_bytes),
            output.begin() + static_cast<std::ptrdiff_t>(*required), std::uint8_t{128});
    }
    const auto left = ((output_width - content_width) / 2U) & ~1U;
    const auto top = ((output_height - content_height) / 2U) & ~1U;
    const auto* source_y = frame.nv12.data();
    const auto* source_uv = source_y + source_y_bytes;
    auto* destination_y = output.data();
    auto* destination_uv = output.data() + output_y_bytes;

    const bool canonical_color = frame.pixel_format == PixelFormat::Nv12 &&
        !frame.color.is_hdr() && frame.color.range == coremedia::ColorRange::Full &&
        (frame.color.transfer == coremedia::TransferFunction::Bt709 ||
            frame.color.transfer == coremedia::TransferFunction::Unspecified) &&
        (frame.color.matrix == coremedia::MatrixCoefficients::Bt709 ||
            frame.color.matrix == coremedia::MatrixCoefficients::Unspecified) &&
        (frame.color.primaries == coremedia::ColorPrimaries::Bt709 ||
            frame.color.primaries == coremedia::ColorPrimaries::Unspecified);
    if (frame.pixel_format == PixelFormat::Nv12 &&
        (!canonicalize_sdr || canonical_color) &&
        content_width == frame.width && content_height == frame.height) {
        if (content_width == output_width && content_height == output_height &&
            source_stride == output_width && allocated_height == output_height) {
            std::memcpy(destination_y, source_y, *required);
            return true;
        }
        for (std::uint32_t y = 0; y < content_height; ++y) {
            std::memcpy(destination_y + static_cast<std::size_t>(top + y) *
                output_width + left, source_y + static_cast<std::size_t>(y) *
                source_stride, content_width);
        }
        for (std::uint32_t y = 0; y < content_height / 2U; ++y) {
            std::memcpy(destination_uv + static_cast<std::size_t>(top / 2U + y) *
                output_width + left, source_uv + static_cast<std::size_t>(y) *
                source_stride, content_width);
        }
        return true;
    }

    static thread_local std::uint32_t cached_source_width{};
    static thread_local std::uint32_t cached_source_height{};
    static thread_local std::uint32_t cached_content_width{};
    static thread_local std::uint32_t cached_content_height{};
    static thread_local std::vector<std::uint32_t> x_map;
    static thread_local std::vector<std::uint32_t> y_map;
    static thread_local std::vector<std::uint32_t> uv_x_map;
    static thread_local std::vector<std::uint32_t> uv_y_map;
    if (cached_source_width != frame.width ||
        cached_source_height != frame.height ||
        cached_content_width != content_width ||
        cached_content_height != content_height) {
        x_map.resize(content_width);
        y_map.resize(content_height);
        uv_x_map.resize(content_width / 2U);
        uv_y_map.resize(content_height / 2U);
        for (std::uint32_t x = 0; x < content_width; ++x) {
            x_map[x] = std::min<std::uint32_t>(frame.width - 1U,
                static_cast<std::uint32_t>(static_cast<std::uint64_t>(x) *
                    frame.width / content_width));
        }
        for (std::uint32_t y = 0; y < content_height; ++y) {
            y_map[y] = std::min<std::uint32_t>(frame.height - 1U,
                static_cast<std::uint32_t>(static_cast<std::uint64_t>(y) *
                    frame.height / content_height));
        }
        const auto source_uv_height = (frame.height + 1U) / 2U;
        for (std::uint32_t x = 0; x < content_width / 2U; ++x) {
            uv_x_map[x] = std::min<std::uint32_t>(
                static_cast<std::uint32_t>(source_uv_pairs - 1U),
                static_cast<std::uint32_t>(static_cast<std::uint64_t>(x) *
                    source_uv_pairs / (content_width / 2U)));
        }
        for (std::uint32_t y = 0; y < content_height / 2U; ++y) {
            uv_y_map[y] = std::min<std::uint32_t>(source_uv_height - 1U,
                static_cast<std::uint32_t>(static_cast<std::uint64_t>(y) *
                    source_uv_height / (content_height / 2U)));
        }
        cached_source_width = frame.width;
        cached_source_height = frame.height;
        cached_content_width = content_width;
        cached_content_height = content_height;
    }

    const auto sample_8bit = [&](const std::uint8_t* row,
        std::size_t component) noexcept {
        return frame.pixel_format == PixelFormat::P010
            ? row[component * 2U + 1U] : row[component];
    };
    if (canonicalize_sdr && !canonical_color) {
        const auto conversion = yuv_conversion_parameters(
            frame.pixel_format, frame.color.range, frame.color.matrix);
        const auto sample_normalized = [&](const std::uint8_t* row,
            std::size_t component) noexcept {
            if (frame.pixel_format == PixelFormat::P010) {
                const auto offset = component * 2U;
                const auto value = static_cast<std::uint16_t>(row[offset]) |
                    (static_cast<std::uint16_t>(row[offset + 1U]) << 8U);
                return static_cast<double>(value) / 65535.0;
            }
            return static_cast<double>(row[component]) / 255.0;
        };
        const auto sample_rgb = [&](std::uint32_t x,
            std::uint32_t y) noexcept {
            const auto source_x = x_map[x];
            const auto source_y_index = y_map[y];
            const auto* y_row = source_y +
                static_cast<std::size_t>(source_y_index) * source_stride;
            const auto* uv_row = source_uv +
                static_cast<std::size_t>(source_y_index / 2U) * source_stride;
            const auto chroma_component = static_cast<std::size_t>(source_x / 2U) * 2U;
            return convert_yuv_to_sdr(
                sample_normalized(y_row, source_x),
                sample_normalized(uv_row, chroma_component),
                sample_normalized(uv_row, chroma_component + 1U),
                frame.color, conversion);
        };
        const auto encode_luma = [](double value) noexcept {
            return static_cast<std::uint8_t>(std::clamp(
                static_cast<int>(std::lround(value * 255.0)), 0, 255));
        };
        const auto encode_chroma = [](double value) noexcept {
            return static_cast<std::uint8_t>(std::clamp(
                static_cast<int>(std::lround(value * 255.0 + 128.0)), 0, 255));
        };
        for (std::uint32_t y = 0; y < content_height; ++y) {
            auto* destination_row = destination_y +
                static_cast<std::size_t>(top + y) * output_width + left;
            for (std::uint32_t x = 0; x < content_width; ++x) {
                const auto rgb = sample_rgb(x, y);
                destination_row[x] = encode_luma(
                    0.2126 * rgb.red + 0.7152 * rgb.green + 0.0722 * rgb.blue);
            }
        }
        for (std::uint32_t y = 0; y < content_height; y += 2U) {
            auto* destination_row = destination_uv +
                static_cast<std::size_t>((top + y) / 2U) * output_width + left;
            for (std::uint32_t x = 0; x < content_width; x += 2U) {
                const auto a = sample_rgb(x, y);
                const auto b = sample_rgb(x + 1U, y);
                const auto c = sample_rgb(x, y + 1U);
                const auto d = sample_rgb(x + 1U, y + 1U);
                const auto red = (a.red + b.red + c.red + d.red) * 0.25;
                const auto green = (a.green + b.green + c.green + d.green) * 0.25;
                const auto blue = (a.blue + b.blue + c.blue + d.blue) * 0.25;
                destination_row[x] = encode_chroma(
                    -0.114572 * red - 0.385428 * green + 0.5 * blue);
                destination_row[x + 1U] = encode_chroma(
                    0.5 * red - 0.454153 * green - 0.045847 * blue);
            }
        }
        return true;
    }
    for (std::uint32_t y = 0; y < content_height; ++y) {
        const auto* source_row = source_y + static_cast<std::size_t>(y_map[y]) *
            source_stride;
        auto* destination_row = destination_y +
            static_cast<std::size_t>(top + y) * output_width + left;
        for (std::uint32_t x = 0; x < content_width; ++x)
            destination_row[x] = sample_8bit(source_row, x_map[x]);
    }
    for (std::uint32_t y = 0; y < content_height / 2U; ++y) {
        const auto* source_row = source_uv +
            static_cast<std::size_t>(uv_y_map[y]) * source_stride;
        auto* destination_row = destination_uv +
            static_cast<std::size_t>(top / 2U + y) * output_width + left;
        for (std::uint32_t x = 0; x < content_width / 2U; ++x) {
            const auto source_component = static_cast<std::size_t>(uv_x_map[x]) * 2U;
            destination_row[x * 2U] = sample_8bit(source_row, source_component);
            destination_row[x * 2U + 1U] = sample_8bit(source_row,
                source_component + 1U);
        }
    }
    return true;
}

bool copy_nv12_frame_letterboxed_sdr(const DecodedFrame& frame,
    std::span<std::uint8_t> output, std::uint32_t output_width,
    std::uint32_t output_height) noexcept {
    return copy_nv12_frame_letterboxed(frame, output, output_width,
        output_height, true);
}

bool rotate_decoded_frame(DecodedFrame& frame, unsigned clockwise_turns,
    std::vector<std::uint8_t>* scratch) {
    const auto turns = clockwise_turns % 4U;
    if (!turns) return true;
    if (frame.nv12.empty() && frame.gpu_frame && !materialize_gpu_frame(frame)) return false;
    if (!frame.width || !frame.height || frame.stride <= 0)
        return false;
    const std::size_t component = frame.pixel_format == PixelFormat::P010 ? 2 : 1;
    const auto stride = static_cast<std::size_t>(frame.stride);
    const auto y_bytes = stride * frame.height;
    if (stride < ((static_cast<std::size_t>(frame.width) + 1U) & ~1ULL) * component ||
        frame.nv12.size() < y_bytes + stride * ((static_cast<std::size_t>(frame.height) + 1U) / 2U))
        return false;
    const auto width = (turns & 1U) ? frame.height : frame.width;
    const auto height = (turns & 1U) ? frame.width : frame.height;
    const auto bytes = checked_video_buffer_size(width, height, frame.pixel_format);
    if (!bytes) return false;
    const auto output_stride = ((static_cast<std::size_t>(width) + 1U) & ~1ULL) * component;
    // The previous frame's source storage can become this frame's destination.
    // No published frame shares its pixel buffer with the worker.
    std::vector<std::uint8_t> local_pixels;
    auto& pixels = scratch && scratch != &frame.nv12 ? *scratch : local_pixels;
    pixels.resize(*bytes);
    const auto rotate = [&]<std::size_t ComponentBytes>() {
        rotate_plane<ComponentBytes>(frame.nv12.data(), pixels.data(), frame.width,
            frame.height, stride, output_stride, turns);
        rotate_plane<ComponentBytes * 2>(frame.nv12.data() + y_bytes,
            pixels.data() + output_stride * height, (frame.width + 1U) / 2U,
            (frame.height + 1U) / 2U, stride, output_stride, turns);
    };
    if (component == 1) rotate.operator()<1>();
    else rotate.operator()<2>();
    if ((width & 1U) && scratch) {
        for (std::size_t y = 0; y < height; ++y)
            std::memset(pixels.data() + (y + 1) * output_stride - component, 0, component);
    }
    frame.width = width;
    frame.height = height;
    frame.stride = static_cast<std::int32_t>(output_stride);
    frame.nv12.swap(pixels);
    frame.gpu_frame.reset();
    return true;
}
} // namespace detail

}


