// SPDX-License-Identifier: GPL-3.0-only
//
#include "OhosAudioRenderer.h"
#include "Media/CoreMedia.h"
namespace {
std::unique_ptr<iPhoneMirror::audio::IAudioRenderer>* as_h(void* p) {
    return reinterpret_cast<std::unique_ptr<iPhoneMirror::audio::IAudioRenderer>*>(p);
}
}
extern "C" void* ohos_audio_create(const void* fmt, int enabled, float vol) {
    const auto* f = reinterpret_cast<const iPhoneMirror::coremedia::AudioStreamBasicDescription*>(fmt);
    auto r = new std::unique_ptr<iPhoneMirror::audio::IAudioRenderer>(
        iPhoneMirror::audio::make_ohos_audio_renderer(*f, enabled != 0, vol));
    return r;
}
extern "C" void ohos_audio_enqueue(void* h, const std::uint8_t* d, std::size_t n) {
    (*as_h(h))->enqueue(std::span<const std::uint8_t>(d, n));
}
extern "C" void ohos_audio_set_enabled(void* h, int on) { (*as_h(h))->set_enabled(on != 0); }
extern "C" void ohos_audio_set_volume(void* h, float v) { (*as_h(h))->set_volume(v); }
extern "C" void ohos_audio_stop(void* h) { (*as_h(h))->stop(); }
extern "C" void ohos_audio_destroy(void* h) { delete as_h(h); }
extern "C" void ohos_audio_stats(void* h, std::uint64_t* out4) {
    const auto s = (*as_h(h))->stats();
    out4[0] = s.active ? 1 : 0; out4[1] = s.queued_frames; out4[2] = s.rendered_frames; out4[3] = s.dropped_frames + s.underruns;
}
