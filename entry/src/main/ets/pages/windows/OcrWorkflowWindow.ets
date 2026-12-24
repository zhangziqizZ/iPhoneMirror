// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/OcrWorkflowWindow.xaml(.cs) 及 Library/Swipe 部分类的 ArkTS 翻译
// 步骤编辑、动作分组、手势点选/框选、滑动编辑、库持久化与上游 WorkflowPlan JSON 导入导出真实可用。
// 上游 OCR 文字识别与步骤执行引擎依赖 Windows OCR（Windows.Media.Ocr）与桌面自动化注入会话，
// 鸿蒙版未接入该执行后端：录制/运行/单步测试按钮保留可点，点击如实报告未执行，不伪造识别或运行成功。
import common from '@ohos.app.ability.common';
import { preferences } from '@kit.ArkData';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import util from '@ohos.util';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, CARD, BORDER, BORDER_SOFT, CONTROL_FILL, ACCENT, ON_ACCENT, ERROR, SUCCESS, WARNING
} from '../../common/Theme';
import { open_workflow_swipe } from './WorkflowSwipeWindow';

export const WINDOW_NAME: string = 'OcrWorkflowWindow';
export const PAGE_PATH: string = 'pages/windows/OcrWorkflowWindow';

const ALL_ACTIONS: string[] = [
  'Text', 'Wait', 'Tap', 'DoubleTap', 'LongPress', 'Swipe', 'Paste', 'Key',
  'SwipeBack', 'Home', 'AppSwitcher', 'ControlCenter', 'NotificationCenter', 'Dock', 'Siri',
  'VolumeUp', 'VolumeDown', 'Mute', 'LockScreen', 'Wake', 'Launch', 'CloseApp', 'Restart', 'Shutdown', 'Call', 'PinchIn', 'PinchOut', 'TextTap'
];

function label_key_of(action: string): string {
  if (action === 'Text') return 'FlowWaitForText';
  if (action === 'TextTap') return 'FlowFindAndTap';
  if (action === 'Tap' || action === 'DoubleTap' || action === 'LongPress' || action === 'Swipe') return 'MappingAction' + action;
  if (action === 'Mute' || action === 'Wait' || action === 'Paste' || action === 'Key' || action === 'Call' ||
      action === 'PinchIn' || action === 'PinchOut' || action === 'Wake') return 'FlowAction' + action;
  if (action === 'Launch') return 'DeviceHubPanelLaunch';
  if (action === 'CloseApp') return 'DeviceHubPanelCloseApp';
  if (action === 'Restart' || action === 'Shutdown') return 'DeviceAction' + action;
  return 'ShortcutSettings' + action;
}

function has_text_input(action: string): boolean {
  return action === 'Text' || action === 'TextTap' || action === 'Paste' || action === 'Key' ||
    action === 'Launch' || action === 'CloseApp' || action === 'Wait';
}

function is_touch_like(action: string): boolean {
  return action === 'Tap' || action === 'DoubleTap' || action === 'LongPress' ||
    action === 'PinchIn' || action === 'PinchOut';
}

function is_valid_step(action: string, value: string): boolean {
  if (ALL_ACTIONS.indexOf(action) < 0 || value.length > 1024) return false;
  if (action === 'Text' || action === 'TextTap') return value.trim().length > 0 && value.length <= 100;
  if (action === 'Paste') return value.length > 0;
  if (action === 'Wait') {
    const n = Number(value);
    return Number.isFinite(n) && n > 0 && n <= 3600;
  }
  if (action === 'Key') return value.trim().length > 0 && value.length <= 128;
  if (action === 'Launch' || action === 'CloseApp') {
    return value.length <= 512 && /^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$/.test(value);
  }
  if (action === 'Call') return /^[0-9a-fA-F-]{36}$/.test(value) && value !== '00000000-0000-0000-0000-000000000000';
  if (action === 'Swipe' || is_touch_like(action)) {
    const parts: string[] = value.split(',');
    if (action === 'Swipe') {
      if (parts.length !== 5) return false;
      const ms = Number(parts[4]);
      if (!Number.isFinite(ms) || ms < 50 || ms > 10000) return false;
      for (let i = 0; i < 4; i++) {
        const c = Number(parts[i]);
        if (!Number.isFinite(c) || c < 0 || c > 100) return false;
      }
      return true;
    }
    if (is_touch_like(action) && parts.length === 2) {
      const x = Number(parts[0]); const y = Number(parts[1]);
      if (!Number.isFinite(x) || !Number.isFinite(y) || x < 0 || x > 100 || y < 0 || y > 100) return false;
      if ((action === 'PinchIn' || action === 'PinchOut') && (x < 5 || x > 95)) return false;
      return true;
    }
  }
  // 无参数动作（导航/系统按键等）要求 Value 为空
  return value.length === 0;
}

export class WorkflowStepItem {
  action: string = 'Text';
  value: string = '';
  constructor(action: string, value: string) {
    this.action = action;
    this.value = value;
  }
  clone(): WorkflowStepItem { return new WorkflowStepItem(this.action, this.value); }
}

export class SavedWorkflowProfile {
  id: string = '';
  name: string = '';
  hotkey: string = '';
  planJson: string = '';
  to_json(): string {
    return JSON.stringify({ Id: this.id, Name: this.name, Hotkey: this.hotkey, Plan: this.planJson });
  }
  static from_json(j: string): SavedWorkflowProfile {
    const p: SavedWorkflowProfile = new SavedWorkflowProfile();
    const o: Record<string, Object> = JSON.parse(j) as Record<string, Object>;
    p.id = typeof o['Id'] === 'string' ? String(o['Id']) : '';
    p.name = typeof o['Name'] === 'string' ? String(o['Name']) : '';
    p.hotkey = typeof o['Hotkey'] === 'string' ? String(o['Hotkey']) : '';
    p.planJson = typeof o['Plan'] === 'string' ? String(o['Plan']) : '';
    return p;
  }
}

function uuid4(): string {
  const hex = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < 36; i++) {
    if (i === 8 || i === 13 || i === 18 || i === 23) out += '-';
    else if (i === 14) out += '4';
    else out += hex.charAt(Math.floor(Math.random() * 16));
  }
  return out;
}

function steps_to_plan_json(steps: WorkflowStepItem[], timeoutSec: number,
  x: number, y: number, w: number, h: number): string {
  const parts: string[] = [];
  for (const st of steps) {
    if (st.action === 'Text') {
      parts.push(JSON.stringify(st.value));
    } else {
      const obj: string[] = ['"Action":' + JSON.stringify(st.action)];
      if (st.value.length > 0) obj.push('"Value":' + JSON.stringify(st.value));
      parts.push('{' + obj.join(',') + '}');
    }
  }
  return '{"Steps":[' + parts.join(',') + '],"Timeout":' + String(Math.round(timeoutSec)) +
    ',"X":' + x.toFixed(4) + ',"Y":' + y.toFixed(4) + ',"Width":' + w.toFixed(4) + ',"Height":' + h.toFixed(4) + '}';
}

function parse_plan_json(json: string): WorkflowStepItem[] {
  const obj: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
  const rawSteps = obj['Steps'];
  if (!Array.isArray(rawSteps)) throw new Error('FlowInvalid');
  const arr = rawSteps as Object[];
  if (arr.length < 1 || arr.length > 30) throw new Error('FlowInvalid');
  const out: WorkflowStepItem[] = [];
  for (const item of arr) {
    if (typeof item === 'string') {
      if (!is_valid_step('Text', item)) throw new Error('FlowInvalid');
      out.push(new WorkflowStepItem('Text', item));
    } else if (typeof item === 'object' && item !== null) {
      const io: Record<string, Object> = item as Record<string, Object>;
      const act: string = typeof io['Action'] === 'string' ? String(io['Action']) : '';
      const val: string = typeof io['Value'] === 'string' ? String(io['Value']) : '';
      if (!is_valid_step(act, val)) throw new Error('FlowInvalid');
      out.push(new WorkflowStepItem(act, val));
    } else {
      throw new Error('FlowInvalid');
    }
  }
  return out;
}

class OcrWindowOpenOptions {
  initialJson: string = '';
  deviceLabel: string = '';
}
let open_opts: OcrWindowOpenOptions = new OcrWindowOpenOptions();

export function open_ocr_workflow(ctx: common.Context, initialJson: string = '', deviceLabel: string = ''): void {
  open_opts = new OcrWindowOpenOptions();
  open_opts.initialJson = initialJson;
  open_opts.deviceLabel = deviceLabel;
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('FlowTitle'), 994, 706, true, 790, 560, false));
}

@Entry
@Component
export default struct OcrWorkflowWindowPage {
  @State page: string = 'library'; // library | editor
  @State library: SavedWorkflowProfile[] = [];
  @State searchText: string = '';
  @State statusText: string = '';
  @State statusError: boolean = false;
  @State draftExists: boolean = false;
  @State draftTitle: string = '';
  @State profileId: string = '';
  @State profileName: string = '';
  @State hotkeyText: string = '';
  @State steps: WorkflowStepItem[] = [];
  @State roundsText: string = '1';
  @State forever: boolean = false;
  @State gapText: string = '1';
  @State timeoutText: string = '15';
  @State rangeLabel: string = '';
  @State rangeX: number = 0;
  @State rangeY: number = 0;
  @State rangeW: number = 100;
  @State rangeH: number = 100;
  @State actionMenuOpen: boolean = false;
  @State expandedGroup: string = '';
  @State pickingStep: number = -1;
  @State openMenuProfileId: string = '';
  @State renamingProfileId: string = '';
  @State renameText: string = '';
  @State deviceLabel: string = '';
  private baselineStepsJson: string = '[]';
  private ctx: common.Context | null = null;
  private drawingRange: boolean = false;
  private startRX: number = 0;
  private startRY: number = 0;
  private canvasW: number = 420;
  private canvasH: number = 260;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx2d: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  aboutToAppear(): void {
    this.ctx = getContext(this) as common.Context;
    this.rangeLabel = t_key('FlowFull');
    this.load_library();
    if (open_opts.initialJson !== '') {
      try {
        const parsed: WorkflowStepItem[] = parse_plan_json(open_opts.initialJson);
        this.steps = parsed;
        this.profileName = '';
        this.profileId = '';
        this.deviceLabel = open_opts.deviceLabel;
        this.page = 'editor';
        this.update_baseline();
      } catch (e) {
        this.statusError = true;
        this.statusText = t_key('FlowInvalid');
      }
      open_opts.initialJson = '';
    }
    open_opts.deviceLabel = '';
  }

  private async pref() {
    const ctx = this.ctx as common.Context;
    return await preferences.getPreferences(ctx, 'ocr_workflow_library');
  }

  private async load_library(): Promise<void> {
    try {
      const p = await this.pref();
      const raw: string = await p.get('profiles', '[]') as string;
      const arr: Object = JSON.parse(raw);
      const out: SavedWorkflowProfile[] = [];
      if (Array.isArray(arr)) {
        const list = arr as Object[];
        for (const it of list) out.push(SavedWorkflowProfile.from_json(JSON.stringify(it)));
      }
      out.sort((a: SavedWorkflowProfile, b: SavedWorkflowProfile): number => a.name.localeCompare(b.name));
      this.library = out;
    } catch (e) {
      this.statusError = true;
      this.statusText = t_key('FlowLibraryError');
    }
  }

  private async save_library(): Promise<boolean> {
    try {
      const p = await this.pref();
      const jsonArr: string = '[' + this.library.map((x: SavedWorkflowProfile): string => x.to_json()).join(',') + ']';
      await p.put('profiles', jsonArr);
      await p.flush();
      return true;
    } catch (e) {
      return false;
    }
  }

  private filtered_library(): SavedWorkflowProfile[] {
    const q: string = this.searchText.trim().toLowerCase();
    if (q === '') return this.library;
    return this.library.filter((x: SavedWorkflowProfile): boolean => x.name.toLowerCase().includes(q));
  }

  private update_baseline(): void {
    this.baselineStepsJson = JSON.stringify(this.steps.map((s: WorkflowStepItem): string => s.action + ':' + s.value));
  }

  private is_dirty(): boolean {
    if (this.page !== 'editor') return false;
    return this.baselineStepsJson !== JSON.stringify(this.steps.map((s: WorkflowStepItem): string => s.action + ':' + s.value));
  }

  private try_leave_to_library(): void {
    if (this.draftExists) {
      this.draftTitle = this.profileName !== '' ? this.profileName : t_key('FlowNew');
    }
    this.page = 'library';
    this.actionMenuOpen = false;
    this.pickingStep = -1;
    this.statusText = '';
    this.load_library();
  }

  private start_new_workflow(): void {
    this.profileId = '';
    this.profileName = '';
    this.hotkeyText = '';
    this.steps = [];
    this.roundsText = '1';
    this.forever = false;
    this.gapText = '1';
    this.timeoutText = '15';
    this.rangeX = 0; this.rangeY = 0; this.rangeW = 100; this.rangeH = 100;
    this.rangeLabel = t_key('FlowFull');
    this.update_baseline();
    this.page = 'editor';
    this.statusText = '';
  }

  private open_profile_for_edit(p: SavedWorkflowProfile): void {
    try {
      this.steps = parse_plan_json(p.planJson);
      this.profileId = p.id;
      this.profileName = p.name;
      this.hotkeyText = p.hotkey;
      this.update_baseline();
      this.page = 'editor';
      this.statusText = '';
    } catch (e) {
      this.statusError = true;
      this.statusText = t_key('FlowInvalid');
    }
  }

  private async save_current(copyAsNew: boolean = false): Promise<void> {
    if (this.steps.length === 0) {
      this.statusError = true;
      this.statusText = t_key('FlowEmptyEditor');
      return;
    }
    for (const st of this.steps) {
      if (!is_valid_step(st.action, st.value)) {
        this.statusError = true;
        this.statusText = t_key('FlowInvalid') + ' · ' + t_key(label_key_of(st.action));
        return;
      }
    }
    let timeout: number = Math.round(Number(this.timeoutText));
    if (!Number.isFinite(timeout) || timeout < 1 || timeout > 600) timeout = 15;
    this.timeoutText = String(timeout);
    const ctx = this.ctx;
    if (ctx === null) return;
    const name: string = this.profileName.trim() === '' ? t_key('FlowNew') : this.profileName.trim();
    let targetId: string = copyAsNew || this.profileId === '' ? uuid4() : this.profileId;
    const plan: string = steps_to_plan_json(this.steps, timeout,
      this.rangeX / 100, this.rangeY / 100, this.rangeW / 100, this.rangeH / 100);
    const next: SavedWorkflowProfile[] = [];
    let replaced = false;
    for (const p of this.library) {
      if (p.id === targetId && !copyAsNew) {
        const np: SavedWorkflowProfile = new SavedWorkflowProfile();
        np.id = targetId; np.name = name; np.hotkey = this.hotkeyText.trim(); np.planJson = plan;
        next.push(np); replaced = true;
      } else {
        next.push(p);
      }
    }
    if (!replaced) {
      const np: SavedWorkflowProfile = new SavedWorkflowProfile();
      np.id = targetId; np.name = name; np.hotkey = this.hotkeyText.trim(); np.planJson = plan;
      next.push(np);
    }
    this.library = next;
    const ok = await this.save_library();
    if (ok) {
      this.profileId = targetId;
      this.profileName = name;
      this.update_baseline();
      this.draftExists = false;
      this.statusError = false;
      this.statusText = t_key('FlowSaved');
      await this.load_library();
    } else {
      this.statusError = true;
      this.statusText = t_key('FlowLibraryError');
    }
  }

  private async delete_profile(id: string): Promise<void> {
    this.library = this.library.filter((p: SavedWorkflowProfile): boolean => p.id !== id);
    await this.save_library();
    await this.load_library();
    this.openMenuProfileId = '';
    this.statusText = '';
  }

  private async apply_rename(id: string): Promise<void> {
    const nm: string = this.renameText.trim();
    if (nm !== '') {
      for (const p of this.library) {
        if (p.id === id) { p.name = nm; p.planJson = p.planJson; }
      }
      await this.save_library();
      await this.load_library();
    }
    this.renamingProfileId = '';
  }

  private async import_json(): Promise<void> {
    try {
      const ctx = this.ctx as common.Context;
      const dp = new picker.DocumentViewPicker(ctx);
      const opt = new picker.DocumentSelectOptions();
      opt.maxSelectNumber = 1;
      opt.fileSuffixFilters = ['.json'];
      const uris: string[] = await dp.select(opt);
      if (uris.length === 0) return;
      const f = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      const st = fs.statSync(f.fd);
      if (st.size > 256 * 1024) {
        fs.closeSync(f);
        this.statusError = true;
        this.statusText = t_key('FlowInvalid');
        return;
      }
      const buf = new ArrayBuffer(st.size);
      fs.readSync(f.fd, buf);
      fs.closeSync(f);
      const td = new util.TextDecoder('utf-8');
      const jsonText: string = td.decodeToString(new Uint8Array(buf));
      const parsed: WorkflowStepItem[] = parse_plan_json(jsonText);
      this.steps = parsed;
      this.profileId = '';
      this.profileName = '';
      this.update_baseline();
      this.page = 'editor';
      this.statusError = false;
      this.statusText = '';
    } catch (e) {
      const msg = String(e);
      if (msg.indexOf('13900042') >= 0 || msg.toLowerCase().includes('cancel')) return;
      this.statusError = true;
      this.statusText = t_key('FlowInvalid');
    }
  }

  private async export_plan(planJson: string, suggestName: string): Promise<void> {
    try {
      const ctx = this.ctx as common.Context;
      const dp = new picker.DocumentViewPicker(ctx);
      const opt = new picker.DocumentSaveOptions();
      const fn: string = (suggestName.trim() !== '' ? suggestName.trim() : 'workflow') + '.json';
      opt.newFileNames = [fn];
      const uris: string[] = await dp.save(opt);
      if (uris.length === 0) return;
      const f = fs.openSync(uris[0], fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      const bytes = new util.TextEncoder().encodeInto(planJson);
      fs.writeSync(f.fd, bytes.buffer);
      fs.closeSync(f);
      this.statusError = false;
      this.statusText = t_key('FlowSaved');
    } catch (e) {
      const msg = String(e);
      if (msg.indexOf('13900042') >= 0 || msg.toLowerCase().includes('cancel')) return;
      this.statusError = true;
      this.statusText = msg;
    }
  }

  private add_action(action: string): void {
    if (this.steps.length >= 30) return;
    let val = '';
    if (action === 'Wait') val = '1';
    else if (action === 'Swipe') val = '50, 80, 50, 20, 300';
    const next = this.steps.map((s: WorkflowStepItem): WorkflowStepItem => s.clone());
    next.push(new WorkflowStepItem(action, val));
    this.steps = next;
    this.actionMenuOpen = false;
    if (action === 'Call') this.statusText = '';
  }

  private add_call_action(profileId: string): void {
    if (this.steps.length >= 30) return;
    const next = this.steps.map((s: WorkflowStepItem): WorkflowStepItem => s.clone());
    next.push(new WorkflowStepItem('Call', profileId));
    this.steps = next;
    this.actionMenuOpen = false;
  }

  private move_step(idx: number, delta: number): void {
    const to: number = idx + delta;
    if (to < 0 || to >= this.steps.length) return;
    const copy = this.steps.map((s: WorkflowStepItem): WorkflowStepItem => s.clone());
    const tmp = copy[idx]; copy[idx] = copy[to]; copy[to] = tmp;
    this.steps = copy;
  }

  private delete_step(idx: number): void {
    const copy = this.steps.map((s: WorkflowStepItem): WorkflowStepItem => s.clone());
    copy.splice(idx, 1);
    this.steps = copy;
  }

  private update_step_value(idx: number, val: string): void {
    const copy = this.steps.map((s: WorkflowStepItem): WorkflowStepItem => s.clone());
    copy[idx].value = val;
    this.steps = copy;
  }

  private edit_swipe_step(idx: number): void {
    const initial = this.steps[idx].value !== '' ? this.steps[idx].value : '50, 80, 50, 20, 300';
    open_workflow_swipe(this.ctx as common.Context, initial, (res: string | null): void => {
      if (res !== null) this.update_step_value(idx, res);
    });
  }

  private is_swipe_dir(val: string, x1: string, y1: string, x2: string, y2: string): boolean {
    const p: string[] = val.split(',').map((s: string): string => s.trim());
    return p.length === 5 && p[0] === x1 && p[1] === y1 && p[2] === x2 && p[3] === y2;
  }

  private swipe_label(val: string): string {
    if (this.is_swipe_dir(val, '50', '80', '50', '20')) return '↑ ' + t_key('MappingSwipeDirection');
    if (this.is_swipe_dir(val, '50', '20', '50', '80')) return '↓ ' + t_key('MappingSwipeDirection');
    if (this.is_swipe_dir(val, '80', '50', '20', '50')) return '← ' + t_key('MappingSwipeDirection');
    if (this.is_swipe_dir(val, '20', '50', '80', '50')) return '→ ' + t_key('MappingSwipeDirection');
    return t_key('MappingSwipeDirection') + ' · ' + val;
  }

  private report_unsupported_engine(actionNameKey: string): void {
    this.statusError = true;
    this.statusText = t_key(actionNameKey) + ': ' +
      t('OCR 文字识别与自动化步骤执行引擎依赖 Windows OCR 与桌面控制会话，HarmonyOS 版尚未接入该后端，本次未执行任何步骤。');
  }

  private redraw_range(): void {
    const c = this.ctx2d;
    if (!c) return;
    c.clearRect(0, 0, this.canvasW, this.canvasH);
    c.fillStyle = '#16181d';
    c.fillRect(0, 0, this.canvasW, this.canvasH);
    c.fillStyle = '#33007acc';
    c.strokeStyle = '#4cc2ff';
    c.lineWidth = 2;
    const x = this.rangeX / 100 * this.canvasW;
    const y = this.rangeY / 100 * this.canvasH;
    const w = this.rangeW / 100 * this.canvasW;
    const h = this.rangeH / 100 * this.canvasH;
    c.fillRect(x, y, w, h);
    c.strokeRect(x, y, w, h);
  }

  @Builder
  library_page() {
    Column() {
      // DraftBar（上游未保存草稿恢复条；简化保留入口）
      SettingsSection({ padH: 16, padV: 12, content: (): void => { this.library_card_inner(); } })
    }
    .width('100%')
    .layoutWeight(1)
    .margin({ top: 10 })
  }

  @Builder
  library_card_inner() {
    Column() {
      Row() {
        Text(t_key('FlowLibrary')).fontSize(16).fontWeight(FontWeight.Medium).fontColor(TEXT)
        Text(' (' + String(this.library.length) + ')').fontSize(12).fontColor(MUTED_TEXT).margin({ left: 8 })
        Blank()
        Row() {
          TextInput({ text: this.searchText, placeholder: t_key('FlowSearch') })
            .width(210).height(36).margin({ right: 6 })
            .onChange((v: string): void => { this.searchText = v; })
          if (this.searchText !== '') {
            SecondaryButton({
              label: '✕',
              on_action: (): void => { this.searchText = ''; }
            })
          }
          Blank().width(6)
          SecondaryButton({
            label: '↻',
            on_action: (): void => { this.load_library(); }
          })
        }
      }
      .width('100%')
      .margin({ bottom: 10 })

      if (this.filtered_library().length === 0) {
        Column() {
          Text(t_key('FlowLibraryEmpty')).fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 8 })
          Text(t_key('FlowLibraryEmptyHelp')).fontSize(12).fontColor(MUTED_TEXT).textAlign(TextAlign.Center).width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column() {
            ForEach(this.filtered_library(), (p: SavedWorkflowProfile) => {
              Column() {
                Row() {
                  Column() {
                    Text(p.name).fontSize(14).fontWeight(FontWeight.Medium).fontColor(TEXT).maxLines(1).width('100%')
                    Text(this.profile_summary(p)).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 3 }).maxLines(1).width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  .margin({ right: 8 })

                  if (p.hotkey !== '') {
                    Text(p.hotkey)
                      .fontSize(11).fontColor(MUTED_TEXT).padding({ left: 8, right: 8, top: 4, bottom: 4 })
                      .borderRadius(6).border({ width: 1, color: BORDER_SOFT }).margin({ right: 10 })
                  }
                  SecondaryButton({
                    label: t_key('MappingEdit'),
                    on_action: (): void => { this.open_profile_for_edit(p); }
                  })
                  Blank().width(6)
                  PrimaryButton({
                    label: t_key('FlowRunOnce'),
                    on_action: (): void => { this.report_unsupported_engine('FlowRunOnce'); }
                  })
                  Blank().width(4)
                  SecondaryButton({
                    label: '···',
                    on_action: (): void => {
                      this.openMenuProfileId = this.openMenuProfileId === p.id ? '' : p.id;
                      this.renameText = p.name;
                      this.renamingProfileId = '';
                    }
                  })
                }
                .width('100%')
                .alignItems(VerticalAlign.Center)

                if (this.openMenuProfileId === p.id) {
                  Row() {
                    SecondaryButton({
                      label: t_key('MappingEdit') + ' / ' + t_key('IpaProfileName'),
                      on_action: (): void => { this.renamingProfileId = p.id; this.renameText = p.name; }
                    })
                    Blank().width(6)
                    SecondaryButton({
                      label: t_key('FlowExport'),
                      on_action: (): void => { this.export_plan(p.planJson, p.name); }
                    })
                    Blank().width(6)
                    SecondaryButton({
                      label: t_key('MappingDelete'),
                      on_action: (): void => { this.delete_profile(p.id); }
                    })
                  }
                  .margin({ top: 8 })
                  .width('100%')
                }
                if (this.renamingProfileId === p.id) {
                  Row() {
                    TextInput({ text: this.renameText }).layoutWeight(1).height(36)
                      .onChange((v: string): void => { this.renameText = v; })
                    Blank().width(6)
                    PrimaryButton({
                      label: t_key('IpaSaveProfile'),
                      on_action: (): void => { this.apply_rename(p.id); }
                    })
                  }
                  .margin({ top: 6 })
                  .width('100%')
                }
              }
              .width('100%')
              .padding({ top: 11, bottom: 11 })
              .border({ width: { top: 1 }, color: BORDER_SOFT })
            }, (p: SavedWorkflowProfile) => p.id)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  private profile_summary(p: SavedWorkflowProfile): string {
    try {
      const st: WorkflowStepItem[] = parse_plan_json(p.planJson);
      return String(st.length) + ' ' + t_key('FlowSteps');
    } catch (e) {
      return t_key('FlowSteps');
    }
  }

  @Builder
  editor_page() {
    Column() {
      // 工具条：返回库、目标标签、热键、ProfileLabel
      Row() {
        SecondaryButton({
          label: '← ' + t_key('FlowLibrary'),
          on_action: (): void => { this.try_leave_to_library(); }
        })
        Text(this.profileName !== '' ? this.profileName : t_key('FlowNew'))
          .fontSize(13).fontColor(TEXT).margin({ left: 10 }).layoutWeight(1).maxLines(1)
        Text(t_key('FlowHotkey')).fontSize(12).fontColor(MUTED_TEXT).margin({ left: 8, right: 6 })
        TextInput({ text: this.hotkeyText, placeholder: t_key('FlowHotkeyExample') })
          .width(135).height(34).maxLength(50)
          .onChange((v: string): void => { this.hotkeyText = v; })
      }
      .width('100%')
      .margin({ top: 6, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      Row() {
        // 左列：预览与框选
        Column() { this.preview_card_inner() }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Blank().width(12)
        // 右列：步骤与选项
        Column() { this.steps_column() }.layoutWeight(1.15).alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Top)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  preview_card_inner() {
    SettingsSection({ padH: 12, padV: 12, content: (): void => { this.preview_body(); } })
  }

  @Builder
  preview_body() {
    Column() {
      Row() {
        Column() {
          Text(t_key('FlowPreview')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
          Text(this.deviceLabel).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 2 }).width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        SecondaryButton({
          label: t_key('RefreshFrame'),
          on_action: (): void => {
            this.statusError = true;
            this.statusText = t('预览帧与 OCR 截图源尚未接入 HarmonyOS 自动化预览通道。');
          }
        })
      }
      .width('100%')
      .margin({ bottom: 10 })

      Stack() {
        Canvas(this.ctx2d)
          .width('100%').height(240)
          .onReady(() => { this.redraw_range(); })
        if (this.pickingStep < 0 && !this.drawingRange) {
          Text(t_key('FlowNoDevice'))
            .fontSize(12).fontColor(MUTED_TEXT)
            .padding(10).backgroundColor('#6616181d').borderRadius(8)
        }
        if (this.pickingStep >= 0) {
          Text(t_key('FlowPickGesture'))
            .fontSize(12).fontColor(ON_ACCENT).padding(8).backgroundColor(ACCENT).borderRadius(8)
        }
      }
      .width('100%')
      .height(240)
      .borderRadius(8)
      .clip(true)
      .gesture(
        TapGesture({ count: 2 }).onAction(() => {
          this.rangeX = 0; this.rangeY = 0; this.rangeW = 100; this.rangeH = 100;
          this.rangeLabel = t_key('FlowFull');
          this.redraw_range();
        })
      )
      .onTouch((e: TouchEvent) => {
        if (e.touches.length === 0) return;
        const tx: number = e.touches[0].x;
        const ty: number = e.touches[0].y;
        if (this.pickingStep >= 0) {
          if (e.type === TouchType.Up) {
            const px: number = Number((Math.max(0, Math.min(100, tx / this.canvasW * 100))).toFixed(1));
            const py: number = Number((Math.max(0, Math.min(100, ty / this.canvasH * 100))).toFixed(1));
            const idx = this.pickingStep;
            this.pickingStep = -1;
            this.update_step_value(idx, px + ', ' + py);
            this.statusText = '';
          }
          return;
        }
        if (e.type === TouchType.Down) {
          this.drawingRange = true;
          this.startRX = tx; this.startRY = ty;
        } else if (e.type === TouchType.Move && this.drawingRange) {
          const x0 = Math.min(this.startRX, tx); const y0 = Math.min(this.startRY, ty);
          this.rangeX = x0 / this.canvasW * 100;
          this.rangeY = y0 / this.canvasH * 100;
          this.rangeW = Math.abs(tx - this.startRX) / this.canvasW * 100;
          this.rangeH = Math.abs(ty - this.startRY) / this.canvasH * 100;
          this.redraw_range();
        } else if (e.type === TouchType.Up && this.drawingRange) {
          this.drawingRange = false;
          if (this.rangeW < 1 || this.rangeH < 1) {
            this.rangeX = 0; this.rangeY = 0; this.rangeW = 100; this.rangeH = 100;
            this.rangeLabel = t_key('FlowFull');
          } else {
            this.rangeLabel = this.rangeX.toFixed(1) + '%, ' + this.rangeY.toFixed(1) + '% (' +
              this.rangeW.toFixed(1) + '% × ' + this.rangeH.toFixed(1) + '%)';
          }
          this.redraw_range();
        }
      })

      Row() {
        Column() {
          Text(this.rangeLabel).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).width('100%')
          Text(t_key('FlowRangeHint')).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 2 }).width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        SecondaryButton({
          label: t_key('FlowClear'),
          on_action: (): void => {
            this.rangeX = 0; this.rangeY = 0; this.rangeW = 100; this.rangeH = 100;
            this.rangeLabel = t_key('FlowFull');
            this.redraw_range();
          }
        })
      }
      .width('100%')
      .margin({ top: 10 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  steps_column() {
    Column() {
      SettingsSection({ padH: 12, padV: 10, content: (): void => { this.steps_card_body(); } })

      Column() { SettingsSection({ padH: 12, padV: 6, content: (): void => { this.options_rows(); } }) }
        .margin({ top: 8 })
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .layoutWeight(1)
  }

  @Builder
  steps_card_body() {
    Column() {
      Row() {
        Text(t_key('FlowSteps')).fontSize(14).fontWeight(FontWeight.Medium).fontColor(TEXT)
        Text(' ' + String(this.steps.length) + ' / 30').fontSize(11).fontColor(MUTED_TEXT).margin({ left: 6 })
        Blank()
        SecondaryButton({
          label: '● ' + t_key('FlowRecord'),
          on_action: (): void => { this.report_unsupported_engine('FlowRecord'); }
        })
        Blank().width(6)
        PrimaryButton({
          label: t_key('FlowAddAction'),
          on_action: (): void => { this.actionMenuOpen = !this.actionMenuOpen; }
        })
      }
      .width('100%')
      .margin({ bottom: 6 })

      Text(t_key('FlowStepHint')).fontSize(11).fontColor(MUTED_TEXT).margin({ bottom: 4 }).width('100%')

      if (this.actionMenuOpen) {
        Column() {
          this.action_chip_row([ 'TextTap', 'Text' ])
          this.group_menu_block('FlowGroupNavigation',
            ['SwipeBack', 'Home', 'AppSwitcher', 'ControlCenter', 'NotificationCenter', 'Dock', 'Launch', 'CloseApp'])
          this.group_menu_block('FlowGroupSystem',
            ['VolumeUp', 'VolumeDown', 'Mute', 'Siri', 'LockScreen', 'Wake', 'Restart', 'Shutdown'])
          this.group_menu_block('FlowGroupInput',
            ['Tap', 'DoubleTap', 'LongPress', 'Swipe', 'PinchIn', 'PinchOut', 'Paste', 'Key'])
          this.action_chip_row(['Wait'])
          if (this.library.filter((p: SavedWorkflowProfile): boolean => p.id !== this.profileId).length > 0) {
            Text(t_key('FlowActionCall')).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6, bottom: 4 }).width('100%')
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.library.filter((p: SavedWorkflowProfile): boolean => p.id !== this.profileId),
                (p: SavedWorkflowProfile) => {
                  Button(p.name)
                    .fontSize(11).height(30).margin({ right: 4, bottom: 4 })
                    .onClick(() => { this.add_call_action(p.id); })
                }, (p: SavedWorkflowProfile) => p.id)
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(8)
        .margin({ bottom: 6 })
        .borderRadius(8)
        .backgroundColor(CONTROL_FILL)
        .border({ width: 1, color: BORDER_SOFT })
        .constraintSize({ maxHeight: 210 })
      }

      if (this.steps.length === 0) {
        Text(t_key('FlowEmptyEditor')).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6, bottom: 6 }).width('100%')
      }

      Scroll() {
        Column() {
          ForEach(this.steps, (st: WorkflowStepItem) => {
            Row() {
              Text(String(this.steps.indexOf(st) + 1))
                .fontSize(12).fontWeight(FontWeight.Medium).fontColor(ACCENT).width(24)
              Column() {
                Text(t_key(label_key_of(st.action))).fontSize(11).fontColor(MUTED_TEXT).width('100%')
                if (st.action === 'Swipe') {
                  SecondaryButton({
                    label: this.swipe_label(st.value),
                    on_action: (): void => { this.edit_swipe_step(this.steps.indexOf(st)); }
                  })
                } else if (has_text_input(st.action)) {
                  TextInput({ text: st.value }).width('100%').height(32).fontSize(12)
                    .maxLength(st.action === 'Text' || st.action === 'TextTap' ? 100 : 512)
                    .onChange((v: string): void => { this.update_step_value(this.steps.indexOf(st), v); })
                } else if (is_touch_like(st.action)) {
                  TextInput({ text: st.value, placeholder: 'X%, Y%' }).width('100%').height(32).fontSize(12)
                    .onChange((v: string): void => { this.update_step_value(this.steps.indexOf(st), v); })
                } else {
                  Text('').height(6)
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Column() {
                Row() {
                  if (is_touch_like(st.action)) {
                    Text('◎').fontSize(14).fontColor(ACCENT).width(22).height(24).textAlign(TextAlign.Center)
                      .onClick(() => {
                        this.pickingStep = this.pickingStep === this.steps.indexOf(st) ? -1 : this.steps.indexOf(st);
                      })
                  }
                  Text('↑').fontSize(13).fontColor(this.steps.indexOf(st) > 0 ? TEXT : MUTED_TEXT).width(20).height(24)
                    .textAlign(TextAlign.Center)
                    .onClick(() => { this.move_step(this.steps.indexOf(st), -1); })
                  Text('↓').fontSize(13).fontColor(this.steps.indexOf(st) < this.steps.length - 1 ? TEXT : MUTED_TEXT)
                    .width(20).height(24).textAlign(TextAlign.Center)
                    .onClick(() => { this.move_step(this.steps.indexOf(st), 1); })
                  Text('✕').fontSize(12).fontColor(ERROR).width(20).height(24).textAlign(TextAlign.Center)
                    .onClick(() => { this.delete_step(this.steps.indexOf(st)); })
                }
                .alignItems(VerticalAlign.Center)
              }
              .margin({ left: 4 })
            }
            .width('100%')
            .padding({ top: 2, bottom: 2 })
            .alignItems(VerticalAlign.Center)
          }, (st: WorkflowStepItem) => String(this.steps.indexOf(st)))
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  group_menu_block(groupKey: string, actions: string[]) {
    Column() {
      Text(t_key(groupKey)).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6, bottom: 4 }).width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(actions, (act: string) => {
          Button(t_key(label_key_of(act)))
            .fontSize(11).height(30).margin({ right: 4, bottom: 4 })
            .enabled(this.steps.length < 30)
            .onClick(() => { this.add_action(act); })
        }, (act: string) => act)
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  action_chip_row(actions: string[]) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(actions, (act: string) => {
        Button(t_key(label_key_of(act)))
          .fontSize(11).height(30).margin({ right: 4, bottom: 4 })
          .enabled(this.steps.length < 30)
          .onClick(() => { this.add_action(act); })
      }, (act: string) => act)
    }
    .width('100%')
  }



  @Builder
  options_rows() {
    Column() {
      Row() {
        Text(t_key('FlowRounds')).fontSize(12).fontColor(TEXT)
        TextInput({ text: this.roundsText }).width(56).height(32).maxLength(4).margin({ left: 6, right: 6 })
          .onChange((v: string): void => { this.roundsText = v; })
        Checkbox({ name: 'forever', group: 'ocr' }).select(this.forever)
          .onChange((c: boolean): void => { this.forever = c; })
        Text(t_key('FlowForever')).fontSize(12).fontColor(TEXT).margin({ left: 4 })
        Text(t_key('FlowGap')).fontSize(12).fontColor(TEXT).margin({ left: 10 })
        TextInput({ text: this.gapText }).width(56).height(32).maxLength(6).margin({ left: 6 })
          .onChange((v: string): void => { this.gapText = v; })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      Row() {
        Text(t_key('FlowTimeout')).fontSize(12).fontColor(TEXT)
        Blank()
        TextInput({ text: this.timeoutText }).width(72).height(32).maxLength(3)
          .onChange((v: string): void => { this.timeoutText = v; })
      }
      .width('100%')
      .margin({ top: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  file_toolbar() {
    Row() {
      SecondaryButton({
        label: t_key('FlowImport'),
        on_action: (): void => { this.import_json(); }
      })
      Blank().width(6)
      PrimaryButton({
        label: t_key('FlowNew'),
        on_action: (): void => { this.start_new_workflow(); }
      })
      Blank().width(6)
      SecondaryButton({
        label: t_key('FlowExport'),
        on_action: (): void => {
          try {
            for (const st of this.steps) if (!is_valid_step(st.action, st.value)) { this.statusError = true; this.statusText = t_key('FlowInvalid'); return; }
            const tsec = Math.max(1, Number(this.timeoutText) || 15);
            this.export_plan(steps_to_plan_json(this.steps, tsec, this.rangeX / 100, this.rangeY / 100, this.rangeW / 100, this.rangeH / 100), this.profileName);
          } catch (e) { this.statusError = true; this.statusText = t_key('FlowInvalid'); }
        }
      })
      Blank().width(6)
      SecondaryButton({
        label: t_key('FlowSaveAs'),
        on_action: (): void => { this.save_current(true); }
      })
      Blank().width(6)
      PrimaryButton({
        label: t_key('FlowSave'),
        on_action: (): void => { this.save_current(false); }
      })
    }
    .width('100%')
    .margin({ top: 4 })
  }

  @Builder
  footer_area() {
    Column() {
      if (this.statusText !== '') {
        Text(this.statusText)
          .fontSize(11).fontColor(this.statusError ? ERROR : MUTED_TEXT).width('100%').maxLines(3)
      }
      Row() {
        Blank().layoutWeight(1)
        if (this.page === 'editor') {
          PrimaryButton({
            label: t_key('FlowRun'),
            on_action: (): void => { this.report_unsupported_engine('FlowRun'); }
          })
        }
      }
      .width('100%')
      .margin({ top: this.statusText !== '' ? 6 : 0 })
    }
    .width('100%')
  }

  build() {
    Column() {
      if (this.page === 'editor') {
        SubWindowShell({
          windowName: WINDOW_NAME,
          title: t_key('FlowTitle'),
          subtitle: t_key('FlowHelp'),
          gap: 8,
          hasNotice: true,
          hasFooter: false,
          hasActions: true,
          actionGap: 10,
          content: (): void => { this.editor_page(); },
          notice: (): void => { this.footer_area(); },
          actions: (): void => { this.file_toolbar(); }
        })
      } else {
        SubWindowShell({
          windowName: WINDOW_NAME,
          title: t_key('FlowTitle'),
          subtitle: t_key('FlowHelp'),
          gap: 8,
          hasNotice: true,
          hasFooter: false,
          hasActions: true,
          actionGap: 10,
          content: (): void => { this.library_page(); },
          notice: (): void => { this.footer_area(); },
          actions: (): void => { this.file_toolbar(); }
        })
      }
    }
  }
}
