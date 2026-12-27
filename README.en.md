> **Security warning**　`mirract[.]app` and `iphonemirror[.]cn` are unaffiliated with this project or the upstream project. Avoid downloads from both sites. Use [upstream official releases](https://github.com/RayrenSX/iPhoneMirror/releases) or build this port from source.

<p align="center">
  <img src="docs/images/mirract-icon.png" width="96" alt="Mirract icon">
</p>

<h1 align="center">Mirract</h1>

<p align="center">
  <strong>Mirror and control your iPhone and iPad on HarmonyOS PC.</strong><br>
  USB and AirPlay · System audio · Multiple devices · Local low-latency processing
</p>

<p align="center">
  <a href="docs/releases/README.md"><img src="https://img.shields.io/badge/version-1.8.6--pre3-2763CA" alt="1.8.6-pre3"></a>
  <img src="https://img.shields.io/badge/platform-HarmonyOS%20PC%20(2in1)-E64646" alt="HarmonyOS PC">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-3DA639.svg" alt="GPL-3.0-only"></a>
  <a href="https://qm.qq.com/q/1jgQMaYX2G"><img src="https://img.shields.io/badge/QQ-1141902129-12B7F5?logo=qq&amp;logoColor=white" alt="HarmonyOS QQ group 1141902129"></a>
</p>

<p align="center">
  <a href="#download">Download</a> · <a href="#quick-start">Quick start</a> · <a href="#control-methods-and-requirements">Control requirements</a> · <a href="#build-from-source">Build</a> · <a href="docs/README.md">User guide</a> · <a href="#support-development">Support</a>
</p>

<p align="center"><strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="README.ja.md">日本語</a></p>

![Mirract main window](docs/images/user-guide/mirract-main.png)

This repository is the **HarmonyOS PC (2in1) community port** of Mirract, an open-source iPhone / iPad mirroring tool originally created by [RayrenSX](https://github.com/RayrenSX/iPhoneMirror) for Windows. Connect over USB or local-network AirPlay to bring video and system audio to your HarmonyOS computer, then use independent windows, multi-device sessions, and local file browsing. Mirroring media is processed locally, with no cloud relay.

## Community

Join the **HarmonyOS port QQ group** to share your experience with Mirract on HarmonyOS PC, ask questions, and discuss feature ideas (port-specific issues can also be filed in this repository's Issues).

- [**HarmonyOS QQ group: 1141902129**](https://qm.qq.com/q/1jgQMaYX2G) (click to join, or search the group number in QQ)
- Upstream Windows community: [QQ group **1050045279**](https://qm.qq.com/q/3mQLkBm7gs) (maintained by original author RayrenSX)

## Download

**HarmonyOS PC (HarmonyOS NEXT, 2in1)** · App developer (`vendor`): **FantasyZZQ** · Upstream baseline: **`v1.8.6-pre3`**

| Version | HAP package | Size / note | Changes |
| --- | :---: | :---: | :---: |
| **Latest prebuilt**<br>[1.1.1](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) | **[Download unsigned HAP](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.1/entry-default-unsigned.hap)** | 14.5 MiB<br>unsigned build | [Release](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) |
| **Previous prebuilt**<br>[1.1.0](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.0) | **[Download unsigned HAP](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.0/entry-default-unsigned.hap)** | 8.7 MiB<br>unsigned build | [Release notes](docs/releases/v1.1.0.md) |

- **Unsigned prebuilt HAPs** — The GitHub Release assets above are `entry-default-unsigned.hap` packages. You must re-sign them with your own signing certificate and provisioning profile (including the `ohos.permission.ACCESS_DDK_USB` ACL) before installing on a device.
- **Recommended: signed local build** — For a **signed** `entry-default-signed.hap` that carries the USB ACL and installs directly without error `9568289`, configure your own signing material locally (see [Build from source](#build-from-source)). See [Build from source](#build-from-source).
- **Version numbering** — HarmonyOS `versionName` only allows digits and dots, so the package version is `1.8.6` (`versionCode` `1008006`), while the in-app version badge and About page display **`v1.8.6-pre3`** to match upstream.

[All releases](https://github.com/zhangziqizZ/iPhoneMirror/releases) · [Upstream releases](https://github.com/RayrenSX/iPhoneMirror/releases) · [Changelog](CHANGELOG.md)

> iOS updates may affect USB and AirPlay compatibility. The prebuilt and source packages lack a commercial app-store signature; install using a trusted developer profile. Check the release notes and [CHANGELOG.md](CHANGELOG.md) for current status.

## Quick start

### First launch: complete the setup wizard

On your first launch, follow the in-app setup wizard (First-run setup) to choose your preferences, review device and connection prompts, and save your settings. You can reopen setup guidance later from the app.

After setup, use one of the connection methods below.

### Connect over USB

1. Open Mirract, connect your iPhone / iPad by USB, unlock it, and choose **Trust This Computer**.
2. Select the device under the source list and click **Start mirroring** (confirm on the in-app device-trust prompt if shown).
3. USB signing ACL is included and the signed HAP installs cleanly. Driver-extension binding and device enumeration are still under on-device verification. The built-in **Files** browser (iOS AFC) uses the `usbManager` authorized channel and does not depend on that restricted ACL.

See the [wired connection guide](docs/有线连接实施方案.md) for current verification status and troubleshooting.

### Connect over AirPlay

1. Connect the computer and iPhone / iPad to the same local network and leave Mirract running.
2. Open **Screen Mirroring** in the phone's Control Center and select the AirPlay receiver.

Change the receiver name and quality under **Settings → Projection → Wireless AirPlay**. AirPlay is currently the most straightforward ready-to-use connection method on this port.

## Control methods and requirements

Mirroring and control are configured separately. **A working mirror does not guarantee control support.**

### USB / wireless touch control

- **Not included in this HarmonyOS port.** Upstream Windows touch control relies on DDI preparation and the external Python `iUsbBridge` bridge, which are not part of this port.
- Ordinary USB and AirPlay **mirroring** do not require touch control.

### Bluetooth control (experimental)

- **Computer**: HarmonyOS PC with Bluetooth and BLE Peripheral-role support; grant the app the HarmonyOS Bluetooth permission when prompted.
- **Phone or tablet**: Enable **Settings → Accessibility → Touch → AssistiveTouch**, then complete Bluetooth HID pairing as prompted (iOS 18+).
- **Current status**: Experimental and **not guaranteed to work**. Pairing may succeed without a mouse pointer appearing on the iPhone. It provides pointer and keyboard input without multi-touch or key mapping. See [SUPPORT.md](SUPPORT.md) before reporting.

## What you can do

- **Keep your phone on your desktop**: Play system audio and use independent preview windows, always-on-top/window placement, rounded corners, and phone bezel options. *(Use the preview window controls for always-on-top.)*
- **View several devices at once**: Multiple device sessions can coexist with independent windows alongside the main preview.
- **Browse phone files over USB**: Use the built-in **Files** entry (iOS AFC) to browse internal storage via the `usbManager` authorization channel without restricted permissions.
- **Use your mouse with AssistiveTouch (experimental)**: BLE HID pointer and keyboard forwarding to your iPhone; see [control requirements](#control-methods-and-requirements).

*Note: Windows-only upstream features such as USB/Wi-Fi touch control via `iUsbBridge`, the standalone driver manager, RTMP/SRT/WHIP streaming, OBS integration, and the Windows 11 virtual camera are not part of this port.*

## Guides and help

| Your goal | Start here |
|---|---|
| Understand features, modules, and port scope | [Project overview](docs/项目简介.md) · [Port notes](docs/移植说明.md) |
| Exchange files or check wired connection details | [Wired connection guide](docs/有线连接实施方案.md) |
| Read all documentation and archived notes | [Documentation index](docs/README.md) |
| Resolve connection, video, or Bluetooth control problems | [Support guide](SUPPORT.md) · [Wired troubleshooting](docs/有线连接实施方案.md) |

## Build from source

Prepare a **HarmonyOS PC / command-line** development environment with **DevEco Studio or Command Line Tools** (HarmonyOS SDK including both `openharmony` and `hms` ETS declarations, Node, and hvigor). For privacy, the public repository leaves `signingConfigs` empty in [`build-profile.json5`](build-profile.json5), so the command below builds an **unsigned HAP**. To install on a real device (especially for USB mirroring with `ohos.permission.ACCESS_DDK_USB` ACL), configure **your own signing certificate and ACL-enabled `.p7b` profile** in DevEco Studio or in `build-profile.json5` locally (do not commit them), then rebuild:

```sh
git clone https://github.com/zhangziqizZ/iPhoneMirror.git
cd iPhoneMirror
sh hvigorw assembleHap --mode module -p product=default
```

The signed build output is located at `entry/build/default/outputs/default/entry-default-signed.hap`. Install it with `hdc install entry-default-signed.hap`.

Before submitting changes, run the repository checks (see [CONTRIBUTING.md](CONTRIBUTING.md)):

```sh
python3 tools/check_arkts_types.py .
python3 tools/check_alias_narrowing.py .
python3 tools/sync_license_files.py --check
python3 tools/add_spdx_headers.py --check
```

## Architecture

The ArkUI app manages devices, sessions, and windows. The unmodified upstream C++ core handles USB / QuickTime capture, decoding, and media processing, while the HarmonyOS platform layer provides USB DDK, AVCodec, OHAudio, EGL/GLES, and BLE HID implementations.

```mermaid
flowchart LR
    Device["iPhone / iPad"] -->|USB / QuickTime| Core["C++ Core (upstream)"]
    Device -->|AirPlay| AirPlay["AirPlay / mDNS receiver"]
    AirPlay --> Core
    Core --> Output["EGL/GLES preview / OHAudio"]
    App["ArkUI app"] -->|NAPI libim_core.so · sessions & settings| Core
    App -->|Pointer & keyboard input| BLE["BLE HID"]
    BLE --> Device
```

| Module | Responsibility |
|---|---|
| `AppScope` / `hvigor` | App-level metadata, layered icons, and `hvigor-config.json5` build configuration |
| `entry/src/main/ets` | ArkTS / ArkUI UI, independent windows, settings, and 6-language dictionaries |
| `entry/src/main/cpp/Core` | Upstream C++20 core (109 files identical to upstream `v1.8.6-pre3` by SHA-256) |
| `entry/src/main/cpp/ohos` | HarmonyOS bridge layer: USB DDK, video decode/render, OHAudio, Bluetooth HID |
| `entry/src/main/cpp/types` | NAPI type declarations for `libim_core.so` |
| `tools` / `docs` | Repo self-check scripts, diagnostic probes, and documentation ([index](docs/README.md)) |

See [docs/项目简介.md](docs/项目简介.md) and [docs/移植说明.md](docs/移植说明.md) for port design details.

## Get involved

Report bugs and suggest features through [GitHub Issues](https://github.com/zhangziqizZ/iPhoneMirror/issues), or join the HarmonyOS [**QQ group 1141902129**](https://qm.qq.com/q/1jgQMaYX2G) (or the upstream [QQ group 1050045279](https://qm.qq.com/q/3mQLkBm7gs)) to discuss the app. Please read [SUPPORT.md](SUPPORT.md) first and include the app version, HarmonyOS / iOS versions, connection type, and reproduction steps. Redact device identifiers (UDID) and personal information from logs.

Read the [contribution guide](CONTRIBUTING.md) before sending code.

Report security vulnerabilities privately following [SECURITY.md](SECURITY.md), or via GitHub [security advisories](https://github.com/zhangziqizZ/iPhoneMirror/security/advisories/new).

## Support development

Mirract and this port are free and open source. All features remain free; donations are never required.

To support the original upstream work by **RayrenSX**, you can visit the [upstream donation guide](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/en/DONATE.md) ([中文](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/zh-CN/DONATE.md)). You can also support this port by giving it a Star, sharing feedback, or reporting compatibility issues.

## Community ports

Thanks to the developers bringing Mirract to more platforms. These ports are independently maintained; see each project for features, downloads, and compatibility.

| Platform | Maintainer | Project |
|---|---|---|
| Linux | [@furruka](https://github.com/furruka) | [Repository](https://github.com/furruka/iPhoneMirror) · [Port notes](https://github.com/furruka/iPhoneMirror/blob/linux-port/docs/LINUX_PORT.md) |
| HarmonyOS (PC) | [@zhangziqizZ](https://github.com/zhangziqizZ) / Bilibili @Fantasy_zzq | [Repository](https://github.com/zhangziqizZ/iPhoneMirror) · [Port notes](https://github.com/zhangziqizZ/iPhoneMirror/blob/main/docs/移植说明.md) |

Upstream project: [RayrenSX/iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror) by **RayrenSX**. This port's HarmonyOS app vendor is **FantasyZZQ**, and it is listed in the upstream README's *Community ports* table.

## License and acknowledgments

Mirract's original code and this port are licensed under [GPL-3.0-only](LICENSE). Distributing modified versions requires compliance with GPLv3 source, notice, and same-license distribution obligations. Third-party components retain their own licenses; see [third-party notices](THIRD_PARTY_NOTICES.md).

Thanks to [danielpaulus/quicktime_video_hack](https://github.com/danielpaulus/quicktime_video_hack) and [chotgpt/quicktime_video_hack_windows](https://github.com/chotgpt/quicktime_video_hack_windows) for protocol research references.

Apple, iPhone, iOS, and QuickTime are trademarks of Apple Inc. This project is not affiliated with, sponsored by, or endorsed by Apple Inc.

---

_Modification notice (GPL-3.0 section 5(a)): derived from <https://github.com/RayrenSX/iPhoneMirror>. First port modifications: 2026-11-07; last updated: 2026-12-27._
