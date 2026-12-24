// SPDX-License-Identifier: GPL-3.0-only
//
// 鸿蒙 IVideoDecoder 接缝实现（AVCodec 的 OH_VideoDecoder）。
//
// 与上游两处关键语义对齐：
//  1) 输入是 length-prefixed（AVCC）样本，OH_VideoDecoder 要的是 Annex-B，
//     因此这里按 format.nalu_length_size 逐 NALU 换起始码；
//  2) 接缝是同步的，OH_VideoDecoder 是回调式的，用输入/输出队列把两边桥起来。
//
// 输出只接受 NV12。AVCodec 给出的像素格式不是 NV12 时**明确失败**，不把别的
// 格式冒充"半平面 Y + 交错 UV"——上游 DecodedFrame 的约定就是 NV12/P010。

#include "OhosVideoDecoder.h"

#include "Logging.h"
#include "Media/VideoFormats.h"
#include "OhosCaptureBridge.h"

#include <algorithm>
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <format>
#include <mutex>
#include <stdexcept>
#include <string>
#include <vector>

#if defined(__has_include)
#  if __has_include(<multimedia/player_framework/native_avcodec_videodecoder.h>)
#    include <multimedia/player_framework/native_avcodec_videodecoder.h>
#    include <multimedia/player_framework/native_avcodec_base.h>
#    include <multimedia/player_framework/native_avcapability.h>
#    include <multimedia/player_framework/native_avbuffer.h>
#    include <multimedia/player_framework/native_avformat.h>
#    define IM_HAVE_OHOS_AVCODEC 1
#  endif
#  if __has_include(<native_window/external_window.h>)
#    include <native_window/external_window.h>
#    include <native_buffer/native_buffer.h>
#    define IM_HAVE_OHOS_NATIVE_WINDOW 1
#  endif
#endif

#ifndef IM_HAVE_OHOS_AVCODEC
#  define IM_HAVE_OHOS_AVCODEC 0
#endif

#ifndef IM_HAVE_OHOS_NATIVE_WINDOW
#  define IM_HAVE_OHOS_NATIVE_WINDOW 0
#endif

// 鸿蒙 OH_VideoDecoder::OnError 累计触发次数（at file scope, NOT inside the
// OhosVideoDecoder class definition below — static methods defined inside the
// class body can't see names declared later in the same TU, and putting this
// above the class avoids that footgun）。
namespace {
// SDK 兼容（2026-11-12）：OH_NativeBuffer_Config 在部分 SDK 版本才有 size
// 成员（物理容量，含对齐 padding）。本 SDK 只有 width/height/format/usage/
// stride，直接写 config.size 会编译失败。用 SFINAE 在编译期探测：有则取，
// 无则返回 0 —— 调用方把 0 当作「API 不支持」，走原本就写好的
// 「记录诊断并放行」分支，不删 6.3-3A 的校验逻辑。
template <typename Config>
auto native_buffer_capacity(const Config& config, int)
    -> decltype(static_cast<std::uint64_t>(config.size)) {
    return static_cast<std::uint64_t>(config.size);
}
template <typename Config>
std::uint64_t native_buffer_capacity(const Config&, long) {
    return 0;
}

// 解码链诊断（导出给 UI 看）：下一步能精确定位断点。
//   pushed_inputs           — 已成功调用 OH_VideoDecoder_PushInputBuffer 的次数
//   output_callbacks        — OnNewOutputBuffer 被调用的次数
//   output_with_pixels      — 其中解码成功、像素非空的次数
//   output_no_pixels        — 其中 pixels 为空的次数（要么 EOS、要么 attr.size 太小、
//                              要么宽高未确定）
//   output_too_small        — pixels 空的子集：attr.size < checked_nv12_buffer_size(w,h)
//   last_output_attr_size     — 最近一次 OnNewOutputBuffer 的 attr.size（字节）
//   last_output_width/height— 最近一次 OnNewOutputBuffer 用的 width/height
//   last_config_width/height— 最近一次 Configure 用的 width/height（create_locked 写入）
//   last_onstream_width/height—最近一次 OnStreamChanged 上报的 width/height（0 = 没回调过）
struct DecoderDiag {
    std::atomic<std::uint64_t> pushed_inputs{0};
    std::atomic<std::uint64_t> output_callbacks{0};
    std::atomic<std::uint64_t> output_with_pixels{0};
    std::atomic<std::uint64_t> output_no_pixels{0};
    std::atomic<std::uint64_t> output_too_small{0};
    std::atomic<std::uint64_t> input_too_large{0};   // 输入缓冲容量不够而整帧丢弃
    std::atomic<std::uint32_t> sps_parse_failures{0}; // SPS 解析失败次数（回退提示值）
    std::atomic<std::int32_t> last_output_attr_size{0};
    std::atomic<std::uint32_t> last_output_width{0};
    std::atomic<std::uint32_t> last_output_height{0};
    std::atomic<std::uint32_t> last_config_width{0};
    std::atomic<std::uint32_t> last_config_height{0};
    std::atomic<std::uint32_t> last_sps_enc_width{0};   // SPS 解析：编码宽（crop 前）
    std::atomic<std::uint32_t> last_sps_enc_height{0};
    std::atomic<std::uint32_t> last_sps_disp_width{0};  // SPS 解析：显示宽（crop 后）
    std::atomic<std::uint32_t> last_sps_disp_height{0};
    std::atomic<std::uint32_t> last_onstream_width{0};
    std::atomic<std::uint32_t> last_onstream_height{0};
    std::atomic<std::uint32_t> first_input_b0_3{0};   // 首个推入帧的前 4 字节（大端打包）
    std::atomic<std::uint32_t> first_input_b4_7{0};   // 首个推入帧的第 5-8 字节
    std::atomic<bool> first_input_recorded{false};
    std::atomic<std::uint32_t> strategy{0};           // 当前解码策略（0..3，见 DecoderStrategy）
    std::atomic<std::uint32_t> strategy_switches{0};  // 自动切换次数
    // ── 喂帧方式诊断（2026-09-19 四档全挂后新增）───────────────────────────
    // 上面所有字段都指向"解码器不吐输出"。四档（硬/软 × 编码/显示尺寸）全试完
    // 仍 callback=0，说明根因不在宽高口径，而在四档**共用**的喂帧方式本身。
    // 这三个计数把喂帧方式的三个可疑点分别量化：
    std::atomic<std::uint64_t> idr_frames{0};         // 扫描识别为 IDR（nal_type=5）的输入帧数
    std::atomic<std::uint64_t> sync_flagged{0};       // 实际标了 SYNC_FRAME 的帧数
    std::atomic<std::uint64_t> inband_param_sets{0};  // 在帧前拼接 SPS/PPS 的次数
    std::atomic<std::uint64_t> push_failures{0};      // PushInputBuffer 返回非 AV_ERR_OK 的次数
    std::atomic<std::int32_t> last_push_error{0};     // 最近一次 push 失败的错误码（AV_AVErrCode）
    std::atomic<std::uint64_t> setattr_failures{0};   // OH_AVBuffer_SetBufferAttr 失败次数
    std::atomic<std::int32_t> last_input_size{0};     // 最近一次实际交给解码器的字节数（含 in-band）
    std::atomic<std::int32_t> input_capacity{0};      // 解码器分配的输入缓冲容量（首次观测值）
    // ── 参数集本体诊断（2026-10-02 加）────────────────────────────────────
    // 之前只看得到"推给解码器的第一帧前 8 字节"，而那 8 字节是「参数集 + 首帧」
    // 拼好的结果，看不出**参数集本身**长什么样。而这次黑屏的根离线里最要紧的
    // 一格恰恰是它：00 00 00 01 67… = SPS 开头（正常），00 00 00 01 28… = PPS
    // 开头（SPS 缺席，解码器永远解不出画面）。所以单独把 Configure 用的那段
    // Codec Config 的头记下来，和 first_input_* 分开看。
    std::atomic<std::uint32_t> config_head_b0_3{0};   // 参数集前 4 字节（大端打包）
    std::atomic<std::uint32_t> config_head_b4_7{0};   // 参数集第 5-8 字节
    std::atomic<std::uint64_t> configures{0};         // configure_annex_b 被调用的次数
    // ── 延迟/帧率专项（2026-10-02 加）────────────────────────────────────
    // pending_overflow > 0 = 解码器内部待推队列溢出过 = 解码跟不上实时，
    // 这是延迟与帧率真正的读数（收包侧的 videoQueueDropped 只管 g_video_queue，
    // 管不到解码器内部那个 deque）。fill_peak 记录本会话观测到的最大堆积深度，
    // 用来区分"偶尔溢出"与"一直满"。
    std::atomic<std::uint64_t> pending_overflow{0};   // 待推队列溢出次数
    std::atomic<std::uint32_t> fill_peak{0};          // 待推队列历史最大深度
    std::atomic<std::uint64_t> needs_idr{0};          // 解码器请求"等 IDR"（溢出后置位）
    // 软件解码器实测解码耗时 EMA（微秒）。0 = 还没量到。用来直接回答
    // "软解扛不扛得住这个分辨率"——不必再靠 fps 反推。
    std::atomic<std::uint64_t> sw_decode_us{0};
    // ── 绿屏诊断（1.0.57）────────────────────────────────────────────────
    // chroma_empty_frames > 0 = 解码器吐出来的帧里 UV 平面是全零的（拷错了位置
    // 或者压根没写 chroma），渲染出来是满屏纯绿。这些帧被**丢弃**而不是上屏，
    // 所以"画面全黑 + 这个数在涨"要把两者连起来读。
    std::atomic<std::uint64_t> chroma_empty_frames{0};
    // 因连续废帧而自动关掉低延迟模式的次数。>0 = 低延迟在本机上会改缓冲布局，
    // 那条路走不通，已按同档重建解码器。
    std::atomic<std::uint32_t> low_latency_disabled{0};
    std::atomic<std::uint32_t> current_codec{0};
    std::atomic<std::uint32_t> codec_switches{0};
    std::atomic<std::uint64_t> nal_vps{0};
    std::atomic<std::uint64_t> nal_hevc_sps{0};
    std::atomic<std::uint64_t> nal_hevc_pps{0};
    std::atomic<std::uint32_t> last_reconfig_reason{0};
    std::atomic<std::int64_t> last_idr_ms{0};
    std::atomic<std::int64_t> idr_interval_ms{0};
};
// 解码器组件名（CreateByName 用的名字）。原子存不了字符串，用互斥锁保护的
// 全局串——只在 create 时写、snapshot 时读，竞争概率可忽略。
std::mutex g_decoder_name_mutex;
std::string g_decoder_name;
DecoderDiag &Diag() {
    static DecoderDiag d;
    return d;
}
std::atomic<std::uint64_t> g_video_decoder_error_total{0};
}

namespace iPhoneMirror::media {
namespace {

// AVCC → Annex-B。上游样本是「每个 NALU 前置 nalu_length_size 字节长度」。
std::span<const std::uint8_t> to_annex_b(std::span<const std::uint8_t> sample,
    std::uint8_t length_size) {
    thread_local std::vector<std::uint8_t> output;
    output.clear();
    output.reserve(sample.size() + 16);
    std::size_t offset = 0;
    const std::size_t width = length_size == 0 ? 4 : length_size;
    while (offset + width <= sample.size()) {
        std::uint32_t length = 0;
        for (std::size_t index = 0; index < width; ++index) {
            length = (length << 8) | sample[offset + index];
        }
        offset += width;
        if (length == 0) continue;
        if (offset + length > sample.size()) break;
        output.push_back(0x00);
        output.push_back(0x00);
        output.push_back(0x00);
        output.push_back(0x01);
        output.insert(output.end(), sample.begin() + static_cast<std::ptrdiff_t>(offset),
            sample.begin() + static_cast<std::ptrdiff_t>(offset + length));
        offset += length;
    }
    return std::span<const std::uint8_t>(output);
}

// H.264 SPS 解析（最小版）：从 Annex-B 字节里找 NAL type=7（SPS），按
// 7.3.2.1.1 / Annex E 走 exp-Golomb 解码，取真实 width/height。
// 失败返回 {0, 0}，调用方应回退到提示值。
//
// 实现要点：
//   * 只支持 profile_idc ∈ {66(Baseline), 77(Main), 100(High)} 及其子集；
//     这之外（含 110/122/244/44/83/86/118/128/138/139/134/135）走 chroma_format_idc
//     分支，**只**把 BitDepthLuma/Chroma + scaling_matrix 部分按"全跳过"处理。
//   * Annex-B 字节流可能含 00 00 00 01 或 00 00 01 起始码；本解析器兼容 3/4 字节。
//   * 不解 scaling_list（iPhone 投屏的 SPS 里通常没有），遇 scaling_matrix_present
//     就返错回退。
struct SpsSize {
    std::uint32_t width{0};          // 编码宽（16 对齐，crop 前）
    std::uint32_t height{0};         // 编码高（crop 前）
    std::uint32_t display_width{0};  // crop 后显示宽 —— Configure 应该用的值
    std::uint32_t display_height{0}; // crop 后显示高
    bool ok{false};
};

// 剥 emulation prevention bytes：RBSP 编码会在字节流里把 00 00 00/01/02/03
// 转义成 00 00 03 xx，解码前必须把"00 00 03"还原成"00 00"。
// iPhone 投屏的 SPS 里这个序列非常常见（1080p/竖屏分辨率的 crop 字段附近
// 几乎必出现）；不剥的话 exp-Golomb 位流从这里开始全部错位，解析出的宽高
// 是垃圾值——Configure 拿垃圾值配置硬件解码器，结果是"推帧无输出无错误"。
std::vector<std::uint8_t> unescape_rbsp(std::span<const std::uint8_t> ebsp) {
    std::vector<std::uint8_t> out;
    out.reserve(ebsp.size());
    for (std::size_t i = 0; i < ebsp.size(); ++i) {
        if (i + 2 < ebsp.size() && ebsp[i] == 0x00 && ebsp[i + 1] == 0x00 &&
            ebsp[i + 2] == 0x03) {
            out.push_back(0x00);
            out.push_back(0x00);
            i += 2; // 跳过转义字节 03，后续循环再消费真正的数据字节
        } else {
            out.push_back(ebsp[i]);
        }
    }
    return out;
}

class BitReader {
public:
    explicit BitReader(const std::uint8_t *data, std::size_t size)
        : data_(data), size_(size) {}
    // u(n): 读 n 位
    std::uint32_t read_bits(int n) {
        std::uint32_t v = 0;
        for (int i = 0; i < n; ++i) {
            if (pos_ >= size_ * 8) return v;
            const std::uint32_t byte = data_[pos_ / 8];
            const std::uint32_t bit = (byte >> (7 - (pos_ % 8))) & 1;
            v = (v << 1) | bit;
            ++pos_;
        }
        return v;
    }
    // ue(v): unsigned exp-Golomb。
    // 编码规则：M = ceil(log2(codeNum+1))，M-1 个 0 + 1 (end marker) + M-1 bits info
    // 解码时先数前导 0 数 N，遇到 1 后 N 位再读 0 bits 作为 info。
    // value = 2^N - 1 + info。
    std::uint32_t read_ue() {
        int zeros = 0;
        while (pos_ < size_ * 8) {
            const std::uint32_t byte = data_[pos_ / 8];
            if (((byte >> (7 - (pos_ % 8))) & 1) != 0) break;
            ++zeros;
            ++pos_;
        }
        // 跳过 end marker（"1"）。这里必 +1：end marker 永远存在，包括 zeros=0 时
        // 也要消费 1 bit，否则连续 ue=0 会全部读到同一个 bit 上。
        if (pos_ < size_ * 8) ++pos_;
        // ★ 守卫必须是 >= 32：`1u << 32` 是未定义行为（移位量等于位宽），
        //   zeros == 32 时下面那行正好踩中。坏码字该返回 0，不该 UB。
        if (zeros >= 32) return 0;
        const std::uint32_t suffix = read_bits(zeros);
        return (1u << zeros) - 1u + suffix;
    }
    // se(v): signed exp-Golomb。码字结构与 ue 相同，值 = 映射表
    // k → k 为奇数取 (k+1)/2 取负、k 为偶数取 k/2。POC 偏移等有符号字段必用；
    // 用 read_ue 读 se 会把 -1/0/1 全读成 0/1/2（位流位置不偏，但值是错的）。
    std::int32_t read_se() {
        const std::uint32_t k = read_ue();
        return (k & 1u) != 0 ? static_cast<std::int32_t>((k + 1) >> 1)
                             : -static_cast<std::int32_t>(k >> 1);
    }
    std::size_t pos() const { return pos_; }
private:
    const std::uint8_t *data_;
    const std::size_t size_;
    std::size_t pos_{0};
};

SpsSize ParseH264Sps(std::span<const std::uint8_t> annex_b) {
    SpsSize out{};
    // 找 NAL type=7（SPS）的起始位置：跳过起始码后第一字节 & 0x1F == 7
    std::size_t i = 0;
    while (i + 3 < annex_b.size()) {
        // 找 00 00 01 起始码（也兼容 00 00 00 01）
        if (annex_b[i] == 0 && annex_b[i + 1] == 0) {
            std::size_t sc_len = 0;
            if (annex_b[i + 2] == 1) sc_len = 3;
            else if (i + 3 < annex_b.size() && annex_b[i + 2] == 0 && annex_b[i + 3] == 1) sc_len = 4;
            else { ++i; continue; }
            const std::size_t nalu_start = i + sc_len;
            if (nalu_start >= annex_b.size()) break;
            const std::uint8_t nal_type = annex_b[nalu_start] & 0x1F;
            if (nal_type != 7) {
                i = nalu_start; // 跳到这个 NALU 之后继续找下一个
                continue;
            }
            // 关键：先剥 emulation prevention 再交给位读取器（见 unescape_rbsp）。
            const std::vector<std::uint8_t> rbsp =
                unescape_rbsp(annex_b.subspan(nalu_start + 1));
            BitReader br(rbsp.data(), rbsp.size());
            const std::uint32_t profile_idc = br.read_bits(8);
            br.read_bits(8); // constraints
            br.read_bits(8); // level_idc
            br.read_ue();    // seq_parameter_set_id
            std::uint32_t chroma_format_idc = 1; // 非 high profile 默认 4:2:0
            std::uint32_t chroma_array_type = 1;
            static constexpr std::uint32_t kHighProfiles[] = {
                100, 110, 122, 244, 44, 83, 86, 118, 128, 138, 139, 134, 135
            };
            bool is_high = false;
            for (auto p : kHighProfiles) if (p == profile_idc) is_high = true;
            // profile 白名单：合法值只有 Baseline/Main/Extended(66/77/88) 与
            // high 系。垃圾位流常解出 200+ 的怪 profile —— 直接判失败回退，
            // 不给"看起来像尺寸"的假结果。
            if (!is_high && profile_idc != 66 && profile_idc != 77 &&
                profile_idc != 88) {
                return out;
            }
            if (is_high) {
                chroma_format_idc = br.read_ue();
                if (chroma_format_idc > 3) return out; // 非法，放弃
                if (chroma_format_idc == 3) {
                    if (br.read_bits(1) != 0) chroma_array_type = 0; // separate_colour_plane
                    else chroma_array_type = 0;
                } else {
                    chroma_array_type = chroma_format_idc;
                }
                br.read_ue(); // bit_depth_luma_minus8
                br.read_ue(); // bit_depth_chroma_minus8
                br.read_bits(1); // qpprime_y_zero_transform_bypass
                if (br.read_bits(1) != 0) return out; // scaling_matrix：不解，安全回退
            }
            br.read_ue(); // log2_max_frame_num_minus4
            const std::uint32_t pic_order_cnt_type = br.read_ue();
            if (pic_order_cnt_type == 0) {
                br.read_ue();
            } else if (pic_order_cnt_type == 1) {
                br.read_bits(1); // delta_pic_order_always_zero
                br.read_se();    // offset_for_non_ref_pic
                br.read_se();    // offset_for_top_to_bottom_field
                const std::uint32_t cycle_len = br.read_ue();
                if (cycle_len > 255) return out; // 防御：正常流不会有这种 SPS
                for (std::uint32_t k = 0; k < cycle_len; ++k) br.read_se();
            } else if (pic_order_cnt_type > 2) {
                return out; // 非法
            }
            br.read_ue(); // max_num_ref_frames
            br.read_bits(1); // gaps_in_frame_num_allowed
            const std::uint32_t pic_w_mbs = br.read_ue();
            const std::uint32_t pic_h_map = br.read_ue();
            const std::uint32_t frame_mbs_only = br.read_bits(1);
            if (!frame_mbs_only) br.read_bits(1); // mb_adaptive_frame_field
            br.read_bits(1); // direct_8x8_inference
            out.width = (pic_w_mbs + 1) * 16;
            out.height = (pic_h_map + 1) * 16 * (frame_mbs_only ? 1u : 2u);
            out.display_width = out.width;
            out.display_height = out.height;
            // frame_cropping（Annex E）：显示尺寸 = 编码尺寸 - crop。OHOS/OMX
            // 生态的解码器 Configure 期待的是**显示**宽高（解码器内部自己做
            // 对齐与 crop），配编码尺寸在部分平台会与码流 SPS 校验不一致。
            if (br.read_bits(1) != 0) { // frame_cropping_flag
                const std::uint32_t crop_left = br.read_ue();
                const std::uint32_t crop_right = br.read_ue();
                const std::uint32_t crop_top = br.read_ue();
                const std::uint32_t crop_bottom = br.read_ue();
                // SubWidthC/SubHeightC 按 ChromaArrayType（7.4.2.1.1）：
                //   0(mono/独立平面) 1/1 · 1(4:2:0) 2/2 · 2(4:2:2) 2/1 · 3(4:4:4) 1/1
                std::uint32_t sub_w = 1;
                std::uint32_t sub_h = 1;
                if (chroma_array_type == 1) { sub_w = 2; sub_h = 2; }
                else if (chroma_array_type == 2) { sub_w = 2; sub_h = 1; }
                const std::uint32_t crop_unit_x =
                    chroma_array_type == 0 ? 1u : sub_w;
                const std::uint32_t crop_unit_y = chroma_array_type == 0
                    ? (2u - frame_mbs_only)
                    : sub_h * (2u - frame_mbs_only);
                const std::uint32_t cut_w = (crop_left + crop_right) * crop_unit_x;
                const std::uint32_t cut_h = (crop_top + crop_bottom) * crop_unit_y;
                if (out.width > cut_w) out.display_width = out.width - cut_w;
                if (out.height > cut_h) out.display_height = out.height - cut_h;
            }
            // sanity：编码尺寸必是 16 的倍数、显示不超过编码、分辨率有上界。
            if (out.width == 0 || out.height == 0 || out.width % 16 != 0 ||
                out.height % 16 != 0 || out.width > 8192 || out.height > 8192 ||
                out.display_width == 0 || out.display_height == 0) {
                return out; // ok=false，调用方回退提示值
            }
            out.ok = true;
            return out;
        } else {
            ++i;
        }
    }
    return out;
}

SpsSize ParseHevcSps(std::span<const std::uint8_t> annex_b) {
    SpsSize out{};
    std::size_t i = 0;
    while (i + 3 < annex_b.size()) {
        if (annex_b[i] == 0 && annex_b[i + 1] == 0) {
            std::size_t sc_len = 0;
            if (annex_b[i + 2] == 1) sc_len = 3;
            else if (i + 3 < annex_b.size() && annex_b[i + 2] == 0 && annex_b[i + 3] == 1) sc_len = 4;
            else { ++i; continue; }
            const std::size_t nalu_start = i + sc_len;
            if (nalu_start >= annex_b.size()) break;
            const std::uint8_t nal_type = (annex_b[nalu_start] >> 1) & 0x3Fu;
            if (nal_type != 33) {
                i = nalu_start;
                continue;
            }
            const std::vector<std::uint8_t> rbsp =
                unescape_rbsp(annex_b.subspan(nalu_start + 2));
            BitReader br(rbsp.data(), rbsp.size());
            br.read_bits(4);
            const std::uint32_t max_sub_layers_minus1 = br.read_bits(3);
            br.read_bits(1);
            br.read_bits(2);
            br.read_bits(1);
            br.read_bits(5);
            br.read_bits(32);
            for (std::uint32_t j = 0; j < max_sub_layers_minus1; ++j) {
                br.read_bits(2);
            }
            if (max_sub_layers_minus1 > 0) {
                for (std::uint32_t j = 0; j < max_sub_layers_minus1; ++j) {
                    br.read_bits(16);
                }
            }
            br.read_ue();
            const std::uint32_t chroma_format_idc = br.read_ue();
            if (chroma_format_idc > 3) return out;
            const std::uint32_t pic_width = br.read_ue();
            const std::uint32_t pic_height = br.read_ue();
            out.width = pic_width;
            out.height = pic_height;
            out.display_width = pic_width;
            out.display_height = pic_height;
            if (br.read_bits(1) != 0) {
                const std::uint32_t crop_left = br.read_ue();
                const std::uint32_t crop_right = br.read_ue();
                const std::uint32_t crop_top = br.read_ue();
                const std::uint32_t crop_bottom = br.read_ue();
                if (pic_width > crop_left + crop_right) {
                    out.display_width = pic_width - crop_left - crop_right;
                }
                if (pic_height > crop_top + crop_bottom) {
                    out.display_height = pic_height - crop_top - crop_bottom;
                }
            }
            if (out.width == 0 || out.height == 0 || out.width > 8192 ||
                out.height > 8192 || out.display_width == 0 || out.display_height == 0) {
                return out;
            }
            out.ok = true;
            return out;
        } else {
            ++i;
        }
    }
    return out;
}

// 拼 Annex-B 形式的参数集，作为 OH_MD_KEY_CODEC_CONFIG 喂给解码器。
//
// 为什么必须喂：iPhone 送的是 AVCC，SPS/PPS(/VPS) 放在 avcC 也就是
// decoder_configuration_record 里，样本流本身未必再带一遍。而 OH_VideoDecoder
// 只认 Annex-B，to_annex_b() 转换的只是样本里的 NALU——参数集不在样本里时，
// 解码器拿不到编码参数，结果不是"画质差一点"，而是**一帧都解不出来**。
//
// 顺序与 Annex-B 约定一致：VPS（仅 HEVC）→ SPS → PPS。
std::vector<std::uint8_t> build_codec_config(
    const coremedia::FormatDescription& format) {
    const auto append = [](std::vector<std::uint8_t>& target,
                             const std::vector<std::uint8_t>& nal) {
        if (nal.empty()) return;
        target.push_back(0x00);
        target.push_back(0x00);
        target.push_back(0x00);
        target.push_back(0x01);
        target.insert(target.end(), nal.begin(), nal.end());
    };
    std::vector<std::uint8_t> config;
    for (const auto& vps : format.video_parameter_sets) append(config, vps);
    for (const auto& sps : format.sequence_parameter_sets) append(config, sps);
    for (const auto& pps : format.picture_parameter_sets) append(config, pps);
    return config;
}

// 在 Annex-B 码流里找是否存在指定 nal_unit_type 的 NALU。
//
// H.264 关心的是 1（非 IDR slice）与 5（IDR slice）：raop 送来的 mirror 帧里
// **不带参数集**（SPS/PPS 走 codec config），但每一帧必然带一个 slice。
//   * 扫到 5 ⇒ 这是关键帧 ⇒ 输入缓冲必须标 AVCODEC_BUFFER_FLAGS_SYNC_FRAME。
//     之前一律标 NONE，解码器有可能一直在等"标了同步帧的输入"才肯吐输出——
//     这恰好解释「四档策略全挂、push>0 而 callback=0、OnError=0」的形态。
//   * 扫到 1 ⇒ 普通 P 帧，不标 SYNC_FRAME（标错会让解码器把它当随机访问点，
//     造成花屏/参考链错乱）。
bool annex_b_has_nal_type(std::span<const std::uint8_t> data, std::uint8_t want_type) {
    std::size_t i = 0;
    while (i + 3 < data.size()) {
        if (data[i] != 0 || data[i + 1] != 0) {
            ++i;
            continue;
        }
        std::size_t sc_len = 0;
        if (data[i + 2] == 1) {
            sc_len = 3;
        } else if (i + 4 < data.size() && data[i + 2] == 0 && data[i + 3] == 1) {
            sc_len = 4;
        } else {
            ++i;
            continue;
        }
        const std::size_t nalu = i + sc_len;
        if (nalu >= data.size()) break;
        if ((data[nalu] & 0x1F) == want_type) return true;
        i = nalu; // 跳到 NALU 头之后，继续找下一个起始码
    }
    return false;
}

} // namespace

#if IM_HAVE_OHOS_AVCODEC

// ★ 2026-10-02 延迟/帧率专项（详见下面 decode_common 里的说明）：解码器内部
//   待推队列的上限。与收包侧 kMirrorQueueLimit 同为 3，但**含义不同，别混**——
//   那个管"收包线程 → 解码线程"，这个管"解码线程 → 解码器"。两处都得有上限，
//   缺任何一个都会形成"生产快于消费"的正反馈，表现为延迟飙升 + 帧率塌陷。
//
//   ★ 2026-10-05（1.0.55）：3 → 2，与上游对齐（上游文档写"视频队列 1–2 帧上界"）。
//     投屏是实时流，队列里每多一帧就是多一帧的端到端延迟；抖动吸收靠"解码器
//     自己的在途帧 + 这一个槽"就够，再多纯粹是把延迟堆给用户看。
static constexpr std::size_t kMaxPendingInput = 2;

static constexpr std::int64_t kRandomAccessGiveupMs = 2000;

// 连续多少帧"UV 平面全零"才认定这一档配置产出的是废帧（而不是偶发脏帧）。
static constexpr std::uint32_t kChromaEmptyStreakLimit = 3;

// NV12 的 UV 平面是否**全零**。
//
// 为什么判这一条：NV12 的 chroma 中性值是 128（哪怕是纯黑白画面，UV 也全是
// 128），真实内容里 UV 字节全为 0 的画面几乎不存在。出现"UV 全 0"只有一种
// 合理解释：**我们根本没拷到 chroma** —— 行距推导错了，src_uv 指到了 Y 平面
// 后面的对齐填充区（通常被清零）。而 YUV(0,0,0) 转 RGB 恰好是 RGB(0,135,0)
// 纯绿 —— 用户说的"画面全绿"就是它。
//
// 退化到这条分支的路径已经写在 OnNewOutputBuffer 里：attr.size 正好等于
// width*height*3/2 时我们认为布局是紧致的（stride == width），可一旦底层实际
// 有字节对齐、而 attr.size 报的是"逻辑大小"，这个假设就失效。
static bool chroma_plane_all_zero(const std::vector<std::uint8_t> &pixels,
    std::uint32_t width, std::uint32_t height) {
    const std::size_t luma = static_cast<std::size_t>(width) * height;
    const std::size_t chroma = luma / 2;
    if (chroma == 0 || pixels.size() < luma + chroma) return false;
    const std::uint8_t *uv = pixels.data() + luma;
    const std::size_t step = chroma > 64 ? chroma / 64 : 1;
    for (std::size_t i = 0; i < chroma; i += step) {
        if (uv[i] != 0) return false;
    }
    return true;
}

class OhosVideoDecoder final : public IVideoDecoder {
public:
    explicit OhosVideoDecoder(DecoderPreference preference)
        : preference_(preference) {}

    ~OhosVideoDecoder() override {
        OH_AVCodec *retired = nullptr;
        std::vector<OH_AVCodec*> also_retired;
        {
            std::scoped_lock lock(mutex_);
            stopping_ = true;
            // ★ 必须在**锁内**把指针摘走：Stop/Destroy 会等在途回调返回，
            //   而回调进入后第一件事就是拿 mutex_。若持锁去 Destroy，回调卡在
            //   lock() 上、Destroy 等回调结束 —— 死锁。摘空之后回调看到
            //   codec_ == nullptr 会直接跳过 FreeOutputBuffer，然后自行返回。
            retired = codec_;
            codec_ = nullptr;
            // 还没轮到销毁的实例（create_locked 失败/换档时登记的）一起摘走：
            // 锁外遍历 retired_codecs_ 会与销毁路径的 swap 抢同一个 vector。
            also_retired.swap(retired_codecs_);
            format_ = {};
        }
        if (retired != nullptr) {
            OH_VideoDecoder_Stop(retired);
            OH_VideoDecoder_Destroy(retired);
        }
        for (OH_AVCodec* pending : also_retired) {
            OH_VideoDecoder_Stop(pending);
            OH_VideoDecoder_Destroy(pending);
        }
    }

    void configure(const coremedia::FormatDescription& format,
        std::uint32_t fps_numerator = 60,
        std::uint32_t fps_denominator = 1) override {
        std::scoped_lock lock(mutex_);
        format_ = format;
        fps_numerator_ = fps_numerator == 0 ? 60 : fps_numerator;
        fps_denominator_ = fps_denominator == 0 ? 1 : fps_denominator;
        ++generation_;
        create_locked();
    }

    // 关键：必须在锁内。pump_input_locked 读 pending_input_ / input_buffer_，
    // 之前写在锁外是 race —— 锁内调用因为 std::mutex 不可重入而看似会死锁，
    // 但 OnNeedInputBuffer 回调也持同一把锁调 pump_input_locked，
    // 所以**只有**「解码器已就绪 + 有空闲 input_buffer」时这条路径才会真正
    // 走到 push —— 首次 push 时 have_input_buffer_=false，pump 直接返回。
    std::vector<DecodedFrame> decode_common(std::vector<std::uint8_t> bytes,
        std::int64_t timestamp_100ns) {
        // 先清上一轮的"待销毁实例"：create_locked 失败时会 retire 并直接 throw，
        // 那条路径走不到下面的解锁段，不在这里兜底就会一直泄漏旧句柄。
        destroy_retired_codecs();
        {
            std::scoped_lock lock(mutex_);
            // 失败后不再尝试：decode_common 的调用方是 C 回调（raop），C++ 异常
            // 穿越 C 栈是未定义行为——所有异常必须在这层以内消化掉。
            if (failed_ && codec_ == nullptr) {
                // ★ 不能在这里永久 return —— 它会把整个会话锁死在"零帧输出"。
                //   上一轮"重建时 CreateByName 失败"最常见的原因是：retire_codec_locked()
                //   把旧实例摘到 retired_codecs_ 但还没 Destroy，紧接着 create_locked()
                //   就建新实例——在只允许单个硬解实例的机型上，新实例创建会失败
                //   （AV_ERR_INVALID_STATE / 资源冲突）。而本函数**开头**已经先跑过
                //   destroy_retired_codecs() 把旧句柄彻底清掉了，所以这一帧正是重建的
                //   最佳窗口。这里只清失败标志和堆积的待推帧，交给下面的 create_locked()
                //   再建一次；建不成也不会永久卡死（下一帧开头又会清一次再试）。
                failed_ = false;
                pending_input_.clear();
            }
            // 绿屏自愈（1.0.57）：关掉低延迟后按同一档重建。放在这里是因为
            // 这里是解码线程，安全；回调里销毁解码器会 UB。
            apply_restart_locked();
            if (codec_ == nullptr) {
                try {
                    create_locked();
                } catch (const std::exception &) {
                    pending_input_.clear();
                    return {};
                }
            }
            // ★ 2026-10-02 延迟/帧率专项：这个 deque 以前**没有任何上限**。
            //   pump_input_locked 一次只推一格，且只有解码器回调交回输入缓冲
            //   （OnNeedInputBuffer）时才会推。软解 3440x1440 时解码一帧远超一帧
            //   的时间间隔 ⇒ 生产快于消费 ⇒ 帧在这里无限堆积。
            //
            //   堆积的恶果是**正反馈**：decode_common 结尾 wait_for(50ms) 是阻塞
            //   解码线程等输出的，队列越长单次等越久，队列更长。而收包侧的
            //   kMirrorQueueLimit 只管 g_video_queue，管不到这里 —— 于是 1.0.48
            //   的"等 IDR 重同步"对真正的堆积点完全无效（用户仍见 93ms 延迟 /
            //   8.6fps）。这就是延迟与帧率的真根因。
            //
            //   上限取 3，与收包侧一致：解码只需 1 帧在途 + 2 帧缓冲即可掩盖
            //   抖动，再多纯粹是延迟。超限时丢**最旧**的帧（保最新，保实时），
            //   并记账 —— 但注意丢在这里同样会断参考链，所以由调用方
            //   （OhosAirPlayReceiver）据此进入"等 IDR"，两处必须成对。
            if (pending_input_.size() >= kMaxPendingInput) {
                pending_input_.pop_front();
                Diag().pending_overflow.fetch_add(1, std::memory_order_relaxed);
                // 溢出即断参考链 ⇒ 请求宿主进入"等 IDR"。宿主必须真的照做，
                // 否则这里丢的帧会让后面每帧都拿错参考（= 花屏）。
                Diag().needs_idr.store(1, std::memory_order_relaxed);
            }
            // ★ IDR 扫描必须在 bytes 被 move 进队列**之前**做完：std::move 之后
            //   源 vector 处于"有效但未指定"状态（libc++/libstdc++ 实现上就是
            //   size()==0、data()==nullptr），再拿它去扫就恒为 false。这条踩过一次：
            //   于是"等 IDR"只能靠 kRandomAccessGiveupMs 超时解除，每次配置、
            //   每次策略换档都要白等 2 秒，四档策略链累计 8 秒黑屏。
            const bool has_idr = waiting_for_random_access_
                ? annex_b_has_nal_type(
                    std::span<const uint8_t>(bytes.data(), bytes.size()), 5)
                : false;
            pending_input_.push_back(PendingInput{std::move(bytes), timestamp_100ns});
            // 只增不减地记最大堆积深度：能区分"偶尔溢出"与"一直满"。
            if (pending_input_.size() > Diag().fill_peak.load(std::memory_order_relaxed)) {
                Diag().fill_peak.store(
                    static_cast<std::uint32_t>(pending_input_.size()),
                    std::memory_order_relaxed);
            }
            if (waiting_for_random_access_) {
                const std::int64_t now_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                    std::chrono::steady_clock::now().time_since_epoch()).count();
                if (has_idr) {
                    waiting_for_random_access_ = false;
                } else if (now_ms - wait_random_access_start_ms_ >= kRandomAccessGiveupMs) {
                    waiting_for_random_access_ = false;
                } else {
                    return {};
                }
            }
            pump_input_locked();
            // 策略链探帧：配置后推了 N 帧仍零输出回调 → 自动切下一档策略。
            if (strategy_chain_active_) {
                ++frames_since_create_;
                maybe_switch_strategy_locked();
            }
        }
        // ★ 2026-10-05（1.0.55，对照上游）：这里**原来要阻塞等输出**——
        //   喂一帧后 wait_for 等这一帧吐出来（1.0.49 起按 EMA 自适应放宽到
        //   50–400ms）。上游 MediaFoundationVideoDecoder::decode_once 的做法
        //   正好相反：ProcessInput 之后只把**当时所有可读的输出一次取走**
        //   （`while (auto output = receive_output()) …`），一次都不等。
        //
        //   等输出有三笔账，都是用户现在抱怨的那两项：
        //   ① 帧率被钉死在 1/等待 —— 解码慢于 waits 的档位每帧都把等待等满；
        //   ② 每帧凭空多等一轮 ⇒ 端到端延迟直接 += 等待时长；
        //   ③ 解码线程被占住 ⇒ 收包侧堆积 ⇒ 反过来触发 pending 溢出/等 IDR。
        //
        //   现在改成非阻塞：有就把**全部**取走（上游同样要求"不能只保留最后一帧"），
        //   没有就返回空。背压改由队列长度承担（见 kMaxPendingInput）而不是等待，
        //   这才是"丢帧保实时"，而不是"排队保完整"。
        //
        //   代价要说清：最后一帧要等下一次输入才会被带出来（上游同步 MFT 同理）。
        //   镜像是持续流，这等于多一帧的间隔；流停了则由 drain() 收尾。
        // ★ 解码器实例的销毁**必须在锁外**做：OH_VideoDecoder_Destroy 会等在途
        //   回调返回，而回调进入后第一件事就是拿 mutex_。持锁 Destroy 时若某个
        //   回调正卡在 lock() 上，两边互等 —— 死锁。所以下面这段都是
        //   "锁内只摘指针（retire_codec_locked），锁外统一销毁"。
        this->destroy_retired_codecs();
        std::scoped_lock relock(mutex_);
        return take_decoded_locked();
    }

    std::vector<DecodedFrame> decode(std::span<const std::uint8_t> length_prefixed_sample,
        std::int64_t timestamp_100ns, std::int64_t duration_100ns) override {
        (void)duration_100ns;
        // ★ 锁内取一份格式化参数：configure()/configure_annex_b() 会整体重写
        //   format_（含 vector 成员），锁外裸读它的字段是数据竞争（UB）。
        std::uint8_t nalu_length_size = 0;
        {
            std::scoped_lock lock(mutex_);
            nalu_length_size = format_.nalu_length_size;
        }
        auto annex_b = to_annex_b(length_prefixed_sample, nalu_length_size);
        return decode_common(
            std::vector<std::uint8_t>(annex_b.begin(), annex_b.end()), timestamp_100ns);
    }

    // AirPlay raop 镜像回调给的已经是 Annex-B（NAL 前带 00 00 00 01 起始码），
    // 直接喂给 OH_VideoDecoder，无需再做 AVCC→Annex-B 的长度前缀转换。
    std::vector<DecodedFrame> decode_annex_b(std::span<const std::uint8_t> annex_b_sample,
        std::int64_t timestamp_100ns) override {
        return decode_common(
            std::vector<std::uint8_t>(annex_b_sample.begin(), annex_b_sample.end()),
            timestamp_100ns);
    }

    std::vector<DecodedFrame> take_ready_frames() override {
        std::scoped_lock lock(mutex_);
        return take_decoded_locked();
    }

    // 直接用整段 Annex-B（SPS/PPS，含起始码）作为 Codec Config 配置解码器。
// 关键：从 SPS 里解析真实 width/height 覆盖外面给的提示值 —— 否则 OH_VideoDecoder
// 收到"配置 1920×1080 / SPS 实际 810×1440"会在硬件解码器上校验失败、静默丢所有帧
// （不调 OnError，看起来像"推到解码器但完全没回调"，正是 16:57/17:08 截图的形态）。
// 同时保存编码尺寸与显示尺寸两套：部分 AVCodec 框架用"内部重解析 SPS 的宽高"校验
// Configure 值，比对口径（编码 16 对齐 vs 显示 crop 后）因版本而异——单押一个口径
// 赌不起，交给策略自动切换链（见 DecoderStrategy）。
    void configure_annex_b(std::span<const std::uint8_t> annex_b_codec_config,
        std::uint32_t width, std::uint32_t height, bool hevc) override {
        // unique_lock：中间要解锁销毁旧解码器实例（理由见下面的 retire 段）。
        std::unique_lock<std::mutex> lock(mutex_);
        codec_config_override_.assign(annex_b_codec_config.begin(),
            annex_b_codec_config.end());
        have_codec_config_override_ = !codec_config_override_.empty();
        Diag().configures.fetch_add(1, std::memory_order_relaxed);
        // ★ 2026-10-14 诊断：参数集到来时打一行（codec/提示尺寸/参数集大小）。
        //   用途①：原神场景确认 iPhone 是否切 HEVC（真机截图只见 AVC，若原神
        //   启动时这行变成 HEVC 即实锤）；用途②：分辨率切换（如
        //   2562×1440→810×1440）后确认本函数确被重新触发——若它被调了而画面
        //   仍冻结，问题才在别处（等 IDR/队列断供）。
        logging::write(logging::Level::Info, "decoder",
            std::format("configure_annex_b：codec={} 提示尺寸={}x{} 参数集={}B",
                hevc ? "HEVC" : "AVC", width, height,
                annex_b_codec_config.size()));
        // ★ 2026-10-14（对齐原版 1.8.5）：原版 MediaFoundation 解码器
        //   （MediaFoundationDecoder.cpp:1105,1116）**永远开 low_latency、
        //   没有关闭路径**。鸿蒙侧此前 persistently_disabled 是单向的——
        //   一旦因 UV 全零被关就永不恢复，长会话里硬解+低延迟被永久阉割。
        //   新参数集 = 新流，旧怪癖未必复现，这里重置让它重新获得机会；
        //   若设备确实仍出 UV 全零，on_chroma_empty_locked 会再次关掉
        //   （有界代价：每个新流至多 kChromaEmptyStreakLimit 帧绿屏）。
        //
        // 开启低延迟模式（OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY），对齐上游永远开启的
        // MF_MT_VIDEO_NO_FRAME_ORDERING，消除硬解按标准多留参考帧做帧重排带来的
        // 约 233ms 固定滞后。安全性由三重自动回退保证：
        //   ① 连续 3 帧 UV 全零（绿屏）立即关低延迟重建；② 硬解档 15 帧探针零像素自动关
        //      低延迟同档重试一次；③ native stride 反推失败自动关低延迟重建。
        low_latency_ = true;
        low_latency_persistently_disabled_ = false;
        hw_ll_retry_done_ = false;
        {
            // 参数集头：一眼看出是 SPS 开头（00 00 00 01 67/64）还是 PPS 开头（28）。
            const auto cb = [&](std::size_t k) -> std::uint32_t {
                return k < codec_config_override_.size()
                    ? codec_config_override_[k] : 0u;
            };
            Diag().config_head_b0_3.store((cb(0) << 24) | (cb(1) << 16) | (cb(2) << 8) | cb(3),
                std::memory_order_relaxed);
            Diag().config_head_b4_7.store((cb(4) << 24) | (cb(5) << 16) | (cb(6) << 8) | cb(7),
                std::memory_order_relaxed);
        }
        // ★ 参数集可能在中途变好（SPS 后来才到）、也可能整个变掉（换分辨率、
        //   会话重连）。
        //   以前这里在 codec_ 已存在时直接复用旧解码器实例，新的参数集只写进
        //   codec_config_override_ 却**从不生效**——create_locked() 里
        //   `if (codec_ != nullptr) return;` 会把它整个跳过去。于是"补到了正确的
        //   SPS/PPS"在 UI 上看起来毫无作用。现在先拆掉旧实例，让新参数集真正生效。
        // ★ 只摘指针、不在这里 Destroy：本函数持有 mutex_，而 Destroy 要等在途
        //   回调返回，回调又会来抢 mutex_ ⇒ 持锁 Destroy 是死锁路径。
        //   真正的 Stop/Destroy 放在下面 unlock 之后（见 "锁外销毁" 那一段）。
        OH_AVCodec *retired = codec_;
        codec_ = nullptr;
        decoded_.clear();
        pending_input_.clear();
        have_input_buffer_ = false;
        input_buffer_ = nullptr;
        failed_ = false;
        drain_complete_ = false;
        const bool was_hevc = format_.codec == static_cast<std::uint32_t>(coremedia::VideoCodec::Hevc);
        codec_changed_ = (hevc != was_hevc);
        format_ = coremedia::FormatDescription{};
        format_.codec = static_cast<std::uint32_t>(
            hevc ? coremedia::VideoCodec::Hevc : coremedia::VideoCodec::H264);
        // SPS 解析拿真值：失败回退到调用方给的提示值，并累计失败次数供 UI 诊断。
        const SpsSize sps = hevc ? ParseHevcSps(annex_b_codec_config)
                                  : ParseH264Sps(annex_b_codec_config);
        if (sps.ok) {
            enc_width_ = sps.width;
            enc_height_ = sps.height;
            disp_width_ = sps.display_width;
            disp_height_ = sps.display_height;
            Diag().last_sps_enc_width.store(sps.width, std::memory_order_relaxed);
            Diag().last_sps_enc_height.store(sps.height, std::memory_order_relaxed);
            Diag().last_sps_disp_width.store(sps.display_width, std::memory_order_relaxed);
            Diag().last_sps_disp_height.store(sps.display_height, std::memory_order_relaxed);
        } else {
            enc_width_ = disp_width_ = width;
            enc_height_ = disp_height_ = height;
            Diag().sps_parse_failures.fetch_add(1, std::memory_order_relaxed);
        }
        // 策略链从第一档（硬件 + 编码尺寸）开始。
        if (codec_changed_) {
            strategy_ = DecoderStrategy::HwEncSize;
        }
        strategy_chain_active_ = true;
        pushed_to_codec_ = 0;
        frames_since_create_ = 0;
        outputs_since_create_ = 0;
        pixels_since_create_ = 0;
        Diag().strategy.store(0, std::memory_order_relaxed);
        ++generation_;
        waiting_for_random_access_ = true;
        wait_random_access_start_ms_ = std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count();
        // ── 锁外销毁旧实例 ──
        // 状态已全部更新完，可以放开锁：此时旧 codec 的回调即使进入，也只是
        // 看到 codec_ == nullptr 后自行返回（不会碰新实例）。
        lock.unlock();
        if (retired != nullptr) {
            OH_VideoDecoder_Stop(retired);
            OH_VideoDecoder_Destroy(retired);
        }
        lock.lock();
        create_locked();
    }

    std::vector<DecodedFrame> drain() override {
        {
            std::scoped_lock lock(mutex_);
            if (codec_ == nullptr) return {};
            draining_ = true;
            push_eos_locked();
        }
        std::unique_lock lock(mutex_);
        output_ready_.wait_for(lock, std::chrono::milliseconds(60),
            [this] { return drain_complete_ || failed_; });
        draining_ = false;
        return take_decoded_locked();
    }

    void flush() override {
        std::scoped_lock lock(mutex_);
        if (codec_ != nullptr) OH_VideoDecoder_Flush(codec_);
        decoded_.clear();
        pending_input_.clear();
        failed_ = false;
        drain_complete_ = false;
        // Flush 后解码器会重新发输入缓冲，之前持有的那个索引已失效。
        have_input_buffer_ = false;
        input_buffer_ = nullptr;
        pushed_to_codec_ = 0;
    }

    [[nodiscard]] DecoderPreference preference() const noexcept override {
        return preference_;
    }
    [[nodiscard]] std::string_view selected_decoder_name() const noexcept override {
        return "ohos-avcodec";
    }
    [[nodiscard]] DecoderAcceleration decoder_acceleration() const noexcept override {
        return acceleration_;
    }
    [[nodiscard]] bool selected_decoder_is_hardware() const noexcept override {
        return acceleration_ == DecoderAcceleration::Hardware;
    }
    [[nodiscard]] PixelFormat output_pixel_format() const noexcept override {
        return PixelFormat::Nv12;
    }

private:
    struct PendingInput {
        std::vector<std::uint8_t> bytes;
        std::int64_t timestamp_100ns{};
    };

    // 解码策略自动切换链（仅 AirPlay annex_b 路径）。背景：OH_VideoDecoder 对
    // "Configure 宽高 vs 码流 SPS 宽高"的校验口径因硬件/框架版本而异（编码 16
    // 对齐尺寸 vs crop 后显示尺寸），且部分平台硬件解码器在 buffer 模式下兼容
    // 性差。推帧 30 帧（约 1.5 秒）仍零输出回调就换下一档，四档全试完仍无输出
    // 才认输——每档都显式重建解码器，SPS/PPS 重新喂。
    enum class DecoderStrategy {
        HwEncSize = 0,   // 硬件解码器 + 编码尺寸（16 对齐，如 816×1440）
        HwDispSize,      // 硬件解码器 + 显示尺寸（crop 后，如 810×1440）
        SwEncSize,       // 软件解码器 + 编码尺寸
        SwDispSize,      // 软件解码器 + 显示尺寸
        Count
    };
    // ★ 2026-10-02：探帧数从 30 降到 8。原来 30 帧在高分辨率下要等好几秒
    //   （软解一帧 100ms+ 时 30 帧 = 3 秒以上），用户在这段时间里只看到
    //   黑屏/卡住。而"这一档能不能用"其实看头几帧就有结论了：喂够 in-band
    //   参数集 + 一个 IDR 之后还没有任何像素出来，就该换档了。
    static constexpr std::uint32_t kStrategyProbeFrames = 15;

    // 出现一帧"UV 全零"的废帧。只记账 + 累计连续数，**不做任何重建**——
    // 调用点是解码器的输出回调，绝不能在人家回调里销毁解码器自己。
    void on_chroma_empty_locked() {
        Diag().chroma_empty_frames.fetch_add(1, std::memory_order_relaxed);
        if (chroma_empty_streak_ < kChromaEmptyStreakLimit) {
            ++chroma_empty_streak_;
            return;
        }
        if (!low_latency_) return;
        low_latency_ = false;
        low_latency_persistently_disabled_ = true;
        Diag().low_latency_disabled.fetch_add(1, std::memory_order_relaxed);
        strategy_restart_requested_ = true;
        logging::write(logging::Level::Warning, "decoder",
            "低延迟模式下连续输出 UV 全零的帧（渲染出来是纯绿）⇒ 关掉低延迟并按"
            "同一档重建解码器");
    }

    /**
     * 锁内把当前实例摘下来，登记到 retired_codecs_，由 destroy_retired_codecs()
     * 在**锁外**统一 Stop/Destroy。
     *
     * ★ 为什么不能就地 Destroy：Destroy 会等在途回调返回，而所有回调进入后
     *   第一件事就是拿 mutex_。持锁 Destroy 时若回调正卡在 lock() 上，就互等死锁。
     *   摘空之后回调只会看到 codec_ == nullptr 并直接返回。
     */
    void retire_codec_locked() {
        if (codec_ == nullptr) return;
        retired_codecs_.push_back(codec_);
        codec_ = nullptr;
    }

    /** 锁外销毁被摘下来的实例（调用方**不得**持有 mutex_）。 */
    void destroy_retired_codecs() {
        std::vector<OH_AVCodec*> doomed;
        {
            std::scoped_lock lock(mutex_);
            doomed.swap(retired_codecs_);
        }
        for (OH_AVCodec* codec : doomed) {
            OH_VideoDecoder_Stop(codec);
            OH_VideoDecoder_Destroy(codec);
        }
    }

    // 执行"按当前档重建解码器"（在解码线程上跑，不在任何回调里）。
    void apply_restart_locked() {
        if (!strategy_restart_requested_) return;
        strategy_restart_requested_ = false;
        retire_codec_locked();
        decoded_.clear();
        pending_input_.clear();
        have_input_buffer_ = false;
        input_buffer_ = nullptr;
        pushed_to_codec_ = 0;
        chroma_empty_streak_ = 0;
        try {
            create_locked();
        } catch (const std::exception &) {
            // ★ 不停用策略链：这次失败往往只是"旧实例尚未 Destroy 导致新实例
            //   创建失败"的暂时态。decode_common 下一帧开头会先销毁旧实例再
            //   重建，保留策略链才能继续换档兜底。异常在此消化，不穿 C 栈。
            failed_ = true;
        }
    }

    void maybe_switch_strategy_locked() {
        if (!strategy_chain_active_) return;
        // 判据只看"真出像素"（pixels_since_create_），不看"有回调"。一个只会
        // 吐空帧的档位不是可用档位——以前用 outputs_since_create_ 会在这种
        // 档位上永久停下，档 2/3（软解）再也不会被试到。
        if (pixels_since_create_ != 0) return; // 当前策略已出画面，不动
        if (frames_since_create_ < kStrategyProbeFrames) return;
        const int next = static_cast<int>(strategy_) + 1;
        if (next >= static_cast<int>(DecoderStrategy::Count)) return; // 全试完
        // ★ 2026-10-14 档位退出诊断：之前链上对"这一档为什么死"零记录，真机
        //   截图只能看到最终落在 (sw)，硬解死因（无回调 / attr.size 太小 /
        //   UV 全零）全靠猜。每档退出时把判据与诊断计数打一行（计数是全局
        //   累计值，相邻两行相减即得本档增量）。
        logging::write(logging::Level::Warning, "decoder",
            std::format(
                "解码档位退出：档={} 探帧={} 可用像素={} 输出回调(全局)={} "
                "too_small(全局)={} last_attr={} onstream={}x{} decoded={}x{}",
                static_cast<int>(strategy_), frames_since_create_,
                pixels_since_create_,
                Diag().output_callbacks.load(std::memory_order_relaxed),
                Diag().output_too_small.load(std::memory_order_relaxed),
                Diag().last_output_attr_size.load(std::memory_order_relaxed),
                Diag().last_onstream_width.load(std::memory_order_relaxed),
                Diag().last_onstream_height.load(std::memory_order_relaxed),
                decoded_width_, decoded_height_));
        // ★ 2026-10-14 硬解零像素的针对性重试：硬件档探帧期 0 可用像素时，
        //   先怀疑 OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY 在该设备硬解上的兼容性
        //   （真机已见两种低延迟怪癖：UV 全零、以及疑似完全不出帧→掉软解），
        //   同档关低延迟重建再探一轮，仍不行才推进下一档。原版在 Windows MFT
        //   上永远开低延迟，但 OHOS 硬解是另一套实现，不能照搬。每实例每流
        //   只试一次（hw_ll_retry_done_ 闸门，configure_annex_b 时重置），
        //   最坏多探 8 帧，代价有界。
        const bool is_hw_tier = strategy_ == DecoderStrategy::HwEncSize ||
                                strategy_ == DecoderStrategy::HwDispSize;
        if (is_hw_tier && low_latency_ && !low_latency_persistently_disabled_ &&
            !hw_ll_retry_done_) {
            hw_ll_retry_done_ = true;
            low_latency_ = false;
            Diag().low_latency_disabled.fetch_add(1, std::memory_order_relaxed);
            frames_since_create_ = 0;
            outputs_since_create_ = 0;
            pixels_since_create_ = 0;
            retire_codec_locked();
            decoded_.clear();
            pending_input_.clear();
            have_input_buffer_ = false;
            input_buffer_ = nullptr;
            pushed_to_codec_ = 0;
            chroma_empty_streak_ = 0;
            logging::write(logging::Level::Warning, "decoder",
                "硬件档探帧零像素 ⇒ 关低延迟同档重试（低延迟兼容性排查）");
            try {
                create_locked();
            } catch (const std::exception &) {
                // 同上：保留策略链，交给下一帧清旧实例后重建。
                failed_ = true;
            }
            return;
        }
        if (codec_ != nullptr) {
            retire_codec_locked();
        }
        decoded_.clear();
        pending_input_.clear();
        have_input_buffer_ = false;
        input_buffer_ = nullptr;
        pushed_to_codec_ = 0;
        frames_since_create_ = 0;
        outputs_since_create_ = 0;
        pixels_since_create_ = 0;
        strategy_ = static_cast<DecoderStrategy>(next);
        Diag().strategy.store(static_cast<std::uint32_t>(strategy_),
            std::memory_order_relaxed);
        Diag().strategy_switches.fetch_add(1, std::memory_order_relaxed);
        try {
            create_locked();
        } catch (const std::exception &) {
            // 重建失败（如平台没有软件解码器组件，或旧实例尚未销毁导致新实例
            // 创建失败）：只置失败态、不停用策略链，让 decode_common 下一帧先
            // 清旧实例再重建。异常在此消化，不穿越 C 回调栈。
            failed_ = true;
        }
    }

    void create_locked() {
        if (codec_ != nullptr) return;
        const auto codec = format_.video_codec();
        const char* mime = codec == coremedia::VideoCodec::Hevc
            ? OH_AVCODEC_MIMETYPE_VIDEO_HEVC
            : OH_AVCODEC_MIMETYPE_VIDEO_AVC;
        // 策略链（仅 AirPlay annex_b 路径启用）：决定硬件/软件解码器与 Configure
        // 宽高口径。USB 的 configure() 路径不参与，保持原有行为。
        bool is_hw = true;
        bool wants_enc_size = false;
        if (strategy_chain_active_) {
            is_hw = strategy_ == DecoderStrategy::HwEncSize ||
                    strategy_ == DecoderStrategy::HwDispSize;
            wants_enc_size = strategy_ == DecoderStrategy::HwEncSize ||
                             strategy_ == DecoderStrategy::SwEncSize;
            format_.width = wants_enc_size ? enc_width_ : disp_width_;
            format_.height = wants_enc_size ? enc_height_ : disp_height_;
        }
        // 优先按能力查询到的组件名创建（能拿到确切名字、可记录到诊断），
        // 查不到再退回 CreateByMime。
        const char* name = nullptr;
        OH_AVCapability* capability = OH_AVCodec_GetCapabilityByCategory(mime,
            false, is_hw ? HARDWARE : SOFTWARE);
        if (capability != nullptr) name = OH_AVCapability_GetName(capability);
        if (name != nullptr) {
            codec_ = OH_VideoDecoder_CreateByName(name);
        } else {
            codec_ = OH_VideoDecoder_CreateByMime(mime);
        }
        {
            std::lock_guard<std::mutex> name_lock(g_decoder_name_mutex);
            g_decoder_name = name != nullptr
                ? std::string(name) + (is_hw ? " (hw)" : " (sw)")
                : std::string("mime:") + mime;
        }
        if (codec_ == nullptr) {
            failed_ = true;
            throw std::runtime_error(std::format(
                "解码器创建失败：{} {}", is_hw ? "hw" : "sw",
                codec == coremedia::VideoCodec::Hevc ? "video/hevc" : "video/avc"));
        }

        OH_AVCodecCallback callback{};
        callback.onError = &OhosVideoDecoder::OnError;
        callback.onStreamChanged = &OhosVideoDecoder::OnStreamChanged;
        callback.onNeedInputBuffer = &OhosVideoDecoder::OnNeedInputBuffer;
        callback.onNewOutputBuffer = &OhosVideoDecoder::OnNewOutputBuffer;
        if (OH_VideoDecoder_RegisterCallback(codec_, callback, this) != AV_ERR_OK) {
            // ★ 半成品实例必须摘掉：留着 codec_ != nullptr 会让 decode_common 的
            //   "codec_ == nullptr 就重建" 永远跳过，解码器就此永久停在坏态。
            //   销毁交给锁外的 destroy_retired_codecs（这里持有 mutex_）。
            retire_codec_locked();
            failed_ = true;
            throw std::runtime_error("OH_VideoDecoder_RegisterCallback 失败");
        }

        OH_AVFormat* description = OH_AVFormat_Create();
        if (format_.width > 0 && format_.height > 0) {
            OH_AVFormat_SetIntValue(description, OH_MD_KEY_WIDTH,
                static_cast<std::int32_t>(format_.width));
            OH_AVFormat_SetIntValue(description, OH_MD_KEY_HEIGHT,
                static_cast<std::int32_t>(format_.height));
        }
        OH_AVFormat_SetIntValue(description, OH_MD_KEY_PIXEL_FORMAT, AV_PIXEL_FORMAT_NV12);
        OH_AVFormat_SetIntValue(description, OH_MD_KEY_FRAME_RATE,
            static_cast<std::int32_t>(fps_numerator_ / fps_denominator_));
        // ★ 2026-10-05（1.0.55，对照上游 v1.8.3 的 docs/D3D11_RENDERING.md）：
        //   上游给解码器设 MF_MT_VIDEO_NO_FRAME_ORDERING 禁掉帧重排，文档记
        //   "禁止无必要的 frame ordering 后，MFT 输入与输出 PTS 逐帧相等，不再
        //    出现约 14 帧（≈233 ms）的周期性滞后"。
        //   鸿蒙侧的对应项是 OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY（@since 12，
        //   值 int32 0/1，用于 configure）：官方口径"the decoder doesn't hold
        //   input and output data more than required by the codec standards"
        //   —— 同样是不让解码器为了排序多攥着帧。投屏是实时流，排序带来的
        //   延迟毫无收益。失败只是丢这个优化，不影响解码本身。
        //   1.0.57：加了 low_latency_ 开关。开着它出来的帧如果 UV 全零（= 纯绿），
        //   说明这面机器上它会换输出缓冲布局（我们靠 attr.size 推 stride 的假设
        //   随之失效），那就自动关掉重建 —— 详见 on_chroma_empty_locked。
        if (low_latency_ && !low_latency_persistently_disabled_ &&
            !OH_AVFormat_SetIntValue(description, OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY, 1)) {
            logging::write(logging::Level::Warning, "decoder",
                "低延迟模式设置失败（OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY），"
                "解码器会按标准多留若干帧做重排，延迟会高");
        }
        // 参数集（SPS/PPS/VPS）必须在 Configure 之前给进去，否则解码器无从得知
        // 编码参数。AVCC 流的参数集在 avcC 里、样本里未必带，见 build_codec_config。
        const std::vector<std::uint8_t> codec_config = have_codec_config_override_
            ? codec_config_override_ : build_codec_config(format_);
        if (!codec_config.empty()) {
            if (!OH_AVFormat_SetBuffer(description, OH_MD_KEY_CODEC_CONFIG,
                    codec_config.data(), codec_config.size())) {
                logging::write(logging::Level::Warning, "decoder",
                    "OH_MD_KEY_CODEC_CONFIG 写入失败，AVCC 流可能解不出帧");
            }
        } else {
            logging::write(logging::Level::Warning, "decoder",
                "FormatDescription 未携带参数集（VPS/SPS/PPS 全空），解码可能失败");
        }
        const OH_AVErrCode configured = OH_VideoDecoder_Configure(codec_, description);
        OH_AVFormat_Destroy(description);
        if (configured != AV_ERR_OK) {
            retire_codec_locked();     // 半成品实例见 RegisterCallback 失败处的说明
            failed_ = true;
            throw std::runtime_error("OH_VideoDecoder_Configure 失败");
        }
        if (OH_VideoDecoder_Prepare(codec_) != AV_ERR_OK ||
            OH_VideoDecoder_Start(codec_) != AV_ERR_OK) {
            retire_codec_locked();
            failed_ = true;
            throw std::runtime_error("OH_VideoDecoder_Prepare/Start 失败");
        }
        // ★ 这里以前写的是从 preference_ 推（SoftwareCompatible 才算软解），
        //   那是**错的**：preference_ 是"用户偏好"，与策略链实际选中的档位无关。
        //   策略链换到档 2/3（软解）后本字段仍报 Hardware —— 于是
        //   decoderName 里的 "(sw)" 与 selected_decoder_is_hardware() 自相矛盾，
        //   诊断读数会骗人（这正是"同一维度恒有两字段"要防的那类假成功）。
        //   真值只有一个：这次建解码器时实际请求的 is_hw。
        acceleration_ = is_hw ? DecoderAcceleration::Hardware
                              : DecoderAcceleration::Software;
        logging::write(logging::Level::Info, "decoder",
            std::format("ohos avcodec decoder started {}x{} fps={}/{}", format_.width,
                format_.height, fps_numerator_, fps_denominator_));
        Diag().last_config_width.store(format_.width, std::memory_order_relaxed);
        Diag().last_config_height.store(format_.height, std::memory_order_relaxed);
        // 实例已成功起跑：清掉任何历史失败标志，避免下游误判为坏态。
        failed_ = false;
    }

    // 输入缓冲由 OnNeedInputBuffer 交给我们，因此这里只把待发样本往前推一格。
    void pump_input_locked() {
        if (codec_ == nullptr || pending_input_.empty() || !have_input_buffer_) return;
        auto pending = std::move(pending_input_.front());
        pending_input_.pop_front();

        // 诊断：记录首个推入帧的前 8 字节。放这里而不是 decode_common，是因为
        // 只有这里能看到"真正要进解码器的 Annex-B 字节"——头部 00 00 00 01 67/68/65/41
        // 一眼判定参数集/IDR/P 帧结构对不对。
        bool expected = false;
        if (Diag().first_input_recorded.compare_exchange_strong(expected, true,
                std::memory_order_relaxed)) {
            const auto b = [&](std::size_t k) -> std::uint32_t {
                return k < pending.bytes.size() ? pending.bytes[k] : 0u;
            };
            Diag().first_input_b0_3.store((b(0) << 24) | (b(1) << 16) | (b(2) << 8) | b(3),
                std::memory_order_relaxed);
            Diag().first_input_b4_7.store((b(4) << 24) | (b(5) << 16) | (b(6) << 8) | b(7),
                std::memory_order_relaxed);
        }

        // ── 喂帧方式（2026-09-19 修复）────────────────────────────────────────
        // 四档策略（硬/软 × 编码/显示尺寸）全部无输出、callback=0、OnError=0，
        // 说明根因不是"配置宽高口径"，而是四档**共用**的喂帧方式。逐条修：
        //
        // ① 关键帧标记。此前所有帧一律 AVCODEC_BUFFER_FLAGS_NONE；解码器有可能
        //    一直在等"标了同步帧的输入"才肯吐输出（AVCodec 把该 flag 定义为
        //    "Indicates that the Buffer contains keyframes"）。用 NAL 扫描识别
        //    IDR（nal_type=5）后标上。
        const bool has_idr = annex_b_has_nal_type(pending.bytes, 5);
        if (has_idr) Diag().idr_frames.fetch_add(1, std::memory_order_relaxed);

        // ② in-band 参数集。OH_MD_KEY_CODEC_CONFIG 是"配置期"给参数集，各实现
        //    采纳口径不一；而裸 Annex-B 流把 SPS/PPS 自带在关键帧前，是所有解码器
        //    都认的通用做法。给「本解码器实例的首帧」和「每个 IDR」前置拼一份。
        const bool need_param_set =
            have_codec_config_override_ && (pushed_to_codec_ == 0 || has_idr);
        std::vector<std::uint8_t> framed;
        if (need_param_set) {
            framed.reserve(codec_config_override_.size() + pending.bytes.size());
            framed.insert(framed.end(), codec_config_override_.begin(),
                codec_config_override_.end());
            framed.insert(framed.end(), pending.bytes.begin(), pending.bytes.end());
        }
        const std::uint8_t* payload = framed.empty() ? pending.bytes.data() : framed.data();
        std::size_t payload_size = framed.empty() ? pending.bytes.size() : framed.size();

        OH_AVCodecBufferAttr attr{};
        attr.pts = pending.timestamp_100ns / 10; // 100ns → us
        attr.size = static_cast<std::int32_t>(payload_size);
        attr.offset = 0;
        attr.flags = has_idr
            ? static_cast<std::uint32_t>(AVCODEC_BUFFER_FLAGS_SYNC_FRAME)
            : static_cast<std::uint32_t>(AVCODEC_BUFFER_FLAGS_NONE);

        const std::int32_t capacity = OH_AVBuffer_GetCapacity(input_buffer_);
        if (capacity > 0) {
            Diag().input_capacity.store(capacity, std::memory_order_relaxed);
        }
        // 容量闸：I 帧可能远大于解码器分配的输入缓冲。不检查就是 memcpy 堆越界写。
        // 先退掉 in-band 参数集（只多几十字节，退掉常常就装得下），仍超限才整帧丢弃
        // ——丢弃比截断安全（截断的 NALU 解不出还可能破坏参考链）。
        if (capacity > 0 && attr.size > capacity && !framed.empty()) {
            payload = pending.bytes.data();
            payload_size = pending.bytes.size();
            attr.size = static_cast<std::int32_t>(payload_size);
        }
        if (capacity > 0 && attr.size > capacity) {
            Diag().input_too_large.fetch_add(1, std::memory_order_relaxed);
            OH_AVCodecBufferAttr drop{};
            drop.pts = 0;
            drop.size = 0;
            drop.offset = 0;
            drop.flags = AVCODEC_BUFFER_FLAGS_NONE;
            (void)OH_AVBuffer_SetBufferAttr(input_buffer_, &drop);
            (void)OH_VideoDecoder_PushInputBuffer(codec_, input_index_);
            have_input_buffer_ = false;
            input_buffer_ = nullptr;
            return;
        }
        if (OH_AVBuffer_SetBufferAttr(input_buffer_, &attr) != AV_ERR_OK) {
            // 以前这里静默 return：缓冲既不推进也不归还，输入路径会卡死且诊断看不见。
            // 现在至少把空缓冲 push 回去归还槽位，让输入队列继续流转。
            Diag().setattr_failures.fetch_add(1, std::memory_order_relaxed);
            OH_AVCodecBufferAttr empty{};
            empty.pts = 0;
            empty.size = 0;
            empty.offset = 0;
            empty.flags = AVCODEC_BUFFER_FLAGS_NONE;
            (void)OH_AVBuffer_SetBufferAttr(input_buffer_, &empty);
            (void)OH_VideoDecoder_PushInputBuffer(codec_, input_index_);
            have_input_buffer_ = false;
            input_buffer_ = nullptr;
            return;
        }
        std::uint8_t* address = OH_AVBuffer_GetAddr(input_buffer_);
        if (address == nullptr) return;
        std::memcpy(address, payload, payload_size);
        // ★ 不再忽略返回值。以前写 `(void)OH_VideoDecoder_PushInputBuffer(...)` 之后
        //   无条件 pushed_inputs++：push 失败（如 AV_ERR_INVALID_STATE）时计数照涨，
        //   正是"已推 N 帧、callback=0"这类假成功的温床。现在只有真正成功才计入。
        const OH_AVErrCode pushed = OH_VideoDecoder_PushInputBuffer(codec_, input_index_);
        have_input_buffer_ = false;
        input_buffer_ = nullptr;
        if (pushed != AV_ERR_OK) {
            Diag().push_failures.fetch_add(1, std::memory_order_relaxed);
            Diag().last_push_error.store(static_cast<std::int32_t>(pushed),
                std::memory_order_relaxed);
            return;
        }
        ++pushed_to_codec_;
        Diag().last_input_size.store(static_cast<std::int32_t>(payload_size),
            std::memory_order_relaxed);
        if (!framed.empty()) {
            Diag().inband_param_sets.fetch_add(1, std::memory_order_relaxed);
        }
        if (has_idr) Diag().sync_flagged.fetch_add(1, std::memory_order_relaxed);
        Diag().pushed_inputs.fetch_add(1, std::memory_order_relaxed);
    }

    void push_eos_locked() {
        if (codec_ == nullptr || !have_input_buffer_) {
            // 没有空闲输入缓冲时也必须让解码器知道没有更多数据了，
            // 否则 drain 会一直等不到输出。
            return;
        }
        OH_AVCodecBufferAttr attr{};
        attr.pts = 0;
        attr.size = 0;
        attr.offset = 0;
        attr.flags = AVCODEC_BUFFER_FLAGS_EOS;
        (void)OH_AVBuffer_SetBufferAttr(input_buffer_, &attr);
        (void)OH_VideoDecoder_PushInputBuffer(codec_, input_index_);
        have_input_buffer_ = false;
    }

    std::vector<DecodedFrame> take_decoded_locked() {
        std::vector<DecodedFrame> result;
        result.swap(decoded_);
        return result;
    }

    static void OnError(OH_AVCodec*, std::int32_t error_code, void* user_data) {
        auto* self = static_cast<OhosVideoDecoder*>(user_data);
        if (self == nullptr) return;
        std::scoped_lock lock(self->mutex_);
        // ★ 2026-10-29 撤销实例校验：SDK 头文件只注明回调首参是 "OH_AVCodec instance"，
        //   并未保证它 == OH_VideoDecoder_CreateByName 的返回值。一旦不等，`codec !=
        //   self->codec_` 会拦掉**全部**合法回调（必然零帧），风险远大于它要防的
        //   "退役实例迟到回调"。缓冲归还改用回调首参 codec 各回各家，无需拦截。
        self->failed_ = true;
        self->output_ready_.notify_all();
        // 给宿主一个总计数，UI 看到 >0 就能立刻指出"OH_VideoDecoder 出错"，不用
        // 去翻库日志。
        g_video_decoder_error_total.fetch_add(1, std::memory_order_relaxed);
        logging::write(logging::Level::Error, "decoder",
            std::format("ohos avcodec error={}", error_code));
    }

    static void OnStreamChanged(OH_AVCodec*, OH_AVFormat* format, void* user_data) {
        auto* self = static_cast<OhosVideoDecoder*>(user_data);
        if (self == nullptr || format == nullptr) return;
        std::int32_t width = 0;
        std::int32_t height = 0;
        OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_PIC_WIDTH, &width);
        OH_AVFormat_GetIntValue(format, OH_MD_KEY_VIDEO_PIC_HEIGHT, &height);
        std::scoped_lock lock(self->mutex_);
        if (width > 0) self->decoded_width_ = static_cast<std::uint32_t>(width);
        if (height > 0) self->decoded_height_ = static_cast<std::uint32_t>(height);
        Diag().last_onstream_width.store(static_cast<std::uint32_t>(width > 0 ? width : 0),
            std::memory_order_relaxed);
        Diag().last_onstream_height.store(static_cast<std::uint32_t>(height > 0 ? height : 0),
            std::memory_order_relaxed);
    }

    static void OnNeedInputBuffer(OH_AVCodec*, std::uint32_t index, OH_AVBuffer* buffer,
        void* user_data) {
        auto* self = static_cast<OhosVideoDecoder*>(user_data);
        if (self == nullptr) return;
        {
            std::scoped_lock lock(self->mutex_);
            // 回到基线行为：不拦回调。退役实例交回的旧 index 即便偶发 push 失败，
            // 也只记一次 push_failures，下一帧新实例回调会覆盖成正确缓冲——不会零帧；
            // 而"拦掉全部回调"才是必然零帧，两害相权取其轻。
            self->input_index_ = index;
            self->input_buffer_ = buffer;
            self->have_input_buffer_ = true;
            self->pump_input_locked();
        }
        self->output_ready_.notify_all();
    }

    static void OnNewOutputBuffer(OH_AVCodec* codec, std::uint32_t index, OH_AVBuffer* buffer,
        void* user_data) {
        auto* self = static_cast<OhosVideoDecoder*>(user_data);
        if (self == nullptr || buffer == nullptr) return;

        // ★★ 2026-10-30 零帧回归修复：恢复"锁外做重活、锁内只写共享状态"的
        //   基线时序。上一版"进入即 std::unique_lock 全程持锁 + 实例校验"有两个
        //   致命问题，正是"airplay 连上后解码器零帧输出"的直接来源：
        //     ① `if (codec != self->codec_) return;`：SDK 头文件只注明回调首参是
        //        "OH_AVCodec instance"，**并未保证**它等于 OH_VideoDecoder_CreateByName
        //        的返回值。真机上二者不等时，每一次合法输出回调都被这条拦掉，
        //        outputs/pixels 恒为 0 —— 必然零帧。删除。
        //     ② 全程持锁做 3MB 像素拷贝，还与解码线程 push / 喂帧回调抢同一把
        //        mutex_，改变了基线已验证能出画面的回调时序。
        //   现结构：锁外读 buffer 属性 / 拷像素 / 归还缓冲；锁内只写 self 的
        //   decoded_ 与计数；通知宿主在解锁后。保留两条已验证修复：
        //     · FreeOutputBuffer 用回调首参 codec —— 旧实例 index 还给旧实例，
        //       天然不串到重建后的新实例（重建后零帧的另一根因）。
        //     · notify_frame_available() 解锁后调用 —— 断开与 im_stop_capture
        //       "持 capture_mutex 析构解码器拿 mutex_" 的 ABBA 环。
        OH_AVCodecBufferAttr attr{};
        if (OH_AVBuffer_GetBufferAttr(buffer, &attr) != AV_ERR_OK) {
            // 取不到属性也得把输出缓冲还回去，否则输出环卡死。用首参 codec 归还。
            if (codec != nullptr) OH_VideoDecoder_FreeOutputBuffer(codec, index);
            return;
        }

        // 宽高是持锁路径会改写的成员，锁外裸读是数据竞争。锁内快照两个整数，
        // 随后整段像素处理在锁外用快照值。
        std::uint32_t width = 0;
        std::uint32_t height = 0;
        {
            std::scoped_lock lock(self->mutex_);
            width = self->decoded_width_ != 0 ? self->decoded_width_ : self->format_.width;
            height = self->decoded_height_ != 0 ? self->decoded_height_ : self->format_.height;
        }

        bool notify_frame = false;
        const bool end_of_stream = (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;

        std::vector<std::uint8_t> pixels;
        std::int32_t stride = 0;
        if (!end_of_stream && attr.size > 0 && width != 0 && height != 0) {
            const auto needed = detail::checked_nv12_buffer_size(width, height);
            if (needed && static_cast<std::uint32_t>(attr.size) >= *needed) {
                const std::uint8_t* address = OH_AVBuffer_GetAddr(buffer);
                if (address != nullptr) {
                    // 行距推导：硬件解码器的输出缓冲常按 16/32/64 对齐行距
                    // （NV12 size = stride × height × 3/2）。attr.size 紧凑相等时
                    // 直接整块拷；更大时按行拷——不处理的话画面会斜着裂开。
                    std::uint32_t stride_bytes = width;
                    // ★★ native buffer 报的 stride 是**权威值**，必须优先于任何推导。
                    //   开低延迟后解码器会把输出缓冲布局从紧致（stride==width）
                    //   换成按 16/32/64 对齐（stride>width），而 attr.size 报的是
                    //   逻辑大小（== w*h*3/2，不含对齐 padding）——那正是 v1.0.59
                    //   撤回低延迟的根因：当年靠 attr.size 反推 stride，布局一换
                    //   就推不出来，UV 拷到 Y 平面尾部 ⇒ 绿屏/颜色全错。现在有
                    //   真值来源，低延迟与"颜色对"不再互斥。
                     bool stride_from_native = false;
#if IM_HAVE_OHOS_NATIVE_WINDOW
                    {
                        OH_NativeBuffer* nativeBuffer = OH_AVBuffer_GetNativeBuffer(buffer);
                        if (nativeBuffer != nullptr) {
                            OH_NativeBuffer_Config config{};
                            OH_NativeBuffer_GetConfig(nativeBuffer, &config);
                            // 合理性上下界：stride 不可能小于宽度（NV12 的 Y 行至
                            // 少装得下一行像素），也不该大到离谱——按 4 倍宽度封顶，
                            // 防止个别设备报野值把下面的读取量撑爆。
                            // 两侧都提到 int64 再比：config.stride 的符号性随 SDK
                            // 版本变化（有符号/无符号都见过），直接比会踩
                            // -Wsign-compare，而且负数会被无符号提升成天文数字。
                            const std::int64_t native_stride =
                                static_cast<std::int64_t>(config.stride);
                            if (native_stride >= static_cast<std::int64_t>(width) &&
                                native_stride <= static_cast<std::int64_t>(width) * 4) {
                                // ★★ 6.3-3A：用 config.size 校验 native stride 读取上界。
                                //   config.size 是物理容量（含对齐 padding），attr.size
                                //   是逻辑大小（不含 padding），后者兜不住前者的越界读。
                                //   公式：Y 平面 stride*height + UV 平面 stride*((h+1)/2)
                                //   <= config.size；不满足则退回紧致行距。
                                //   config.size == 0 时保持现状（API 不支持，记录一次诊断）。
                                const std::uint64_t config_size =
                                    native_buffer_capacity(config, 0);
                                if (config_size > 0) {
                                    const std::uint64_t uv_rows =
                                        static_cast<std::uint64_t>((height + 1u) / 2u);
                                    const std::uint64_t needed_bytes =
                                        static_cast<std::uint64_t>(native_stride) *
                                            static_cast<std::uint64_t>(height) +
                                        static_cast<std::uint64_t>(native_stride) * uv_rows;
                                    if (needed_bytes <= config_size) {
                                        stride_bytes = static_cast<std::uint32_t>(native_stride);
                                        stride_from_native = true;
                                    } else {
                                        // stride 越界，退回紧致行距（宁可画面错位，不越界）
                                        logging::write(logging::Level::Warning, "decoder",
                                            "native stride exceeds buffer capacity, falling back to tight stride");
                                    }
                                } else {
                                    // config.size == 0：API 不支持查询，按原生 stride 放行；
                                    // 此处像素正常拷贝上屏，不计入 output_too_small（误报丢帧）。
                                    stride_bytes = static_cast<std::uint32_t>(native_stride);
                                    stride_from_native = true;
                                }
                            }
                            OH_NativeBuffer_Unreference(nativeBuffer);
                        }
                    }
#endif
                    if (!stride_from_native) {
                        // 拿不到 native buffer（软解档、或未链接 native_window）：
                        // 退回从 attr.size 反推。这条路在低延迟下必然失效，所以
                        // 推不出来就自愈关掉低延迟——与 v1.0.59 的处置一致，只是
                        // 现在只有"确实推不出来"时才付这个代价，不再是常态。
                        if (height > 0) {
                            const std::uint32_t derived =
                                static_cast<std::uint32_t>(attr.size) / (height * 3u / 2u);
                            if (derived >= width) {
                                stride_bytes = derived;
                            } else if (self->low_latency_) {
                                self->low_latency_ = false;
                                self->low_latency_persistently_disabled_ = true;
                                Diag().low_latency_disabled.fetch_add(1, std::memory_order_relaxed);
                                self->strategy_restart_requested_ = true;
                                logging::write(logging::Level::Warning, "decoder",
                                    "stride derivation failed (derived < width), disabling low-latency to avoid chroma corruption");
                            }
                        }
                        // ★ 行距自检**只对推导值生效**。推导值本身是从 attr.size
                        //   反推的，stride 一旦被高估，真正要读的
                        //   `stride × height × 3/2` 就会超过 attr.size
                        //   （810×1440 配 stride 1024 ⇒ 多读 462KB，堆越界）。
                        //   attr.size 报的是逻辑大小、可能不含对齐 padding，这条
                        //   不能指望它兜住。不成立就退回紧致行距：宁可画面错位，
                        //   也不能越界读。
                        //
                        //   ★★ 这条**绝不能**套到 native buffer 给的真值上：
                        //   真值的对齐 padding 本来就不在 attr.size 里，套上去会
                        //   把正确的 stride 抹掉，等于又把低延迟的收益退回去。
                        if (stride_bytes != width &&
                            static_cast<std::uint64_t>(stride_bytes) *
                                static_cast<std::uint64_t>(height) * 3ull / 2ull >
                                static_cast<std::uint64_t>(attr.size)) {
                            stride_bytes = width;
                        }
                    }

                    // ★ 2026-10-02 延迟专项（两处都在"收包→上屏"的关键路径上）：
                    //
                    //   ① 不再用 resize()。vector<uint8_t>::resize() 是**值初始化**，
                    //      要先 memset 一遍整块（1080p 约 3MB），紧接着又被下面的
                    //      拷贝整体覆盖 —— 等于每帧多写一趟 3MB 内存。改成
                    //      reserve + 直接拷入，一次分配、一次写入。
                    //
                    //   ② stride 与 width 相等时（多数硬件解码器的实际情形）Y/UV
                    //      各**一次**整块 memcpy 就够。原写法无条件逐行拷贝，1080p
                    //      每帧要做 1080 + 540 = 1620 次 memcpy 调用；60fps 下是
                    //      每秒近十万次函数调用，纯属加在这条路上的税。
                    const std::size_t luma_bytes =
                        static_cast<std::size_t>(width) * height;
                    const std::uint8_t* src_y = address;
                    const std::uint8_t* src_uv = address + static_cast<std::size_t>(stride_bytes) * height;

                    if (stride_bytes == width) {
                        pixels.assign(src_y, src_y + luma_bytes);
                        pixels.insert(pixels.end(), src_uv, src_uv + luma_bytes / 2);
                    } else {
                        pixels.resize(*needed);
                        std::uint8_t* dst = pixels.data();
                        for (std::uint32_t row = 0; row < height; ++row) {
                            std::memcpy(dst + static_cast<std::size_t>(row) * width,
                                src_y + static_cast<std::size_t>(row) * stride_bytes, width);
                        }
                        std::uint8_t* dst_uv = dst + luma_bytes;
                        for (std::uint32_t row = 0; row < (height + 1u) / 2u; ++row) {
                            std::memcpy(dst_uv + static_cast<std::size_t>(row) * width,
                                src_uv + static_cast<std::size_t>(row) * stride_bytes, width);
                        }
                    }
                    stride = static_cast<std::int32_t>(width);
                }
            } else {
                Diag().output_too_small.fetch_add(1, std::memory_order_relaxed);
            }
        }
        // 锁外归还输出缓冲：用回调首参 codec（各回各家），既不串到重建后的新
        // 实例，也避免持锁调 FreeOutputBuffer 与同步回调重入抢锁。
        if (codec != nullptr) {
            (void)OH_VideoDecoder_FreeOutputBuffer(codec, index);
        }

        Diag().output_callbacks.fetch_add(1, std::memory_order_relaxed);
        Diag().last_output_attr_size.store(attr.size, std::memory_order_relaxed);
        Diag().last_output_width.store(width, std::memory_order_relaxed);
        Diag().last_output_height.store(height, std::memory_order_relaxed);

        // ★ 2026-10-02：只有**真正交出像素**才算"这一档能用"。
        //   以前任何输出回调（含 attr.size 不足被丢的 output_too_small、含 EOS）
        //   都自增 outputs_since_create_，而策略链判据正是
        //   `outputs_since_create_ != 0 就停止切换` —— 于是一个只会吐空帧的
        //   坏档位会被当成"成功"，链永远卡在上面不再往下试（档 2/3 永不使用）。
        //   判据必须与"有没有画面"同维度，否则策略链在测一个它不该测的东西。
        // ★ 2026-10-05（1.0.57）：**坏像素不算"出像素"**。
        //   以前的判据只有"回调有没有像素"，一个只会吐绿屏帧的档位会被当成
        //   可用档位，策略链永不推进 —— 用户就只能对着绿屏干看着。现在废帧不进
        //   outputs_/pixels_ 计数，策略链会照常往下试；同时由
        //   on_chroma_empty_locked 判断要不要直接关掉低延迟模式重建。
        // 【锁内】只写 self 的共享状态：decoded_ / 计数 / 策略链标志 / 条件变量。
        // 上面像素处理全程锁外，这里不能裸写这些成员，故重新取锁。
        {
        std::scoped_lock lock(self->mutex_);
        const bool usable_pixels = !pixels.empty() &&
            !chroma_plane_all_zero(pixels, width, height);
        if (!pixels.empty() && !usable_pixels) {
            self->on_chroma_empty_locked();
        }
        if (usable_pixels) {
            self->chroma_empty_streak_ = 0;
            ++self->outputs_since_create_;
            ++self->pixels_since_create_;
        }
        if (usable_pixels) {
            DecodedFrame frame;
            frame.width = width;
            frame.height = height;
            frame.stride = stride;
            frame.timestamp_100ns = attr.pts * 10; // us → 100ns
            frame.received_at = std::chrono::steady_clock::now();
            frame.pixel_format = PixelFormat::Nv12;
            frame.color = self->format_.color;
            frame.nv12 = std::move(pixels);
            self->decoded_.push_back(std::move(frame));
            // ★ 2026-10-05（1.0.55）：产出节奏 EMA（微秒）—— 两次"真出像素"
            //   之间的间隔。1.0.55 起它取代了旧的"阻塞等输出等了多久"：那个数
            //   含等待上限、不是解码耗时；改成非阻塞取帧后没有等待可量，改为量
            //   真实产出间隔，才是"解码器多久吐一帧"（≈ 解码能力上限）。
            {
                const auto now = std::chrono::steady_clock::now();
                const std::int64_t now_us =
                    std::chrono::duration_cast<std::chrono::microseconds>(
                        now.time_since_epoch()).count();
                const std::int64_t prev_us = self->last_output_us_.exchange(now_us,
                    std::memory_order_relaxed);
                if (prev_us != 0 && now_us > prev_us) {
                    const std::uint64_t interval =
                        static_cast<std::uint64_t>(now_us - prev_us);
                    const std::uint64_t prev =
                        Diag().sw_decode_us.load(std::memory_order_relaxed);
                    Diag().sw_decode_us.store(prev == 0
                        ? interval : (prev * 7 + interval) / 8,
                        std::memory_order_relaxed);
                }
            }
            Diag().output_with_pixels.fetch_add(1, std::memory_order_relaxed);
            notify_frame = true;
        } else {
            Diag().output_no_pixels.fetch_add(1, std::memory_order_relaxed);
        }
        if (end_of_stream) self->drain_complete_ = true;
        self->output_ready_.notify_all();
        } // scoped_lock 析构 ⇒ 释放 mutex_

        // ★ 通知宿主必须在解锁之后：notify_frame_available() 要拿 capture_mutex，
        //   而 im_stop_capture() 是"持 capture_mutex → 析构会话 → 析构解码器
        //   （拿 mutex_）"。若持着 mutex_ 去拿 capture_mutex 就是 ABBA，点
        //   "停止投屏"时正好有输出回调在跑会卡死。先放开再通知，环就断了。
        if (notify_frame) {
            ohos_bridge::notify_frame_available();
        }
    }

  mutable std::mutex mutex_;
  std::condition_variable output_ready_;
  // 上一次"真出像素"的时刻（steady_clock µs），用来算产出间隔（见 OnNewOutputBuffer）
  std::atomic<std::int64_t> last_output_us_{0};

    OH_AVCodec* codec_{};
    /** 被摘下来、等锁外销毁的旧实例（见 retire_codec_locked）。 */
    std::vector<OH_AVCodec*> retired_codecs_;
    OH_AVBuffer* input_buffer_{};
    std::uint32_t input_index_{};
    bool have_input_buffer_{};
#if IM_HAVE_OHOS_NATIVE_WINDOW
    OHNativeWindow* output_surface_{};
#endif
    // 当前这个解码器实例已成功推入的帧数。用来判定"本实例的首帧"——首帧必须
    // 带上 in-band 参数集（SPS/PPS），否则解码器无从得知编码参数。
    std::uint64_t pushed_to_codec_{};

    coremedia::FormatDescription format_{};
    // AirPlay 直推入口使用：整段 Annex-B（SPS/PPS 含起始码）作为 Codec Config，
    // 跳过 build_codec_config 的 FormatDescription 解析。
    std::vector<std::uint8_t> codec_config_override_;
    bool have_codec_config_override_{false};
    // SPS 解析出的双套尺寸（编码 16 对齐 / crop 后显示），供策略链按档切换。
    std::uint32_t enc_width_{};
    std::uint32_t enc_height_{};
    std::uint32_t disp_width_{};
    std::uint32_t disp_height_{};
    DecoderStrategy strategy_{DecoderStrategy::HwEncSize};
    // ★ 低延迟模式开关（1.0.57，绿屏自愈）：true = configure 时设
    //   OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY。一旦确认这面机器上开着它出来的帧
    //   UV 全零（= 纯绿），就永久关掉并按同一档重建解码器 —— 用户在绿屏里干等
    //   没有任何意义。默认开：它是 1.0.55 对照上游补的那条，先试才有收益。
    // ★ 2026-10-05 撤回（1.0.59）：v1.0.55 默认开 `OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY`
    //   是为了兑现"上游禁帧重排 ≈233ms 收益"的对照结论。本机发现开它后**色彩错了**：
    //   硬件解码器输出缓冲布局由"紧致（stride==width）"变成"带字节对齐
    //   （stride>width）"，而 attr.size 报的是逻辑大小（== w*h*3/2），下面那条
    //   stride 反推的判据 `attr.size != *needed` 不成立 ⇒ stride_bytes 默认取 width
    //   ⇒ UV 拷到 Y 平面尾部，色彩全错。
    //
    //   v1.0.57 的 chroma 全零判据救不到这种情况 —— UV 不是恰好全零（填充区有
    //   残留），所以判据放行；结果是"色彩全错的画面"，不是"绿屏"。"颜色不对"
    //   是用户报的现象，"画面全绿"是判据要抓的极端特例，两者本质同源。
    //
    //   撤回 v1.0.55 的低延迟开关；保留 v1.0.55 的非阻塞取帧（那是另一条独立
    //   改动）。代价：v1.0.55 测得的 ≈233ms 周期性滞后恢复，延迟回到 250-300ms 量级，
    //   与"颜色对"二选一。先要颜色对。
    //
        // ★★ 2026-10-29 回退为 false：2026-10-23 曾改成 true，随后真机即报
        //   "AirPlay 连上后解码器零帧输出"。该开关 @since 12、会改变硬解输出缓冲的
        //   提供方式，而当前 SDK 上它的实际行为未在真机验证过；基线（能稳定出画面）
        //   恒为 false。低延迟是性能优化，先让画面出来；出帧稳定后再单独评估。
        //   注：stride 真值分支、ABBA 解锁等真正的正确性修复不受影响，继续保留。
        bool low_latency_{true};
    bool low_latency_persistently_disabled_{false};
    // 硬解档"关低延迟同档重试"只做一次的闸门（防止无限重建），见
    // maybe_switch_strategy_locked；configure_annex_b 时随新流重置。
    bool hw_ll_retry_done_{false};
    std::uint32_t chroma_empty_streak_{0};
    // 由输出回调置位、由 decode_common（解码线程）执行 —— **绝不在解码器的回调
    // 里销毁解码器自己**，那等于在人家函数栈还没返回时拆地基。
    bool strategy_restart_requested_{false};
    bool strategy_chain_active_{false};
    bool codec_changed_{false};
    bool waiting_for_random_access_{false};
    std::int64_t wait_random_access_start_ms_{0};
    std::uint32_t frames_since_create_{0};
    std::uint32_t outputs_since_create_{0};
    // ★ 只有真正交出像素的输出数。策略链判据用它（而不是 outputs_since_create_）
    //   ——"解码器有回调"与"解码器能出画面"是两个维度，必须分开量。
    std::uint32_t pixels_since_create_{0};
    std::uint32_t fps_numerator_{60};
    std::uint32_t fps_denominator_{1};
    std::uint32_t decoded_width_{};
    std::uint32_t decoded_height_{};
    std::uint64_t generation_{};

    std::deque<PendingInput> pending_input_;
    std::vector<DecodedFrame> decoded_;
    bool failed_{};
    bool stopping_{};
    bool draining_{};
    bool drain_complete_{};
    DecoderPreference preference_{DecoderPreference::Auto};
    DecoderAcceleration acceleration_{DecoderAcceleration::Unknown};
};

#else // !IM_HAVE_OHOS_AVCODEC

// 该 SDK 未提供 AVCodec：构造即明确失败，不做"能构造但不能解码"的假象。
class OhosVideoDecoder final : public IVideoDecoder {
public:
    explicit OhosVideoDecoder(DecoderPreference preference) : preference_(preference) {
        throw std::runtime_error(
            "该 SDK 未提供 AVCodec（multimedia/player_framework/native_avcodec_videodecoder.h）");
    }
    void configure(const coremedia::FormatDescription&, std::uint32_t = 60,
        std::uint32_t = 1) override {}
    std::vector<DecodedFrame> decode(std::span<const std::uint8_t>, std::int64_t,
        std::int64_t) override {
        return {};
    }
    std::vector<DecodedFrame> drain() override { return {}; }
    void flush() override {}
    [[nodiscard]] DecoderPreference preference() const noexcept override { return preference_; }
    [[nodiscard]] std::string_view selected_decoder_name() const noexcept override { return "unavailable"; }
    [[nodiscard]] DecoderAcceleration decoder_acceleration() const noexcept override { return DecoderAcceleration::Unknown; }
    [[nodiscard]] bool selected_decoder_is_hardware() const noexcept override { return false; }
    [[nodiscard]] PixelFormat output_pixel_format() const noexcept override { return PixelFormat::Nv12; }

private:
    DecoderPreference preference_;
};

#endif

std::unique_ptr<IVideoDecoder> make_ohos_video_decoder(DecoderPreference preference) {
    return std::make_unique<OhosVideoDecoder>(preference);
}

// ── 给 AirPlay 接收端宿主用的诊断接口 ──────────────────────────────────────
//
// 鸿蒙 OH_VideoDecoder 的错误回调是 static 函数，没法直接注入"通知宿主"的回调。
// 这里把计数暴露成 C 函数，OhosAirPlayReceiver 每次 im_airplay_get_stats 都主动读
// 一次。计数本身由 OnError（同步）推进，原子 relaxed 就够。
//
// 同步性：当 OnError 触发时 g_video_decoder_error_total 已经 +1，但解码器内部的
// failed_/decoded_ 状态也已经在同一把 mutex 下改好。宿主读计数时不一定能
// 看到"对应的 decoded_.empty()"，不过 UI 上只需要"错误数 > 0 ⇒ 立刻报错"，
// 不需要精同步。
extern "C" std::uint64_t im_video_decoder_errors() {
    return g_video_decoder_error_total.load(std::memory_order_relaxed);
}

// 取出并清零"请宿主进入等 IDR"的请求位（exchange 语义）。
//
// ★ 为什么必须消费即清，而不是让宿主直接读 needs_idr：这是个**请求位**，
//   每帧都会读到。若不清零，解码线程每处理一帧都会重复触发一次
//   "清队列 + 等 IDR"，等于把流锁死在等待态、永远等不到能推进的那一帧。
extern "C" std::uint64_t im_video_decoder_take_needs_idr() {
    return Diag().needs_idr.exchange(0, std::memory_order_relaxed);
}

extern "C" void im_video_decoder_set_codec(uint32_t codec, uint32_t switches) {
    Diag().current_codec.store(codec, std::memory_order_relaxed);
    Diag().codec_switches.store(switches, std::memory_order_relaxed);
}

extern "C" void im_video_decoder_set_idr_stats(int64_t last_ms, int64_t interval_ms) {
    Diag().last_idr_ms.store(last_ms, std::memory_order_relaxed);
    Diag().idr_interval_ms.store(interval_ms, std::memory_order_relaxed);
}

extern "C" void im_video_decoder_diag(iPhoneMirror::media::DecoderDiagSnapshot* out) {
    if (out == nullptr) return;
    const DecoderDiag &d = Diag();
    out->pushed_inputs        = d.pushed_inputs.load(std::memory_order_relaxed);
    out->output_callbacks     = d.output_callbacks.load(std::memory_order_relaxed);
    out->output_with_pixels   = d.output_with_pixels.load(std::memory_order_relaxed);
    out->output_no_pixels     = d.output_no_pixels.load(std::memory_order_relaxed);
    out->output_too_small     = d.output_too_small.load(std::memory_order_relaxed);
    out->input_too_large      = d.input_too_large.load(std::memory_order_relaxed);
    out->sps_parse_failures   = d.sps_parse_failures.load(std::memory_order_relaxed);
    out->last_attr_size       = d.last_output_attr_size.load(std::memory_order_relaxed);
    out->last_out_width       = d.last_output_width.load(std::memory_order_relaxed);
    out->last_out_height      = d.last_output_height.load(std::memory_order_relaxed);
    out->last_cfg_width       = d.last_config_width.load(std::memory_order_relaxed);
    out->last_cfg_height      = d.last_config_height.load(std::memory_order_relaxed);
    out->last_sps_enc_width   = d.last_sps_enc_width.load(std::memory_order_relaxed);
    out->last_sps_enc_height  = d.last_sps_enc_height.load(std::memory_order_relaxed);
    out->last_sps_disp_width  = d.last_sps_disp_width.load(std::memory_order_relaxed);
    out->last_sps_disp_height = d.last_sps_disp_height.load(std::memory_order_relaxed);
    out->last_stream_width    = d.last_onstream_width.load(std::memory_order_relaxed);
    out->last_stream_height   = d.last_onstream_height.load(std::memory_order_relaxed);
    out->first_input_b0_3     = d.first_input_b0_3.load(std::memory_order_relaxed);
    out->first_input_b4_7     = d.first_input_b4_7.load(std::memory_order_relaxed);
    out->strategy             = d.strategy.load(std::memory_order_relaxed);
    out->strategy_switches    = d.strategy_switches.load(std::memory_order_relaxed);
    out->idr_frames           = d.idr_frames.load(std::memory_order_relaxed);
    out->sync_flagged         = d.sync_flagged.load(std::memory_order_relaxed);
    out->inband_param_sets    = d.inband_param_sets.load(std::memory_order_relaxed);
    out->push_failures        = d.push_failures.load(std::memory_order_relaxed);
    out->last_push_error      = d.last_push_error.load(std::memory_order_relaxed);
    out->setattr_failures     = d.setattr_failures.load(std::memory_order_relaxed);
    out->last_input_size      = d.last_input_size.load(std::memory_order_relaxed);
    out->input_capacity       = d.input_capacity.load(std::memory_order_relaxed);
    out->config_head_b0_3     = d.config_head_b0_3.load(std::memory_order_relaxed);
    out->config_head_b4_7     = d.config_head_b4_7.load(std::memory_order_relaxed);
    out->configures           = d.configures.load(std::memory_order_relaxed);
    out->pending_overflow     = d.pending_overflow.load(std::memory_order_relaxed);
    out->fill_peak            = d.fill_peak.load(std::memory_order_relaxed);
    out->needs_idr            = d.needs_idr.load(std::memory_order_relaxed);
    out->sw_decode_us         = d.sw_decode_us.load(std::memory_order_relaxed);
    out->chroma_empty_frames  = d.chroma_empty_frames.load(std::memory_order_relaxed);
    out->low_latency_disabled = d.low_latency_disabled.load(std::memory_order_relaxed);
    out->current_codec        = d.current_codec.load(std::memory_order_relaxed);
    out->codec_switches       = d.codec_switches.load(std::memory_order_relaxed);
    out->nal_vps              = d.nal_vps.load(std::memory_order_relaxed);
    out->nal_hevc_sps         = d.nal_hevc_sps.load(std::memory_order_relaxed);
    out->nal_hevc_pps         = d.nal_hevc_pps.load(std::memory_order_relaxed);
    out->last_reconfig_reason = d.last_reconfig_reason.load(std::memory_order_relaxed);
    out->last_idr_ms          = d.last_idr_ms.load(std::memory_order_relaxed);
    out->idr_interval_ms      = d.idr_interval_ms.load(std::memory_order_relaxed);
    {
        std::lock_guard<std::mutex> name_lock(g_decoder_name_mutex);
        std::snprintf(out->decoder_name, sizeof(out->decoder_name), "%s",
            g_decoder_name.c_str());
    }
}

} // namespace iPhoneMirror::media
