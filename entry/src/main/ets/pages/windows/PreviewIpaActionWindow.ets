// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/PreviewIpaActionWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec
} from '../../common/SubWindow';
import { t_key, t_format } from '../../common/i18n';
import { TEXT, MUTED_TEXT, CONTROL_FILL, BORDER_SOFT } from '../../common/Theme';

export const WINDOW_NAME: string = 'PreviewIpaActionWindow';
export const PAGE_PATH: string = 'pages/windows/PreviewIpaActionWindow';

/** 0=取消（上游 SelectedAction=null 关窗），1=Transfer，2=Install。 */
export enum PreviewIpaAction {
  Cancel = 0,
  Transfer = 1,
  Install = 2
}

class PreviewIpaActionRequest {
  deviceName: string = '';
  files: string[] = [];
  useNekoDrop: boolean = false;
  onResult: (action: PreviewIpaAction) => void = () => {};

  constructor(deviceName: string, files: string[], useNekoDrop: boolean,
              onResult: (action: PreviewIpaAction) => void) {
    this.deviceName = deviceName;
    this.files = files;
    this.useNekoDrop = useNekoDrop;
    this.onResult = onResult;
  }
}

let pending_request: PreviewIpaActionRequest | null = null;

function base_name(path: string): string {
  const n: number = path.lastIndexOf('/');
  const m: number = path.lastIndexOf('\\');
  const cut: number = Math.max(n, m);
  return cut >= 0 ? path.substring(cut + 1) : path;
}

export function open_preview_ipa_action(ctx: common.Context, deviceName: string, files: string[],
  useNekoDrop: boolean, onResult: (action: PreviewIpaAction) => void): void {
  pending_request = new PreviewIpaActionRequest(deviceName, files, useNekoDrop, onResult);
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('IpaDropTitle'), 510, 330, false, 360, 300));
}

@Entry
@Component
export default struct PreviewIpaActionWindowPage {
  @State targetText: string = '';
  @State filesText: string = '';
  @State mixedText: string = '';
  @State mixedVisible: boolean = false;
  @State useNekoDrop: boolean = false;
  private onResult: (action: PreviewIpaAction) => void = () => {};
  private finished: boolean = false;

  aboutToAppear(): void {
    const r: PreviewIpaActionRequest | null = pending_request;
    if (r !== null) {
      this.useNekoDrop = r.useNekoDrop;
      this.onResult = r.onResult;
      pending_request = null;
      const packages: string[] = [];
      for (const f of r.files) {
        if (f.toLowerCase().endsWith('.ipa')) packages.push(f);
      }
      this.targetText = t_format('IpaDropTarget', r.deviceName, String(packages.length));
      const names: string[] = [];
      for (let i = 0; i < packages.length && i < 3; i++) names.push(base_name(packages[i]));
      this.filesText = names.join('\n');
      this.mixedVisible = packages.length !== r.files.length;
      this.mixedText = t_format('IpaDropMixedFiles', String(r.files.length), String(packages.length));
    }
  }

  private choose(action: PreviewIpaAction): void {
    if (this.finished) return;
    this.finished = true;
    this.onResult(action);
    SubWindowHost.close(WINDOW_NAME);
  }

  @Builder
  action_card(titleKey: string, hintKey: string, isPrimary: boolean) {
    Column() {
      Text(t_key(titleKey))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(TEXT)
        .width('100%')
      if (hintKey !== '') {
        Text(t_key(hintKey))
          .fontSize(12)
          .fontColor(MUTED_TEXT)
          .margin({ top: 4 })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(isPrimary ? CONTROL_FILL : CONTROL_FILL)
    .border({ width: 1, color: BORDER_SOFT })
    .margin({ top: 10 })
    .onClick(() => { this.choose(isPrimary ? PreviewIpaAction.Transfer : PreviewIpaAction.Install); })
  }

  @Builder
  body() {
    Column() {
      Text(this.targetText)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(TEXT)
        .width('100%')
      if (this.filesText !== '') {
        Text(this.filesText)
          .fontSize(12)
          .fontColor(MUTED_TEXT)
          .margin({ top: 6 })
          .width('100%')
      }
      this.action_card(this.useNekoDrop ? 'NekoDropHandOff' : 'IpaDropTransfer',
        this.useNekoDrop ? 'FileDropNekoHint' : 'IpaDropTransferHint', true)
      this.action_card('IpaDropInstall', 'IpaDropInstallHint', false)
      if (this.mixedVisible) {
        Text(this.mixedText)
          .fontSize(12)
          .fontColor(MUTED_TEXT)
          .margin({ top: 12 })
          .width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('IpaDropTitle'),
        subtitle: '',
        gap: 16,
        hasNotice: false,
        hasFooter: false,
        hasActions: false,
        content: (): void => { this.body(); }
      })
    }
  }
}
