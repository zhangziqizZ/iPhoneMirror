// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/PreviewIpaInstallWindow.xaml(.cs) 的 ArkTS 翻译
// IPA 签名会话（IIpaSigningSession，外部运行时进程）与设备安装后端属 Windows 专属，
// 鸿蒙版界面完整照搬；点「安装」如实提示 IPA 运行时不可用，不伪造进度或安装成功。
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import { TEXT, MUTED_TEXT, CARD, BORDER, ERROR } from '../../common/Theme';
import { open_ipa_signing_profiles } from './IpaSigningProfilesWindow';

export const WINDOW_NAME: string = 'PreviewIpaInstallWindow';
export const PAGE_PATH: string = 'pages/windows/PreviewIpaInstallWindow';

let pending_device: string = '';
let pending_udid: string = '';
let pending_files: string[] = [];

function base_name(path: string): string {
  const n: number = path.lastIndexOf('/');
  const m: number = path.lastIndexOf('\\');
  const cut: number = Math.max(n, m);
  return cut >= 0 ? path.substring(cut + 1) : path;
}

export function open_preview_ipa_install(ctx: common.Context, deviceName: string, udid: string, files: string[]): void {
  pending_device = deviceName;
  pending_udid = udid;
  pending_files = files.slice();
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('IpaInstallTitle'), 530, 540, false, 420, 420));
}

@Entry
@Component
export default struct PreviewIpaInstallWindowPage {
  @State targetText: string = '';
  @State filesText: string = '';
  @State profileNames: string[] = [];
  @State selectedProfile: number = 0;
  @State modeHint: string = '';
  @State statusText: string = '';
  @State failed: boolean = false;
  private udid: string = '';

  aboutToAppear(): void {
    this.udid = pending_udid;
    const files: string[] = pending_files.slice();
    const dev: string = pending_device;
    pending_files = [];
    this.targetText = t_format('IpaDropTarget', dev, String(files.length));
    const names: string[] = [];
    for (let i = 0; i < files.length && i < 4; i++) names.push(base_name(files[i]));
    let ft: string = names.join('\n');
    if (files.length > 4) ft += '\n' + t_format('IpaMorePackages', String(files.length - 4));
    this.filesText = ft;
    this.reload_profiles();
  }

  private reload_profiles(): void {
    const saved: string[] = AppStorage.get<string[]>('ipaSigningProfileNames') ?? [];
    this.profileNames = saved.slice();
    this.selectedProfile = 0;
    this.update_hint();
  }

  private update_hint(): void {
    if (this.selectedProfile > 0) {
      this.modeHint = t_key('IpaExistingHint');
    } else if (this.profileNames.length > 0) {
      this.modeHint = t_key('IpaExistingHint');
    } else {
      this.modeHint = t_key('IpaNoSavedProfiles');
    }
  }

  private select_options(): SelectOption[] {
    const out: SelectOption[] = [{ value: t_key('IpaModeExisting') }];
    for (const n of this.profileNames) out.push({ value: n });
    return out;
  }

  @Builder
  target_card() {
    Column() {
      Text(this.targetText).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
      Text(this.filesText).fontSize(12).fontColor(MUTED_TEXT).margin({ top: 5 }).width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .borderRadius(8)
    .backgroundColor(CARD)
    .border({ width: 1, color: BORDER })
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        this.target_card()

        Column() {
          Text(t_key('IpaProfilePlan')).fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
          Select(this.select_options())
            .selected(this.selectedProfile)
            .value(this.select_options()[this.selectedProfile].value)
            .width('100%')
            .onSelect((index: number): void => {
              this.selectedProfile = index;
              this.update_hint();
            })
          Text(this.modeHint).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 7 }).width('100%')
          Row() {
            SecondaryButton({
              label: t_key('IpaManageProfiles'),
              on_action: (): void => {
                open_ipa_signing_profiles(getContext(this) as common.Context, this.udid);
              }
            })
          }
          .margin({ top: 10 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 14 })

        if (this.statusText !== '') {
          Text(this.statusText)
            .fontSize(12)
            .fontColor(this.failed ? ERROR : TEXT)
            .margin({ top: 14, bottom: 6 })
            .width('100%')
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ bottom: 8 })
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .margin({ top: 14 })
  }

  @Builder
  actions() {
    Row() {
      Blank().layoutWeight(1)
      SecondaryButton({
        label: t_key('Close'),
        on_action: (): void => { SubWindowHost.close(WINDOW_NAME); }
      })
      Blank().width(10)
      PrimaryButton({
        label: t_key('IpaInstall'),
        on_action: (): void => {
          // 如实报告：上游依赖外部 IIpaSigningSession 签名运行时与安装会话，鸿蒙未移植该 Windows 后端。
          this.failed = true;
          this.statusText = t_key('IpaRuntimeUnavailable') + '\n' + t('HarmonyOS 版未包含 Windows IPA 签名与安装组件，未修改或安装任何文件。');
        }
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('IpaInstallTitle'),
        subtitle: '',
        gap: 14,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 14,
        content: (): void => { this.body(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}
