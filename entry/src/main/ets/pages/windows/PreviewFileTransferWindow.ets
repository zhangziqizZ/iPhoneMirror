// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/PreviewFileTransferWindow.xaml(.cs) 的 ArkTS 翻译
// 上游通过设备自动化 JSON 通道 _request(bundleId, path, ct) 枚举手机共享文档 App 并逐文件导入。
// 鸿蒙版未接入该 DeviceHub/自动化文件导入后端：界面照搬，如实显示无法加载目标/不能发送，不伪造进度。
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import { TEXT, MUTED_TEXT } from '../../common/Theme';

export const WINDOW_NAME: string = 'PreviewFileTransferWindow';
export const PAGE_PATH: string = 'pages/windows/PreviewFileTransferWindow';

export class SharedDocApp {
  name: string = '';
  bundleId: string = '';
  constructor(name: string, bundleId: string) {
    this.name = name;
    this.bundleId = bundleId;
  }
}

class FileTransferRequest {
  deviceName: string = '';
  files: string[] = [];
  skipped: number = 0;
  allowAirDrop: boolean = false;
  onAirDrop: (files: string[]) => void = () => {};
  constructor(deviceName: string, files: string[], skipped: number, allowAirDrop: boolean,
              onAirDrop: (files: string[]) => void) {
    this.deviceName = deviceName;
    this.files = files;
    this.skipped = skipped;
    this.allowAirDrop = allowAirDrop;
    this.onAirDrop = onAirDrop;
  }
}

let pending_req: FileTransferRequest | null = null;

export function open_preview_file_transfer(ctx: common.Context, deviceName: string, files: string[],
  skipped: number = 0, allowAirDrop: boolean = true, onAirDrop: (files: string[]) => void = () => {}): void {
  pending_req = new FileTransferRequest(deviceName, files, skipped, allowAirDrop, onAirDrop);
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('PreviewFilesTitle'), 480, 500, false, 420, 380));
}

function base_name(path: string): string {
  const n: number = path.lastIndexOf('/');
  const m: number = path.lastIndexOf('\\');
  const cut: number = Math.max(n, m);
  return cut >= 0 ? path.substring(cut + 1) : path;
}

@Entry
@Component
export default struct PreviewFileTransferWindowPage {
  @State targetText: string = '';
  @State skippedText: string = '';
  @State skippedVisible: boolean = false;
  @State previewNames: string[] = [];
  @State remainingText: string = '';
  @State apps: SharedDocApp[] = [];
  @State selectedApp: number = -1;
  @State statusText: string = '';
  @State airDropVisible: boolean = false;
  private allFiles: string[] = [];
  private onAirDrop: (files: string[]) => void = () => {};

  aboutToAppear(): void {
    const r: FileTransferRequest | null = pending_req;
    if (r !== null) {
      this.allFiles = r.files.slice();
      this.onAirDrop = r.onAirDrop;
      this.airDropVisible = r.allowAirDrop;
      this.targetText = t_format('PreviewFilesTarget', r.deviceName, String(r.files.length));
      this.skippedVisible = r.skipped > 0 && r.files.length > 0;
      this.skippedText = this.skippedVisible ? t_format('PreviewFilesSkipped', String(r.skipped)) : '';
      const names: string[] = [];
      for (let i = 0; i < r.files.length && i < 4; i++) names.push(base_name(r.files[i]));
      this.previewNames = names;
      this.remainingText = r.files.length > 4 ? t_format('PreviewFilesMore', String(r.files.length - 4)) : '';
      pending_req = null;
    }
    if (this.allFiles.length === 0) {
      this.statusText = t_key('PreviewFilesNoFiles');
    } else {
      // 如实反映：当前平台桥未提供 _request 目标枚举接口，显示确切原因而不是永远停在「正在加载…」。
      this.statusText = t('文件传输目标枚举与导入依赖设备控制文件通道（DeviceHub），当前 HarmonyOS 版本尚未接入该后端，暂不能向手机发送文件。');
    }
  }

  private app_options(): SelectOption[] {
    const out: SelectOption[] = [];
    for (const a of this.apps) out.push({ value: a.name });
    return out;
  }

  @Builder
  body() {
    Column() {
      Text(this.targetText).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
      if (this.skippedVisible) {
        Text(this.skippedText).fontSize(12).fontColor(MUTED_TEXT).margin({ top: 5 }).width('100%')
      }
      Column() {
        ForEach(this.previewNames, (n: string) => {
          Text(n).fontSize(12).fontColor(MUTED_TEXT).maxLines(1).margin({ bottom: 3 }).width('100%')
        }, (n: string) => n)
      }
      .margin({ top: 8 })
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      if (this.remainingText !== '') {
        Text(this.remainingText).fontSize(12).fontColor(MUTED_TEXT).margin({ top: 4 }).width('100%')
      }

      Text(t_key('PreviewFilesDestination')).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ top: 14, bottom: 5 }).width('100%')
      Select(this.app_options())
        .selected(this.selectedApp >= 0 ? this.selectedApp : 0)
        .value(this.selectedApp >= 0 ? this.apps[this.selectedApp].name : t_key('Unavailable'))
        .width('100%')
        .enabled(this.apps.length > 0)
        .onSelect((index: number): void => {
          this.selectedApp = index;
          if (this.selectedApp >= 0) this.statusText = t_key('PreviewFilesSharedDocuments');
        })

      if (this.statusText !== '') {
        Text(this.statusText).fontSize(12).fontColor(MUTED_TEXT).margin({ top: 10 }).width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actions() {
    Row() {
      SecondaryButton({
        label: t_key('Close'),
        on_action: (): void => { SubWindowHost.close(WINDOW_NAME); }
      })
      Blank().width(8)
      if (this.airDropVisible) {
        SecondaryButton({
          label: t_key('AirDropTitle'),
          on_action: (): void => {
            if (this.allFiles.length === 0) return;
            const cb = this.onAirDrop;
            SubWindowHost.close(WINDOW_NAME);
            cb(this.allFiles.slice());
          }
        })
        Blank().width(8)
      }
      PrimaryButton({
        label: t_key('PreviewFilesSend'),
        actionEnabled: true,
        on_action: (): void => {
          this.statusText = this.allFiles.length === 0 ? t_key('PreviewFilesNoFiles') : t('当前 HarmonyOS 版本尚未接入设备控制文件导入后端，文件未发送。');
        }
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('PreviewFilesTitle'),
        subtitle: '',
        gap: 16,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 18,
        content: (): void => { this.body(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}
