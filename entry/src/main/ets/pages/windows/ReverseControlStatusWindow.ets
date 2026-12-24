// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/ReverseControlStatusWindow.xaml(.cs) 与 ReverseControlStatusViewModel 的 ArkTS 翻译
// 视图由上游快照模型 RcStatusSnapshot 驱动：阶段流程、5 秒就绪倒计时、蓝牙配对 5 步引导、Prompt 交互、失败详情与重试。
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection,
  PrimaryButton, SecondaryButton, NoticeBanner
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import { bluetooth_release_shortcut_label } from './ShortcutSettingsWindow';
import {
  TEXT, MUTED_TEXT, ACCENT, ON_ACCENT, CONTROL_FILL, CARD, BORDER_SOFT, ERROR, SUCCESS, WARNING
} from '../../common/Theme';

export const WINDOW_NAME: string = 'ReverseControlStatusWindow';
export const PAGE_PATH: string = 'pages/windows/ReverseControlStatusWindow';

export enum RcStatusMode {
  Usb = 0,
  Wireless = 1,
  Bluetooth = 2
}

export class RcPromptOption {
  id: string = '';
  title: string = '';
  detail: string = '';
  isEnabled: boolean = true;
  constructor(id: string, title: string, detail: string, isEnabled: boolean = true) {
    this.id = id; this.title = title; this.detail = detail; this.isEnabled = isEnabled;
  }
}

export class RcPromptInfo {
  type: string = 'info'; // info | warning | error
  title: string = '';
  message: string = '';
  primaryText: string = ''; // 空字符串 = 隐藏主按钮（上游 PrimaryButtonText is null）
  secondaryText: string = ''; // 空字符串 = 隐藏次按钮
  technicalDetails: string = '';
  options: RcPromptOption[] = [];
  allowRefresh: boolean = false;
  primaryEnabled: boolean = true;
}

export class RcStatusSnapshot {
  mode: RcStatusMode = RcStatusMode.Usb;
  deviceName: string = 'iPhone';
  stage: string = 'Connecting'; // 上游 ControlStage 枚举名
  description: string = '';
  error: string = '';
  failureDetails: string = '';
  durationSec: number = 0; // <=0 表示无总耗时数据
  canCancel: boolean = true;
  isTerminal: boolean = false;
  prompt: RcPromptInfo | null = null;
}

export class RcStatusCallbacks {
  onCancel: () => void = () => {};
  onClose: () => void = () => {};
  onRetry: (() => void) | null = null;
  onPromptResolve: (action: number, optionId: string | null) => void = () => {};
  onRefreshOptions: (() => RcPromptOption[]) | null = null;
  onCountdownElapsed: () => void = () => {};
}

const USB_STAGES: string[] = [
  'CheckingBinding', 'CheckingPermissions', 'PreparingDeviceSupport', 'Connecting',
  'InitializingServices', 'StartingInputRouter'
];
const WIRELESS_STAGES: string[] = [
  'CheckingBinding', 'CheckingPermissions', 'Connecting', 'InitializingServices', 'StartingInputRouter'
];
const BLUETOOTH_STAGES: string[] = [
  'CheckingBinding', 'CheckingBluetooth', 'SwitchingBluetoothPeripheral',
  'WaitingForPhoneConnection', 'VerifyingTouch'
];

class RcState {
  static snapshot: RcStatusSnapshot = new RcStatusSnapshot();
  static callbacks: RcStatusCallbacks = new RcStatusCallbacks();
  static epoch: number = 0; // 单调递增，供已打开的窗口感知新快照
}

/** 供反控流程实时更新已打开状态窗口的快照（等价上游 service.StatusChanged）。 */
export function update_reverse_control_status(snap: RcStatusSnapshot): void {
  RcState.snapshot = snap;
  RcState.epoch++;
  AppStorage.setOrCreate('rcStatusEpoch', RcState.epoch);
}

export function open_reverse_control_status(ctx: common.Context, snap: RcStatusSnapshot,
  callbacks?: RcStatusCallbacks): void {
  RcState.snapshot = snap;
  if (callbacks !== undefined) RcState.callbacks = callbacks;
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('ReverseControlTitle'), 542, 660, false, 460, 500));
}

@Entry
@Component
export default struct ReverseControlStatusWindowPage {
  @StorageLink('rcStatusEpoch') @Watch('on_epoch_changed') rcEpoch: number = 0;
  @State snap: RcStatusSnapshot = new RcStatusSnapshot();
  @State remainingSec: number = 5;
  @State selectedOptionId: string = '';
  @State refreshMessage: string = '';
  private cb: RcStatusCallbacks = new RcStatusCallbacks();
  private timerId: number = -1;
  private deadlineMs: number = 0;
  private promptKey: string = '';

  aboutToAppear(): void {
    this.cb = RcState.callbacks;
    this.apply_snap(RcState.snapshot);
  }

  aboutToDisappear(): void {
    this.stop_timer();
  }

  on_epoch_changed(): void {
    this.apply_snap(RcState.snapshot);
  }

  private prompt_signature(s: RcStatusSnapshot): string {
    if (s.prompt === null) return '';
    return s.stage + '|' + s.prompt.title + '|' + s.prompt.message + '|' + String(s.prompt.options.length);
  }

  private apply_snap(s: RcStatusSnapshot): void {
    const wasReady = this.snap.stage === 'Ready';
    const hadPrompt = this.snap.prompt !== null;
    const newPrompt = this.prompt_signature(s) !== this.promptKey;
    this.snap = s;
    if (newPrompt) {
      this.promptKey = this.prompt_signature(s);
      this.refreshMessage = '';
      this.selectedOptionId = '';
      if (s.prompt !== null && !s.prompt.allowRefresh && s.prompt.options.length > 0) {
        this.selectedOptionId = s.prompt.options[0].id;
      }
    }
    if (s.prompt !== null || s.stage !== 'Ready') {
      this.stop_timer();
      this.remainingSec = 5;
    } else if (!wasReady || hadPrompt) {
      this.start_countdown();
    }
  }

  private start_countdown(): void {
    this.stop_timer();
    this.remainingSec = 5;
    this.deadlineMs = Date.now() + 5000;
    this.timerId = setInterval((): void => {
      const leftMs: number = this.deadlineMs - Date.now();
      const rem: number = Math.max(0, Math.ceil(leftMs / 1000));
      if (rem !== this.remainingSec) this.remainingSec = rem;
      if (leftMs <= 0) {
        this.stop_timer();
        if (this.snap.stage === 'Ready' && this.snap.prompt === null) {
          this.cb.onCountdownElapsed();
          this.close_window();
        }
      }
    }, 100);
  }

  private stop_timer(): void {
    if (this.timerId !== -1) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private close_window(): void {
    this.stop_timer();
    SubWindowHost.close(WINDOW_NAME);
  }

  private is_failure(): boolean {
    return this.snap.stage === 'Failed' && this.snap.prompt === null;
  }

  private is_bt_pairing(): boolean {
    return this.snap.mode === RcStatusMode.Bluetooth &&
      this.snap.stage === 'WaitingForPhoneConnection' && this.snap.prompt === null;
  }

  private device_summary(): string {
    const modeLabel: string = this.snap.mode === RcStatusMode.Usb ? t_key('WiredControlLabel')
      : (this.snap.mode === RcStatusMode.Wireless ? t_key('WirelessControlLabel') : t_key('BluetoothControlLabel'));
    return this.snap.deviceName + ' · ' + modeLabel;
  }

  private workflow_stage_names(): string[] {
    return this.snap.mode === RcStatusMode.Usb ? USB_STAGES
      : (this.snap.mode === RcStatusMode.Wireless ? WIRELESS_STAGES : BLUETOOTH_STAGES);
  }

  private stage_progress(name: string): string {
    if (this.snap.stage === 'Failed') {
      const list: string[] = this.workflow_stage_names();
      const curIdx: number = list.indexOf(this.snap.stage);
      const idx: number = list.indexOf(name);
      if (curIdx >= 0 && idx > curIdx) return 'Pending';
      // 当前失败节点按失败标记；若失败阶段不在正常流程列表（如 CheckingDevice），全部未完成项标 Pending。
      if (curIdx < 0) return idx === 0 ? 'Failed' : 'Pending';
      return idx < curIdx ? 'Completed' : (idx === curIdx ? 'Failed' : 'Pending');
    }
    const cur: string = this.snap.stage;
    if (cur === 'Ready' || cur === 'Recovering') return 'Completed';
    const list: string[] = this.workflow_stage_names();
    const curIdx: number = list.indexOf(cur);
    const idx: number = list.indexOf(name);
    if (curIdx >= 0) {
      if (idx < curIdx) return 'Completed';
      if (idx === curIdx) return this.snap.stage === 'Cancelled' ? 'Skipped' : 'Active';
      return 'Pending';
    }
    if (list.length > 0 && idx === list.length - 1 && cur === 'StartingInputRouter') return 'Active';
    return 'Pending';
  }

  private marker_text(prog: string): string {
    if (prog === 'Completed') return '✓';
    if (prog === 'Failed') return '✕';
    if (prog === 'Active') return '◌';
    if (prog === 'Skipped') return '—';
    return '○';
  }

  private marker_color(prog: string): string {
    if (prog === 'Completed') return SUCCESS;
    if (prog === 'Failed') return ERROR;
    if (prog === 'Active') return ACCENT;
    return MUTED_TEXT;
  }

  private stage_duration(prog: string): string {
    if (prog === 'Active') return '…';
    
    return '';
  }

  private prompt_tone(): string {
    if (this.snap.prompt === null) return ACCENT;
    return this.snap.prompt.type === 'error' ? ERROR : (this.snap.prompt.type === 'warning' ? WARNING : ACCENT);
  }

  private prompt_primary_enabled(): boolean {
    if (this.snap.prompt === null) return false;
    if (!this.snap.prompt.primaryEnabled) return false;
    if (this.snap.prompt.options.length === 0) return true;
    for (const o of this.snap.prompt.options) {
      if (o.id === this.selectedOptionId) return o.isEnabled;
    }
    return false;
  }

  private resolve_prompt(action: number): void {
    if (action === 1 && !this.prompt_primary_enabled()) return;
    const oid: string | null = action === 1 ? (this.selectedOptionId !== '' ? this.selectedOptionId : null) : null;
    this.cb.onPromptResolve(action, oid);
  }

  private refresh_options(): void {
    if (this.cb.onRefreshOptions === null) {
      this.refreshMessage = t_key('BluetoothRefreshFailed');
      return;
    }
    try {
      const items: RcPromptOption[] = this.cb.onRefreshOptions();
      this.refreshMessage = '';
      const keep: string = this.selectedOptionId;
      const p = this.snap.prompt;
      if (p !== null) {
        const np = new RcPromptInfo();
        np.type = p.type;
        np.title = p.title;
        np.message = p.message;
        np.primaryText = p.primaryText;
        np.secondaryText = p.secondaryText;
        np.technicalDetails = p.technicalDetails;
        np.options = items;
        np.allowRefresh = p.allowRefresh;
        np.primaryEnabled = p.primaryEnabled;
        this.snap.prompt = np;
      }
      this.selectedOptionId = '';
      for (const it of items) if (it.isEnabled && it.id === keep) this.selectedOptionId = it.id;
      if (items.length === 0) this.refreshMessage = t_key('BluetoothClientBindingEmptyTitle');
    } catch (e) {
      this.refreshMessage = t_key('BluetoothRefreshFailed');
    }
  }

  @Builder
  header_block() {
    Row() {
      if (this.is_failure()) {
        Text('!').fontSize(20).fontWeight(FontWeight.Bold).fontColor(ERROR)
          .width(32).height(32).textAlign(TextAlign.Center).margin({ right: 10 })
          .backgroundColor(CONTROL_FILL).borderRadius(16)
      }
      Column() {
        Text(t_key('ControlStage' + this.snap.stage))
          .fontSize(17).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
        Text(this.device_summary())
          .fontSize(12).fontColor(MUTED_TEXT).margin({ top: 3 }).width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .margin({ bottom: 12 })
  }

  @Builder
  stages_card() {
    SettingsSection({ padH: 14, padV: 10, content: (): void => { this.stages_rows(); } })
  }

  @Builder
  stages_rows() {
    Column() {
      ForEach(this.workflow_stage_names(), (sname: string) => {
        Row() {
          Text(this.marker_text(this.stage_progress(sname)))
            .fontSize(15).fontColor(this.marker_color(this.stage_progress(sname))).width(24)
          Text(t_key('ControlStage' + sname))
            .fontSize(13).fontColor(TEXT).layoutWeight(1).margin({ left: 4 })
          Text(this.stage_duration(this.stage_progress(sname)))
            .fontSize(11).fontColor(MUTED_TEXT).margin({ left: 8 })
        }
        .width('100%')
        .padding({ top: 5, bottom: 5 })
      }, (sname: string) => sname)
    }
    .width('100%')
  }

  @Builder
  prompt_card() {
    SettingsSection({ padH: 14, padV: 12, content: (): void => { this.prompt_inner(); } })
  }

  @Builder
  prompt_inner() {
    Column() {
      Row() {
        Text(this.snap.prompt !== null && this.snap.prompt.type === 'error' ? '!' : (this.snap.prompt !== null && this.snap.prompt.type === 'warning' ? '▲' : 'i'))
          .fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.prompt_tone())
          .width(26).height(26).textAlign(TextAlign.Center).borderRadius(8)
          .backgroundColor(CONTROL_FILL).margin({ right: 10 })
        Text(this.snap.prompt !== null ? this.snap.prompt.title : '')
          .fontSize(13).fontWeight(FontWeight.Medium).fontColor(TEXT).layoutWeight(1)
        if (this.snap.prompt !== null && this.snap.prompt.allowRefresh) {
          SecondaryButton({
            label: t_key('BluetoothClientBindingRefresh'),
            on_action: (): void => { this.refresh_options(); }
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.snap.prompt !== null ? this.snap.prompt.message : '')
        .fontSize(12).fontColor(TEXT).margin({ top: 10 }).width('100%')

      if (this.snap.prompt !== null && this.snap.prompt.options.length > 0) {
        Column() {
          ForEach(this.snap.prompt.options, (opt: RcPromptOption) => {
            Column() {
              Text(opt.title).fontSize(13).fontWeight(FontWeight.Medium).fontColor(opt.isEnabled ? TEXT : MUTED_TEXT).width('100%')
              if (opt.detail !== '') {
                Text(opt.detail).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 3 }).width('100%')
              }
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .margin({ bottom: 6 })
            .borderRadius(8)
            .backgroundColor(CONTROL_FILL)
            .border({ width: 2, color: this.selectedOptionId === opt.id ? ACCENT : Color.Transparent })
            .opacity(opt.isEnabled ? 1 : 0.55)
            .onClick(() => { if (opt.isEnabled) this.selectedOptionId = opt.id; })
          }, (opt: RcPromptOption) => opt.id)
        }
        .width('100%')
        .margin({ top: 10 })
        .constraintSize({ maxHeight: 220 })
      }
      if (this.refreshMessage !== '') {
        Text(this.refreshMessage).fontSize(12).fontColor(ERROR).margin({ top: 8 }).width('100%')
      }
      if (this.snap.prompt !== null && this.snap.prompt.technicalDetails !== '') {
        Text(this.snap.prompt.technicalDetails)
          .fontSize(11).fontColor(MUTED_TEXT).margin({ top: 10 }).width('100%')
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        this.header_block()
        if (this.is_failure()) {
          Text(this.snap.error !== '' ? this.snap.error : (this.snap.description !== '' ? this.snap.description : t_key('ControlPreparing')))
            .fontSize(13).fontColor(TEXT).width('100%')
          if (this.snap.failureDetails !== '') {
            Text(this.snap.failureDetails)
              .fontSize(11).fontColor(MUTED_TEXT).margin({ top: 10 }).width('100%')
              .padding(8).backgroundColor(CONTROL_FILL).borderRadius(8)
          }
        } else {
          Column() {
            Text('▶').fontSize(18).fontColor(ON_ACCENT).width(46).height(46)
              .textAlign(TextAlign.Center).borderRadius(23).backgroundColor(ACCENT).padding({ top: 12 })
            Text(t_key('ControlStage' + this.snap.stage))
              .fontSize(17).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ top: 10 }).textAlign(TextAlign.Center)
            Text(this.snap.error !== '' ? this.snap.error : (this.snap.description !== '' ? this.snap.description : t_key('ControlPreparing')))
              .fontSize(12).fontColor(MUTED_TEXT).margin({ top: 4 }).textAlign(TextAlign.Center).width('100%')
            if (this.snap.mode === RcStatusMode.Bluetooth && this.snap.stage === 'Ready' && this.snap.prompt === null) {
              Text(t_format('BluetoothControlReleaseHintFormat', bluetooth_release_shortcut_label()))
                .fontSize(12).fontColor(TEXT).margin({ top: 8 }).textAlign(TextAlign.Center).width('100%')
            }
            if (this.snap.stage === 'Ready' && this.snap.prompt === null) {
              Text(t_format('ControlCloseCountdown', String(this.remainingSec)))
                .fontSize(13).fontColor(ACCENT).margin({ top: 5 })
              if (this.snap.durationSec > 0) {
                Text(t_format('ControlTotalDuration', this.snap.durationSec.toFixed(1)))
                  .fontSize(11).fontColor(MUTED_TEXT).margin({ top: 3 })
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)

          Column() { this.stages_card() }.width('100%').margin({ top: 14 })
        }

        if (this.is_bt_pairing()) {
          Column() {
            SettingsSection({ padH: 14, padV: 12, content: (): void => { this.bt_steps_inner(); } })
          }
          .width('100%')
          .margin({ top: 8 })
        }

        if (this.snap.prompt !== null) {
          Column() { this.prompt_card() }.width('100%').margin({ top: 8 })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
  }

  @Builder
  bt_steps_inner() {
    Column() {
      Text(t_key('ControlBluetoothPairingTitle')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 8 }).width('100%')
      Text('1  ' + t_key('BluetoothControlPairStepOneFormat')).fontSize(11).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
      Text('2  ' + t_format('BluetoothControlPairStepTwo', this.snap.deviceName)).fontSize(11).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
      Text('3  ' + t_key('BluetoothControlPairStepThree')).fontSize(11).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
      Text('4  ' + t_key('BluetoothControlPairStepFour')).fontSize(11).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
      Text('5  ' + t_key('BluetoothControlPairStepFive')).fontSize(11).fontColor(TEXT).width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actions() {
    Row() {
      if (this.snap.canCancel && !this.snap.isTerminal && this.snap.prompt === null) {
        SecondaryButton({
          label: t_key('Cancel'), minButtonWidth: 88,
          on_action: (): void => { this.cb.onCancel(); }
        })
        Blank().width(8)
      }
      if (this.snap.prompt !== null) {
        if (this.snap.prompt.secondaryText !== '') {
          SecondaryButton({
            label: this.snap.prompt.secondaryText, minButtonWidth: 84,
            on_action: (): void => { this.resolve_prompt(2); }
          })
          Blank().width(8)
        }
        if (this.snap.prompt.primaryText !== '') {
          PrimaryButton({
            label: this.snap.prompt.primaryText, minButtonWidth: 96,
            actionEnabled: this.prompt_primary_enabled(),
            on_action: (): void => { this.resolve_prompt(1); }
          })
          Blank().width(8)
        }
      }
      Blank().layoutWeight(1)
      if (this.snap.isTerminal) {
        SecondaryButton({
          label: t_key('Close'), minButtonWidth: 88,
          on_action: (): void => { this.close_window(); this.cb.onClose(); }
        })
        Blank().width(8)
      }
      if ((this.snap.stage === 'Failed' || this.snap.stage === 'WaitingForDeveloperMode') && this.cb.onRetry !== null) {
        PrimaryButton({
          label: t_key('ReverseControlRetry'), minButtonWidth: 88,
          on_action: (): void => {
            if (this.cb.onRetry !== null) this.cb.onRetry();
          }
        })
      }
      if (!this.snap.canCancel && !this.snap.isTerminal && this.snap.prompt === null) {
        SecondaryButton({
          label: t_key('Close'), minButtonWidth: 88,
          on_action: (): void => { this.close_window(); this.cb.onClose(); }
        })
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('ReverseControlTitle'),
        subtitle: '',
        gap: 12,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 12,
        content: (): void => { this.body(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}
