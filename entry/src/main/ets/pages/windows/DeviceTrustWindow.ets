// SPDX-License-Identifier: GPL-3.0-only
//
// DeviceTrustWindow.ets —— 独立窗口：确认设备信任状态
//
// 对照上游 src/DriverInstaller/Windows/DeviceTrustWindow.xaml（67 行）
//              src/DriverInstaller/Windows/DeviceTrustWindow.xaml.cs（45 行）
// 布局逐项对齐原版：橙提示卡 / 蓝色主按钮 / 描边次按钮 / 右下红色「尚未处理」/ 右上 ×。
// 文案按鸿蒙语境改写，配色沿用工程主题语义色。
//
// ★ 这是「正常窗口」不是弹窗：由 DeviceTrustAbility（独立 UIAbility）承载，
//   任务栏有独立入口、主窗口最小化不影响它。所以不再用 SubWindowShell（子窗口的
//   自绘标题栏 + findWindow 关闭），关闭改走 terminateSelf()。
//   用户反馈写进 AppStorage，主窗口 Index 的 @Watch 消费并触发重新枚举。

import common from '@ohos.app.ability.common';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@ohos.base';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  APP_BACKGROUND, TEXT, MUTED_TEXT, BORDER, WARNING, WARNING_SURFACE,
  PRIMARY_ACTION, PRIMARY_ACTION_TEXT, CONTROL_FILL,
  DANGER, DANGER_BUTTON_TEXT, BUTTON_CORNER, RADIUS_CARD,
} from '../../common/Theme';
import { DEVICE_TRUST_ABILITY } from '../../common/WindowServices';
import { SUBWINDOW_ERROR_KEY } from '../../common/SubWindow';

const DOMAIN: number = 0x0101;
const TAG: string = 'im_device_trust_window';

/** 用户反馈写进 AppStorage，由主窗口 Index 的 @Watch 消费并触发重新枚举。 */
export const DEVICE_TRUST_ANSWER_KEY: string = 'im.deviceTrustAnswer';

/** 拉起独立 Ability（不是 SubWindowHost.open 的子窗口）。 */
export function open_device_trust(ctx: common.Context): void {
  let bundleName: string = '';
  try {
    bundleName = (ctx as common.UIAbilityContext).abilityInfo.bundleName;
  } catch (error) {
    hilog.warn(DOMAIN, TAG, '读 bundleName 失败: %{public}s',
      (error as BusinessError).message);
  }
  const want: Want = {
    bundleName: bundleName,
    abilityName: DEVICE_TRUST_ABILITY,
  };
  try {
    (ctx as common.UIAbilityContext).startAbility(want).catch((error: BusinessError): void => {
      const text: string = `打开确认设备信任状态窗口失败：${error.message}`;
      AppStorage.setOrCreate<string>(SUBWINDOW_ERROR_KEY, text);
      hilog.error(DOMAIN, TAG, '%{public}s', text);
    });
  } catch (error) {
    const failure: BusinessError = error as BusinessError;
    AppStorage.setOrCreate<string>(SUBWINDOW_ERROR_KEY,
      `打开确认设备信任状态窗口失败：${failure.message}`);
    hilog.error(DOMAIN, TAG, 'startAbility 异常: %{public}s', failure.message);
  }
}

@Entry
@Component
struct DeviceTrustWindow {
  /** 橙色提示卡：第一行醒目警示，第二行解释（原版 Border + 两个 TextBlock）。 */
  @Builder
  notice_card() {
    Column() {
      Text('请解锁 iPhone 或 iPad，并查看设备屏幕')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(WARNING)
        .width('100%');
      Text('本机刚刚完成 USB 驱动扩展绑定，可能会重新识别设备。如果设备出现「要信任此电脑吗？」，请点击「信任」并输入设备密码。')
        .fontSize(13)
        .fontColor(TEXT)
        .lineHeight(20)
        .width('100%')
        .margin({ top: 10 });
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 16 })
    .borderRadius(RADIUS_CARD)
    .backgroundColor(WARNING_SURFACE)
    .border({ width: 1, color: WARNING })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  head() {
    Row() {
      Text('确认设备信任状态')
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT)
        .layoutWeight(1);
      Text('×')
        .fontSize(22)
        .fontColor(MUTED_TEXT)
        .padding({ left: 12, right: 4 })
        .onClick((): void => { this.close_window(); });
    }
    .width('100%')
    .margin({ bottom: 6 });
  }

  @Builder
  options() {
    Column() {
      Text('设备上出现了什么情况？')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT)
        .width('100%')
        .margin({ top: 26, bottom: 14 });

      // 主选项：蓝色实心按钮
      Row() {
        Text('出现了提示，我已点击「信任」')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(PRIMARY_ACTION_TEXT);
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(PRIMARY_ACTION)
      .borderRadius(BUTTON_CORNER)
      .onClick((): void => { this.answer('trusted'); });

      // 次选项：描边按钮
      Row() {
        Text('没有出现提示（此前已信任此电脑）')
          .fontSize(15)
          .fontColor(TEXT);
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(CONTROL_FILL)
      .border({ width: 1, color: BORDER })
      .borderRadius(BUTTON_CORNER)
      .margin({ top: 12 })
      .onClick((): void => { this.answer('already'); });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  pending_button() {
    Row() {
      Text('尚未处理')
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(DANGER_BUTTON_TEXT);
    }
    .width(140)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(DANGER)
    .borderRadius(BUTTON_CORNER)
    .onClick((): void => { this.close_window(); });
  }

  /** 把用户回答交给主窗口，然后关闭本 Ability 的窗口。 */
  private answer(value: string): void {
    AppStorage.setOrCreate<string>(DEVICE_TRUST_ANSWER_KEY, value);
    this.close_window();
  }

  /** 独立 Ability 的窗口必须 terminateSelf，window.findWindow 找不到它。 */
  private close_window(): void {
    try {
      const ctx: common.Context | undefined = this.getUIContext().getHostContext();
      if (ctx === undefined || ctx === null) {
        return;
      }
      (ctx as common.UIAbilityContext).terminateSelf().catch((error: BusinessError): void => {
        hilog.warn(DOMAIN, TAG, 'terminateSelf 失败: %{public}s', error.message);
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'terminateSelf 异常: %{public}s',
        (error as BusinessError).message);
    }
  }

  build() {
    Column() {
      this.head();
      this.notice_card();
      this.options();
      Blank();
      Row() {
        Blank();
        this.pending_button();
      }
      .width('100%');
    }
    .width('100%')
    .height('100%')
    .padding({ left: 28, right: 28, top: 24, bottom: 24 })
    .backgroundColor(APP_BACKGROUND)
    .alignItems(HorizontalAlign.Start);
  }
}
