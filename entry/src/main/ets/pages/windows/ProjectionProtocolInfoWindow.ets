// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/ProjectionProtocolInfoWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec, PrimaryButton
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, ACCENT, ON_ACCENT, WARNING, CONTROL_FILL, BORDER_SOFT, WORKSPACE_ITEM_SELECTED
} from '../../common/Theme';

export const WINDOW_NAME: string = 'ProjectionProtocolInfoWindow';
export const PAGE_PATH: string = 'pages/windows/ProjectionProtocolInfoWindow';

export function open_projection_protocol_info(ctx: common.Context): void {
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('ProtocolCompareTitle'), 840, 560, false, 600, 420));
}

class ProtoCell {
  key: string = '';
  span: number = 1;
  startCol: number = 0;
  rowIndex: number = 0;

  constructor(key: string, span: number, startCol: number, rowIndex: number) {
    this.key = key;
    this.span = span;
    this.startCol = startCol;
    this.rowIndex = rowIndex;
  }
}

@Entry
@Component
export default struct ProjectionProtocolInfoWindowPage {
  @State wiredCol: number = 1;
  @State wirelessCol: number = 3;
  private readonly rowKeys: string[][] = [
    ['ProtocolConnection', 'ProtocolUsb', 'ProtocolNetwork'],
    ['ProjectionProtocolTitle', 'UsbModeAirPlayLabel', 'UsbModeDemoLabel', 'WirelessBackendOriginal', 'WirelessBackendUxPlay'],
    ['ProtocolWhen', 'ProtocolAirPlayHelp', 'ProtocolDemoHelp', 'ProtocolOriginalHelp', 'ProtocolUxPlayHelp'],
    ['ProtocolStatus', 'ProtocolLive', 'ProtocolFixed', 'ProtocolLive', 'ProtocolLive'],
    ['ProtocolVideo', 'ProtocolExternal', 'ControlInputNo', 'ProtocolCast', 'ControlInputNo'],
    ['ProtocolNote', 'ProtocolCrop', 'ProtocolDemoNote', 'ProtocolPort', 'ProtocolDownload'],
    ['ProtocolSwitch', 'ProtocolStop', 'ProtocolApply']
  ];

  aboutToAppear(): void {
    const m: number = AppStorage.get<number>('usbProjectionMode') ?? 1;
    this.wiredCol = m === 0 ? 2 : 1;
    const backend: number = AppStorage.get<number>('wirelessReceiverBackend') ?? 0;
    this.wirelessCol = backend === 1 ? 4 : 3;
  }

  private row_cells(row: number): ProtoCell[] {
    const keys: string[] = this.rowKeys[row];
    const out: ProtoCell[] = [];
    let col: number = 0;
    for (const k of keys) {
      const span: number = (keys.length === 3 && col > 0) ? 2 : 1;
      out.push(new ProtoCell(k, span, col, row));
      col += span;
    }
    return out;
  }

  private is_selected(col: number): boolean {
    return col !== 0 && (col === this.wiredCol || col === this.wirelessCol);
  }

  private cell_bg(c: ProtoCell): string {
    if (c.startCol === this.wiredCol && this.wiredCol === this.wirelessCol && c.rowIndex === 0) return ACCENT;
    if (this.is_selected(c.startCol)) return c.rowIndex === 0 ? ACCENT : WORKSPACE_ITEM_SELECTED;
    return CONTROL_FILL;
  }

  private cell_fg(c: ProtoCell): string {
    const strong: boolean = c.rowIndex <= 1 || c.startCol === 0;
    if (c.rowIndex === 0 && this.is_selected(c.startCol)) return ON_ACCENT;
    if (c.key === 'ProtocolFixed') return WARNING;
    if (strong || this.is_selected(c.startCol)) return TEXT;
    return MUTED_TEXT;
  }

  @Builder
  body() {
    Column() {
      Scroll() {
        Column() {
          Column() {
            ForEach([0, 1, 2, 3, 4, 5, 6], (r: number) => {
              Row() {
                ForEach(this.row_cells(r), (c: ProtoCell) => {
                  Text(t_key(c.key))
                    .fontSize(12)
                    .fontWeight((r <= 1 || c.startCol === 0) ? FontWeight.Medium : FontWeight.Normal)
                    .fontColor(this.cell_fg(c))
                    .textAlign(c.startCol === 0 ? TextAlign.Start : TextAlign.Center)
                    .padding(8)
                    .backgroundColor(this.cell_bg(c))
                    .layoutWeight(c.span * (c.startCol === 0 ? 0.85 : 1))
                }, (c: ProtoCell) => `${r}_${c.key}`)
              }
              .width('100%')
              .border({
                width: { top: r > 1 ? 1 : 0, bottom: r === 6 ? 0 : 1 },
                color: BORDER_SOFT
              })
            }, (r: number) => String(r))
          }
          .width('100%')
          .padding(5)
          .borderRadius(12)
          .backgroundColor(CONTROL_FILL)
          .border({ width: 1, color: BORDER_SOFT })

          Text(t_key('ProtocolSelectionScope'))
            .fontSize(12)
            .fontColor(MUTED_TEXT)
            .margin({ top: 10, left: 4, right: 4 })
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
        title: t_key('ProtocolCompareTitle'),
        subtitle: t_key('ProtocolChoiceHint'),
        gap: 14,
        hasNotice: false,
        hasFooter: false,
        hasActions: false,
        content: (): void => { this.body(); }
      })
    }
  }
}
