# Third-party notices

This file describes third-party material intentionally included in the source
tree or release package. Each component remains under its upstream license.
The root GNU General Public License v3.0 only applies to original iPhoneMirror
material and does not replace, narrow or relicense any component listed below.

## Licenses shipped inside the release package (GPL-3.0 §4)

GPL-3.0 §4 requires that a copy of the License accompany any distribution in
object code form. The HarmonyOS port is distributed as a HAP, so the license
texts below are shipped **inside the package** under
`entry/src/main/resources/rawfile/licenses/` and are readable in-app via
「关于 → 许可全文」:

| Package file | Authority (source tree) | Covers |
|---|---|---|
| `gpl-3.0.txt` | root `LICENSE` | This project (GPL-3.0-only) |
| `third-party-notices.md` | root `THIRD_PARTY_NOTICES.md` | This file |
| `openssl-apache-2.0.txt` | `entry/src/main/cpp/third_party/openssl/LICENSE` | OpenSSL 3 (Apache-2.0) |
| `fdk-aac.txt` | `entry/src/main/cpp/third_party/airplayserver/lib/lib/fdk-aac/NOTICE` | Fraunhofer FDK AAC |
| `airplayserver-mit.txt` | `entry/src/main/cpp/third_party/airplayserver/LICENSE-airplayserver` | AirPlayServer (MIT) |
| `playfair-gpl-3.0.txt` | `entry/src/main/cpp/third_party/airplayserver/lib/lib/playfair/LICENSE.md` | PlayFair (GPL-3.0) |
| `fluent-icons-mit.txt` | `tools/fluent-icons/LICENSE` | Microsoft Fluent System Icons (MIT) |

The copies are kept in sync with the authoritative files by
`tools/sync_license_files.py`; `python3 tools/sync_license_files.py --check`
fails with a non-zero exit code if any of them has drifted.

> ## ⚠ 鸿蒙移植读者：请先读这段，后文大部分条目**不适用于你**
>
> 本文件是**从上游 Windows 版整体搬来**的，正文里的条目大量描写 Windows 专属
> 技术栈（`ffmpeg.exe`、PowerShell 脚本 `*.ps1` / `*.psd1`、WPF-UI、Markdig、
> `quicktime_video_hack` 测试夹具等）。这些**在鸿蒙移植里一个都不存在**，
> 也不参与构建，后文保留仅为向上游溯源。
>
> **鸿蒙移植实际连进 `libim_core.so` 的第三方组件只有三个**，均位于
> `entry/src/main/cpp/third_party/airplayserver/`（**静态**链接）：
>
> | 组件 | 许可 | 链接方式 | 源内位置 |
> |---|---|---|---|
> | AirPlayServer 接收端运行时 | MIT | 静态 | `entry/src/main/cpp/third_party/airplayserver/LICENSE-airplayserver` |
> | PlayFair | **GPL-3.0** | 静态 | `entry/src/main/cpp/third_party/airplayserver/lib/lib/playfair/LICENSE.md` |
> | Fraunhofer FDK AAC | FDK AAC License | 静态 | `entry/src/main/cpp/third_party/airplayserver/lib/lib/fdk-aac/NOTICE` |
>
> ⚠ FDK 的许可全文在 `NOTICE`（4447 字节）里。**同目录的
> `MODULE_LICENSE_FRAUNHOFER` 是个 0 字节空文件** —— 那是 Android AOSP
> 树里用来放「模块许可摘要」的占位文件，上游 AirPlayServer 快照带过来时
> 就是空的。FDK 许可 §2 原文要求 *"You must retain the complete text of
> this software license in redistributions of the FDK AAC Codec or your
> modifications thereto"*，空文件不构成完整文本，因此本声明**指向
> `NOTICE`** 而不是 `MODULE_LICENSE_FRAUNHOFER`。
>
> 另需注意 `entry/src/main/cpp/third_party/airplayserver/compat/fdk-aac/`
> 是本工程**新增**的 ARM 架构补齐文件（vendored 快照只有 mips/ppc/x86，
> 缺 arm/，在 aarch64 上会缺符号）。按 FDK 许可 §2 末段，它们属于
> *modifications thereto*，须在显著位置声明改动与日期；这些文件已在各自
> 头部写明用途。
>
> 另有**动态链接**的 OpenSSL 3（AFC 的两条 TLS 会话所需），详见下方
> [OpenSSL 3](#openssl-3) 一节 —— 它是 2026-11-07 起新增的第四个组件。
>
> 此外还有一份**纯数据资源**类的第三方材料：Microsoft Fluent System Icons
> （MIT）的 32 个 SVG 图标路径被逐字搬进 `tools/fluent-icons/`，并由
> `tools/gen_fluent_icons.py` 编译进 `entry/src/main/ets/common/FluentIcon.ets`
> 随 HAP 分发。MIT 要求"substantial portions"随分发保留版权与许可声明，
> 因此其许可全文 vendored 在 `tools/fluent-icons/LICENSE`，并随包分发为
> `rawfile/licenses/fluent-icons-mit.txt`（详见下方
> [Fluent System Icons](#fluent-system-icons) 一节）。
>
> 本项目本体以 **GPL-3.0-only** 发布；PlayFair 同为 GPL-3.0，因此静态合并后
> 组合作品仍以 GPL-3.0 分发（与上文第一段的声明一致 —— 移植即衍生作品，遵循
> GPL-3.0 section 5(a)）。
>
> **合规要点**：下方 AirPlayServer 一节里那句 *"the application does not link to
> the receiver"* 描写的是**上游 Windows 版的进程隔离架构**（外部 DLL + named pipe），
> 在鸿蒙版**不成立** —— `entry/src/main/cpp/CMakeLists.txt` 里明确写着
> `target_link_libraries(im_core ... airplay_receiver)`，是真的静态链接。
> 该句保留仅为原文溯源，请勿据其判断鸿蒙版的许可义务。
>
> *本节新增于 2026-10-11；此前本文件未做任何平台适配。*

## Fraunhofer FDK AAC (static, airplayserver runtime)

The FDK AAC Codec Library is statically linked into `libim_core.so` through
the AirPlayServer runtime subset. It is a **source-code distribution**: the
complete upstream snapshot (417 files) is vendored under
`entry/src/main/cpp/third_party/airplayserver/lib/lib/fdk-aac/` and is
tracked in this repository, satisfying FDK AAC License §2's requirement to
*"make available free of charge copies of the complete source code of the FDK
AAC Codec and your modifications thereto to recipients of copies in binary
form"* — the binary form is the HAP, and the corresponding source is this
public repository.

The license text is reproduced in full at
`entry/src/main/cpp/third_party/airplayserver/lib/lib/fdk-aac/NOTICE`.

Two conditions of that license apply to every distribution of this project and
are **not** satisfied by the GPL-3.0 terms of the surrounding work:

1. **No patent license is granted.** FDK AAC License §3 states verbatim:
   *"NO EXPRESS OR IMPLIED LICENSES TO ANY PATENT CLAIMS, including without
   limitation the patents of Fraunhofer, ARE GRANTED BY THIS SOFTWARE LICENSE."*
   The AAC patent claims required to encode or decode bit streams must be
   obtained separately, through Via Licensing (<https://www.vialicensing.com>)
   or directly from the respective patent owners, for products that comply with
   the ISO/IEC MPEG audio standards. The GPL's §11 patent grant covers only
   "patent claims of contributors to the covered work" and therefore does
   **not** extend to the AAC patent claims implicated by the FDK AAC Codec.
2. **No copyright license fees may be charged for the FDK AAC Codec itself.**
   FDK AAC License §2 states: *"You may not charge copyright license fees for
   anyone to use, copy or distribute the FDK AAC Codec software or your
   modifications thereto."* This constrains the FDK AAC Codec portion of the
   distribution; the GPL-3.0 §2 permission to charge for the combined work
   continues to apply to everything outside the FDK AAC Codec.
3. **Fraunhofer's name may not be used to endorse or promote** products derived
   from the library (FDK AAC License §2), and modified versions must carry
   prominent notices stating that the software was changed and the date of the
   change, with the term "Fraunhofer FDK AAC Codec Library for Android"
   replaced accordingly. The files added under
   `entry/src/main/cpp/third_party/airplayserver/compat/fdk-aac/` carry such
   notices.

## OpenSSL 3

The HarmonyOS port links dynamically against OpenSSL 3 for the TLS sessions
used by the iOS AFC file-conduit channel (lockdown handshake + AFC tunnel).

- Project: https://www.openssl.org
- License: Apache-2.0
- Version: 3.x (headers 3.0.7; runtime libraries 3.0.15)

Two artifacts are included in the source tree:

| Artifact | Location | Notes |
|---|---|---|
| Public headers | `entry/src/main/cpp/third_party/openssl/include/openssl/` | From the conda-forge `openssl-3.0.7` package, headers only |
| Runtime libraries | `entry/src/main/libs/arm64-v8a/libssloh.so.3`, `libcryptooh.so.3` | From the platform's own Python (hnp) distribution; shipped with the HAP |

The HarmonyOS NDK does not bundle OpenSSL. The two shared libraries above are
redistributed unmodified as part of the release package, and are resolved at
runtime by the loader via `DT_NEEDED`
(`libssloh.so.3` → `libcryptooh.so.3` → `libc.so`).

Apache License 2.0 §4(a) requires that a copy of the License accompany the
redistribution. The complete license text is therefore vendored at
`entry/src/main/cpp/third_party/openssl/LICENSE` — the Apache-2.0 text
verbatim (11358 bytes, including the optional `APPENDIX: How to apply the
Apache License to your work` section; byte-identical to
`https://www.apache.org/licenses/LICENSE-2.0.txt`). OpenSSL upstream's own
`openssl-3.0.15/LICENSE.txt` is the same text with the appendix omitted, so
the vendored copy is the more complete of the two.

The license is also shipped inside the release package under
`rawfile/licenses/openssl-apache-2.0.txt` (§4 of the Apache License also
requires that the NOTICE file be reproduced if one is distributed — OpenSSL
3.x does not ship a separate `NOTICE.txt`, its attribution is carried in
`ACKNOWLEDGEMENTS.md` upstream, so no NOTICE copy is required here).

The `compat/openssl/` shim in the source tree is **not** a third-party
component: it is an original placeholder that lets the tree compile without
OpenSSL headers. Once the real headers are on the include path (after
`compat/`), the shim forwards to them via `__has_include_next` and becomes
inactive.

## quicktime_video_hack protocol fixtures

The binary fixtures in `src/Core/tests/fixtures/quicktime_video_hack/` are
unmodified protocol captures from Daniel Paulus' `quicktime_video_hack`
project. They are used only as interoperability test vectors; no upstream
implementation source is copied into iPhoneMirror.

- Project: https://github.com/danielpaulus/quicktime_video_hack
- Copyright (c) 2019 danielpaulus
- License: MIT
- Included license: `src/Core/tests/fixtures/quicktime_video_hack/LICENSE`

## libusb 1.0.29

`third_party/libusb/` contains the public headers, x64 runtime DLL and import
library used by the optional libusb-1.0 transport. iPhoneMirror dynamically
links to the library.

- Project: https://github.com/libusb/libusb
- License: GNU Lesser General Public License 2.1 or later
- Included license: `third_party/libusb/COPYING`

## libusb-win32 1.2.6.0

`third_party/libusb-win32/` contains the public compatibility header and the
x64 dynamic import library used by the native core. The main application ships
the signed upstream x64 `libusb0.dll` user-mode runtime so it can start before
the capture filter is installed. The standalone driver manager carries the
remaining signed runtime and kernel-driver payload under
`src/DriverInstaller/Assets/libusb-win32-1.2.6.0/`.

- Project: https://github.com/mcuee/libusb-win32
- Release archive: https://sourceforge.net/projects/libusb-win32/files/libusb-win32-releases/1.2.6.0/
- Dynamic import library: GNU Lesser General Public License version 3
- Driver payload licenses: `src/DriverInstaller/Assets/libusb-win32-1.2.6.0/COPYING_GPL.txt`,
  `COPYING_LGPL.txt`, `README.txt` and `AUTHORS.txt`
- Driver payload hashes and signature validation are enforced by
  `src/DriverInstaller/Services/DriverConstants.cs` and `DriverPayload.cs`.

The driver manager does not copy proprietary Aisi binaries. Apple USB support
is installed from a signed offline AppleMobileDeviceSupport MSI when available,
from the Apple Devices Microsoft Store product through Windows Package Manager,
or from Apple's official HTTPS iTunes installer as a compatibility fallback.
Apple software is not redistributed in this repository or its release assets.

## Microsoft Visual C++ runtime

The Windows release includes app-local x64 copies of `msvcp140.dll`,
`vcruntime140.dll` and `vcruntime140_1.dll`. They satisfy the runtime imports of
the bundled libusb and AirPlayServer binaries on clean Windows installations.
The build copies these files only from an installed Visual Studio Redistributable
directory after validating their Microsoft Authenticode signatures.

- Publisher: Microsoft Corporation
- Deployment documentation:
  https://learn.microsoft.com/cpp/windows/redistributing-visual-cpp-files
- License terms:
  https://visualstudio.microsoft.com/license-terms/

## AirPlayServer 1.1.2 wireless receiver

`third_party/airplay-server/` contains a pinned runtime subset of the
AirPlayServer x64 release with local compatibility patches. The GPL-licensed
`iPhoneMirror.WirelessHost.exe` process loads its protocol/decoder DLL and sends
decoded I420 video and PCM audio to the GPL-3.0-only application over a named
pipe. The application and native capture core do not link to the receiver DLL.

- Project: https://github.com/xenos1337/AirPlayServer
- Version/commit: v1.1.2 / `34ba6cfd49b2432cf30e89913d66decb775763e4`
- AirPlayServer wrapper: MIT
- PlayFair implementation and receiver runtime: GPL version 3
- FFmpeg 4.4.2 runtime: LGPL version 2.1 or later
- Fraunhofer FDK AAC: Fraunhofer FDK AAC license
- Exact hashes, source links and license files:
  `third_party/airplay-server/SOURCE.md`

## FFmpeg 8.1.2 media-output runtime

The default release uses an FFmpeg essentials build staged at `tools/ffmpeg/`.
An explicitly requested compact edition may omit this runtime and use a
user-installed FFmpeg from `PATH`. The bundled runtime is prepared by
`scripts/prepare_ffmpeg.ps1`, which verifies the published archive SHA-256
before copying `ffmpeg.exe`, the license, build README and source record into
the application output. This runtime is independent of the older FFmpeg DLLs
distributed with AirPlayServer.

- Binary package: https://www.gyan.dev/ffmpeg/builds/packages/ffmpeg-8.1.2-essentials_build.zip
- Upstream FFmpeg source: https://ffmpeg.org/releases/ffmpeg-8.1.2.tar.xz
- License for the distributed essentials build: GNU General Public License v3
- Included license and build/source metadata: `tools/ffmpeg/LICENSE.txt`,
  `tools/ffmpeg/README.txt` and `tools/ffmpeg/SOURCE.txt`
- Pinned archive and extracted-file hashes:
  `scripts/ffmpeg-runtime-manifest.psd1`
- The build enables GPL components such as libx264 and is therefore distributed
  under GPLv3 terms. It encodes projection video and, when available, muxes the
  captured iPhone PCM audio into recordings and live-streaming output.

## Markdig Markdown processor

The in-app update window uses Markdig 1.3.2 to parse GitHub Release notes into
safe WPF document elements. Markdig is distributed under the BSD 2-Clause
License. Source and license: https://github.com/xoofx/markdig

## WPF-UI 4.3.0 and Microsoft Fluent System Icons

The main application and standalone driver manager use WPF-UI 4.3.0. Its
`SymbolIcon` control embeds the Microsoft Fluent System Icons font in the
WPF-UI assembly, so application icons do not depend on fonts installed in
Windows.

- WPF-UI: https://github.com/lepoco/wpfui
- Microsoft Fluent System Icons: https://github.com/microsoft/fluentui-system-icons
- WPF-UI copyright (c) 2021-2025 Leszek Pomianowski and WPF UI Contributors
- Microsoft Fluent System Icons copyright (c) 2020 Microsoft Corporation
- License: MIT
- Exact upstream license and bundled component notices are copied into release
  packages as `licenses/WPF-UI-LICENSE.md` and
  `licenses/WPF-UI-ThirdPartyNotices.txt`.

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Inno Setup installer engine

The Windows Setup executable is built with Inno Setup 6.7.3. The compiler is
downloaded from the official JRSoftware GitHub release and verified against the
SHA-256 recorded in `scripts/inno-runtime-manifest.psd1`. The generated Setup
engine is redistributed under the Inno Setup License:
https://jrsoftware.org/files/is/license.txt

# Linux port components

The components in this section are used only by the Linux build of this fork.
The Linux build vendors no prebuilt binaries: every component below is either a
system library resolved at build time or built from upstream source. See
`docs/LINUX_PORT.md` for the fork's modification notice.

## UxPlay

The Linux wireless receiver replaces the Windows-only vendored
`airplay2dll.dll` with UxPlay's AirPlay receiver library, built from upstream
source. UxPlay is GPL-3.0, which is compatible with this project's
GPL-3.0-only license. UxPlay itself incorporates PlayFair (GPL-3.0) and
llhttp (MIT); those notices travel with the UxPlay source tree.

- Project: https://github.com/FDH2/UxPlay
- License: GNU General Public License v3.0

## libplacebo

Used by the Linux preview renderer for NV12/P010 handling, colour management,
PQ/HLG tone mapping and dmabuf import. Dynamically linked.

- Project: https://code.videolan.org/videolan/libplacebo
- License: GNU Lesser General Public License 2.1 or later

## FFmpeg

The Linux build decodes H.264/HEVC and AAC/ALAC through the distribution's
FFmpeg libraries (`libavcodec`, `libavutil`, `libswresample`, `libswscale`)
instead of the vendored Windows FFmpeg runtime. Dynamically linked.

- Project: https://ffmpeg.org/
- License: GNU Lesser General Public License 2.1 or later, depending on the
  distribution's build configuration

## libusb

The Linux USB transport links against the distribution's libusb-1.0 rather
than the vendored Windows headers, import library and DLL under
`third_party/libusb/`. Dynamically linked.

- Project: https://github.com/libusb/libusb
- License: GNU Lesser General Public License 2.1 or later

## Avahi

DNS-SD service registration and browsing use Avahi's `libdns_sd` compatibility
layer, which replaces this project's Windows-only `DnsSdShim`. Dynamically
linked.

- Project: https://github.com/avahi/avahi
- License: GNU Lesser General Public License 2.1 or later

## PipeWire

Audio playback on Linux uses PipeWire's client library in place of WASAPI.
Dynamically linked.

- Project: https://gitlab.freedesktop.org/pipewire/pipewire
- License: MIT

## systemd libudev

Linux USB device discovery uses libudev in place of SetupAPI and cfgmgr32.
Dynamically linked.

- Project: https://github.com/systemd/systemd
- License: GNU Lesser General Public License 2.1 or later

## Avalonia

The Linux graphical shell replaces the Windows-only WPF and WPF-UI user
interface with Avalonia, resolved as a NuGet dependency.

- Project: https://github.com/AvaloniaUI/Avalonia
- License: MIT

## Fluent System Icons

The OpenHarmony shell replaces the WPF-UI `SymbolIcon` glyphs (which render the
Fluent System Icons font) with the icons' own vector paths, drawn by ArkUI's
`Shape` + `Path`. The unmodified SVG sources are vendored under
`tools/fluent-icons/`, and `tools/gen_fluent_icons.py` turns them into
`entry/src/main/ets/common/FluentIcon.ets`. No coordinate is altered.

- Project: https://github.com/microsoft/fluentui-system-icons
- Copyright (c) Microsoft Corporation
- License: MIT
- Vendored license copy: `tools/fluent-icons/LICENSE` (upstream MIT text verbatim)
- Shipped inside the release package as `rawfile/licenses/fluent-icons-mit.txt`

The 32 vendored SVGs are copied verbatim (path data and viewBox unchanged), so
the generated `FluentIcon.ets` contains substantial portions of the Fluent
System Icons work. MIT therefore requires the copyright notice and permission
notice to travel with it: the license text is vendored at
`tools/fluent-icons/LICENSE`, shipped in the package under
`rawfile/licenses/fluent-icons-mit.txt`, and the generated source file states
the upstream project and its MIT license in its header.

## OpenHarmony system libraries (no third-party binary bundled)

The OpenHarmony media, audio, USB and graphics backends in
`entry/src/main/cpp/ohos/` link only against system NDK libraries that ship with
the OS and are resolved at load time — `libusb_ndk.z.so` (USB DDK),
`libnative_media_vdec.so` / `libnative_media_codecbase.so` /
`libnative_media_core.so` (AVCodec), `libohaudio.so` (OHAudio),
`libnative_window.so` and `libEGL.so` / `libGLESv3.so`
(NativeWindow / GLES). No third-party binary is redistributed with this port.

All third-party components are provided without warranty.
