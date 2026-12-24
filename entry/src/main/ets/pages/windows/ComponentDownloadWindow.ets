// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/ComponentDownloadWindow.xaml 的 ArkTS 翻译。
// 上游用于下载并安装 Windows 版 UxPlay 组件（UxPlayComponent.InstallAsync）。
// 鸿蒙版无该 Windows 组件安装后端：界面完整照搬，状态如实显示平台不支持，不伪造进度或成功。
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec,
  SettingsSection, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key } from '../../common/i18n';
import { TEXT, MUTED_TEXT, ACCENT, BORDER_SOFT } from '../../common/Theme';

export const WINDOW_NAME: string = 'ComponentDownloadWindow';
export const PAGE_PATH: string = 'pages/windows/ComponentDownloadWindow';

export function open_component_download(ctx: common.Context): void {
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('UxPlayDownloadTitle'), 580, 400, true, 480, 400));
}

@Entry
@Component
export default struct ComponentDownloadWindowPage {
  @State statusText: string = '';
  @State detailText: string = '';
  @State percentage: number = 0;
  @State canRetry: boolean = false;

  aboutToAppear(): void {
    this.report_unsupported(false);
  }

  private report_unsupported(isRetry: boolean): void {
    this.statusText = t('此组件下载仅支持 Windows 版（UxPlay 等桌面组件不适用于 HarmonyOS）。');
    this.detailText = isRetry
      ? t('重试无法安装：当前平台没有对应的 Windows 组件安装程序。')
      : t('未开始下载，也未修改本机任何组件。');
    this.percentage = 0;
    this.canRetry = true;
  }

  @Builder
  card_content() {
    Column() {
      Text(this.statusText)
        .fontSize(13)
        .fontColor(TEXT)
        .margin({ bottom: 12 })
        .width('100%')
      Progress({ value: this.percentage, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(7)
        .color(ACCENT)
        .backgroundColor(BORDER_SOFT)
      Text(this.detailText)
        .fontSize(12)
        .fontColor(MUTED_TEXT)
        .margin({ top: 10 })
        .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  body() {
    Column() {
      Column() {
        SettingsSection({ padH: 16, padV: 16, content: (): void => { this.card_content(); } })
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  actions() {
    Row() {
      Blank().layoutWeight(1)
      SecondaryButton({
        label: t_key('UxPlayDownloadCancel'), minButtonWidth: 100,
        on_action: (): void => { SubWindowHost.close(WINDOW_NAME); }
      })
      if (this.canRetry) {
        Blank().width(10)
        PrimaryButton({
          label: t_key('UxPlayDownloadRetry'), minButtonWidth: 100,
          on_action: (): void => { this.report_unsupported(true); }
        })
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('UxPlayDownloadTitle'),
        subtitle: t_key('UxPlayDownloadDescription'),
        gap: 16,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 16,
        actionsSplit: false,
        content: (): void => { this.body(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}
