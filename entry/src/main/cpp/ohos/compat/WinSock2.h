// SPDX-License-Identifier: GPL-3.0-only
// Minimal Winsock2 -> POSIX socket shim for OHOS.
#pragma once
#include <sys/types.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <poll.h>
#include <sys/ioctl.h>

using SOCKET = int;
#define INVALID_SOCKET (-1)
#define SOCKET_ERROR (-1)
constexpr int SD_SEND = 1;
constexpr int SD_RECEIVE = 0;
constexpr int SD_BOTH = 2;

inline int WSAGetLastError() noexcept { return errno; }
using WSADATA = int;
inline int WSAStartup(unsigned short, void*) noexcept { return 0; }
inline int WSACleanup() noexcept { return 0; }
#ifndef MAKEWORD
#define MAKEWORD(a, b) ((unsigned short)(((unsigned char)(a)) | (((unsigned short)(unsigned char)(b)) << 8)))
#endif

inline int closesocket(SOCKET s) noexcept { return close(s); }
using ioctlsocket_cmd_t = unsigned long;
inline int ioctlsocket(SOCKET s, long cmd, u_long* arg) noexcept { return ioctl(s, (unsigned long)cmd, (void*)arg); }

#define WSAEINVAL EINVAL
#define WSAEWOULDBLOCK EWOULDBLOCK
#define WSAEINPROGRESS EINPROGRESS
#define WSAETIMEDOUT ETIMEDOUT
#define WSAECONNRESET ECONNRESET
#define WSAENOTCONN ENOTCONN
#define WSAESHUTDOWN ESHUTDOWN
#define WSAEISCONN EISCONN
#define WSAEADDRINUSE EADDRINUSE
#define WSAEADDRNOTAVAIL EADDRNOTAVAIL
#define WSAECONNREFUSED ECONNREFUSED
#define WSAECONNABORTED ECONNABORTED
#define WSAEHOSTUNREACH EHOSTUNREACH
#define WSAENETUNREACH ENETUNREACH
#define WSAEAFNOSUPPORT EAFNOSUPPORT
#define WSAEOPNOTSUPP EOPNOTSUPP


inline int getsockopt(SOCKET s, int level, int optname, char* optval, int* optlen) noexcept {
    socklen_t l = optlen ? (socklen_t)*optlen : 0;
    int r = ::getsockopt(s, level, optname, (void*)optval, &l);
    if (optlen) *optlen = (int)l;
    return r;
}
inline int setsockopt(SOCKET s, int level, int optname, const char* optval, int optlen) noexcept {
    return ::setsockopt(s, level, optname, (const void*)optval, (socklen_t)optlen);
}
