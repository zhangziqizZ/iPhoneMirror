> **安全提示**　请仅从本仓库或上游 [官方 Releases](https://github.com/RayrenSX/iPhoneMirror/releases) 获取安装包。第三方网站 `mirract[.]app` 与 `iphonemirror[.]cn` 与本项目及上游均无关联。

<p align="center">
  <img src="entry/src/main/resources/base/media/icon.png" width="96" alt="Mirract icon">
</p>

<h1 align="center">Mirract</h1>

<p align="center">
  <strong>在鸿蒙电脑上镜像并连接你的 iPhone 和 iPad。</strong><br>
  USB 与 AirPlay · 系统音频 · 多设备窗口 · 本地低延迟处理
</p>

<p align="center">
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/version-1.8.6--pre3-2763CA" alt="1.8.6-pre3"></a>
  <img src="https://img.shields.io/badge/platform-HarmonyOS%20PC%20(2in1)-E64646" alt="HarmonyOS PC">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-3DA639.svg" alt="GPL-3.0-only"></a>
</p>

<p align="center">
  <a href="#下载与安装">下载与安装</a> · <a href="#快速开始">快速开始</a> · <a href="#功能特性">功能特性</a> · <a href="#源码构建">源码构建</a> · <a href="#上游项目与移植说明">上游与移植</a>
</p>

Mirract 鸿蒙 PC 版是开源 iPhone / iPad 投屏工具 [Mirract（iPhoneMirror）](https://github.com/RayrenSX/iPhoneMirror) 的 **HarmonyOS PC（2in1）社区移植版**。通过 USB 有线或局域网 AirPlay 无线连接，把视频与系统音频带到鸿蒙电脑，并可按需使用独立窗口、多设备预览与本地文件管理。投屏媒体均在本机处理，不经过云端中转。

> 状态标记：✅ 已实现可用 · 🚧 已实现但开发中或待真机复验 · 🧪 实验性（**开发中，不保证可用**）· ⛔ 尚未实现

## 下载与安装

**HarmonyOS PC（HarmonyOS NEXT，2in1）** · 已内置签名与 USB 受限权限 ACL

| 项目 | 说明 |
| --- | --- |
| 对齐上游版本 | **`v1.8.6-pre3`**（界面版本胶囊与关于页同步显示 `v1.8.6-pre3`） |
| 鸿蒙包版本 | `versionName` **`1.8.6`**（`versionCode` `1008006`）——受鸿蒙 `versionName` 仅允许数字和点的规范约束 |
| 安装包 | `entry-default-signed.hap`（`bundleName`：`com.rayrensx.iphonemirror`） |
| 开发者（`vendor`） | **FantasyZZQ** |
| 本移植仓库 | [zhangziqizZ/iPhoneMirror](https://github.com/zhangziqizZ/iPhoneMirror) |

- **直接安装**：本仓库 `build-profile.json5` 所用签名 profile 已包含 `ohos.permission.ACCESS_DDK_USB` 受限权限（`acls.allowed-acls`），打出的签名 HAP 可直接安装，不会触发 `9568289` 权限校验拦截。
- **命令行安装**：`hdc install entry-default-signed.hap`。
- **变更记录**：见 [CHANGELOG.md](CHANGELOG.md)。

## 快速开始

### 连接 AirPlay（无线，推荐首选）

1. 让鸿蒙电脑和 iPhone / iPad 连接同一个局域网，保持 Mirract 运行。
2. 在 iPhone / iPad 控制中心打开 **屏幕镜像**，选择本机的 AirPlay 接收端。
3. 接收端名称与画质可在 **设置 → 投屏 → 无线 AirPlay** 中调整。

### 连接 USB（有线）

1. 用数据线连接 iPhone / iPad 与鸿蒙电脑，解锁设备并点击 **信任此电脑**。
2. 在来源列表选择设备并点击 **开始投屏**。若系统弹出设备信任确认页，请按提示确认。
3. USB 签名 ACL 已就位；驱动扩展绑定与设备枚举仍在真机复验中，详细状态与排障见 [有线连接实施方案](docs/有线连接实施方案.md)（更多文档索引见 [docs/README.md](docs/README.md)）。「文件」入口（iOS AFC）走 usbManager 授权通道，不依赖该受限 ACL。

## 功能特性

- **✅ AirPlay 无线接收**：局域网内镜像 iPhone / iPad 屏幕并播放系统音频。
- **🚧 USB 有线画面采集**：Lightning 与 USB-C 设备支持，签名 ACL 已就位可直接安装，驱动绑定与真机链路持续复验中。
- **✅ 文件管理（iOS AFC）**：侧边栏「文件」入口，通过 usbManager 授权通道浏览 iPhone 内部存储，不需要受限权限。
- **✅ 多设备与独立窗口**：EGL/GLES 低延迟预览渲染，多设备会话并存，支持独立预览窗口、圆角与手机边框显示开关。
- **🧪 蓝牙反控鼠标（实验性，不保证可用）**：鼠标移到投屏画面上操控 iPhone（BLE HID）。需在 iOS 开启「辅助触控」并完成蓝牙配对；当前可能出现已配对但 iPhone 上未出现指针的情况，详见 [SUPPORT.md](SUPPORT.md)。
- **⛔ 上游 USB / 无线触控桥与 Windows 专属组件**：上游依赖 Python `iUsbBridge`（DDI）的触控反控、驱动管理器、OBS 输出与虚拟摄像头为 Windows 版能力，本移植不包含。

## 平台要求

- 鸿蒙 PC（HarmonyOS NEXT，2in1）
- iPhone / iPad：iOS 13.4+
- 蓝牙反控需授予鸿蒙系统蓝牙权限（首次启用时弹窗申请）

## 源码构建

准备 **DevEco Studio 或 Command Line Tools** 环境（含 HarmonyOS SDK 的 `openharmony` 与 `hms` 声明、Node 与 hvigor），并保留仓库 `build-profile.json5` 中指向有效签名材料（含 USB ACL profile）的配置：

```sh
git clone https://github.com/zhangziqizZ/iPhoneMirror.git
cd iPhoneMirror
sh hvigorw assembleHap --mode module -p product=default
```

构建产物位于：

```
entry/build/default/outputs/default/entry-default-signed.hap
```

提交改动前建议运行仓库自检（详见 [CONTRIBUTING.md](CONTRIBUTING.md)）：

```sh
python3 tools/check_arkts_types.py .
python3 tools/check_alias_narrowing.py .
python3 tools/sync_license_files.py --check
python3 tools/add_spdx_headers.py --check
```

## 架构

ArkUI 界面管理设备、会话与窗口；上游 C++ 核心负责 USB / QuickTime 采集、解码与音视频处理，鸿蒙平台适配层补齐 USB DDK、AVCodec、OHAudio、EGL 与蓝牙 HID 实现。

```mermaid
flowchart LR
    Device["iPhone / iPad"] -->|USB / QuickTime| Core["C++ Core（与上游一致）"]
    Device -->|AirPlay| AirPlay["AirPlay / mDNS 接收"]
    AirPlay --> Core
    Core --> Output["EGL/GLES 预览 · OHAudio 音频"]
    App["ArkUI 界面（Index / 子窗口）"] -->|NAPI libim_core.so · 会话与设置| Core
    App -->|蓝牙反控输入| BLE["BLE HID"]
    BLE --> Device
```

| 目录 | 职责 |
| --- | --- |
| `entry/src/main/ets` | ArkTS / ArkUI 界面、独立子窗口、设置与多语言词典 |
| `entry/src/main/cpp/Core` | 上游原版 C++20 核心（109 个文件与上游逐字节一致） |
| `entry/src/main/cpp/ohos` | 鸿蒙平台桥接层：USB DDK、解码渲染、音频、蓝牙 HID 等 |
| `entry/src/main/cpp/types` | NAPI 模块 `libim_core.so` 的类型声明 |
| `tools` | 许可同步、SPDX 头与 ArkTS 类型自检脚本 |
| `AppScope` / `hvigor` | 应用级配置、分层图标与 `hvigor-config.json5` 构建配置 |
| `tools` | 许可同步、SPDX 头与 ArkTS 类型自检脚本，以及协议/链路诊断探针 |
| `docs` | 文档目录（完整索引见 [docs/README.md](docs/README.md)）：[项目简介](docs/项目简介.md)、[移植说明](docs/移植说明.md)、[有线连接实施方案](docs/有线连接实施方案.md) |

## 上游项目与移植说明

- **上游项目**：[RayrenSX/iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror)（原作者 **RayrenSX**）
- **当前对齐上游版本**：`v1.8.6-pre3`（`entry/src/main/cpp/Core` 共 109 个文件与上游 sha256 一致，UI、文案与窗口交互同步对齐原版）
- **移植收录**：上游官方 README 的「Community ports」已收录本 HarmonyOS (PC) 移植（维护者 [@zhangziqizZ](https://github.com/zhangziqizZ) / Bilibili @Fantasy_zzq）。
- **本移植维护仓库**：[zhangziqizZ/iPhoneMirror](https://github.com/zhangziqizZ/iPhoneMirror) · 应用开发者（`vendor`）：**FantasyZZQ**
- **参与与反馈**：
  - 提 issue 前请先读 [SUPPORT.md](SUPPORT.md)（iOS 配置、诊断复制与必填信息清单）；本仓库反馈入口为 [Issues](https://github.com/zhangziqizZ/iPhoneMirror/issues)。
  - 贡献代码请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)。
  - 安全问题请通过 [SECURITY.md](SECURITY.md) 指引私密报告（涉及 UDID / 配对记录 / USB 抓包时切勿公开贴出）；社区准则见 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。

## 许可与鸣谢

本移植与上游一致，以 **GPL-3.0-only** 发布（见 [`LICENSE`](LICENSE)）。第三方组件各自保留其原始许可，详见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。

随包分发的许可文本共七份：GPL-3.0、第三方组件声明、OpenSSL（Apache-2.0）、Fraunhofer FDK AAC、AirPlayServer（MIT）、PlayFair（GPL-3.0）、Microsoft Fluent System Icons（MIT），位于 `entry/src/main/resources/rawfile/licenses/`，也可在应用内「关于 → 许可全文」阅读。由 `tools/sync_license_files.py` 统一同步校验。

自有源文件（`entry/src/main/cpp/ohos/**` 与 `entry/src/main/ets/**`）标注 `SPDX-License-Identifier: GPL-3.0-only`；`entry/src/main/cpp/Core/**` 与 `third_party/**` 为上游原样拷贝，按 CONTRIBUTING § 1.1 保持零改动，由根目录 `LICENSE` 覆盖。

上游特别致谢协议研究参考项目 [danielpaulus/quicktime_video_hack](https://github.com/danielpaulus/quicktime_video_hack) 与 [chotgpt/quicktime_video_hack_windows](https://github.com/chotgpt/quicktime_video_hack_windows)。

## 免责声明

本项目**非 Apple 官方软件**，与 Apple Inc. 无任何关联。AirPlay 与 QuickTime 屏幕采集属于 Apple 的私有协议；本项目仅作自有设备调试用途。

本程序按「现状」提供，不附带任何明示或默示的担保，包括适销性与特定用途适用性的担保。

---

_本项目是上游 Mirract / iPhoneMirror 的衍生作品，遵循 GPL-3.0 section 5(a) 显著标注 modification notice：原项目见 <https://github.com/RayrenSX/iPhoneMirror>。_
_首次修改日期：2026-11-07（鸿蒙移植；首次在 GPL-3.0-only 下发布）；最近更新：2026-12-27。_
