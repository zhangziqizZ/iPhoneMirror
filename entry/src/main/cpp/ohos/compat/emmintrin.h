// SPDX-License-Identifier: GPL-3.0-only
// Minimal SSE2 intrinsic emulation (16-byte lane ops) for OHOS ARM64.
#pragma once
#include <cstdint>
#include <cstring>

struct __m128i { alignas(16) unsigned char data[16]; };
inline __m128i _mm_loadu_si128(const __m128i* p) noexcept { __m128i r; std::memcpy(r.data, p, 16); return r; }
inline __m128i _mm_set1_epi8(char v) noexcept { __m128i r; for (int i=0;i<16;++i) r.data[i]=(unsigned char)v; return r; }
inline __m128i _mm_set1_epi16(short v) noexcept { __m128i r; std::int16_t* s=(std::int16_t*)r.data; for (int i=0;i<8;++i) s[i]=v; return r; }
inline __m128i _mm_min_epu8(__m128i a, __m128i b) noexcept { __m128i r; for (int i=0;i<16;++i) r.data[i]=a.data[i]<b.data[i]?a.data[i]:b.data[i]; return r; }
inline __m128i _mm_max_epu8(__m128i a, __m128i b) noexcept { __m128i r; for (int i=0;i<16;++i) r.data[i]=a.data[i]>b.data[i]?a.data[i]:b.data[i]; return r; }
inline __m128i _mm_cmpeq_epi8(__m128i a, __m128i b) noexcept { __m128i r; for (int i=0;i<16;++i) r.data[i]=(a.data[i]==b.data[i])?0xFF:0; return r; }
inline __m128i _mm_srli_epi16(__m128i a, int count) noexcept { __m128i r; const std::uint16_t* u=(const std::uint16_t*)a.data; std::uint16_t* o=(std::uint16_t*)r.data; for (int i=0;i<8;++i) o[i]=(std::uint16_t)(u[i]>>count); return r; }
inline __m128i _mm_cmpgt_epi16(__m128i a, __m128i b) noexcept { __m128i r; const std::int16_t* x=(const std::int16_t*)a.data; const std::int16_t* y=(const std::int16_t*)b.data; std::int16_t* o=(std::int16_t*)r.data; for (int i=0;i<8;++i) o[i]=(x[i]>y[i])?-1:0; return r; }
inline __m128i _mm_or_si128(__m128i a, __m128i b) noexcept { __m128i r; for (int i=0;i<16;++i) r.data[i]=a.data[i]|b.data[i]; return r; }
inline int _mm_movemask_epi8(__m128i a) noexcept { int m=0; for (int i=0;i<16;++i) if (a.data[i]&0x80) m|=(1<<i); return m; }

// OHOS_SSE_PS_ADDED
struct __m128 { alignas(16) float f[4]; };
inline __m128 _mm_load_ps(const float* p) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=p[i]; return r; }
inline __m128 _mm_set1_ps(float v) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=v; return r; }
inline __m128 _mm_setzero_ps() noexcept { return _mm_set1_ps(0.0f); }
inline __m128 _mm_add_ps(__m128 a, __m128 b) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=a.f[i]+b.f[i]; return r; }
inline __m128 _mm_sub_ps(__m128 a, __m128 b) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=a.f[i]-b.f[i]; return r; }
inline __m128 _mm_mul_ps(__m128 a, __m128 b) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=a.f[i]*b.f[i]; return r; }
inline __m128 _mm_min_ps(__m128 a, __m128 b) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=a.f[i]<b.f[i]?a.f[i]:b.f[i]; return r; }
inline __m128 _mm_max_ps(__m128 a, __m128 b) noexcept { __m128 r; for(int i=0;i<4;++i) r.f[i]=a.f[i]>b.f[i]?a.f[i]:b.f[i]; return r; }
inline __m128 __m128_from_si(__m128i a) noexcept { __m128 r; for(int i=0;i<4;++i) std::memcpy(&r.f[i], a.data+i*4, 4); return r; }
inline __m128 _mm_cvtepi32_ps(__m128i a) noexcept { __m128 r; const std::int32_t* s=(const std::int32_t*)a.data; for(int i=0;i<4;++i) r.f[i]=(float)s[i]; return r; }
inline __m128i _mm_cvttps_epi32(__m128 a) noexcept { __m128i r; std::int32_t* s=(std::int32_t*)r.data; for(int i=0;i<4;++i) s[i]=(std::int32_t)a.f[i]; return r; }
inline __m128i _mm_setzero_si128() noexcept { __m128i r; std::memset(r.data,0,16); return r; }
inline __m128i _mm_set1_epi32(int v) noexcept { __m128i r; std::int32_t* s=(std::int32_t*)r.data; for(int i=0;i<4;++i) s[i]=v; return r; }
inline __m128i _mm_slli_epi32(__m128i a, int c) noexcept { __m128i r; const std::uint32_t* s=(const std::uint32_t*)a.data; std::uint32_t* o=(std::uint32_t*)r.data; for(int i=0;i<4;++i) o[i]=s[i]<<c; return r; }
inline __m128i _mm_loadl_epi64(const __m128i* p) noexcept { __m128i r=_mm_setzero_si128(); std::memcpy(r.data,p,8); return r; }
inline void _mm_storeu_si128(__m128i* p, __m128i v) noexcept { std::memcpy(p,v.data,16); }
inline __m128i _mm_and_si128(__m128i a, __m128i b) noexcept { __m128i r; for(int i=0;i<16;++i) r.data[i]=a.data[i]&b.data[i]; return r; }
inline __m128i _mm_unpacklo_epi8(__m128i a, __m128i b) noexcept { __m128i r; for(int i=0;i<8;++i){ r.data[2*i]=a.data[i]; r.data[2*i+1]=b.data[i]; } return r; }
inline __m128i _mm_unpacklo_epi16(__m128i a, __m128i b) noexcept { __m128i r; const std::uint16_t* x=(const std::uint16_t*)a.data; const std::uint16_t* y=(const std::uint16_t*)b.data; std::uint16_t* o=(std::uint16_t*)r.data; for(int i=0;i<4;++i){ o[2*i]=x[i]; o[2*i+1]=y[i]; } return r; }
inline __m128i _mm_unpackhi_epi16(__m128i a, __m128i b) noexcept { __m128i r; const std::uint16_t* x=(const std::uint16_t*)a.data; const std::uint16_t* y=(const std::uint16_t*)b.data; std::uint16_t* o=(std::uint16_t*)r.data; for(int i=0;i<4;++i){ o[2*i]=x[i+4]; o[2*i+1]=y[i+4]; } return r; }

inline __m128i _mm_unpacklo_epi32(__m128i a, __m128i b) noexcept { __m128i r; const std::uint32_t* x=(const std::uint32_t*)a.data; const std::uint32_t* y=(const std::uint32_t*)b.data; std::uint32_t* o=(std::uint32_t*)r.data; for(int i=0;i<2;++i){ o[2*i]=x[i]; o[2*i+1]=y[i]; } return r; }
inline __m128i _mm_unpackhi_epi32(__m128i a, __m128i b) noexcept { __m128i r; const std::uint32_t* x=(const std::uint32_t*)a.data; const std::uint32_t* y=(const std::uint32_t*)b.data; std::uint32_t* o=(std::uint32_t*)r.data; for(int i=0;i<2;++i){ o[2*i]=x[i+2]; o[2*i+1]=y[i+2]; } return r; }
inline void _mm_storel_epi64(__m128i* p, __m128i a) noexcept { std::memcpy(p,a.data,8); }
inline __m128i _mm_srli_si128(__m128i a, int imm) noexcept { __m128i r; for(int i=0;i<16;++i) r.data[i]=(i+imm<16)?a.data[i+imm]:0; return r; }

inline __m128i _mm_unpacklo_epi64(__m128i a, __m128i b) noexcept { __m128i r; std::memcpy(r.data,a.data,8); std::memcpy(r.data+8,b.data,8); return r; }
inline __m128i _mm_unpackhi_epi64(__m128i a, __m128i b) noexcept { __m128i r; std::memcpy(r.data,a.data+8,8); std::memcpy(r.data+8,b.data+8,8); return r; }
