> **安全警告**　`mirract[.]app` 和 `iphonemirror[.]cn` 均非项目官网。请勿从这两个网站下载安装软件。前者提供的 `Mirract.v1.8.5b.zip` 含有高度可疑的 `Mirract.exe`，请勿运行或授予管理员权限。请从 [上游官方发布页](https://github.com/RayrenSX/iPhoneMirror/releases) 获取原版，或从本仓库源码自行构建鸿蒙版。

<p align="center">
  <img src="docs/images/mirract-icon.png" width="96" alt="Mirract 图标">
</p>

<h1 align="center">Mirract</h1>

<p align="center">
  <strong>在鸿蒙电脑上投屏与操作你的 iPhone、iPad。</strong><br>
  USB 与 AirPlay · 系统声音 · 多设备 · 本地低延迟处理
</p>

<p align="center">
  <a href="docs/releases/README.md"><img src="https://img.shields.io/badge/version-1.8.6--pre3-2763CA" alt="1.8.6-pre3"></a>
  <img src="https://img.shields.io/badge/platform-HarmonyOS%20PC%20(2in1)-E64646" alt="HarmonyOS PC">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-3DA639.svg" alt="GPL-3.0-only"></a>
  <a href="https://qm.qq.com/q/1jgQMaYX2G"><img src="https://img.shields.io/badge/QQ-1141902129-12B7F5?logo=qq&amp;logoColor=white" alt="鸿蒙版 QQ群 1141902129"></a>
</p>

<p align="center">
  <a href="#下载">下载</a> · <a href="#快速开始">快速开始</a> · <a href="#反控方式与使用条件">反控条件</a> · <a href="#从源码构建">源码构建</a> · <a href="docs/README.md">使用教程</a> · <a href="#支持项目">支持项目</a>
</p>

<p align="center"><a href="README.en.md">English</a> · <strong>简体中文</strong> · <a href="README.ja.md">日本語</a></p>

![Mirract 主窗口](docs/images/user-guide/mirract-main.png)

Mirract 鸿蒙版是开源 iPhone / iPad 投屏工具 [Mirract](https://github.com/RayrenSX/iPhoneMirror)（原作者 **RayrenSX**，Windows 版）的 **HarmonyOS PC（2in1）社区移植版**。用数据线连接，或通过局域网 AirPlay 投屏，让手机画面与系统声音进入鸿蒙电脑；再按需要使用独立窗口、多设备并存和本地文件管理。投屏媒体在本机处理，无云端中转。

## 社区交流

欢迎加入 **鸿蒙版 QQ 群**，交流 Mirract 在 HarmonyOS PC 上的使用体验、反馈问题、讨论功能建议（鸿蒙移植问题也可同步到本仓库 Issues 提交）。

- [**鸿蒙版 QQ 群：1141902129**](https://qm.qq.com/q/1jgQMaYX2G)（点击链接一键加群，或在 QQ 中搜索群号加入）
- 上游 Windows 原版社区：[QQ群 **1050045279**](https://qm.qq.com/q/3mQLkBm7gs)（原作者 RayrenSX 维护）

## 下载

**HarmonyOS PC（HarmonyOS NEXT，2in1）** · 应用开发者（`vendor`）：**FantasyZZQ** · 对齐上游基线：**`v1.8.6-pre3`**

| 版本 | 安装包（HAP） | 大小 / 说明 | 更新内容 |
| --- | :---: | :---: | :---: |
| **最新预编译**<br>[1.1.1](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) | **[下载未签名 HAP](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.1/entry-default-unsigned.hap)** | 14.5 MiB<br>未签名构建 | [发布页](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) |
| **较早预编译**<br>[1.1.0](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.0) | **[下载未签名 HAP](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.0/entry-default-unsigned.hap)** | 8.7 MiB<br>未签名构建 | [发布说明](docs/releases/v1.1.0.md) |

- **预编译包为未签名包** — Releases 附件为 `entry-default-unsigned.hap`，必须自行用带 `ohos.permission.ACCESS_DDK_USB` 权限（ACL）的证书与 profile 重新签名后才能安装到真机。
- **推荐：从源码直接构建带签名包** — 克隆源码后按[从源码构建](#从源码构建)说明配置你本人的签名材料（含 USB ACL），即可生成可直接安装、不触发 `9568289` 报错的 **`entry-default-signed.hap`**（公开仓库本身不含个人签名材料）。
- **版本号说明** — 鸿蒙 `versionName` 规范仅允许数字和点，因此包内版本号为 `1.8.6`（`versionCode` `1008006`），应用内版本胶囊与关于页同步显示 **`v1.8.6-pre3`** 与上游保持一致。

[全部版本](https://github.com/zhangziqizZ/iPhoneMirror/releases) · [上游发布页](https://github.com/RayrenSX/iPhoneMirror/releases) · [版本记录](CHANGELOG.md)

> 预编译包未做应用市场商业签名，请通过可信开发者 profile 签名安装。iOS 更新可能影响 USB 和 AirPlay 兼容性；当前 USB 链路状态与已知限制请查看下方说明与 [CHANGELOG.md](CHANGELOG.md)。

## 快速开始

### 首次启动：跟随设置向导完成配置

首次打开应用时，按程序内的首次启动设置向导（First-run setup）选择基础偏好并确认设备与连接提示，保存设置；后续也可在应用内重新查看设置引导。

完成设置后，再按以下方式开始使用（当前 **AirPlay 无线投屏最稳定易用**）。

### 使用数据线

1. 启动 Mirract，用数据线连接 iPhone / iPad，解锁并选择“信任此电脑”。
2. 在投屏来源列表中选择设备，点击“开始投屏”（若弹出设备信任确认窗口，请按提示确认）。
3. 当前 USB 受限权限 ACL 已包含在签名配置中，带签名包可直接安装；驱动扩展绑定与设备枚举仍在真机复验中。「文件」入口（iOS AFC）走 `usbManager` 授权通道，不依赖受限 ACL。

驱动绑定与真机链路状态及排障步骤见[有线连接实施方案](docs/有线连接实施方案.md)。

### 使用 AirPlay

1. 让电脑与 iPhone / iPad 连接到同一局域网，并保持 Mirract 运行。
2. 在手机控制中心打开“屏幕镜像”，选择本机的 AirPlay 接收端。

接收端名称和画质可在“设置 → 投屏 → 无线 AirPlay”调整。找不到接收端或连接后黑屏？查看 [SUPPORT.md](SUPPORT.md) 与[项目简介](docs/项目简介.md)。

## 反控方式与使用条件

投屏和反控分别配置。**能投屏不代表能反控。**

### USB / 无线触控反控

- **本鸿蒙移植暂未包含。** 上游 Windows 版的 USB / 无线触控反控依赖开发者镜像（DDI）和外部 Python 桥 `iUsbBridge`，本移植未集成该链路。
- 普通 USB / AirPlay **投屏**不依赖触控反控，可单独正常使用。

### 蓝牙反控（实验性，不保证可用）

- **电脑要求**：鸿蒙电脑需具备蓝牙并支持 BLE 外设模式（Peripheral role），首次启用时按提示授予系统蓝牙权限。
- **手机要求**：iOS / iPadOS 在“设置 → 辅助功能 → 触控 → 辅助触控”中开启辅助触控（iOS 18+ 必须开启），并按提示完成 HID 蓝牙配对和设备绑定。
- **当前状态与区别**：不依赖 17.4 触控门槛、开发者模式或 DDI，也无需越狱；但当前处于开发阶段，**可能出现配对成功但 iPhone 上不显示鼠标指针的情况**。提供鼠标指针和键盘输入，不支持多指触控或键位映射。提反馈前请先阅读 [SUPPORT.md](SUPPORT.md)。

## 你可以用它做什么

- **把手机放在桌面上用**：播放系统声音，使用独立预览窗口、置顶控制、圆角与手机边框开关安排桌面工作区。
- **同时查看多台设备**：多台设备独立会话，切换主预览时其他投屏窗口可继续运行。
- **有线浏览手机文件**：通过侧边栏「文件」（iOS AFC）经 `usbManager` 授权通道浏览 iPhone 内部存储，不需要受限权限。
- **用鼠标键盘操控手机（实验性）**：在开启「辅助触控」后，通过蓝牙 HID 向 iPhone 发送指针与键盘操作（见[反控条件](#反控方式与使用条件)）。

*说明：上游 Windows 专属的 `iUsbBridge` 触控桥、独立驱动管理器、RTMP / SRT / WHIP 推流、OBS 输出与虚拟摄像头组件不包含在本移植中。*

## 使用与帮助

| 你的需求 | 入口 |
|---|---|
| 了解功能范围、模块与移植策略 | [项目简介](docs/项目简介.md) · [移植说明](docs/移植说明.md) |
| 使用 USB 文件传输或排查有线连接 | [有线连接实施方案](docs/有线连接实施方案.md) |
| 查阅全部文档与历史归档 | [文档索引](docs/README.md) |
| 连接失败、黑屏或蓝牙反控无响应 | [问题反馈指南](SUPPORT.md) · [有线连接排障](docs/有线连接实施方案.md) |

## 从源码构建

在 **DevEco Studio 或 Command Line Tools** 环境上准备：

- HarmonyOS SDK（需包含 `openharmony` 与 `hms` 的 ETS 声明），以及对应的 Node 与 `hvigorw` 工具链。
- **签名说明**：为避免泄露个人证书与密码，公开仓库中的 [`build-profile.json5`](build-profile.json5) 已将 `signingConfigs` 留空，直接执行下方命令生成的是**未签名 HAP**（适合编译验证）。若要安装到真机并启用 USB 有线投屏（`ohos.permission.ACCESS_DDK_USB` ACL），请使用你自己的开发者证书与带 USB ACL 的 `.p7b` profile 在 DevEco Studio「项目结构 → 签名配置」中配置签名（**请勿把含密码与个人路径的配置提交回公开仓库**），再执行构建生成 `entry-default-signed.hap`。

在终端中执行：

```sh
git clone https://github.com/zhangziqizZ/iPhoneMirror.git
cd iPhoneMirror
sh hvigorw assembleHap --mode module -p product=default
```

构建并签名后，产物位于 `entry/build/default/outputs/default/entry-default-signed.hap`，可用 `hdc install entry-default-signed.hap` 直接安装。

提交代码前建议运行仓库自检脚本：

```sh
python3 tools/check_arkts_types.py .
python3 tools/check_alias_narrowing.py .
python3 tools/sync_license_files.py --check
python3 tools/add_spdx_headers.py --check
```

## 项目架构

ArkUI 界面管理设备、会话与窗口，未改动的上游 C++ 核心负责 USB / QuickTime 采集、解码与音视频处理，鸿蒙平台桥接层补齐 USB DDK、AVCodec、OHAudio、EGL/GLES 与蓝牙 HID 实现。

```mermaid
flowchart LR
    Device["iPhone / iPad"] -->|USB / QuickTime| Core["C++ 音视频核心（与上游一致）"]
    Device -->|AirPlay| AirPlay["AirPlay / mDNS 无线接收"]
    AirPlay --> Core
    Core --> Output["EGL/GLES 预览 / OHAudio 声音"]
    App["ArkUI 界面"] -->|NAPI libim_core.so · 会话与设置| Core
    App -->|鼠标与键盘输入| BLE["BLE HID"]
    BLE --> Device
```

| 模块 | 职责 |
|---|---|
| `AppScope` / `hvigor` | 应用级配置、分层图标与 `hvigor-config.json5` 构建配置 |
| `entry/src/main/ets` | ArkTS / ArkUI 界面、独立子窗口、设置与 6 语言词典 |
| `entry/src/main/cpp/Core` | 上游 C++20 核心（109 个文件与上游 `v1.8.6-pre3` sha256 逐字节一致） |
| `entry/src/main/cpp/ohos` | 鸿蒙平台桥接：USB DDK、解码与渲染、OHAudio 音频、蓝牙 HID |
| `entry/src/main/cpp/types` | NAPI 模块 `libim_core.so` 的类型声明 |
| `tools` / `docs` | 仓库自检脚本、诊断探针与[文档目录](docs/README.md) |

移植设计与代码结构详见[项目简介](docs/项目简介.md)与[移植说明](docs/移植说明.md)。

## 参与项目

欢迎通过本移植仓库的 [GitHub Issues](https://github.com/zhangziqizZ/iPhoneMirror/issues) 反馈鸿蒙版问题和提出建议，也可以加入鸿蒙版 [**QQ群 1141902129**](https://qm.qq.com/q/1jgQMaYX2G) 或上游 [QQ群 1050045279](https://qm.qq.com/q/3mQLkBm7gs) 交流体验。反馈前请先阅读 [SUPPORT.md](SUPPORT.md)，并附上应用版本、鸿蒙 / iOS 系统版本、连接方式和复现步骤；日志中的设备标识（UDID）与个人信息请先脱敏。

贡献可以从改进文档、多语言翻译、报告设备兼容性或修复一个具体问题开始。提交代码前请阅读[贡献指南](CONTRIBUTING.md)。

安全漏洞请按照 [SECURITY.md](SECURITY.md) 指引通过本仓库 GitHub 私密漏洞报告（Security Advisories）提交。

## 支持项目

Mirract 免费开源，所有功能均免费使用，捐赠完全自愿。

- **支持本移植**：欢迎为本仓库点一个 **Star**，或在应用内「关于 → 支持作者」查看说明；也感谢你的问题反馈与贡献。
- **支持上游原版作者 RayrenSX**：可前往上游项目的[赞赏说明（中文）](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/zh-CN/DONATE.md) · [PayPal](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/en/DONATE.md#paypal)。

## 社区移植

感谢社区开发者把 Mirract 带到更多平台。以下版本由各自作者独立维护，功能、下载与兼容性以对应项目为准。

| 平台 | 维护者 | 项目 |
|---|---|---|
| Linux | [@furruka](https://github.com/furruka) | [仓库](https://github.com/furruka/iPhoneMirror) · [移植说明](https://github.com/furruka/iPhoneMirror/blob/linux-port/docs/LINUX_PORT.md) |
| HarmonyOS（鸿蒙 PC） | [@zhangziqizZ](https://github.com/zhangziqizZ) / B站 @Fantasy_zzq | [仓库](https://github.com/zhangziqizZ/iPhoneMirror) · [移植说明](https://github.com/zhangziqizZ/iPhoneMirror/blob/main/docs/移植说明.md) |

本仓库即上表中的 HarmonyOS（鸿蒙 PC）移植项目。上游原版项目：[RayrenSX/iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror)（作者 **RayrenSX**）；本移植应用开发者（`vendor`）为 **FantasyZZQ**。

## 许可与致谢

本移植与上游 Mirract 自有代码均采用 [GPL-3.0-only](LICENSE)。分发修改版时，请遵守 GPLv3 的源码提供、版权声明和同许可证分发要求。第三方组件遵循各自许可证，详见[第三方声明](THIRD_PARTY_NOTICES.md)。

感谢 [danielpaulus/quicktime_video_hack](https://github.com/danielpaulus/quicktime_video_hack) 和 [chotgpt/quicktime_video_hack_windows](https://github.com/chotgpt/quicktime_video_hack_windows) 提供的协议研究参考。

Apple、iPhone、iOS、QuickTime 是 Apple Inc. 的商标。本项目与 Apple Inc. 无隶属、赞助或认可关系。

---

_Modification notice（GPL-3.0 section 5(a) 修改声明）：本项目为 <https://github.com/RayrenSX/iPhoneMirror> 的衍生移植作品。首次鸿蒙移植修改日期：2026-11-07；最近更新：2026-12-27。_
