#pragma once
using LONG_PTR = intptr_t;
using ULONG_PTR = uintptr_t;
// SPDX-License-Identifier: GPL-3.0-only
// OHOS compatibility shim for the subset of Win32 base types and helpers used by
// upstream iPhoneMirror.Core. wchar_t on OHOS/Linux is UTF-32; conversions treat
// each wchar_t as a Unicode code point (surrogates are combined when decoding
// UTF-16 inputs and emitted as code points).

#include <cerrno>
#include <cstdint>
#include <cstring>
#include <cwchar>
#include <cwctype>
#include <strings.h>
#include <string>
#include <string_view>
#include <time.h>
#include <unistd.h>

#define TRUE 1
#define FALSE 0
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define CP_UTF8 65001u
#define CP_ACP 0u
#define MB_ERR_INVALID_CHARS 0x00000008u
#define WC_ERR_INVALID_CHARS 0x00000080u
#define INFINITE 0xFFFFFFFFu
#define WAIT_OBJECT_0 0u
#define WAIT_TIMEOUT 258u
#define WAIT_FAILED 0xFFFFFFFFu
#define ERROR_SUCCESS 0u
#define ERROR_FILE_NOT_FOUND 2u
#define ERROR_NOT_FOUND 1168u
#define ERROR_TIMEOUT 1460u
#define ERROR_CANCELLED 1223u
#define MAX_PATH 260

#define __stdcall
#define __cdecl
#define __fastcall
#ifndef WINAPI
#define WINAPI
#endif

using BOOL = int;
using BYTE = std::uint8_t;
using WORD = std::uint16_t;
using DWORD = std::uint32_t;
using UINT = unsigned int;
using ULONG = unsigned long;
using LONG = std::int32_t;
using LONGLONG = std::int64_t;
using ULONGLONG = std::uint64_t;
using DWORD_PTR = std::uintptr_t;
using ULONG_PTR = std::uintptr_t;
using SIZE_T = std::size_t;
using HANDLE = void*;
using HMODULE = void*;
using HINSTANCE = void*;
using HWND = void*;
using LPVOID = void*;
using LPCVOID = const void*;
using LPSTR = char*;
using LPCSTR = const char*;
using LPWSTR = wchar_t*;
using LPCWSTR = const wchar_t*;
using PUCHAR = unsigned char*;
using UCHAR = unsigned char;

union LARGE_INTEGER {
    struct { DWORD LowPart; LONG HighPart; };
    std::int64_t QuadPart;
};
using PLARGE_INTEGER = LARGE_INTEGER*;

struct GUID { DWORD Data1; WORD Data2; WORD Data3; BYTE Data4[8]; };

#define INVALID_HANDLE_VALUE ((HANDLE)(std::intptr_t)-1)

inline DWORD& _ohos_tls_last_error() { thread_local DWORD v = 0; return v; }
inline DWORD GetLastError() noexcept { return _ohos_tls_last_error() ? _ohos_tls_last_error() : (DWORD)errno; }
inline void SetLastError(DWORD v) noexcept { _ohos_tls_last_error() = v; }

inline void Sleep(DWORD ms) noexcept {
    if (ms == INFINITE) { for (;;) pause(); }
    timespec ts{ (time_t)(ms / 1000), (long)((ms % 1000) * 1000000L) };
    while (nanosleep(&ts, &ts) != 0 && errno == EINTR) {}
}
inline DWORD GetTickCount() noexcept {
    timespec ts{}; clock_gettime(CLOCK_MONOTONIC, &ts);
    return (DWORD)((ts.tv_sec * 1000ULL + ts.tv_nsec / 1000000ULL) & 0xFFFFFFFFULL);
}
inline ULONGLONG GetTickCount64() noexcept {
    timespec ts{}; clock_gettime(CLOCK_MONOTONIC, &ts);
    return (ULONGLONG)(ts.tv_sec * 1000ULL + ts.tv_nsec / 1000000ULL);
}

inline int MultiByteToWideChar(unsigned int code_page, DWORD flags, LPCSTR src, int src_len,
                               LPWSTR dst, int dst_len) {
    (void)code_page;
    if (!src || src_len == 0) { SetLastError(ERROR_SUCCESS); return 0; }
    if (!dst || dst_len == 0) {
        int n = 0; size_t rem = src_len < 0 ? std::strlen(src) : (size_t)src_len;
        const unsigned char* p = (const unsigned char*)src;
        while (rem > 0) {
            if (*p < 0x80) { p += 1; rem -= 1; }
            else if ((*p >> 5) == 0x6 && rem >= 2) { p += 2; rem -= 2; }
            else if ((*p >> 4) == 0xE && rem >= 3) { p += 3; rem -= 3; }
            else if ((*p >> 3) == 0x1E && rem >= 4) { p += 4; rem -= 4; }
            else { p += 1; rem -= 1; }
            n += 1;
        }
        return n;
    }
    int written = 0;
    size_t rem = src_len < 0 ? std::strlen(src) : (size_t)src_len;
    const unsigned char* p = (const unsigned char*)src;
    while (rem > 0 && written < dst_len) {
        uint32_t cp = 0; int adv = 1;
        if (*p < 0x80) { cp = *p; adv = 1; }
        else if ((*p >> 5) == 0x6 && rem >= 2) { cp = ((uint32_t)(p[0] & 0x1F) << 6) | (p[1] & 0x3F); adv = 2; }
        else if ((*p >> 4) == 0xE && rem >= 3) { cp = ((uint32_t)(p[0] & 0x0F) << 12) | ((uint32_t)(p[1] & 0x3F) << 6) | (p[2] & 0x3F); adv = 3; }
        else if ((*p >> 3) == 0x1E && rem >= 4) { cp = ((uint32_t)(p[0] & 0x07) << 18) | ((uint32_t)(p[1] & 0x3F) << 12) | ((uint32_t)(p[2] & 0x3F) << 6) | (p[3] & 0x3F); adv = 4; }
        else { cp = 0xFFFD; adv = 1; }
        dst[written++] = (wchar_t)cp;
        p += adv; rem -= adv;
        if (src_len < 0 && cp == 0) break;
    }
    return written;
}

inline int WideCharToMultiByte(unsigned int code_page, DWORD flags, LPCWSTR src, int src_len,
                               LPSTR dst, int dst_len, LPCSTR def_char, BOOL* used_default) {
    (void)code_page; (void)flags; (void)def_char; (void)used_default;
    if (!src || src_len == 0) { SetLastError(ERROR_SUCCESS); return 0; }
    size_t rem = src_len < 0 ? std::wcslen(src) : (size_t)src_len;
    const wchar_t* p = src;
    auto count_bytes = [](uint32_t cp) -> int {
        if (cp < 0x80) return 1;
        if (cp < 0x800) return 2;
        if (cp < 0x10000) return 3;
        return 4;
    };
    if (!dst || dst_len == 0) {
        int n = 0;
        for (size_t i = 0; i < rem; ++i) n += count_bytes((uint32_t)p[i]);
        return n;
    }
    int written = 0;
    for (size_t i = 0; i < rem && written < dst_len; ++i) {
        uint32_t cp = (uint32_t)p[i];
        unsigned char tmp[4]; int k = 0;
        if (cp < 0x80) { tmp[k++] = (unsigned char)cp; }
        else if (cp < 0x800) { tmp[k++] = (unsigned char)(0xC0 | (cp >> 6)); tmp[k++] = (unsigned char)(0x80 | (cp & 0x3F)); }
        else if (cp < 0x10000) { tmp[k++] = (unsigned char)(0xE0 | (cp >> 12)); tmp[k++] = (unsigned char)(0x80 | ((cp >> 6) & 0x3F)); tmp[k++] = (unsigned char)(0x80 | (cp & 0x3F)); }
        else { tmp[k++] = (unsigned char)(0xF0 | (cp >> 18)); tmp[k++] = (unsigned char)(0x80 | ((cp >> 12) & 0x3F)); tmp[k++] = (unsigned char)(0x80 | ((cp >> 6) & 0x3F)); tmp[k++] = (unsigned char)(0x80 | (cp & 0x3F)); }
        for (int j = 0; j < k && written < dst_len; ++j) dst[written++] = (char)tmp[j];
        if (src_len < 0 && cp == 0) break;
    }
    return written;
}

inline int _stricmp(const char* a, const char* b) { return strcasecmp(a, b); }
inline int _strnicmp(const char* a, const char* b, size_t n) { return strncasecmp(a, b, n); }
inline int _wcsicmp(const wchar_t* a, const wchar_t* b) {
    while (*a && *b) {
        wint_t ca = towlower(*a), cb = towlower(*b);
        if (ca != cb) return (int)ca - (int)cb;
        ++a; ++b;
    }
    return (int)towlower(*a) - (int)towlower(*b);
}
inline int _wcsnicmp(const wchar_t* a, const wchar_t* b, size_t n) {
    for (size_t i = 0; i < n; ++i) {
        wint_t ca = towlower(a[i]), cb = towlower(b[i]);
        if (ca != cb || !a[i] || !b[i]) return (int)ca - (int)cb;
    }
    return 0;
}
inline BOOL CloseHandle(HANDLE) noexcept { return TRUE; }

inline DWORD GetEnvironmentVariableW(LPCWSTR name, LPWSTR buf, DWORD size) noexcept {
    if (!name) return 0;
    char n8[256]; int n = WideCharToMultiByte(CP_UTF8, 0, name, -1, n8, sizeof(n8), nullptr, nullptr);
    if (n <= 0) return 0;
    const char* val = getenv(n8);
    if (!val) return 0;
    DWORD need = (DWORD)(MultiByteToWideChar(CP_UTF8, 0, val, -1, nullptr, 0)) - 1;
    if (!buf || size == 0) return need + 1;
    if (need >= size) return need + 1;
    MultiByteToWideChar(CP_UTF8, 0, val, -1, buf, (int)size);
    return need;
}

// OHOS_WIN32_EXTRA2
#ifndef _TRUNCATE
#define _TRUNCATE ((size_t)-1)
#endif
#ifndef GWL_STYLE
#define GWL_STYLE (-16)
#define GWL_EXSTYLE (-20)
#define WS_EX_NOREDIRECTIONBITMAP 0x00200000L
#endif
inline std::size_t wcsnlen_s(const wchar_t* s, std::size_t max) noexcept { return s ? wcsnlen(s, max) : 0; }
inline DWORD GetCurrentProcessId() noexcept { return (DWORD)getpid(); }
inline BOOL IsWindow(HWND h) noexcept { return h != nullptr; }
inline BOOL IsWindowVisible(HWND h) noexcept { return h != nullptr; }
inline HWND GetForegroundWindow() noexcept { return nullptr; }
inline LONG_PTR GetWindowLongPtrW(HWND, int) noexcept { return 0; }
inline HANDLE GetPropW(HWND, LPCWSTR) noexcept { return nullptr; }
// 命名管道/文件存根：返回失败让 Windows 子进程宿主逻辑如实报不支持
#ifndef GENERIC_READ
#define GENERIC_READ 0x80000000u
#define GENERIC_WRITE 0x40000000u
#define OPEN_EXISTING 3
#define CREATE_ALWAYS 2
#define OPEN_ALWAYS 4
#define FILE_ATTRIBUTE_NORMAL 0x80
#define INVALID_HANDLE_VALUE ((HANDLE)(intptr_t)-1)
#define ERROR_PIPE_BUSY 231u
#define ERROR_FILE_NOT_FOUND 2u
#define ERROR_BROKEN_PIPE 109u
#define ERROR_INVALID_IMAGE_HASH 577u
#define ERROR_ACCESS_DISABLED_BY_POLICY 1260u
#define ERROR_SYSTEM_INTEGRITY_ROLLBACK_DETECTED 294u
#define ERROR_SYSTEM_INTEGRITY_REPUTATION_OFFLINE 295u
#define ERROR_SYSTEM_INTEGRITY_REPUTATION_UNFRIENDLY_FILE 296u
#define ERROR_SYSTEM_INTEGRITY_WHQL_NOT_SATISFIED 297u
#define WC_ERR_INVALID_CHARS 0x80u
#define CREATE_NEW_PROCESS_GROUP 0x00000200u
#define CREATE_NO_WINDOW 0x08000000u
#endif
inline HANDLE CreateFileW(LPCWSTR, DWORD, DWORD, void*, DWORD, DWORD, HANDLE) noexcept { return INVALID_HANDLE_VALUE; }
inline BOOL DeleteFileW(LPCWSTR) noexcept { return FALSE; }
inline BOOL MoveFileExW(LPCWSTR, LPCWSTR, DWORD) noexcept { return FALSE; }
inline BOOL ReadFile(HANDLE, void*, DWORD n, DWORD* read, void*) noexcept { if(read)*read=0; (void)n; return FALSE; }
inline BOOL WriteFile(HANDLE, const void*, DWORD n, DWORD* written, void*) noexcept { if(written)*written=0; (void)n; return FALSE; }
inline BOOL WaitNamedPipeW(LPCWSTR, DWORD) noexcept { return FALSE; }
inline DWORD GetModuleFileNameW(HMODULE, LPWSTR, DWORD) noexcept { return 0; }
struct STARTUPINFOW { DWORD cb{}; };
struct PROCESS_INFORMATION { HANDLE hProcess{}; HANDLE hThread{}; DWORD dwProcessId{}; DWORD dwThreadId{}; };
inline BOOL CreateProcessW(LPCWSTR, LPWSTR, void*, void*, BOOL, DWORD, void*, LPCWSTR, STARTUPINFOW*, PROCESS_INFORMATION*) noexcept { return FALSE; }
inline HANDLE CreateEventW(void*, BOOL, BOOL, LPCWSTR) noexcept { return nullptr; }
inline BOOL SetEvent(HANDLE) noexcept { return FALSE; }
inline DWORD WaitForSingleObject(HANDLE, DWORD) noexcept { return 0x102u; }
inline BOOL TerminateProcess(HANDLE, unsigned int) noexcept { return FALSE; }


// OHOS_WIN32_EXTRA3
#ifndef GA_ROOT
#define GA_ROOT 2
#define INVALID_FILE_ATTRIBUTES ((DWORD)-1)
#define FILE_ATTRIBUTE_DIRECTORY 0x10
#endif
inline void wcsncpy_s(wchar_t* dst, std::size_t dstsz, const wchar_t* src, std::size_t count) noexcept {
    if (!dst || dstsz==0) return;
    std::size_t n = count < dstsz-1 ? count : dstsz-1;
    std::size_t i=0; for(; i<n && src && src[i]; ++i) dst[i]=src[i]; dst[i]=L'\0';
}
inline DWORD GetFileAttributesW(LPCWSTR) noexcept { return INVALID_FILE_ATTRIBUTES; }
inline UINT GetSystemDirectoryW(LPWSTR, UINT) noexcept { return 0; }

inline HWND GetAncestor(HWND h, UINT) noexcept { return h; }
template <std::size_t Size>
inline void wcsncpy_s(wchar_t (&dst)[Size], const wchar_t* src, std::size_t count) noexcept {
    wcsncpy_s(dst, (std::size_t)Size, src, count);
}
inline BOOL IsIconic(HWND) noexcept { return FALSE; }
