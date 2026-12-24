// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/IpaSigningProfilesWindow.xaml(.cs) 的 ArkTS 翻译
// 本地方案存储与附件落盘用 HarmonyOS preferences + 应用沙箱文件实现（真实保存，重启不丢）。
// 上游依赖外部进程 IIpaSigningSession 的 Apple ID 登录/2FA 与证书在线校验属 Windows 专属后端，
// 对应按钮如实报告运行时不可用，绝不伪造登录成功或在线验证结果。
import common from '@ohos.app.ability.common';
import { preferences } from '@kit.ArkData';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import {
  SubWindowHost, SubWindowShell, make_subwindow_spec, SettingsSection,
  RoundedTextBox, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t, t_key, t_format } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, CARD, BORDER, BORDER_SOFT, ERROR, ACCENT, CONTROL_FILL, WARNING
} from '../../common/Theme';

export const WINDOW_NAME: string = 'IpaSigningProfilesWindow';
export const PAGE_PATH: string = 'pages/windows/IpaSigningProfilesWindow';

const PREF_NAME: string = 'ipa_signing_profiles_store';
const PREF_KEY: string = 'profiles_json';

export class IpaSigningProfileItem {
  id: string = '';
  deviceId: string = '';
  deviceName: string = '';
  name: string = '';
  mode: string = 'apple_id'; // apple_id | p12 | pem
  isDefault: boolean = false;
  email: string = '';
  anisetteServer: string = '';
  certName: string = '';
  keyName: string = '';
  certPath: string = '';
  keyPath: string = '';
  profileNames: string[] = [];
  profilePaths: string[] = [];
  certificatePassword: string = '';
  bundleId: string = '';
  removeExtensions: boolean = false;

  clone(): IpaSigningProfileItem {
    const c: IpaSigningProfileItem = new IpaSigningProfileItem();
    c.id = this.id; c.deviceId = this.deviceId; c.deviceName = this.deviceName;
    c.name = this.name; c.mode = this.mode; c.isDefault = this.isDefault;
    c.email = this.email; c.anisetteServer = this.anisetteServer;
    c.certName = this.certName; c.keyName = this.keyName;
    c.certPath = this.certPath; c.keyPath = this.keyPath;
    c.profileNames = this.profileNames.slice(); c.profilePaths = this.profilePaths.slice();
    c.certificatePassword = this.certificatePassword;
    c.bundleId = this.bundleId; c.removeExtensions = this.removeExtensions;
    return c;
  }

  equalFields(o: IpaSigningProfileItem | null): boolean {
    if (o === null) return false;
    return this.id === o.id && this.mode === o.mode && this.isDefault === o.isDefault &&
      this.name === o.name && this.email === o.email && this.anisetteServer === o.anisetteServer &&
      this.certName === o.certName && this.keyName === o.keyName &&
      this.profileNames.join('|') === o.profileNames.join('|') &&
      this.certificatePassword === o.certificatePassword &&
      this.bundleId === o.bundleId && this.removeExtensions === o.removeExtensions;
  }

  to_json(): string {
    return JSON.stringify({
      id: this.id, deviceId: this.deviceId, deviceName: this.deviceName,
      name: this.name, mode: this.mode, isDefault: this.isDefault,
      email: this.email, anisetteServer: this.anisetteServer,
      certName: this.certName, keyName: this.keyName,
      certPath: this.certPath, keyPath: this.keyPath,
      profileNames: this.profileNames, profilePaths: this.profilePaths,
      certificatePassword: this.certificatePassword,
      bundleId: this.bundleId, removeExtensions: this.removeExtensions
    });
  }

  static from_json(j: string): IpaSigningProfileItem {
    const obj: Record<string, Object> = JSON.parse(j) as Record<string, Object>;
    const p: IpaSigningProfileItem = new IpaSigningProfileItem();
    const s = (k: string): string => typeof obj[k] === 'string' ? String(obj[k]) : '';
    p.id = s('id'); p.deviceId = s('deviceId'); p.deviceName = s('deviceName');
    p.name = s('name'); p.mode = s('mode') || 'apple_id'; p.isDefault = obj['isDefault'] === true;
    p.email = s('email'); p.anisetteServer = s('anisetteServer');
    p.certName = s('certName'); p.keyName = s('keyName');
    p.certPath = s('certPath'); p.keyPath = s('keyPath');
    const pn = obj['profileNames']; const pp = obj['profilePaths'];
    if (Array.isArray(pn)) { const a = pn as Object[]; for (const x of a) p.profileNames.push(String(x)); }
    if (Array.isArray(pp)) { const a = pp as Object[]; for (const x of a) p.profilePaths.push(String(x)); }
    p.certificatePassword = s('certificatePassword');
    p.bundleId = s('bundleId'); p.removeExtensions = obj['removeExtensions'] === true;
    return p;
  }
}

export class IpaDeviceOption {
  id: string = '';
  name: string = '';
  label: string = '';
  constructor(id: string, name: string) {
    this.id = id; this.name = name;
    this.label = name;
  }
}

export function can_bind_ipa_device(udid: string): boolean {
  const clean: string = udid.replace(/-/g, '');
  if (clean.length !== 24 && clean.length !== 40) return false;
  return /^[0-9a-fA-F]+$/.test(clean);
}

function is_same_device(a: string, b: string): boolean {
  return a.replace(/-/g, '').toLowerCase() === b.replace(/-/g, '').toLowerCase();
}

function uuid_v4(): string {
  const hex = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < 36; i++) {
    if (i === 8 || i === 13 || i === 18 || i === 23) out += '-';
    else if (i === 14) out += '4';
    else out += hex.charAt(Math.floor(Math.random() * 16));
  }
  return out;
}

function base_name(p: string): string {
  const uriPath = p.split('?')[0];
  const cut = Math.max(uriPath.lastIndexOf('/'), uriPath.lastIndexOf('\\'));
  return cut >= 0 ? decodeURIComponent(uriPath.substring(cut + 1)) : uriPath;
}

async function store_load(ctx: common.Context): Promise<IpaSigningProfileItem[]> {
  const out: IpaSigningProfileItem[] = [];
  try {
    const pref = await preferences.getPreferences(ctx, PREF_NAME);
    const raw: string = await pref.get(PREF_KEY, '') as string;
    if (raw !== '') {
      const arr: Object = JSON.parse(raw);
      if (Array.isArray(arr)) {
        const list = arr as Object[];
        for (const item of list) out.push(IpaSigningProfileItem.from_json(JSON.stringify(item)));
      }
    }
  } catch (e) {
    // 读取失败由调用方提示 IpaProfilesReadError
  }
  return out;
}

async function store_save(ctx: common.Context, list: IpaSigningProfileItem[]): Promise<boolean> {
  try {
    const pref = await preferences.getPreferences(ctx, PREF_NAME);
    const jsonArr = '[' + list.map((p: IpaSigningProfileItem): string => p.to_json()).join(',') + ']';
    await pref.put(PREF_KEY, jsonArr);
    await pref.flush();
    return true;
  } catch (e) {
    return false;
  }
}

class IpaProfilesRequest {
  initialDevice: string = '';
}
let pending_udid: string = '';

export function open_ipa_signing_profiles(ctx: common.Context, udid: string = ''): void {
  pending_udid = udid;
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('IpaProfilesTitle'), 778, 740, true, 660, 560));
}

@Entry
@Component
export default struct IpaSigningProfilesWindowPage {
  @State devices: IpaDeviceOption[] = [];
  @State deviceIdx: number = -1;
  @State profilesForDevice: IpaSigningProfileItem[] = [];
  @State profileIdx: number = -1; // -1 表示无选中或新建草稿
  @State isCreate: boolean = false;
  @State showEditor: boolean = false;
  @State statusText: string = '';
  @State statusError: boolean = false;
  @State accountStatus: string = '';
  @State modeIndex: number = 0; // 0 apple_id, 1 p12, 2 pem
  @State profileName: string = '';
  @State appleIdText: string = '';
  @State applePassword: string = '';
  @State anisetteText: string = '';
  @State certPassword: string = '';
  @State bundleIdText: string = '';
  @State defaultChecked: boolean = false;
  @State removeExtChecked: boolean = false;
  @State certName: string = '';
  @State keyName: string = '';
  @State profileNamesText: string = '';
  @State showCodePanel: boolean = false;
  @State codeText: string = '';
  @State confirmDelete: boolean = false;
  @State confirmDiscard: boolean = false;
  @State draftTargetIdx: number = -1;

  private saved: IpaSigningProfileItem[] = [];
  private ctx: common.Context | null = null;
  private certLocalPath: string = '';
  private keyLocalPath: string = '';
  private profileLocalPaths: string[] = [];
  private baseline: IpaSigningProfileItem | null = null;
  private editingId: string = '';
  private profileBeforeDraft: number = -1;
  private initialized: boolean = false;

  aboutToAppear(): void {
    const ctx = getContext(this) as common.Context;
    this.ctx = ctx;
    this.load_all(ctx, pending_udid);
    pending_udid = '';
    this.initialized = true;
  }

  private async load_all(ctx: common.Context, initialUdid: string): Promise<void> {
    this.saved = await store_load(ctx);
    // 设备候选 = AppStorage 已连接 UDID/名称 + 已保存方案中的设备（过滤为 24/40 位合法 UDID）
    const found: IpaDeviceOption[] = [];
    const addDev = (id: string, name: string): void => {
      if (!can_bind_ipa_device(id)) return;
      for (const d of found) { if (is_same_device(d.id, id)) return; }
      found.push(new IpaDeviceOption(id, name || id));
    };
    const connectedIds: string[] = AppStorage.get<string[]>('connectedDeviceUdids') ?? [];
    const connectedNames: string[] = AppStorage.get<string[]>('connectedDeviceNames') ?? [];
    for (let i = 0; i < connectedIds.length; i++) {
      addDev(connectedIds[i], i < connectedNames.length ? connectedNames[i] : connectedIds[i]);
    }
    for (const p of this.saved) addDev(p.deviceId, p.deviceName);
    this.devices = found;
    let pick = -1;
    for (let i = 0; i < found.length; i++) {
      if (initialUdid !== '' && is_same_device(found[i].id, initialUdid)) pick = i;
    }
    if (pick < 0 && found.length > 0) pick = 0;
    this.deviceIdx = pick;
    this.show_device_profiles();
  }

  private current_device(): IpaDeviceOption | null {
    return this.deviceIdx >= 0 && this.deviceIdx < this.devices.length ? this.devices[this.deviceIdx] : null;
  }

  private async refresh_profiles_after(ctx: common.Context, selectId: string = ''): Promise<void> {
    this.saved = await store_load(ctx);
    this.show_device_profiles(selectId);
    AppStorage.setOrCreate('ipaSigningProfileNames', this.saved.map((p: IpaSigningProfileItem): string => p.name));
  }

  private show_device_profiles(selectId: string = ''): void {
    const dev = this.current_device();
    if (dev === null) {
      this.profilesForDevice = [];
      this.profileIdx = -1;
      this.showEditor = false;
      this.statusText = t_key('IpaNoSigningDevice');
      this.statusError = false;
      return;
    }
    const list: IpaSigningProfileItem[] = [];
    for (const p of this.saved) if (is_same_device(p.deviceId, dev.id)) list.push(p);
    list.sort((a: IpaSigningProfileItem, b: IpaSigningProfileItem): number => {
      if (a.isDefault !== b.isDefault) return a.isDefault ? -1 : 1;
      return a.name.localeCompare(b.name);
    });
    this.profilesForDevice = list;
    if (this.profilesForDevice.length === 0) {
      this.showEditor = false;
      this.isCreate = false;
      this.profileIdx = -1;
      this.statusText = '';
      this.baseline = null;
      return;
    }
    let idx = 0;
    if (selectId !== '') {
      for (let i = 0; i < list.length; i++) if (list[i].id === selectId) idx = i;
    }
    this.profileIdx = idx;
    this.populate_editor(list[idx], false);
  }

  private populate_editor(p: IpaSigningProfileItem | null, create: boolean): void {
    const dev = this.current_device();
    this.isCreate = create;
    this.editingId = create || p === null ? '' : p.id;
    this.showEditor = true;
    this.profileName = p !== null ? p.name : '';
    this.modeIndex = p === null ? 0 : (p.mode === 'p12' ? 1 : (p.mode === 'pem' ? 2 : 0));
    this.appleIdText = p !== null ? p.email : '';
    this.anisetteText = p !== null ? p.anisetteServer : '';
    this.certPassword = p !== null ? p.certificatePassword : '';
    this.applePassword = '';
    this.bundleIdText = p !== null ? p.bundleId : '';
    this.removeExtChecked = p !== null ? p.removeExtensions : false;
    this.defaultChecked = p !== null ? p.isDefault : this.profilesForDevice.length === 0;
    this.certName = p !== null ? p.certName : '';
    this.keyName = p !== null ? p.keyName : '';
    this.profileNamesText = p !== null ? p.profileNames.join('\n') : '';
    this.certLocalPath = p !== null ? p.certPath : '';
    this.keyLocalPath = p !== null ? p.keyPath : '';
    this.profileLocalPaths = p !== null ? p.profilePaths.slice() : [];
    this.accountStatus = (p !== null && p.mode === 'apple_id') ? t_key('IpaProfileUsesSession') : '';
    this.showCodePanel = false;
    this.codeText = '';
    this.confirmDelete = false;
    this.confirmDiscard = false;
    this.statusText = '';
    this.statusError = false;
    this.baseline = p !== null ? p.clone() : (dev !== null ? this.read_draft() : null);
    if (dev !== null) {
      const b: IpaSigningProfileItem = this.read_draft();
      b.id = p !== null ? p.id : '';
      this.baseline = b;
    }
  }

  private current_mode(): string {
    return this.modeIndex === 1 ? 'p12' : (this.modeIndex === 2 ? 'pem' : 'apple_id');
  }

  private read_draft(): IpaSigningProfileItem {
    const d: IpaSigningProfileItem = new IpaSigningProfileItem();
    const dev = this.current_device();
    d.id = this.editingId;
    d.deviceId = dev !== null ? dev.id : '';
    d.deviceName = dev !== null ? dev.name : '';
    d.name = this.profileName.trim();
    d.mode = this.current_mode();
    d.isDefault = this.defaultChecked;
    d.email = this.appleIdText.trim();
    d.anisetteServer = this.anisetteText.trim();
    d.certName = this.certName; d.keyName = this.keyName;
    d.certPath = this.certLocalPath; d.keyPath = this.keyLocalPath;
    d.profilePaths = this.profileLocalPaths.slice();
    d.profileNames = this.profileNamesText.split('\n').filter((x: string): boolean => x.trim().length > 0).map((x: string): string => x.trim());
    d.certificatePassword = this.certPassword;
    d.bundleId = this.bundleIdText.trim();
    d.removeExtensions = this.removeExtChecked;
    return d;
  }

  private can_discard(): boolean {
    if (this.baseline === null || !this.showEditor) return true;
    const d: IpaSigningProfileItem = this.read_draft();
    return (d.equalFields(this.baseline) && this.applePassword.length === 0);
  }

  private switch_device(idx: number): void {
    if (!this.can_discard()) {
      this.confirmDiscard = true;
      this.draftTargetIdx = idx;
      return;
    }
    this.deviceIdx = idx;
    this.show_device_profiles();
  }

  private switch_profile(idx: number): void {
    if (!this.can_discard()) {
      this.confirmDiscard = true;
      this.draftTargetIdx = -100 - idx;
      return;
    }
    this.profileIdx = idx;
    this.populate_editor(this.profilesForDevice[idx], false);
  }

  private new_profile(): void {
    if (!this.can_discard()) {
      this.confirmDiscard = true;
      this.draftTargetIdx = -999;
      return;
    }
    this.profileBeforeDraft = this.profileIdx;
    this.profileIdx = -1;
    this.populate_editor(null, true);
  }

  private cancel_draft(): void {
    if (!this.can_discard()) {
      this.confirmDiscard = true;
      this.draftTargetIdx = -1000;
      return;
    }
    this.show_device_profiles(this.profileBeforeDraft >= 0 && this.profileBeforeDraft < this.profilesForDevice.length
      ? this.profilesForDevice[this.profileBeforeDraft].id : '');
  }

  private try_discard(): void {
    this.confirmDiscard = false;
    const target: number = this.draftTargetIdx;
    this.draftTargetIdx = -1;
    if (target >= 0) { this.deviceIdx = target; this.show_device_profiles(); }
    else if (target <= -100 && target > -1000) {
      const pidx = (-100 - target);
      this.profileIdx = pidx;
      this.populate_editor(this.profilesForDevice[pidx], false);
    } else if (target === -999) {
      this.profileIdx = -1;
      this.populate_editor(null, true);
    } else {
      this.show_device_profiles();
    }
  }

  private mode_options(): SelectOption[] {
    return [
      { value: t_key('IpaModeAppleId') },
      { value: t_key('IpaModeP12') },
      { value: t_key('IpaModePem') }
    ];
  }

  private device_options(): SelectOption[] {
    return this.devices.map((d: IpaDeviceOption): SelectOption => ({ value: d.label }));
  }

  private profile_options(): SelectOption[] {
    return this.profilesForDevice.map((p: IpaSigningProfileItem): SelectOption => ({
      value: p.isDefault ? t_format('IpaDefaultProfileName', p.name) : p.name
    }));
  }

  private async import_attachments(kind: string): Promise<void> {
    const ctx = this.ctx;
    if (ctx === null) return;
    try {
      const docPicker = new picker.DocumentViewPicker(ctx);
      const opt = new picker.DocumentSelectOptions();
      opt.maxSelectNumber = kind === 'profile' ? 64 : 1;
      if (kind === 'cert') opt.fileSuffixFilters = ['.p12', '.pfx', '.pem', '.cer', '.crt', '.der'];
      else if (kind === 'key') opt.fileSuffixFilters = ['.pem', '.key', '.der'];
      else opt.fileSuffixFilters = ['.mobileprovision', '.provisionprofile'];
      const uris: string[] = await docPicker.select(opt);
      if (uris.length === 0) return;
      if (uris.length > 64) {
        this.statusError = true;
        this.statusText = t_key('IpaProfileFileReadError');
        return;
      }
      const dir: string = ctx.filesDir + '/ipa_profile_attachments';
      if (!fs.accessSync(dir)) fs.mkdirSync(dir, true);
      let total: number = 0;
      const copiedNames: string[] = [];
      const copiedPaths: string[] = [];
      for (const u of uris) {
        const src = fs.openSync(u, fs.OpenMode.READ_ONLY);
        const stat = fs.statSync(src.fd);
        total += stat.size;
        if (total > 32 * 1024 * 1024) {
          fs.closeSync(src);
          this.statusError = true;
          this.statusText = t_key('IpaProfileFileReadError');
          return;
        }
        const fn: string = base_name(u);
        const dstPath: string = dir + '/' + Date.now().toString(36) + '_' + fn;
        const dst = fs.openSync(dstPath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
        const buf = new ArrayBuffer(stat.size);
        fs.readSync(src.fd, buf);
        fs.writeSync(dst.fd, buf);
        fs.closeSync(src);
        fs.closeSync(dst);
        copiedNames.push(fn);
        copiedPaths.push(dstPath);
      }
      if (kind === 'cert') {
        this.certName = copiedNames[0];
        this.certLocalPath = copiedPaths[0];
      } else if (kind === 'key') {
        this.keyName = copiedNames[0];
        this.keyLocalPath = copiedPaths[0];
      } else {
        this.profileNamesText = copiedNames.join('\n');
        this.profileLocalPaths = copiedPaths;
      }
      this.statusText = '';
      this.statusError = false;
    } catch (e) {
      // 用户取消选择不报错；其他读取失败如实提示
      const msg: string = String(e);
      if (msg.indexOf('13900042') < 0 && msg.toLowerCase().indexOf('cancel') < 0) {
        this.statusError = true;
        this.statusText = t_key('IpaProfileFileReadError');
      }
    }
  }

  private do_login_or_verify(verify: boolean): void {
    // 上游通过 IIpaSigningSession 外部进程登录 Apple ID（含 2FA）。鸿蒙无该签名运行时。
    this.statusError = true;
    this.showCodePanel = false;
    this.statusText = t_key('IpaRuntimeUnavailable') + '\n' + t('HarmonyOS 版未包含 Apple ID 签名登录与双重认证组件，未向服务器发送账号信息。');
    this.accountStatus = '';
  }

  private async do_save(): Promise<void> {
    const ctx = this.ctx;
    if (ctx === null) return;
    if (this.current_mode() === 'apple_id' && this.applePassword.length > 0) {
      this.statusError = true;
      this.statusText = t_key('IpaCompleteLogin');
      return;
    }
    const draft: IpaSigningProfileItem = this.read_draft();
    if (draft.mode !== 'apple_id') {
      if (this.certName === '' || (draft.mode === 'pem' && this.keyName === '')) {
        this.statusError = true;
        this.statusText = t_key('IpaBadCertificate');
        return;
      }
      if (draft.profilePaths.length === 0) {
        this.statusError = true;
        this.statusText = t_key('IpaProfileRequired');
        return;
      }
    }
    if (draft.mode !== 'apple_id' && draft.bundleId !== '') {
      if (!/^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$/.test(draft.bundleId)) {
        this.statusError = true;
        this.statusText = t_key('IpaInvalidBundleId');
        return;
      }
    }
    if (draft.id === '') draft.id = uuid_v4();
    if (draft.name === '') {
      draft.name = draft.mode === 'apple_id' ? t_key('IpaModeAppleId') : (draft.mode === 'p12' ? t_key('IpaModeP12') : t_key('IpaModePem'));
    }
    if (draft.mode === 'apple_id') {
      // 上游此模式不存证书/密码附件
      draft.certName = ''; draft.certPath = ''; draft.keyName = ''; draft.keyPath = '';
      draft.certificatePassword = ''; draft.profileNames = []; draft.profilePaths = [];
    } else {
      draft.email = ''; draft.anisetteServer = '';
      if (draft.mode === 'p12') { draft.keyName = ''; draft.keyPath = ''; }
    }
    const next: IpaSigningProfileItem[] = [];
    for (const p of this.saved) {
      if (is_same_device(p.deviceId, draft.deviceId)) {
        if (draft.isDefault) {
          const pc = p.clone(); pc.isDefault = false; next.push(pc);
        } else if (p.id !== draft.id) {
          next.push(p);
        }
      } else {
        next.push(p);
      }
    }
    const replaced: IpaSigningProfileItem[] = [];
    let foundOld = false;
    for (const p of next) {
      if (p.id === draft.id) { foundOld = true; replaced.push(draft); }
      else replaced.push(p);
    }
    if (!foundOld) replaced.push(draft);
    const ok = await store_save(ctx, replaced);
    if (!ok) {
      this.statusError = true;
      this.statusText = t_key('IpaProfilesWriteError');
      return;
    }
    await this.refresh_profiles_after(ctx, draft.id);
    // 诚实说明：本地方案与附件已持久化，但未经 Windows 签名运行时在线校验。
    this.statusError = false;
    this.statusText = t_key('IpaProfileSaved') + ' · ' + t('已保存至本机；证书/账号在线校验需 Windows 签名组件，本次未执行。');
  }

  private async do_delete(): Promise<void> {
    const ctx = this.ctx;
    if (ctx === null || this.profileIdx < 0 || this.profileIdx >= this.profilesForDevice.length) return;
    const target: IpaSigningProfileItem = this.profilesForDevice[this.profileIdx];
    const rest: IpaSigningProfileItem[] = this.saved.filter((p: IpaSigningProfileItem): boolean => p.id !== target.id);
    const ok = await store_save(ctx, rest);
    if (ok) {
      await this.refresh_profiles_after(ctx, '');
      this.statusError = false;
      this.statusText = t_key('IpaProfileRemoved');
    } else {
      this.statusError = true;
      this.statusText = t_key('IpaProfilesWriteError');
    }
    this.confirmDelete = false;
  }

  private mode_hint(): string {
    return this.current_mode() === 'apple_id' ? t_key('IpaAppleIdHint') : t_key('IpaCertificateHint');
  }

  @Builder
  cert_picker_row(label: string, valueText: string, kind: string, isArea: boolean) {
    Column() {
      Text(label).fontSize(12).fontColor(TEXT).margin({ top: 9, bottom: 4 }).width('100%')
      Row() {
        Column() {
          Text(valueText)
            .fontSize(12)
            .fontColor(valueText === '' ? MUTED_TEXT : TEXT)
            .width('100%')
            .maxLines(isArea ? 4 : 1)
        }
        .layoutWeight(1)
        .padding({ left: 10, right: 8, top: 10, bottom: 10 })
        .borderRadius(8)
        .backgroundColor(CONTROL_FILL)
        .border({ width: 1, color: BORDER_SOFT })

        Blank().width(8)
        SecondaryButton({
          label: t_key('DeviceHubBrowse'),
          on_action: (): void => { this.import_attachments(kind); }
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  editor_card() {
    Column() {
      Text(this.isCreate ? t_key('IpaNewProfileHeading') : t_key('IpaEditProfileHeading'))
        .fontSize(15).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 8 }).width('100%')
      SettingsSection({ padH: 14, padV: 12, content: (): void => { this.editor_columns(); } })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 14 })
  }

  @Builder
  editor_columns() {
    Row() {
      // 左栏：签名详情
      Column() {
        Text(t_key('IpaSigningDetails')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
        Text(t_key('IpaSigningMode')).fontSize(12).fontColor(TEXT).margin({ top: 4, bottom: 4 }).width('100%')
        Select(this.mode_options())
          .selected(this.modeIndex)
          .value(this.mode_options()[this.modeIndex].value)
          .width('100%')
          .onSelect((index: number): void => {
            if (index !== this.modeIndex && this.modeIndex !== 0) {
              this.certName = ''; this.keyName = ''; this.certLocalPath = ''; this.keyLocalPath = ''; this.certPassword = '';
            }
            this.modeIndex = index;
          })
        Text(this.mode_hint()).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6 }).width('100%')

        if (this.modeIndex === 0) {
          // Apple ID 面板
          Column() {
            Text(t_key('IpaAppleId')).fontSize(12).fontColor(TEXT).margin({ top: 9, bottom: 4 }).width('100%')
            TextInput({ text: this.appleIdText }).width('100%').height(36)
              .onChange((v: string): void => { this.appleIdText = v; this.accountStatus = ''; this.showCodePanel = false; })
            Text(t_key('IpaApplePassword')).fontSize(12).fontColor(TEXT).margin({ top: 9, bottom: 4 }).width('100%')
            TextInput({ text: this.applePassword }).type(InputType.Password).width('100%').height(36)
              .onChange((v: string): void => { this.applePassword = v; })
            Text(t_key('IpaAnisetteServer')).fontSize(12).fontColor(TEXT).margin({ top: 9, bottom: 4 }).width('100%')
            TextInput({ text: this.anisetteText }).width('100%').height(36)
              .onChange((v: string): void => { this.anisetteText = v; this.accountStatus = ''; this.showCodePanel = false; })
            Row() {
              SecondaryButton({
                label: t_key('IpaLogin'),
                on_action: (): void => { this.do_login_or_verify(false); }
              })
            }
            .margin({ top: 10 })
            .width('100%')
            if (this.accountStatus !== '') {
              Text(this.accountStatus).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 6 }).width('100%')
            }
            if (this.showCodePanel) {
              Text(t_key('IpaVerificationCode')).fontSize(12).fontColor(TEXT).margin({ top: 8, bottom: 4 }).width('100%')
              Row() {
                TextInput({ text: this.codeText }).maxLength(6).layoutWeight(1).height(36)
                  .onChange((v: string): void => { this.codeText = v; })
                Blank().width(8)
                SecondaryButton({
                  label: t_key('IpaVerify'),
                  on_action: (): void => { this.do_login_or_verify(true); }
                })
              }
              .width('100%')
            }
            Text(t_key('IpaApplePrivacy')).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 10 }).width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        } else {
          // 证书 / PEM 面板
          Column() {
            this.cert_picker_row(this.modeIndex === 1 ? t_key('IpaP12Certificate') : t_key('IpaCertificate'),
              this.certName, 'cert', false)
            if (this.modeIndex === 2) {
              this.cert_picker_row(t_key('IpaPrivateKey'), this.keyName, 'key', false)
            }
            this.cert_picker_row(t_key('IpaProfiles'), this.profileNamesText, 'profile', true)
            Text(t_key('IpaCertificatePassword')).fontSize(12).fontColor(TEXT).margin({ top: 9, bottom: 4 }).width('100%')
            TextInput({ text: this.certPassword }).type(InputType.Password).width('100%').height(36)
              .onChange((v: string): void => { this.certPassword = v; })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
      }
      .layoutWeight(3)
      .alignItems(HorizontalAlign.Start)

      Blank().width(22)
      Column().width(1).height('100%').backgroundColor(BORDER)
      Blank().width(22)

      // 右栏：方案设置
      Column() {
        Text(t_key('IpaPlanSettings')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
        Text(t_key('IpaProfileName')).fontSize(12).fontColor(TEXT).margin({ top: 4, bottom: 4 }).width('100%')
        TextInput({ text: this.profileName }).maxLength(80).width('100%').height(36)
          .onChange((v: string): void => { this.profileName = v; })
        Row() {
          Checkbox({ name: 'defaultProfile', group: 'ipa' })
            .select(this.defaultChecked)
            .onChange((c: boolean): void => { this.defaultChecked = c; })
          Text(t_key('IpaDefaultProfile')).fontSize(12).fontColor(TEXT).margin({ left: 6 })
        }
        .margin({ top: 10 })
        .width('100%')
        Column().width('100%').height(1).backgroundColor(BORDER).margin({ top: 12 })
        Text(t_key('IpaBundleId')).fontSize(12).fontColor(TEXT).margin({ top: 8, bottom: 4 }).width('100%')
        TextInput({ text: this.bundleIdText }).width('100%').height(36)
          .onChange((v: string): void => { this.bundleIdText = v; })
        Text(t_key('IpaBundleIdDefaultHint')).fontSize(11).fontColor(MUTED_TEXT).margin({ top: 5 }).width('100%')
        Row() {
          Checkbox({ name: 'removeExtensions', group: 'ipa' })
            .select(this.removeExtChecked)
            .onChange((c: boolean): void => { this.removeExtChecked = c; })
          Text(t_key('IpaRemoveExtensions')).fontSize(12).fontColor(TEXT).margin({ left: 6 })
        }
        .margin({ top: 10 })
        .width('100%')
      }
      .layoutWeight(2)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        Text(t_key('IpaProfilesIntro')).fontSize(12).fontColor(MUTED_TEXT).margin({ bottom: 12 }).width('100%')

        Row() {
          Column() {
            Text(t_key('IpaProfileDevice')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
            Select(this.device_options())
              .selected(this.deviceIdx >= 0 ? this.deviceIdx : 0)
              .value(this.deviceIdx >= 0 ? this.devices[this.deviceIdx].label : t_key('IpaNoSigningDevice'))
              .width('100%')
              .enabled(this.devices.length > 0 && !this.isCreate)
              .onSelect((index: number): void => { this.switch_device(index); })
          }
          .layoutWeight(this.profilesForDevice.length > 0 ? 2 : 5)
          .alignItems(HorizontalAlign.Start)

          if (this.profilesForDevice.length > 0) {
            Blank().width(14)
            Column() {
              Text(t_key('IpaSavedProfiles')).fontSize(12).fontWeight(FontWeight.Medium).fontColor(TEXT).margin({ bottom: 5 }).width('100%')
              Select(this.profile_options())
                .selected(this.profileIdx >= 0 ? this.profileIdx : 0)
                .value(this.profileIdx >= 0 ? this.profile_options()[this.profileIdx].value : t_key('IpaSelectSavedProfile'))
                .width('100%')
                .onSelect((index: number): void => { this.switch_profile(index); })
            }
            .layoutWeight(3)
            .alignItems(HorizontalAlign.Start)
          }

          if (!this.isCreate && this.current_device() !== null) {
            Blank().width(12)
            Column() {
              SecondaryButton({
                label: t_key('IpaNewProfile'),
                on_action: (): void => { this.new_profile(); }
              })
            }
            .height(38)
            .justifyContent(FlexAlign.End)
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Bottom)

        if (!this.showEditor) {
          Column() {
            Text(t_key('IpaProfilesEmptyState')).fontSize(12).fontColor(MUTED_TEXT).width('100%')
          }
          .padding({ left: 14, right: 14, top: 12, bottom: 12 })
          .borderRadius(8)
          .backgroundColor(CARD)
          .border({ width: 1, color: BORDER })
          .margin({ top: 16 })
          .width('100%')
        } else {
          this.editor_card()
        }

        if (this.confirmDiscard) {
          Column() {
            Text(t_key('IpaDiscardProfileChanges')).fontSize(12).fontColor(WARNING).width('100%')
            Row() {
              SecondaryButton({
                label: t_key('Cancel'),
                on_action: (): void => { this.confirmDiscard = false; this.draftTargetIdx = -1; }
              })
              Blank().width(8)
              PrimaryButton({
                label: t_key('Continue'),
                on_action: (): void => { this.try_discard(); }
              })
            }
            .margin({ top: 8 })
          }
          .width('100%')
          .padding(10)
          .margin({ top: 10 })
          .borderRadius(8)
          .backgroundColor(CARD)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding({ right: 4, bottom: 6 })
    }
    .layoutWeight(1)
    .scrollBar(BarState.Auto)
    .margin({ top: 10 })
  }

  @Builder
  notice_footer() {
    Column() {
      if (this.confirmDelete) {
        Row() {
          Text(t_format('IpaRemoveProfilePrompt', this.profileIdx >= 0 ? this.profilesForDevice[this.profileIdx].name : ''))
            .fontSize(12).fontColor(TEXT).layoutWeight(1)
          SecondaryButton({
            label: t_key('Cancel'),
            on_action: (): void => { this.confirmDelete = false; }
          })
          Blank().width(6)
          PrimaryButton({
            label: t_key('IpaRemoveProfile'),
            on_action: (): void => { this.do_delete(); }
          })
        }
        .width('100%')
        .margin({ top: 6 })
      }
      if (this.statusText !== '') {
        Text(this.statusText)
          .fontSize(12)
          .fontColor(this.statusError ? ERROR : MUTED_TEXT)
          .margin({ top: 10 })
          .width('100%')
      }
    }
    .width('100%')
  }

  @Builder
  actions() {
    Row() {
      if (!this.isCreate && this.profileIdx >= 0 && this.showEditor) {
        SecondaryButton({
          label: t_key('IpaRemoveProfile'),
          on_action: (): void => { this.confirmDelete = true; }
        })
      }
      Blank().layoutWeight(1)
      if (this.isCreate) {
        SecondaryButton({
          label: t_key('IpaCancelNewProfile'),
          on_action: (): void => { this.cancel_draft(); }
        })
        Blank().width(8)
      } else {
        SecondaryButton({
          label: t_key('Close'),
          on_action: (): void => {
            if (this.can_discard()) SubWindowHost.close(WINDOW_NAME);
            else { this.confirmDiscard = true; this.draftTargetIdx = -1000; }
          }
        })
        Blank().width(8)
      }
      if (this.showEditor) {
        PrimaryButton({
          label: t_key('IpaSaveProfile'),
          on_action: (): void => { this.do_save(); }
        })
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('IpaProfilesTitle'),
        subtitle: '',
        gap: 12,
        hasNotice: true,
        hasFooter: false,
        hasActions: true,
        actionGap: 14,
        content: (): void => { this.body(); },
        notice: (): void => { this.notice_footer(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}

