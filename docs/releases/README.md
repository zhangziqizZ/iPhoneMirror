# Mirract 鸿蒙 PC 版发布说明索引

返回[文档索引](../README.md)。版本变更见 [CHANGELOG](../../CHANGELOG.md)。

本目录记录本移植仓库的版本说明与历史归档。实际可下载安装包与校验信息以 [本仓库 GitHub Releases](https://github.com/zhangziqizZ/iPhoneMirror/releases) 为准；上游 Windows 原版发布记录见 [上游 Releases](https://github.com/RayrenSX/iPhoneMirror/releases)。

## 本移植版本

- **v1.8.6-pre3**（预发布）— [GitHub Release](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.8.6-pre3) · [简体中文发布说明](v1.8.6-pre3.zh-CN.md)：包名 `com.fantasyzzq.iphonemirror`，新增官方屏幕录制（仅窗口模式）等；附调试签名包（含 USB ACL，限授权设备）与未签名包（供自签），附 `SHA256SUMS.txt`。
- **v1.1.1** — [GitHub Release](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1)（预编译包为 `entry-default-unsigned.hap` 未签名包，需重签名安装；推荐[从源码构建](../../README.zh-CN.md#从源码构建)带签名版本）。
- **v1.1.0**（2026-11-07 归档）— [本地发布说明](v1.1.0.md) · [GitHub Release](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.0) · [历史变更日志归档](../CHANGELOG-archive.md)。

## 当前对齐的上游基线

- **上游 Mirract `v1.8.6-pre3`** — [上游 Release 页面](https://github.com/RayrenSX/iPhoneMirror/releases/tag/v1.8.6-pre3)。本移植的 C++ Core（`entry/src/main/cpp/Core`）与界面文案、窗口布局均对齐该版本；鸿蒙包内 `versionName` 为 `1.8.6`，界面显示 `v1.8.6-pre3`。
