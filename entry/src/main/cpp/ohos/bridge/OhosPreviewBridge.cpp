// SPDX-License-Identifier: GPL-3.0-only
//
#include "Renderer/D3D11PreviewRenderer.h"
#include "Renderer/FrameGenerator.h"
#include "OhosPreviewRenderer.h"
#include "OhosCaptureBridge.h"

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <mutex>
#include <thread>

namespace iPhoneMirror::ohos_bridge {
namespace {
std::mutex g_frame_mu;
std::condition_variable g_frame_cv;
std::shared_ptr<const media::DecodedFrame> g_latest_frame;
}

std::shared_ptr<const media::DecodedFrame> latest_render_frame() {
    std::lock_guard lock(g_frame_mu);
    return g_latest_frame;
}
void notify_frame_available() {
    g_frame_cv.notify_all();
}
bool wait_frame_available(std::chrono::milliseconds timeout) {
    std::unique_lock lock(g_frame_mu);
    return g_frame_cv.wait_for(lock, timeout, [] { return false; }) || true;
}
void publish_bridge_frame(std::shared_ptr<const media::DecodedFrame> frame) {
    {
        std::lock_guard lock(g_frame_mu);
        g_latest_frame = std::move(frame);
    }
    notify_frame_available();
}
} // namespace iPhoneMirror::ohos_bridge

namespace iPhoneMirror::renderer {

namespace {
std::atomic<bool> g_frame_runtime{false};
}

struct D3D11PreviewRenderer::Impl {
    FrameProvider provider;
    std::atomic<bool> stop{false};
    std::atomic<std::uint32_t> max_fps{60};
    std::atomic<std::uint32_t> interp_mode{0};
    std::atomic<int> rotation{0};
    std::atomic<double> fps{-1.0};
    OutputDiagnostics diag{};
    std::mutex perf_mu;
    PreviewPerfSnapshot perf{};
    std::thread pump;

    Impl(FrameProvider p) : provider(std::move(p)) {}
    void run_pump() {
        using clock = std::chrono::steady_clock;
        auto next = clock::now();
        std::uint64_t count = 0;
        auto win = clock::now();
        while (!stop.load(std::memory_order_relaxed)) {
            auto cap = max_fps.load();
            int interval_ms = cap == 0 ? 16 : static_cast<int>(std::max(2u, 1000u / cap));
            if (provider) {
                try {
                    if (auto frame = provider()) {
                        if (!frame->presentation_skipped) {
                            ohos_bridge::publish_bridge_frame(frame);
                            // OhosPreviewRenderer::present 按值移动投递，渲染器丢旧帧保低延迟
                            media::DecodedFrame copy = *frame;
                            media::OhosPreviewRenderer::instance().present(std::move(copy));
                            ++count;
                        }
                    }
                } catch (...) {
                    // provider 生命周期结束时安全退出
                    break;
                }
            }
            if (std::chrono::duration_cast<std::chrono::milliseconds>(clock::now() - win).count() >= 1000) {
                fps.store(static_cast<double>(count) * 1000.0 /
                    std::max(1LL, static_cast<long long>(std::chrono::duration_cast<std::chrono::milliseconds>(clock::now() - win).count())));
                count = 0; win = clock::now();
            }
            next += std::chrono::milliseconds(interval_ms);
            std::this_thread::sleep_until(next);
            if (clock::now() - next > std::chrono::milliseconds(200)) next = clock::now();
        }
    }
};

D3D11PreviewRenderer::D3D11PreviewRenderer(HWND window, FrameProvider provider)
    : impl_(std::make_unique<Impl>(std::move(provider))) {
    if (window != nullptr) {
        media::OhosPreviewRenderer::instance().attach(static_cast<std::uint64_t>(reinterpret_cast<std::uintptr_t>(window)));
    }
    impl_->pump = std::thread([this] { impl_->run_pump(); });
}
D3D11PreviewRenderer::~D3D11PreviewRenderer() {
    impl_->stop.store(true);
    if (impl_->pump.joinable()) impl_->pump.join();
}
void D3D11PreviewRenderer::request_refresh() noexcept {}
void D3D11PreviewRenderer::clear() noexcept { ohos_bridge::publish_bridge_frame(nullptr); }
std::uint32_t D3D11PreviewRenderer::active_interpolation_mode() const noexcept { return impl_->interp_mode.load(); }
void D3D11PreviewRenderer::set_interpolation(std::uint32_t, std::uint32_t mode, std::uint32_t, std::uint32_t) noexcept {
    // 补帧（RIFE/DLSS/FSR）依赖 Windows Direct3D 12，鸿蒙如实报不支持（mode=8 Unavailable）
    impl_->interp_mode.store(mode == 0 ? 0u : 8u);
}
std::uint32_t D3D11PreviewRenderer::interpolation_target() const noexcept { return 0; }
void D3D11PreviewRenderer::set_dlss_output(std::weak_ptr<DlssOutput>) noexcept {}
void D3D11PreviewRenderer::set_preview_recording(std::weak_ptr<PreviewRecording>) noexcept {}
double D3D11PreviewRenderer::preview_fps() const noexcept { return impl_->fps.load(); }
std::uint32_t D3D11PreviewRenderer::adapter_capabilities(std::uint32_t) { return 0; }
bool D3D11PreviewRenderer::adapter_info(std::uint32_t, std::uint32_t&, wchar_t*, std::uint32_t) { return false; }
void D3D11PreviewRenderer::set_max_fps(std::uint32_t fps) noexcept { impl_->max_fps.store(fps == 0 ? 60 : fps); }
void D3D11PreviewRenderer::set_render_size_limit(std::uint32_t, std::uint32_t) noexcept {}
void D3D11PreviewRenderer::set_corner_profile(float r, float e) noexcept { media::OhosPreviewRenderer::instance().set_corner_profile(r, e); }
void D3D11PreviewRenderer::set_phone_frame(bool) noexcept {}
void D3D11PreviewRenderer::set_device_frame(std::shared_ptr<const DeviceFrameArtwork>) noexcept {}
int D3D11PreviewRenderer::presented_phone_frame_orientation() const noexcept { return 0; }
void D3D11PreviewRenderer::set_rotation(std::int32_t quarter_turns) noexcept {
    impl_->rotation.store(quarter_turns);
    media::OhosPreviewRenderer::instance().set_rotation(quarter_turns);
}
void D3D11PreviewRenderer::set_opacity(float) noexcept {}
void D3D11PreviewRenderer::set_color_output_preference(media::ColorOutputPreference p) noexcept { impl_->diag.requested_preference = p; }
void D3D11PreviewRenderer::set_image_adjustments(float b, float c, float s, float g) noexcept {
    media::OhosPreviewRenderer::instance().set_image_adjustments(b, c, s, g);
}
OutputDiagnostics D3D11PreviewRenderer::output_diagnostics() const noexcept { return impl_->diag; }
PreviewPerfSnapshot D3D11PreviewRenderer::perf_snapshot() const noexcept { std::lock_guard lock(impl_->perf_mu); return impl_->perf; }
void D3D11PreviewRenderer::reset_perf_snapshot() noexcept { std::lock_guard lock(impl_->perf_mu); impl_->perf = {}; }

namespace detail {
bool has_frame_runtime() { return false; }
bool set_frame_runtime(const wchar_t*) { g_frame_runtime.store(false); return false; }
unsigned query_capabilities(IDXGIAdapter*, bool) { return 0; }
std::unique_ptr<FrameGenerator> create_generator(ID3D11Device*, unsigned, unsigned, unsigned, bool) { return nullptr; }
} // namespace detail

} // namespace iPhoneMirror::renderer
