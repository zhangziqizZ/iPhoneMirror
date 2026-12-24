# SPDX-License-Identifier: GPL-3.0-only
# iPhoneMirror-ohos (Mirract v1.8.6-pre3) HarmonyOS native build entry.
# Core/ is a verbatim copy of upstream src/Core; platform adaptations live in ohos/ and ohos/bridge/.

cmake_minimum_required(VERSION 3.16)
project(im_core C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(IM_CPP_DIR ${CMAKE_CURRENT_SOURCE_DIR})
set(IM_CORE_DIR ${IM_CPP_DIR}/Core)
set(IM_OHOS_DIR ${IM_CPP_DIR}/ohos)
set(IM_COMPAT_DIR ${IM_OHOS_DIR}/compat)

add_subdirectory(third_party/airplayserver)

# 12 upstream Core translation units compiled verbatim on HarmonyOS.
set(IPHONEMIRROR_CORE_UPSTREAM_SOURCES
    ${IM_CORE_DIR}/src/Capture/CaptureSession.cpp
    ${IM_CORE_DIR}/src/Capture/WirelessCaptureSession.cpp
    ${IM_CORE_DIR}/src/Media/CoreMedia.cpp
    ${IM_CORE_DIR}/src/Media/H264.cpp
    ${IM_CORE_DIR}/src/Media/ScreenContentGeometry.cpp
    ${IM_CORE_DIR}/src/Protocol/Plist.cpp
    ${IM_CORE_DIR}/src/Protocol/QuickTimePacket.cpp
    ${IM_CORE_DIR}/src/Protocol/QuickTimeSession.cpp
    ${IM_CORE_DIR}/src/Transport/Socket.cpp
    ${IM_CORE_DIR}/src/Transport/UsbMuxClient.cpp
    ${IM_CORE_DIR}/src/Device/DeviceManager.cpp
    ${IM_CORE_DIR}/src/CoreApi.cpp
)

# HarmonyOS platform implementations (AVCodec / OHAudio / EGL / USB DDK / mDNS / pairing).
set(IPHONEMIRROR_CORE_OHOS_SOURCES
    ${IM_OHOS_DIR}/OhosAirPlayReceiver.cpp
    ${IM_OHOS_DIR}/OhosAppleUsbDiscovery.cpp
    ${IM_OHOS_DIR}/OhosAudioRenderer.cpp
    ${IM_OHOS_DIR}/OhosCoreDeviceTunnel.cpp
    ${IM_OHOS_DIR}/OhosIosAfc.cpp
    ${IM_OHOS_DIR}/OhosMdnsResponder.cpp
    ${IM_OHOS_DIR}/OhosMediaBackends.cpp
    ${IM_OHOS_DIR}/OhosPairing.cpp
    ${IM_OHOS_DIR}/OhosPairingPki.cpp
    ${IM_OHOS_DIR}/OhosPairingStore.cpp
    ${IM_OHOS_DIR}/OhosPreviewRenderer.cpp
    ${IM_OHOS_DIR}/OhosSharedGpuFrame.cpp
    ${IM_OHOS_DIR}/OhosUsbDdk.cpp
    ${IM_OHOS_DIR}/OhosUsbFdDevice.cpp
    ${IM_OHOS_DIR}/OhosUsbFdTransport.cpp
    ${IM_OHOS_DIR}/OhosUsbMux.cpp
    ${IM_OHOS_DIR}/OhosUsbTransport.cpp
    ${IM_OHOS_DIR}/OhosVideoDecoder.cpp
    ${IM_OHOS_DIR}/OhosHidMessage.cpp
    ${IM_OHOS_DIR}/OhosInputBridge.cpp
)

# Bridge layer for upstream classes whose Windows backends are not compiled on HarmonyOS.
file(GLOB IPHONEMIRROR_OHOS_BRIDGE_SOURCES CONFIGURE_DEPENDS ${IM_OHOS_DIR}/bridge/*.cpp)

add_library(iPhoneMirrorCore STATIC
    ${IPHONEMIRROR_CORE_UPSTREAM_SOURCES}
    ${IPHONEMIRROR_CORE_OHOS_SOURCES}
    ${IPHONEMIRROR_OHOS_BRIDGE_SOURCES}
)

target_include_directories(iPhoneMirrorCore
    PRIVATE
        ${IM_COMPAT_DIR}
        ${IM_CORE_DIR}/include
        ${IM_CORE_DIR}/src
        ${IM_OHOS_DIR}/legacy_include
        ${IM_CPP_DIR}/third_party/libusb/include
        ${IM_CPP_DIR}/third_party/libusb-win32/include
        ${IM_CPP_DIR}/third_party/openssl/include
        ${IM_CPP_DIR}/third_party/airplayserver/lib/include
        ${IM_CPP_DIR}/third_party/airplayserver/lib/lib
        ${IM_CPP_DIR}/third_party/airplayserver
        ${IM_OHOS_DIR}
        ${IM_CPP_DIR}
)

target_compile_options(iPhoneMirrorCore PRIVATE
    -include ${IM_COMPAT_DIR}/ohos_cxx_compat.h
    -finput-charset=UTF-8 -fexec-charset=UTF-8
    -Wno-unknown-pragmas -Wno-deprecated-declarations
)

target_compile_definitions(iPhoneMirrorCore PRIVATE
    IM_PLATFORM_OHOS
    IPHONEMIRROR_CORE_EXPORTS
    IPHONEMIRROR_CORE_VERSION="1.8.6-pre3"
)

target_link_libraries(iPhoneMirrorCore PUBLIC airplay_receiver)

add_library(im_core SHARED ${IM_CPP_DIR}/napi_bridge.cpp)

target_include_directories(im_core PRIVATE
    ${IM_COMPAT_DIR}
    ${IM_CORE_DIR}/include
    ${IM_CORE_DIR}/src
    ${IM_OHOS_DIR}/legacy_include
    ${IM_OHOS_DIR}
    ${IM_CPP_DIR}
    ${IM_CPP_DIR}/third_party/airplayserver
    ${IM_CPP_DIR}/third_party/airplayserver/lib/include
)

target_compile_definitions(im_core PRIVATE
    IM_PLATFORM_OHOS
    IPHONEMIRROR_CORE_VERSION="1.8.6-pre3"
)

target_compile_options(im_core PRIVATE
    -include ${IM_COMPAT_DIR}/ohos_cxx_compat.h
    -finput-charset=UTF-8 -fexec-charset=UTF-8
    -Wno-unknown-pragmas -Wno-deprecated-declarations
)

target_link_libraries(im_core
    iPhoneMirrorCore
    airplay_receiver
    ace_napi.z
    libhilog_ndk.z.so
    libnative_window.so
    libnative_buffer.so
    libEGL.so
    libGLESv3.so
    libnative_media_core.so
    libnative_media_codecbase.so
    libnative_media_vdec.so
    libohaudio.so
    libusb_ndk.z.so
    libohcrypto.so
    ${IM_CPP_DIR}/../../../src/main/libs/arm64-v8a/libssloh.so.3
    ${IM_CPP_DIR}/../../../src/main/libs/arm64-v8a/libcryptooh.so.3
    z
)

target_link_options(im_core PRIVATE -Wl,--no-undefined)
