// SPDX-License-Identifier: GPL-3.0-only
//
// DeveloperDetailsWindow.ets —— 独立窗口：开发者详细信息
//
// 主界面右下角浮层只有 430×380，五段诊断文本要滚动好几屏。这个窗口把同一份文本
// 放大到 820×640 完整展示，且不挡预览画面。文本由 Index.ets 的 poll_status()
// 每轮写进 AppStorage（DEV_DETAILS_TEXT_KEY），所以两边内容始终一致、实时刷新。
//
// ★ 这是「正常窗口」不是弹窗：由 DeveloperDetailsAbility（独立 UIAbility）承载，
//   任务栏有独立入口、主窗口最小化不影响它，也不再用 SubWindowShell。

import common from '@ohos.app.ability.common';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@ohos.base';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  APP_BACKGROUND, TEXT, MUTED_TEXT, CARD, BORDER, RADIUS_CARD,
} from '../../common/Theme';
import { DEV_DETAILS_ABILITY } from '../../common/WindowServices';
import { SUBWINDOW_ERROR_KEY } from '../../common/SubWindow';

const DOMAIN: number = 0x0101;
const TAG: string = 'im_dev_details_window';

/** 主窗口 Index.ets 每轮轮询写入；本窗口用 @StorageLink 实时读取。 */
export const DEV_DETAILS_TEXT_KEY: string = 'im.devDetailsText';

/** 拉起独立 Ability（不是 SubWindowHost.open 的子窗口）。 */
export function open_developer_details(ctx: common.Context): void {
  let bundleName: string = '';
  try {
    bundleName = (ctx as common.UIAbilityContext).abilityInfo.bundleName;
  } catch (error) {
    hilog.warn(DOMAIN, TAG, '读 bundleName 失败: %{public}s',
      (error as BusinessError).message);
  }
  const want: Want = {
    bundleName: bundleName,
    abilityName: DEV_DETAILS_ABILITY,
  };
  try {
    (ctx as common.UIAbilityContext).startAbility(want).catch((error: BusinessError): void => {
      const text: string = `打开开发者详细信息窗口失败：${error.message}`;
      AppStorage.setOrCreate<string>(SUBWINDOW_ERROR_KEY, text);
      hilog.error(DOMAIN, TAG, '%{public}s', text);
    });
  } catch (error) {
    const failure: BusinessError = error as BusinessError;
    AppStorage.setOrCreate<string>(SUBWINDOW_ERROR_KEY,
      `打开开发者详细信息窗口失败：${failure.message}`);
    hilog.error(DOMAIN, TAG, 'startAbility 异常: %{public}s', failure.message);
  }
}

@Entry
@Component
struct DeveloperDetailsWindow {
  @StorageLink(DEV_DETAILS_TEXT_KEY) detailsText: string = '';

  build() {
    Column() {
      Text('开发者详细信息')
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT)
        .width('100%');
      Text('设备清单 / 连接链路 / 无线 AirPlay / 投屏读数 / 链路诊断（实时刷新）')
        .fontSize(12)
        .fontColor(MUTED_TEXT)
        .width('100%')
        .margin({ top: 6, bottom: 16 });

      Scroll() {
        Text(this.detailsText.length > 0 ? this.detailsText : '（暂无诊断信息）')
          .fontSize(12)
          .fontColor(MUTED_TEXT)
          .fontFamily('monospace')
          .width('100%');
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 14, right: 14, top: 12, bottom: 12 })
      .borderRadius(RADIUS_CARD)
      .backgroundColor(CARD)
      .border({ width: 1, color: BORDER })
      .scrollBar(BarState.Auto)
      .align(Alignment.Top);
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 20, bottom: 20 })
    .backgroundColor(APP_BACKGROUND)
    .alignItems(HorizontalAlign.Start);
  }
}
