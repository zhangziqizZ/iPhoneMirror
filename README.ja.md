> **セキュリティ警告**　`mirract[.]app` と `iphonemirror[.]cn` は本プロジェクトおよび上流プロジェクトとは無関係です。両サイトからのダウンロードは避けてください。[上流公式リリース](https://github.com/RayrenSX/iPhoneMirror/releases) から取得するか、本リポジトリのソースからビルドしてください。

<p align="center">
  <img src="docs/images/mirract-icon.png" width="96" alt="Mirract アイコン">
</p>

<h1 align="center">Mirract</h1>

<p align="center">
  <strong>HarmonyOS PC で iPhone・iPad の画面を映し、操作する。</strong><br>
  USB と AirPlay · システム音声 · 複数デバイス · ローカル低遅延処理
</p>

<p align="center">
  <a href="docs/releases/README.md"><img src="https://img.shields.io/badge/version-1.8.6--pre3-2763CA" alt="1.8.6-pre3"></a>
  <img src="https://img.shields.io/badge/platform-HarmonyOS%20PC%20(2in1)-E64646" alt="HarmonyOS PC">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--only-3DA639.svg" alt="GPL-3.0-only"></a>
  <a href="https://qm.qq.com/q/1jgQMaYX2G"><img src="https://img.shields.io/badge/QQ-1141902129-12B7F5?logo=qq&amp;logoColor=white" alt="HarmonyOS版 QQグループ 1141902129"></a>
</p>

<p align="center">
  <a href="#ダウンロード">ダウンロード</a> · <a href="#クイックスタート">クイックスタート</a> · <a href="#操作方法と利用条件">操作の条件</a> · <a href="#ソースからビルド">ビルド</a> · <a href="docs/README.md">ユーザーガイド</a> · <a href="#開発を支援">開発を支援</a>
</p>

<p align="center"><a href="README.en.md">English</a> · <a href="README.zh-CN.md">简体中文</a> · <strong>日本語</strong></p>

![Mirract のメイン画面](docs/images/user-guide/mirract-main.png)

Mirract HarmonyOS 版は、オープンソースの iPhone / iPad ミラーリングツール [Mirract](https://github.com/RayrenSX/iPhoneMirror)（原作者 **RayrenSX**、Windows 版）の **HarmonyOS PC（2in1）向けコミュニティ移植版**です。USB またはローカルネットワークの AirPlay で、映像とシステム音声を HarmonyOS PC に映し出します。独立ウィンドウ、複数デバイスの同時表示、ローカルファイル管理にも対応しています。メディア処理はすべて本機で行われ、クラウド経由の中継はありません。

## コミュニティ

**HarmonyOS 版 QQ グループ**に参加して、HarmonyOS PC での利用体験の共有、質問、機能の提案ができます（HarmonyOS 移植版の不具合は本リポジトリの Issues にも報告できます）。

- [**HarmonyOS 版 QQ グループ：1141902129**](https://qm.qq.com/q/1jgQMaYX2G)（リンクをクリックして参加、または QQ でグループ番号を検索）
- 上流 Windows 版コミュニティ：[QQ グループ **1050045279**](https://qm.qq.com/q/3mQLkBm7gs)（原作者 RayrenSX が管理）

## ダウンロード

**HarmonyOS PC（HarmonyOS NEXT、2in1）** · アプリ開発者（`vendor`）：**FantasyZZQ** · 対応する上流バージョン：**`v1.8.6-pre3`**

| バージョン | パッケージ（HAP） | サイズ / 備考 | 変更点 |
| --- | :---: | :---: | :---: |
| **最新のビルド済み**<br>[1.1.1](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) | **[未署名 HAP をダウンロード](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.1/entry-default-unsigned.hap)** | 14.5 MiB<br>未署名ビルド | [リリース](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.1) |
| **過去のビルド済み**<br>[1.1.0](https://github.com/zhangziqizZ/iPhoneMirror/releases/tag/v1.1.0) | **[未署名 HAP をダウンロード](https://github.com/zhangziqizZ/iPhoneMirror/releases/download/v1.1.0/entry-default-unsigned.hap)** | 8.7 MiB<br>未署名ビルド | [リリースノート](docs/releases/v1.1.0.md) |

- **ビルド済みパッケージは未署名** — GitHub Releases の `entry-default-unsigned.hap` は未署名のため、端末にインストールする前に `ohos.permission.ACCESS_DDK_USB`（ACL）を含む独自の証明書とプロファイルで再署名が必要です。
- **推奨：ソースから署名済みパッケージをビルド** — 公開リポジトリには個人の署名情報は含まれていないため、[ソースからビルド](#ソースからビルド)の案内に従ってご自身の署名材料（USB ACL 入り）を設定してビルドすると、直接インストール可能な **`entry-default-signed.hap`** が生成され、`9568289` エラーを回避できます。詳しくは[ソースからビルド](#ソースからビルド)を参照してください。
- **バージョン表記について** — HarmonyOS の `versionName` は数字とドットのみ許可されるため、パッケージ内は `1.8.6`（`versionCode` `1008006`）とし、アプリ内のバッジと「このアプリ」画面では上流と同じ **`v1.8.6-pre3`** を表示します。

[すべてのリリース](https://github.com/zhangziqizZ/iPhoneMirror/releases) · [上流リリース](https://github.com/RayrenSX/iPhoneMirror/releases) · [変更履歴](CHANGELOG.md)

> 事前ビルドパッケージはストア向けの商用署名を受けていません。信頼できる開発者プロファイルで署名してインストールしてください。iOS のアップデートにより USB / AirPlay の互換性に影響が出る場合があります。

## クイックスタート

### 初回起動：セットアップウィザードを完了する

初回起動時は、アプリ内の初回セットアップウィザード（First-run setup）に従って基本設定を選び、デバイスと接続に関する案内を確認して設定を保存します。後からアプリ内の案内から再確認することもできます。

### USB で接続

1. Mirract を起動し、USB ケーブルで iPhone / iPad を接続してロックを解除し、「このコンピュータを信頼」を選択します。
2. ソース一覧で対象デバイスを選び、「ミラーリング開始」をクリックします（端末の信頼確認画面が表示された場合は案内に従います）。
3. USB の署名 ACL は組み込まれており、署名済みパッケージは直接インストールできます。ドライバー拡張のバインドとデバイス列挙は実機検証中です。内蔵の「ファイル」（iOS AFC）は `usbManager` の認可経路を使うため、この制限付き権限に依存しません。

詳細な検証状況とトラブルシューティングは[有線接続の実施ガイド](docs/有线连接实施方案.md)を参照してください。

### AirPlay で接続

1. コンピュータと iPhone / iPad を同じローカルネットワークに接続し、Mirract を起動したままにします。
2. iPhone / iPad のコントロールセンターで「画面ミラーリング」を開き、本機の AirPlay レシーバー名を選択します。

レシーバー名と画質は「設定 → 投屏（投影）→ ワイヤレス AirPlay（無線 AirPlay）」で変更できます。現在この移植版では、AirPlay 経由の接続が最も手軽で安定した使い方です。

## 操作方法と利用条件

ミラーリングと操作は個別に設定されます。**画面が映ることと、操作ができることは別です。**

### USB / ワイヤレスのタッチ操作

- **この HarmonyOS 移植版には含まれていません。** 上流 Windows 版のタッチ操作は DDI の準備と外部 Python ブリッジ `iUsbBridge` に依存しており、本移植には組み込まれていません。
- 通常の USB / AirPlay の**ミラーリング**はタッチ操作なしで利用できます。

### Bluetooth 操作（実験的・動作保証なし）

- **PC の条件**：Bluetooth 搭載で BLE ペリフェラルロール（Peripheral role）に対応する HarmonyOS PC が必要です。初回利用時のプロンプトで Bluetooth 権限を許可してください。
- **端末の条件**：iPhone / iPad の「設定 → アクセシビリティ → タッチ → AssistiveTouch（アシスティブタッチ）」をオンにし（iOS 18 以降は必須）、案内に従って HID ペアリングとバインドを完了します。
- **現在の状況と違い**：17.4 のバージョン要件、開発者モード、DDI や脱獄は不要です。ただし開発中のため、**ペアリングが成功しても iPhone 上にマウスポインタが表示されない場合があります**。提供されるのはポインタとキーボード入力で、マルチタッチやキー割り当てには対応していません。報告前に [SUPPORT.md](SUPPORT.md) をお読みください。

## できること

- **スマホをデスクトップに置いて使う**：システム音声の再生、独立プレビューウィンドウ、最前面表示の切り替え、角丸や本体フレーム表示のカスタマイズ。
- **複数の端末を同時に表示**：各端末が独立したセッションを持ち、メインプレビューを切り替えても他の画面は表示を続けられます。
- **USB 経由でファイルを参照**：サイドバーの「ファイル」（iOS AFC）から `usbManager` の認可経路で端末内部ストレージを閲覧できます（制限付き権限不要）。
- **マウスで端末を操作（実験的）**：「アシスティブタッチ」を有効にし、BLE HID 経由で iPhone にポインタとキーボード入力を送信します（[操作の条件](#操作方法と利用条件)を参照）。

*注：Windows 版専用の `iUsbBridge` タッチブリッジ、独立ドライバーマネージャー、RTMP / SRT / WHIP 配信、OBS 出力、仮想カメラは本移植には含まれていません。*

## ガイドとヘルプ

| 目的 | 入口 |
|---|---|
| 機能の範囲・モジュール・移植方針を知る | [プロジェクト概要](docs/项目简介.md) · [移植の説明](docs/移植说明.md) |
| 有線接続の確認や USB ファイル転送 | [有線接続の実施ガイド](docs/有线连接实施方案.md) |
| ドキュメント一覧と過去の記録を見る | [ドキュメント一覧](docs/README.md) |
| 接続・映像・Bluetooth 操作の問題を解決する | [サポートガイド](SUPPORT.md) · [有線トラブルシューティング](docs/有线连接实施方案.md) |

## ソースからビルド

**DevEco Studio または Command Line Tools** 環境を用意します：

- HarmonyOS SDK（`openharmony` と `hms` の両方の ETS 宣言を含むこと）と、対応する Node、`hvigorw` ツールチェーン。
- **署名について**：個人の証明書やパスワードの漏洩を防ぐため、公開リポジトリの [`build-profile.json5`](build-profile.json5) では `signingConfigs` を空にしています。そのため以下のコマンドだけでは**未署名 HAP** が生成されます。実機へインストールし、USB 有線ミラーリング（`ohos.permission.ACCESS_DDK_USB` ACL）を使うには、ご自身の証明書と USB ACL 対応の `.p7b` プロファイルを DevEco Studio の署名設定で構成し（**公開リポジトリへの再コミットは避けてください**）、ビルドして `entry-default-signed.hap` を生成してください。

ターミナルで実行します：

```sh
git clone https://github.com/zhangziqizZ/iPhoneMirror.git
cd iPhoneMirror
sh hvigorw assembleHap --mode module -p product=default
```

署名済みビルドの出力は `entry/build/default/outputs/default/entry-default-signed.hap` です。`hdc install entry-default-signed.hap` でインストールできます。

コードを提出する前に、リポジトリのチェックを実行してください：

```sh
python3 tools/check_arkts_types.py .
python3 tools/check_alias_narrowing.py .
python3 tools/sync_license_files.py --check
python3 tools/add_spdx_headers.py --check
```

## アーキテクチャ

ArkUI アプリがデバイス、セッション、ウィンドウを管理し、無改変の上流 C++ コアが USB / QuickTime キャプチャ、デコード、メディア処理を担当します。HarmonyOS のプラットフォーム層が USB DDK、AVCodec、OHAudio、EGL/GLES、BLE HID を実装します。

```mermaid
flowchart LR
    Device["iPhone / iPad"] -->|USB / QuickTime| Core["C++ メディアコア（上流版）"]
    Device -->|AirPlay| AirPlay["AirPlay / mDNS レシーバー"]
    AirPlay --> Core
    Core --> Output["EGL/GLES プレビュー / OHAudio"]
    App["ArkUI アプリ"] -->|NAPI libim_core.so · セッションと設定| Core
    App -->|ポインタとキーボード入力| BLE["BLE HID"]
    BLE --> Device
```

| モジュール | 役割 |
|---|---|
| `AppScope` / `hvigor` | アプリメタデータ、レイヤードアイコン、`hvigor-config.json5` ビルド設定 |
| `entry/src/main/ets` | ArkTS / ArkUI の UI、独立ウィンドウ、設定、6 言語の辞書 |
| `entry/src/main/cpp/Core` | 上流の C++20 コア（109 ファイルが上流 `v1.8.6-pre3` と SHA-256 で一致） |
| `entry/src/main/cpp/ohos` | HarmonyOS ブリッジ層：USB DDK、デコードと描画、OHAudio、Bluetooth HID |
| `entry/src/main/cpp/types` | NAPI モジュール `libim_core.so` の型定義 |
| `tools` / `docs` | セルフチェックスクリプト、診断プローブ、[ドキュメント一覧](docs/README.md) |

移植設計と構造については[プロジェクト概要](docs/项目简介.md)と[移植の説明](docs/移植说明.md)を参照してください。

## プロジェクトへの参加

不具合の報告や機能の提案は本移植リポジトリの [GitHub Issues](https://github.com/zhangziqizZ/iPhoneMirror/issues) へお願いします。[HarmonyOS 版の QQ グループ 1141902129](https://qm.qq.com/q/1jgQMaYX2G) でも利用体験を共有・相談できます。アプリのバージョン、HarmonyOS / iOS のバージョン、接続方式、再現手順を記載し、[SUPPORT.md](SUPPORT.md) を事前にご確認ください。ログに含まれる UDID や個人情報は伏せてください。

ドキュメントの改善、翻訳、端末互換性の報告、不具合修正からでも参加できます。コードを提出する前に[貢献ガイド](CONTRIBUTING.md)をお読みください。

セキュリティの脆弱性は [SECURITY.md](SECURITY.md) の案内に従い、GitHub の非公開の脆弱性報告（Security Advisories）から報告してください。

## 開発を支援

Mirract と本移植版は無料・オープンソースです。すべての機能は無料で利用でき、寄付は不要です。

- **本移植版の応援**：本リポジトリへの **Star** や、端末互換性の報告・フィードバックをぜひお願いします（アプリ内の「このアプリ → 作者を支援」からも確認できます）。
- **上流作者 RayrenSX の支援**：上流プロジェクトの[寄付ガイド（中文）](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/zh-CN/DONATE.md) · [PayPal](https://github.com/RayrenSX/iPhoneMirror/blob/main/docs/en/DONATE.md#paypal) から支援できます。

## コミュニティ移植版

Mirract を他のプラットフォームへ移植してくださる開発者に感謝します。各移植版は独立して維持されています。機能、ダウンロード、互換性は各プロジェクトをご確認ください。

| プラットフォーム | メンテナー | プロジェクト |
|---|---|---|
| Linux | [@furruka](https://github.com/furruka) | [リポジトリ](https://github.com/furruka/iPhoneMirror) · [移植の説明](https://github.com/furruka/iPhoneMirror/blob/linux-port/docs/LINUX_PORT.md) |
| HarmonyOS（PC） | [@zhangziqizZ](https://github.com/zhangziqizZ) / Bilibili @Fantasy_zzq | [リポジトリ](https://github.com/zhangziqizZ/iPhoneMirror) · [移植の説明](https://github.com/zhangziqizZ/iPhoneMirror/blob/main/docs/移植说明.md) |

本リポジトリは上記の HarmonyOS（PC）移植プロジェクトです。上流プロジェクト：[RayrenSX/iPhoneMirror](https://github.com/RayrenSX/iPhoneMirror)（作者 **RayrenSX**）。本移植のアプリ開発者（`vendor`）は **FantasyZZQ** です。

## ライセンスと謝辞

本移植と Mirract のオリジナルコードは [GPL-3.0-only](LICENSE) です。改変版の配布では、GPLv3 のソース提供、著作権表示、同一ライセンスでの配布要件に従ってください。サードパーティのコンポーネントには各ライセンスが適用されます。[サードパーティ通知](THIRD_PARTY_NOTICES.md)を参照してください。

プロトコル調査の参考を提供してくださった [danielpaulus/quicktime_video_hack](https://github.com/danielpaulus/quicktime_video_hack) と [chotgpt/quicktime_video_hack_windows](https://github.com/chotgpt/quicktime_video_hack_windows) に感謝します。

Apple、iPhone、iOS、QuickTime は Apple Inc. の商標です。本プロジェクトは Apple Inc. と提携しておらず、後援や承認も受けていません。

---

_改変通知（GPL-3.0 セクション 5(a)）：本プロジェクトは <https://github.com/RayrenSX/iPhoneMirror> から派生した移植作品です。初回移植の改変日：2026-11-07、最終更新：2026-12-27。_
