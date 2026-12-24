// SPDX-License-Identifier: GPL-3.0-only
//
// LicenseWindow.ets —— 子窗口：开源许可与第三方声明（随包全文阅读器）
//
// 为什么要有这个窗口
// ------------------
// GPL-3.0 section 4：*"if you distribute copies of the Program ... in object
// code form ... you must cause the appropriate notices to be displayed"*，且
// 二进制分发必须**随附许可证副本**。本工程的 HAP 就是二进制分发物，所以
//   · 许可证副本已经打进包内（entry/src/main/resources/rawfile/licenses/，
//     由 tools/sync_license_files.py 从权威副本同步，见该脚本头部说明）；
//   · 但**打进包里不等于用户看得到** —— 鸿蒙应用私有目录里的文件用户点不开，
//     「许可证信息」按钮此前只跳 GitHub 的 LICENSE，第三方声明（THIRD_PARTY_NOTICES）
//     在应用内完全不可达。
// 本窗口就是补上这一段：从 rawfile 读出随包文本，直接在应用里展示。
//
// 文本从哪来
// ----------
//   rawfile/licenses/gpl-3.0.txt               GPL-3.0 全文（本项目）
//   rawfile/licenses/third-party-notices.md   第三方组件声明
//   rawfile/licenses/openssl-apache-2.0.txt   OpenSSL 3（Apache-2.0）
//   rawfile/licenses/fdk-aac.txt               Fraunhofer FDK AAC
//   rawfile/licenses/airplayserver-mit.txt     AirPlayServer（MIT）
//   rawfile/licenses/playfair-gpl-3.0.txt      PlayFair（GPL-3.0）
//   rawfile/licenses/fluent-icons-mit.txt      Fluent System Icons（MIT）
//
// ★ 为什么文件名全小写：鸿蒙资源名规范要求小写字母 + 下划线，rawfile 虽然宽松，
//   保持小写可以彻底避开资源编译器的命名校验。
//
// ★ 为什么不用 $rawfile()：那个宏只能给 Image/Video 这类组件当 URL 用，拿不到
//   文本内容；读文本只能用 resourceManager.getRawFileContent（异步）+
//   util.TextDecoder 解码。
//
// ── 窗口属性 ───────────────────────────────────────────────────────────────
//   760×620，可缩放（SubWindowHost.open 里按 vp→px 换算后设尺寸）。
//   布局：左侧文档列表（固定 240vp）+ 右侧全文滚动区。
//   全文用等宽字体（monospace）—— 许可证是逐行读的代码式文本，等宽才不串行。

import { BusinessError } from '@ohos.base';
import common from '@ohos.app.ability.common';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';
import {
  SubWindowShell, SubWindowHost, PrimaryButton,
  SUBWINDOW_ROW_GAP, SubWindowSpec,
} from '../../common/SubWindow';
import {
  ACCENT, DARK, TEXT, MUTED_TEXT, CARD, CONTROL_FILL,
} from '../../common/Theme';
import { t } from '../../common/i18n';

const TAG: string = 'im_license';
const DOMAIN: number = 0x0100;

export const WINDOW_NAME: string = 'LicenseWindow';
export const PAGE_PATH: string = 'pages/windows/LicenseWindow';

/** 左侧列表宽度（vp）。 */
const LIST_WIDTH: number = 240;
/** 左侧条目高度（vp）。 */
const ITEM_HEIGHT: number = 46;
/** 条目之间的间隔（vp）。 */
const ITEM_GAP: number = 4;

/** 一份许可文档。 */
export class LicenseDocument {
  /** 显示标题（本地化）。 */
  readonly title: string;
  /** 一句话说明这份文本管的是谁。 */
  readonly subtitle: string;
  /** rawfile 内的相对路径（相对 rawfile 根，不含 "rawfile/" 前缀）。 */
  readonly path: string;

  constructor(title: string, subtitle: string, path: string) {
    this.title = title;
    this.subtitle = subtitle;
    this.path = path;
  }
}

/** Strings。 */
const S_TITLE = (): string => t('开源许可');
const S_SUBTITLE = (): string => t('本应用随包附带的许可证全文与第三方声明。');
const S_LOADING = (): string => t('正在读取…');
const S_LOAD_FAILED = (): string => t('读取失败：%s');
const S_CLOSE = (): string => t('关闭');

/**
 * 七份随包文本。顺序即左侧列表顺序。
 *
 * ★ title / subtitle 存的是**简体中文原文**（不是 t() 的返回值）——
 *   翻译在 build() 期间由 t(doc.title) 现场做，这样才能跟语言档位建立联动。
 *   若在模块加载期就 t() 掉，切语言时左侧列表会留着一半语言不跟着变。
 *   （工程惯例见各处 `const S_X = (): string => t('...')` 的惰性写法。）
 */
const DOCUMENTS: LicenseDocument[] = [
  new LicenseDocument('GPL-3.0（本项目）', '本项目许可证全文',
    'licenses/gpl-3.0.txt'),
  new LicenseDocument('第三方组件声明', '各组件的许可与归属',
    'licenses/third-party-notices.md'),
  new LicenseDocument('Apache-2.0（OpenSSL）', 'AFC 的 TLS 运行时',
    'licenses/openssl-apache-2.0.txt'),
  new LicenseDocument('FDK AAC（Fraunhofer）', '音频编码器，无专利授权',
    'licenses/fdk-aac.txt'),
  new LicenseDocument('MIT（AirPlayServer）', 'AirPlay 接收端运行时',
    'licenses/airplayserver-mit.txt'),
  new LicenseDocument('GPL-3.0（PlayFair）', 'FairPlay 密钥协商',
    'licenses/playfair-gpl-3.0.txt'),
  new LicenseDocument('MIT（Fluent System Icons）', '界面图标矢量路径',
    'licenses/fluent-icons-mit.txt'),
];

/**
 * 按原版打开这个子窗口。
 *
 * ★ .catch 里不允许再抛异常：Promise 拒绝回调里取 undefined.message 会二次抛错，
 *   会被运行时当成未捕获异常结束应用（与其它子窗口同律）。
 */
export function open_license(ctx: common.Context): void {
  const spec: SubWindowSpec = {
    name: WINDOW_NAME,
    page: PAGE_PATH,
    title: S_TITLE(),
    width: 760,
    height: 620,
    resizable: true,
    minWidth: 640,
    minHeight: 460,
    modal: false,
  };
  SubWindowHost.open(ctx, spec).catch((error: BusinessError): void => {
    const reason: string = error !== undefined && error !== null && error.message !== undefined
      ? error.message : '未知原因';
    hilog.error(DOMAIN, TAG, '打开失败: %{public}s', reason);
  });
}

@Entry
@Component
struct LicenseWindow {
  /** 当前选中的文档下标。 */
  @State selectedIndex: number = 0;
  /** 当前文档的全文。 */
  @State bodyText: string = S_LOADING();
  /** 窗口是否已销毁（异步读取回来时可能已经关窗）。 */
  private destroyed: boolean = false;

  aboutToAppear(): void {
    this.load_document(0);
  }

  aboutToDisappear(): void {
    this.destroyed = true;
  }

  /**
   * 取本页所在的 Ability 上下文。
   *
   * 走 UIContext → getHostContext() 这条正路（与 AboutWindow.ets 同写法）：
   * 无参 getContext() 在新 SDK 上已废弃，抛错没人接管会结束应用。
   */
  private ability_context(): common.Context | null {
    try {
      const hosted: common.Context | undefined = this.getUIContext().getHostContext();
      if (hosted !== undefined && hosted !== null) {
        return hosted;
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, '取 Ability 上下文失败: %{public}s',
        (error as BusinessError).message);
    }
    return null;
  }

  /**
   * 读 rawfile 里的文本并显示。
   *
   * 失败不静默：把原因写进正文，用户能看见"为什么这里没有全文"，
   * 而不是看到一片空白（这个工程一贯禁止假成功）。
   */
  private async load_document(index: number): Promise<void> {
    const doc: LicenseDocument = DOCUMENTS[index];
    this.selectedIndex = index;
    this.bodyText = S_LOADING();
    try {
      const ctx: common.Context | null = this.ability_context();
      if (ctx === null) {
        this.bodyText = S_LOAD_FAILED().replace('%s', '取不到应用上下文');
        return;
      }
      const bytes: Uint8Array = await ctx.resourceManager.getRawFileContent(doc.path);
      if (this.destroyed) {
        return;
      }
      const text: string = util.TextDecoder.create('utf-8').decodeToString(bytes);
      this.bodyText = text.length > 0 ? text : S_LOAD_FAILED().replace('%s', '文件为空');
    } catch (error) {
      const failure: BusinessError = error as BusinessError;
      const reason: string = failure !== undefined && failure !== null && failure.message !== undefined
        ? failure.message : '未知原因';
      hilog.error(DOMAIN, TAG, '读取 %{public}s 失败: %{public}s', doc.path, reason);
      if (!this.destroyed) {
        this.bodyText = S_LOAD_FAILED().replace('%s', reason);
      }
    }
  }

  /** 左侧文档列表。 */
  @Builder
  document_list() {
    Column() {
      ForEach(DOCUMENTS, (doc: LicenseDocument, index: number): void => {
        Column() {
          // t() 在 build() 期间调用 → 与语言档位联动，切语言时列表跟着重译。
          Text(t(doc.title))
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.selectedIndex === index ? ACCENT : TEXT)
            .width('100%');
          Text(t(doc.subtitle))
            .fontSize(11)
            .fontColor(MUTED_TEXT)
            .width('100%')
            .margin({ top: 2 });
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .height(ITEM_HEIGHT)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 12, right: 12 })
        .borderRadius(10)
        .backgroundColor(this.selectedIndex === index ? CONTROL_FILL : CARD)
        .margin({ bottom: ITEM_GAP })
        .onClick((): void => { this.load_document(index); });
      }, (doc: LicenseDocument, index: number): string => `${index}_${doc.path}`);
    }
    .width(LIST_WIDTH)
    .alignItems(HorizontalAlign.Start);
  }

  /** 右侧全文滚动区。 */
  @Builder
  document_body() {
    Scroll() {
      Text(this.bodyText)
        .fontSize(11)
        .fontColor(TEXT)
        .fontFamily('monospace')
        .lineHeight(16)
        .width('100%')
        .copyOption(CopyOptions.LocalDevice);
    }
    .width('100%')
    .height('100%')
    .padding(14)
    .borderRadius(10)
    .backgroundColor(CARD)
    .scrollBar(BarState.Auto)
    .align(Alignment.Top);
  }

  /** 主体：左列表 + 右全文。 */
  @Builder
  content() {
    Row() {
      this.document_list();
      this.document_body();
    }
    .width('100%')
    .height('100%')
    .alignItems(VerticalAlign.Top);
  }

  /** 底部按钮条：关闭（右）。 */
  @Builder
  actions() {
    PrimaryButton({
      label: S_CLOSE(),
      minButtonWidth: 96,
      on_action: (): void => { SubWindowHost.close(WINDOW_NAME); },
    });
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: S_TITLE(),
        subtitle: S_SUBTITLE(),
        gap: SUBWINDOW_ROW_GAP,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 0,
        actionsSplit: false,
        content: (): void => { this.content(); },
        actions: (): void => { this.actions(); },
      });
    }
  }
}
