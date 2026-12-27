// SPDX-License-Identifier: GPL-3.0-only
//
#pragma once
#include <cstdint>
namespace iPhoneMirror {
constexpr std::uint32_t MaxTouchSlots = 5;
constexpr std::uint32_t MaxKeyboardUsages = 30;

enum class ReverseControlState : std::int32_t {
    Idle = 0,
    Connecting = 1,
    Ready = 2,
    Error = 3,
};

struct TouchPoint {
    std::int32_t pointerId;
    char action[8];
    float normalizedX;
    float normalizedY;
};

struct ReverseControlStatus {
    std::uint32_t struct_size;
    std::uint32_t api_version;
    std::int32_t state;
    wchar_t lastErrorCode[64];
    wchar_t lastErrorMessage[192];
};
}
