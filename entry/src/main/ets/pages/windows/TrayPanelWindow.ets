// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/TrayPanelWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, CONTROL_FILL, CONTROL_HOVER, BORDER_SOFT, WARNING, ERROR, SUCCESS, ACCENT, ON_ACCENT
} from '../../common/Theme';

export const WINDOW_NAME: string = 'TrayPanelWindow';
export const PAGE_PATH: string = 'pages/windows/TrayPanelWindow';

export class TrayDeviceItem {
  name: string = '';
  detail: string = '';
  constructor(name: string, detail: string) {
    this.name = name;
    this.detail = detail;
  }
}

export class TrayPanelOptions {
  devices: TrayDeviceItem[] = [];
  selectedName: string = '';
  wirelessStatus: string = '';
  wirelessTone: string = '';
  mode: number = 1; // 0 Lightweight, 1 Complete, 2 Tray
  showRestoreMain: boolean = true;
  showRestoreInteraction: boolean = false;
  onStart: (deviceName: string) => void = () => {};
  onStop: () => void = () => {};
  onRefresh: () => void = () => {};
  onSettings: () => void = () => {};
  onExit: () => void = () => {};
  onRestore: () => void = () => {};
  onRestoreInteraction: () => void = () => {};
  onModeChange: (mode: number) => void = () => {};
}

let pending_opts: TrayPanelOptions | null = null;

export function open_tray_panel(ctx: common.Context, opts?: TrayPanelOptions): void {
  pending_opts = opts ?? new TrayPanelOptions();
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, 'Mirract', 420, 560, false, 380, 420, false));
}

@Entry
@Component
export default struct TrayPanelWindowPage {
  @State devices: TrayDeviceItem[] = [];
  @State selectedName: string = '';
  @State wirelessStatus: string = '';
  @State wirelessTone: string = '';
  @State mode: number = 1;
  @State feedbackText: string = '';
  @State busy: boolean = false;
  @State showRestoreMain: boolean = true;
  @State showRestoreInteraction: boolean = false;
  private opts: TrayPanelOptions = new TrayPanelOptions();

  aboutToAppear(): void {
    const o: TrayPanelOptions | null = pending_opts;
    if (o !== null) {
      this.opts = o;
      pending_opts = null;
    }
    this.devices = this.opts.devices;
    this.selectedName = this.opts.selectedName !== '' ? this.opts.selectedName
      : (this.devices.length > 0 ? this.devices[0].name : '');
    this.wirelessStatus = this.opts.wirelessStatus;
    this.wirelessTone = this.opts.wirelessTone;
    this.mode = this.opts.mode;
    this.showRestoreMain = this.opts.showRestoreMain;
    this.showRestoreInteraction = this.opts.showRestoreInteraction;
  }

  private mode_options(): SelectOption[] {
    return [
      { value: t_key('ApplicationModeLightweight') },
      { value: t_key('ApplicationModeComplete') },
      { value: t_key('ApplicationModeTray') }
    ];
  }

  @Builder
  devices_section() {
    Column() {
      Row() {
        Text(t_key('DevicesTitle')).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT)
        Blank()
        Button(t_key('RefreshDevices'))
          .fontSize(11)
          .fontColor(TEXT)
          .backgroundColor(CONTROL_FILL)
          .borderRadius(6)
          .height(28)
          .enabled(!this.busy)
          .onClick(() => {
            if (this.busy) return;
            this.feedbackText = t_key('UiRefreshing');
            this.opts.onRefresh();
            this.feedbackText = '';
          })
      }
      .width('100%')

      if (this.devices.length > 0) {
        List({ space: 2 }) {
          ForEach(this.devices, (d: TrayDeviceItem) => {
            ListItem() {
              Column() {
                Text(d.name).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).maxLines(1).width('100%')
                Text(d.detail).fontSize(11).fontColor(MUTED_TEXT).maxLines(1).width('100%')
              }
              .width('100%')
              .alignItems(HorizontalAlign.Start)
              .padding(6)
              .borderRadius(8)
              .backgroundColor(this.selectedName === d.name ? CONTROL_HOVER : Color.Transparent)
              .onClick(() => { if (!this.busy) this.selectedName = d.name; })
            }
          }, (d: TrayDeviceItem) => d.name)
        }
        .width('100%')
        .height(134)
        .margin({ top: 6 })
      } else {
        Text(t_key('TrayNoDevices'))
          .fontSize(12)
          .fontColor(MUTED_TEXT)
          .margin({ top: 10 })
          .width('100%')
      }

      Row() {
        Button(t_key('TrayStartMirroring'))
          .fontSize(12)
          .fontColor(ON_ACCENT)
          .backgroundColor(ACCENT)
          .borderRadius(10)
          .height(38)
          .layoutWeight(1.6)
          .enabled(!this.busy && this.selectedName !== '')
          .onClick(() => {
            if (this.busy || this.selectedName === '') return;
            this.busy = true;
            this.feedbackText = t_key('TrayStarting');
            try {
              this.opts.onStart(this.selectedName);
              this.feedbackText = '';
              this.busy = false;
              SubWindowHost.close(WINDOW_NAME);
            } catch (err) {
              this.busy = false;
              this.feedbackText = t_key('TrayStartFailed');
            }
          })
        Blank().width(8)
        Button(t_key('StopMirroring'))
          .fontSize(12)
          .fontColor(TEXT)
          .backgroundColor(CONTROL_FILL)
          .borderRadius(10)
          .height(38)
          .layoutWeight(1)
          .onClick(() => { this.opts.onStop(); })
      }
      .width('100%')
      .margin({ top: 10 })

      if (this.wirelessStatus !== '' && this.wirelessTone !== 'Info') {
        Text(this.wirelessStatus)
          .fontSize(11)
          .fontColor(this.wirelessTone === 'Error' ? ERROR : (this.wirelessTone === 'Success' ? SUCCESS : MUTED_TEXT))
          .margin({ top: 8 })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  body() {
    Column() {
      if (this.showRestoreInteraction) {
        Button(t_key('IndependentWindowRestoreInteraction'))
          .fontSize(13)
          .fontColor(ON_ACCENT)
          .backgroundColor(ACCENT)
          .width('100%')
          .margin({ bottom: 10 })
          .onClick(() => {
            SubWindowHost.close(WINDOW_NAME);
            this.opts.onRestoreInteraction();
          })
      }

      SettingsSection({ padH: 14, padV: 12, content: (): void => { this.devices_section(); } })

      if (this.feedbackText !== '') {
        Text(this.feedbackText)
          .fontSize(11)
          .fontColor(WARNING)
          .margin({ top: 10 })
          .width('100%')
      }

      Row() {
        Text(t_key('ApplicationModeLabel'))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(TEXT)
          .layoutWeight(1)
        Select(this.mode_options())
          .selected(this.mode)
          .value(this.mode_options()[this.mode].value)
          .width(170)
          .enabled(!this.busy)
          .onSelect((index: number): void => {
            this.mode = index;
            AppStorage.setOrCreate('applicationDisplayMode', index);
            this.opts.onModeChange(index);
          })
      }
      .width('100%')
      .margin({ top: 14 })

      if (this.showRestoreMain) {
        Button(t_key('TrayRestoreMainWindow'))
          .fontSize(12)
          .fontColor(TEXT)
          .backgroundColor(CONTROL_FILL)
          .borderRadius(8)
          .width('100%')
          .margin({ top: 8 })
          .onClick(() => { this.opts.onRestore(); })
      }

      Row() {
        Button(t_key('ProjectionSettingsTitle'))
          .fontSize(12)
          .fontColor(TEXT)
          .backgroundColor(CONTROL_FILL)
          .borderRadius(8)
          .height(36)
          .layoutWeight(1)
          .onClick(() => {
            this.opts.onSettings();
          })
        Blank().width(8)
        Button(t_key('TrayExit'))
          .fontSize(12)
          .fontColor(TEXT)
          .backgroundColor(CONTROL_FILL)
          .borderRadius(8)
          .height(36)
          .layoutWeight(1)
          .onClick(() => {
            this.opts.onExit();
          })
      }
      .width('100%')
      .margin({ top: 12 })
      .padding({ top: 10 })
      .border({ width: { top: 1 }, color: BORDER_SOFT })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: 'Mirract',
        subtitle: '',
        gap: 10,
        hasNotice: false,
        hasFooter: false,
        hasActions: false,
        content: (): void => { this.body(); }
      })
    }
  }
}
