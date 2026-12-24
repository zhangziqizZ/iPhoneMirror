// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/ControlInputModeInfoWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec, PrimaryButton
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, ACCENT, ON_ACCENT, WARNING, CONTROL_FILL, BORDER_SOFT, WORKSPACE_ITEM_SELECTED
} from '../../common/Theme';

export const WINDOW_NAME: string = 'ControlInputModeInfoWindow';
export const PAGE_PATH: string = 'pages/windows/ControlInputModeInfoWindow';

/** mode 对应上游 ControlInputMode：Auto=0 Direct=1 Indigo=2 MediaStream=3。 */
export function open_control_input_mode_info(ctx: common.Context, mode: number, hintKey: string): void {
  ControlInputFocus.set_mode(mode, hintKey);
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('ControlInputCompareTitle'), 808, 594, false, 640, 480));
}

export class ControlInputFocus {
  static focus: number = 1;
  static hintKey: string = 'ControlInputAutoHint';
  static set_mode(mode: number, hintKey: string): void {
    ControlInputFocus.focus = mode === 1 ? 2 : (mode === 2 ? 3 : (mode === 3 ? 4 : 1));
    ControlInputFocus.hintKey = hintKey;
  }
}

@Entry
@Component
export default struct ControlInputModeInfoWindowPage {
  @State focus: number = ControlInputFocus.focus;
  @State hintKey: string = ControlInputFocus.hintKey;
  private readonly rows: string[][] = [
    ['CompareFeature', 'Auto', 'Direct', 'Indigo', 'Stream'],
    ['CompareCamera', 'CameraAvailable', 'CameraAvailable', 'CameraAvailable', 'CameraRisk'],
    ['CompareLock', 'SystemLock', 'SystemLock', 'SystemLock', 'MayStayOn'],
    ['CompareTouch', 'PreferMulti', 'Multi', 'Single', 'Multi'],
    ['ComparePhysical', 'Yes', 'Yes', 'Yes', 'Yes'],
    ['CompareKeyboard', 'IfDirect', 'Yes', 'No', 'Yes'],
    ['CompareSync', 'Yes', 'Yes', 'Yes', 'Yes'],
    ['CompareClipboard', 'IfDirect', 'Yes', 'No', 'Yes'],
    ['CompareChannel', 'PreferHid', 'Hid', 'IndigoChannel', 'StreamChannel'],
    ['CompareFailure', 'TrySingle', 'Retry', 'Retry', 'TryDirect']
  ];

  aboutToAppear(): void {
    this.focus = ControlInputFocus.focus;
    this.hintKey = ControlInputFocus.hintKey;
  }

  private fg(row: number, col: number, cellSuffix: string): string {
    if (row === 0 && col === this.focus) return ON_ACCENT;
    if (cellSuffix === 'CameraRisk') return WARNING;
    if (row === 0 || col === 0 || col === this.focus) return TEXT;
    return MUTED_TEXT;
  }

  @Builder
  body() {
    Column() {
      Scroll() {
        Column() {
          Column() {
            ForEach([0, 1, 2, 3, 4, 5, 6, 7, 8, 9], (r: number) => {
              Row() {
                    ForEach([0, 1, 2, 3, 4], (col: number) => {
                  Text(t_key('ControlInput' + this.rows[r][col]))
                    .fontSize(12)
                    .fontWeight((r === 0 || col === 0) ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.fg(r, col, this.rows[r][col]))
                    .textAlign(col === 0 ? TextAlign.Start : TextAlign.Center)
                    .padding({ left: 9, right: 9, top: 7, bottom: 7 })
                    .backgroundColor(col === this.focus ? (r === 0 ? ACCENT : WORKSPACE_ITEM_SELECTED) : CONTROL_FILL)
                    .borderRadius(r === 0 ? 7 : 0)
                    .layoutWeight(col === 0 ? 1.05 : (col === 4 ? 1.2 : 1))
                }, (col: number) => `${r}_${col}`)
              }
              .width('100%')
              .border({ width: { top: r > 1 ? 1 : 0 }, color: BORDER_SOFT })
            }, (r: number) => String(r))
          }
          .width('100%')
          .padding(5)
          .borderRadius(12)
          .backgroundColor(CONTROL_FILL)
          .border({ width: 1, color: BORDER_SOFT })

          Text(t_key('ControlInputCompareScope'))
            .fontSize(12)
            .fontColor(MUTED_TEXT)
            .margin({ top: 10, left: 4, right: 4 })
            .width('100%')
          Text(t_key('ControlInputCompareLockNote'))
            .fontSize(12)
            .fontColor(MUTED_TEXT)
            .margin({ top: 4, left: 4, right: 4 })
            .width('100%')
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)

      Row() {
        Blank().layoutWeight(1)
        PrimaryButton({
          label: t_key('Close'), minButtonWidth: 112,
          on_action: (): void => { SubWindowHost.close(WINDOW_NAME); }
        })
      }
      .width('100%')
      .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('ControlInputCompareTitle'),
        subtitle: t_key(this.hintKey),
        gap: 14,
        hasNotice: false,
        hasFooter: false,
        hasActions: false,
        content: (): void => { this.body(); }
      })
    }
  }
}
