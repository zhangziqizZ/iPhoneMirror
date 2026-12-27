# iPhoneMirror · 鸿蒙 PC 版

**在鸿蒙电脑上投屏 iPhone。**

iPhoneMirror 鸿蒙版是上游 [iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror)
（Windows 版）的鸿蒙 PC（HarmonyOS 2in1）移植：把上游的协议栈与采集状态机整棵搬过来，
只补一层鸿蒙平台实现（USB DDK / AVCodec / OHAudio / EGL / 自研 mDNS）。

USB 有线采集与 AirPlay 无线接收同在一套界面里，低延迟、不经过任何云端中转。

> 状态标记：✅ 已实现可用 · 🚧 已实现但开发中或待真机复验 · 🧪 实验性（**开发中，不保证可用**）· ⛔ 尚未实现

详细功能与代码结构见 [`docs/项目简介.md`](docs/项目简介.md) 与
[`docs/移植说明.md`](docs/移植说明.md)。

## 上游对齐与版本说明

- **上游项目**：[RayrenSX/iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror)（原作者 **RayrenSX**，GPL-3.0）
- **当前对齐上游版本**：`v1.8.6-pre3`（`entry/src/main/cpp/Core` 共 109 个文件与上游逐字节一致）
- **本移植仓库**：[zhangziqizZ/iPhoneMirror](https://github.com/zhangziqizZ/iPhoneMirror) · HarmonyOS 应用开发者（`vendor`）：**FantasyZZQ**
- **版本号说明**：鸿蒙 `app.json5` 的 `versionName` 规范仅允许数字和点，包内版本号记为 **`1.8.6`**（`versionCode` 为 `1008006`）；应用界面内的版本胶囊与关于页同步显示上游版本标识 **`v1.8.6-pre3`**。


## ⚠ 请先读：当前版本的功能成熟度

本版本请把 **「AirPlay 无线接收 / USB 有线投屏 / 音频」当作主要功能**。

**USB 有线投屏的签名 ACL 已就位，带该权限声明的 HAP 可以直接安装。**
`ohos.permission.ACCESS_DDK_USB` 是 `system_basic` 级、必须进签名 profile 的
`acls.allowed-acls`。当前签名材料（`~/.ohos/config/default_iPhoneMirror-ohos*.p7b`，
即 [`build-profile.json5`](build-profile.json5) 的 `signingConfigs` 所指向的那份）里
已含这条 ACL，产出的 `entry-default-signed.hap` 的 `module.json` 也带着该声明
⇒ 装包不再被 `9568289` 拦下，`OH_Usb_Init()` 也不再因权限返回 `201`。
此前本文件里「ACL 拿不到、装不上、请用 AirPlay」的说法**已作废**。

有线链路剩下的不是签名，而是**真机复验**：驱动扩展 bind（`22900001`）、设备枚举与
「信任此电脑」弹窗。状态与排障步骤见
[`docs/有线连接实施方案.md`](docs/有线连接实施方案.md)。usbManager fd 备用通道已能
绕开 bind 闸门；应用内「文件」入口（iOS AFC）走的正是这条备用通道，浏览 iPhone 内部
存储不查签名 ACL。

**蓝牙反向控制（鼠标放到投屏画面上操控 iPhone）仍在实现阶段，不保证可用。**
目前的表现可能是：iPhone 的蓝牙列表里能看到本机、也能配对成功，但 **iPhone 上
始终不出现鼠标指针**。这是**已知情况**，不是你的操作错了，也不是配置问题。

这条功能的问题是**欢迎反馈**的（我们需要现场数据才能往下推进），但请不要把它
当成"本版本应该能用"的功能 —— 它没有可用性承诺。提 issue 前请先读
[SUPPORT.md](SUPPORT.md) 开头那段，并按 § 二 的步骤 A 附上「复制诊断」的输出。

## 关键能力

- ✅ 应用内文件资源管理器（iOS AFC，有线）—— 侧边栏「文件」入口，走 usbManager 授权通道，不需要受限权限
- 🚧 USB 有线投屏（画面采集，iPhone/iPad，Lightning 与 USB-C）—— **签名 ACL 已就位、HAP 可安装**；驱动绑定与真机链路仍在复验，见上方「请先读」
- ✅ AirPlay 无线接收（局域网内 iPhone 屏幕镜像）
- ✅ EGL/GLES 预览渲染、多设备并存
- 🧪 蓝牙反控鼠标（鼠标放到投屏画面上即可操控 iPhone）—— **开发者预览，仍在实现阶段，不保证可用**。iOS 18+ 用户另须开「辅助触控」+ 在系统蓝牙设置里配对，详见 [SUPPORT.md](SUPPORT.md)
- ⛔ 有线反控（上游靠外部 Python 桥走 usbmux + DDI；本工程不包含）

## 平台要求

- 鸿蒙 PC（HarmonyOS NEXT，2in1）
- iPhone/iPad：iOS 13.4+（iOS 18+ 反控需开「辅助触控」）
- 鸿蒙系统蓝牙权限（应用首次启用反控时会弹窗申请）

## 给用户的支持

- **遇到问题请先看** [**SUPPORT.md**](SUPPORT.md) — 含"必读的三步"（iOS 端配置 / 取诊断按钮 / 提交 issue 时必须贴的信息）
- **想知道哪些功能还没做** — 同上文件"已知不实现"一节

## 给开发者的参与方式

- **想贡献代码请看** [**CONTRIBUTING.md**](CONTRIBUTING.md) — 含构建步骤、两条自检脚本、提 PR 前的硬规则
- **命令行快速构建签名 HAP**（需已配置工具链与签名材料）：
  `sh hvigorw assembleHap --mode module -p product=default`
  产物位于 `entry/build/default/outputs/default/entry-default-signed.hap`
- **了解工程整体策略** — [`docs/移植说明.md`](docs/移植说明.md)（面向维护者）

## 安全与社区

- [**SECURITY.md**](SECURITY.md) — 含 UDID / 配对记录 / USB 抓包的报告**请私密**，不要公开提 issue
- [**CODE_OF_CONDUCT.md**](CODE_OF_CONDUCT.md) — 社区行为准则（Contributor Covenant）

## 反馈

提 issue 请走本仓库的 [Issue 页面](../../issues)。
请按模板（bug 报告 / 功能请求）填好后提交；SUPPORT.md 里列了"必填信息清单"。

## 版本

完整变更日志见 [**CHANGELOG.md**](CHANGELOG.md)。

## 许可

本项目以 **GPL-3.0-only** 发布（上游同许可）。第三方组件各自保留其原始许可，
详见 [`LICENSE`](LICENSE) 与 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)。

许可证全文与第三方声明**随 HAP 一起分发**（`entry/src/main/resources/rawfile/licenses/`），
应用内「关于 → 许可全文」可直接阅读。两者由
[`tools/sync_license_files.py`](tools/sync_license_files.py) 从源码树里的权威副本同步，
`python3 tools/sync_license_files.py --check` 可校验是否漂移。

随包分发的许可文本共七份：GPL-3.0（本项目）、第三方组件声明、OpenSSL（Apache-2.0）、
Fraunhofer FDK AAC（FDK AAC License）、AirPlayServer（MIT）、PlayFair（GPL-3.0）、
Microsoft Fluent System Icons（MIT）。

自有源文件（`entry/src/main/cpp/ohos/**` 与 `entry/src/main/ets/**`）逐个标注
`SPDX-License-Identifier: GPL-3.0-only`；`entry/src/main/cpp/Core/**` 与
`entry/src/main/cpp/third_party/**` 是逐字节上游拷贝，按 CONTRIBUTING § 1.1 保持零改动，
由仓库根 `LICENSE` 覆盖。`python3 tools/add_spdx_headers.py --check` 可校验覆盖情况。

## 免责声明

本项目**非 Apple 官方软件**，与 Apple Inc. 无任何关联。AirPlay 与 QuickTime
屏幕采集属于 Apple 的私有协议；本项目仅作自有设备调试用途。

本程序按「现状」提供，不附带任何明示或默示的担保，包括适销性与特定用途
适用性的担保。

---

_本项目是上游 iPhoneMirror 的衍生作品，遵循 GPL-3.0 section 5(a) 显著标注_
_modification notice：原项目见 <https://github.com/RayrenSX/iPhoneMirror>。_
_修改日期：2026-11-07（鸿蒙移植；首次在 GPL-3.0-only 下发布）。_