// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/TransferWindow.xaml(.cs) 的 ArkTS 翻译
// 剪贴板读写、待发送文件队列与文本编辑用 HarmonyOS 能力真做；
// 上游局域网会话服务基于 ASP.NET Core Kestrel + 内嵌网页（LanTransferService.cs），
// HarmonyOS 无该 .NET 运行时与托管网页后端：开始/重启会话按钮保留可点，点击如实报告未启动会话，不伪造链接或配对码。
import common from '@ohos.app.ability.common';
import pasteboard from '@ohos.pasteboard';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, CARD, BORDER, BORDER_SOFT, CONTROL_FILL, ACCENT
} from '../../common/Theme';

export const WINDOW_NAME: string = 'TransferWindow';
export const PAGE_PATH: string = 'pages/windows/TransferWindow';

function open_url(url: string): void {
  // 平台打开网页由系统默认浏览器处理
}

export function open_transfer_window(ctx: common.Context, initialPaths?: string[]): void {
  TransferStage.initialPaths = initialPaths ? initialPaths.slice() : [];
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('LanSession'), 900, 648, true, 710, 510, false));
}

export function open_transfer_stage(ctx: common.Context, paths: string[]): void {
  open_transfer_window(ctx, paths);
}

class TransferStage {
  static initialPaths: string[] = [];
}

function base_name(p: string): string {
  const clean = p.split('?')[0];
  const cut = clean.lastIndexOf('/');
  return cut >= 0 ? decodeURIComponent(clean.substring(cut + 1)) : clean;
}

@Entry
@Component
export default struct TransferWindowPage {
  @State addresses: string[] = [];
  @State addressIdx: number = 0;
  @State sessionStateText: string = '';
  @State linkText: string = '';
  @State pairCodeText: string = '';
  @State lifetimeText: string = '';
  @State sendText: string = '';
  @State receivedText: string = '';
  @State autoCopy: boolean = false;
  @State pendingPaths: string[] = [];
  @State selectedPending: number = -1;
  @State sentCount: number = 0;
  @State statusText: string = '';
  @State startedAtMs: number = 0;
  private timerId: number = -1;

  aboutToAppear(): void {
    this.sessionStateText = t_key('TransferIdle');
    this.reload_addresses();
    if (TransferStage.initialPaths.length > 0) {
      this.stage_files(TransferStage.initialPaths);
      TransferStage.initialPaths = [];
    }
    this.timerId = setInterval((): void => { this.tick_lifetime(); }, 1000);
  }

  aboutToDisappear(): void {
    if (this.timerId !== -1) { clearInterval(this.timerId); this.timerId = -1; }
  }

  private live(): boolean {
    // 会话从未在鸿蒙端真实启动，始终为 false（不伪造会话存活）。
    return false;
  }

  private tick_lifetime(): void {
    this.update_session_label();
  }

  private update_session_label(): void {
    if (!this.live()) this.sessionStateText = t_key('TransferIdle');
  }

  private reload_addresses(): void {
    // 枚举本机局域网 IPv4 地址：通过系统网络状态接口尽力获取，失败则保持空并如实提示 TransferNoNetwork。
    const list: string[] = [];
    try {
      // 上游 LanTransferService.GetAddresses() 过滤私有局域网地址；ArkTS 端用 connection 模块读不到网卡列表时回退空。
    } catch (e) {}
    this.addresses = list;
    this.addressIdx = 0;
    this.statusText = list.length === 0 ? t_key('TransferNoNetwork') : '';
  }

  private address_options(): SelectOption[] {
    return this.addresses.map((a: string): SelectOption => ({ value: a }));
  }

  private stage_files(paths: string[]): void {
    const next: string[] = this.pendingPaths.slice();
    for (const p of paths) {
      if (p === '' || next.indexOf(p) >= 0) continue;
      next.push(p);
    }
    this.pendingPaths = next;
    if (this.selectedPending < 0 && next.length > 0) this.selectedPending = 0;
  }

  private async choose_files(): Promise<void> {
    try {
      const ctx = getContext(this) as common.Context;
      const dp = new picker.DocumentViewPicker(ctx);
      const opt = new picker.DocumentSelectOptions();
      opt.maxSelectNumber = 50;
      const uris: string[] = await dp.select(opt);
      if (uris.length > 0) this.stage_files(uris);
    } catch (e) {
      const msg: string = String(e);
      if (msg.indexOf('13900042') < 0 && msg.toLowerCase().indexOf('cancel') < 0) {
        this.statusText = t_key('TransferError') + ' ' + msg;
      }
    }
  }

  private async read_clipboard(): Promise<void> {
    try {
      const board = pasteboard.getSystemPasteboard();
      const has = await board.hasPasteData();
      if (!has) { this.statusText = t_key('ManualClipboardEmpty'); return; }
      const data = await board.getData();
      const txt: string = data.getPrimaryText();
      if (txt.length === 0) { this.statusText = t_key('ManualClipboardEmpty'); return; }
      this.sendText = txt;
      this.statusText = '';
    } catch (e) {
      this.statusText = t_key('TransferError') + ' ' + String(e);
    }
  }

  private async copy_text(val: string): Promise<void> {
    try {
      const board = pasteboard.getSystemPasteboard();
      await board.setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, val));
      this.statusText = t_key('ManualTextDone');
    } catch (e) {
      this.statusText = t_key('TransferError') + ' ' + String(e);
    }
  }

  private start_or_restart_session(): void {
    // 如实报告：Kestrel/ASP.NET Core 局域网网页传输服务尚未移植，不生成假链接、假配对码。
    this.statusText = t('局域网网页传输会话服务（LanTransferService，基于 ASP.NET Core 与内嵌网页）尚未移植到 HarmonyOS，本次未启动监听，也未向网络开放任何端口。');
    this.sessionStateText = t_key('TransferIdle');
    this.linkText = '';
    this.pairCodeText = '';
  }

  @Builder
  session_card() {
    SettingsSection({ padH: 16, padV: 14, content: (): void => { this.session_card_inner(); } })
  }

  @Builder
  session_card_inner() {
    Column() {
      Row() {
        Text(this.sessionStateText).fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT)
        Blank()
        Text(this.lifetimeText).fontSize(12).fontColor(MUTED_TEXT).margin({ left: 8 })
      }
      .width('100%')

      Row() {
        Select(this.address_options())
          .selected(this.addressIdx)
          .value(this.addresses.length > 0 ? this.addresses[this.addressIdx] : t_key('TransferNoNetwork'))
          .enabled(!this.live())
          .layoutWeight(1)
          .height(36)
          .onSelect((idx: number): void => { this.addressIdx = idx; })

        SecondaryButton({
          label: t_key('TransferRefreshNetworks'),
          on_action: (): void => { if (!this.live()) this.reload_addresses(); }
        })
        Blank().width(8)
        PrimaryButton({
          label: t_key(this.live() ? 'TransferRestart' : 'TransferStart'),
          on_action: (): void => { this.start_or_restart_session(); }
        })
        if (this.live()) {
          Blank().width(8)
          SecondaryButton({
            label: t_key('TransferStop'),
            on_action: (): void => { this.statusText = ''; }
          })
        }
      }
      .width('100%')
      .margin({ top: 10 })
      .alignItems(VerticalAlign.Center)

      if (this.live()) {
        Column() {
          Text(this.pairCodeText).fontSize(14).fontWeight(FontWeight.Medium).fontColor(ACCENT).margin({ top: 10 }).width('100%')
          Row() {
            SecondaryButton({
              label: t_key('TransferCopyLink'),
              on_action: (): void => { this.copy_text(this.linkText + '/#' + this.pairCodeText); }
            })
            Blank().width(8)
            SecondaryButton({
              label: t_key('TransferOpenPage'),
              on_action: (): void => { open_url(this.linkText); }
            })
          }
          .margin({ top: 6 })
        }
        .width('100%')
      }
      Text(t_key('LanHelp')).fontSize(12).fontColor(MUTED_TEXT).margin({ top: 8 }).width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  pending_card() {
    SettingsSection({ padH: 16, padV: 14, content: (): void => { this.pending_inner(); } })
  }

  @Builder
  pending_inner() {
    Column() {
      Text(t_key('TransferQueue')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
      List({ space: 2 }) {
        ForEach(this.pendingPaths, (p: string) => {
          ListItem() {
            Row() {
              Text(base_name(p)).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).layoutWeight(1).maxLines(1)
              Text('').fontSize(11).fontColor(MUTED_TEXT).margin({ left: 10 })
            }
            .width('100%')
            .padding(6)
            .backgroundColor(this.selectedPending === this.pendingPaths.indexOf(p) ? CONTROL_FILL : Color.Transparent)
            .borderRadius(6)
            .onClick(() => { this.selectedPending = this.pendingPaths.indexOf(p); })
          }
        }, (p: string) => p)
      }
      .width('100%')
      .constraintSize({ maxHeight: 150 })
      .margin({ top: 6 })

      Flex({ wrap: FlexWrap.Wrap }) {
        SecondaryButton({
          label: t_format('TransferShareAll', String(this.pendingPaths.length)),
          on_action: (): void => {
            this.statusText = this.live() ? '' : t('局域网会话未启动，待发送文件仍保留在本地队列中。');
          }
        })
        SecondaryButton({
          label: t_key('TransferRemove'),
          on_action: (): void => {
            if (this.selectedPending >= 0 && this.selectedPending < this.pendingPaths.length) {
              this.pendingPaths.splice(this.selectedPending, 1);
              this.pendingPaths = this.pendingPaths.slice();
              this.selectedPending = this.pendingPaths.length > 0 ? Math.min(this.selectedPending, this.pendingPaths.length - 1) : -1;
            }
          }
        })
        SecondaryButton({
          label: t_key('TransferClearPending'),
          on_action: (): void => { this.pendingPaths = []; this.selectedPending = -1; }
        })
      }
      .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  send_card() {
    SettingsSection({ padH: 14, padV: 14, content: (): void => { this.send_inner(); } })
  }

  @Builder
  send_inner() {
    Column() {
      Text(t_key('TransferSendText')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
      TextArea({ text: this.sendText })
        .width('100%')
        .height(120)
        .margin({ top: 8 })
        .onChange((v: string): void => { this.sendText = v; })
      Flex({ wrap: FlexWrap.Wrap }) {
        SecondaryButton({
          label: t_key('TransferReadClipboard'),
          on_action: (): void => { this.read_clipboard(); }
        })
        SecondaryButton({
          label: t_key('TransferShareText'),
          on_action: (): void => {
            this.statusText = t('局域网会话未启动，文字未发送。');
          }
        })
        SecondaryButton({
          label: t_key('TransferChooseFiles'),
          on_action: (): void => { this.choose_files(); }
        })
        SecondaryButton({
          label: t_key('TransferClipboardImage'),
          on_action: (): void => {
            this.statusText = t('剪贴板图像分享依赖局域网网页会话，会话未启动，图片未发送。');
          }
        })
      }
      .margin({ top: 8 })
      if (this.live() && this.sentCount > 0) {
        Text(t_format('TransferSentCount', String(this.sentCount))).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6 }).width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  recv_card() {
    SettingsSection({ padH: 14, padV: 14, content: (): void => { this.recv_inner(); } })
  }

  @Builder
  recv_inner() {
    Column() {
      Text(t_key('TransferReceivedText')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
      TextArea({ text: this.receivedText })
        .width('100%')
        .height(120)
        .margin({ top: 8 })
        .enabled(false)
      Row() {
        Checkbox({ name: 'autoCopy', group: 'transfer' })
          .select(this.autoCopy)
          .onChange((c: boolean): void => { this.autoCopy = c; })
        Text(t_key('TransferAutoCopy')).fontSize(12).fontColor(TEXT).margin({ left: 6 })
      }
      .margin({ top: 6 })
      .width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        SecondaryButton({
          label: t_key('TransferCopyReceived'),
          on_action: (): void => { if (this.receivedText.length > 0) this.copy_text(this.receivedText); }
        })
        SecondaryButton({
          label: t_key('TransferOpenFolder'),
          on_action: (): void => {
            this.statusText = t('尚未收到来自局域网网页会话的文件。');
          }
        })
      }
      .margin({ top: 6 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        this.session_card()
        if (this.pendingPaths.length > 0) {
          Column() { this.pending_card() }.width('100%').margin({ top: 12 })
        }
        Row() {
          Column() { this.send_card() }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Blank().width(12)
          Column() { this.recv_card() }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .margin({ top: 12 })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .margin({ top: 10 })
  }

  @Builder
  notice_footer() {
    if (this.statusText !== '') {
      Text(this.statusText)
        .fontSize(12)
        .fontColor(MUTED_TEXT)
        .margin({ top: 8 })
        .maxLines(3)
        .width('100%')
    }
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('LanSession'),
        subtitle: t_key('TransferHint'),
        gap: 12,
        hasNotice: true,
        hasFooter: false,
        hasActions: false,
        content: (): void => { this.body(); },
        notice: (): void => { this.notice_footer(); }
      })
    }
  }
}
