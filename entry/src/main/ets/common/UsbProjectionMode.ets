// SPDX-License-Identifier: GPL-3.0-only
//
// UsbProjectionMode.ets —— 有线投屏模式（对齐上游 Mirract v1.8.6-pre3）
//
// 上游来源：
//   src/App/Models/DeviceCaptureState.cs : enum UsbProjectionMode : uint { Demo = 0, AirPlay = 1 }
//     （旧 Aisi=2 已退役；上游 CoreApi.cpp 与 MainViewModel 会把旧值 2 迁移为 AirPlay）
//   src/App/ViewModels/MainViewModel.cs  : UsbProjectionModes = [ AirPlay, Demo ]（推荐项在前）
//   文案键：UsbModeAirPlay* / UsbModeDemo*，按当前语言动态读取 6 语词典。

import { t_key } from './i18n';

export enum UsbProjectionMode {
  Demo = 0,
  AirPlay = 1,
}

/** 把持久化旧值（含已退役的 2 = Aisi）归一化为上游有效枚举。 */
export function normalize_usb_projection_mode(mode: number): UsbProjectionMode {
  return mode === 0 ? UsbProjectionMode.Demo : UsbProjectionMode.AirPlay;
}

export class UsbProjectionModeOption {
  readonly mode: UsbProjectionMode;
  private readonly labelKey: string;
  private readonly advantageKey: string;
  private readonly disadvantageKey: string;
  private readonly noticeKey: string;

  constructor(mode: UsbProjectionMode, labelKey: string, advantageKey: string,
              disadvantageKey: string, noticeKey: string) {
    this.mode = mode;
    this.labelKey = labelKey;
    this.advantageKey = advantageKey;
    this.disadvantageKey = disadvantageKey;
    this.noticeKey = noticeKey;
  }

  get label(): string { return t_key(this.labelKey); }
  get advantage(): string { return t_key(this.advantageKey); }
  get disadvantage(): string { return t_key(this.disadvantageKey); }
  get notice(): string { return t_key(this.noticeKey); }
}

/** 与上游 MainViewModel.UsbProjectionModes 顺序一致：AirPlay（推荐）在前，Demo（兼容）在后。 */
export const USB_PROJECTION_MODES: UsbProjectionModeOption[] = [
  new UsbProjectionModeOption(
    UsbProjectionMode.AirPlay,
    'UsbModeAirPlayLabel', 'UsbModeAirPlayAdvantage',
    'UsbModeAirPlayDisadvantage', 'UsbModeAirPlayNotice'),
  new UsbProjectionModeOption(
    UsbProjectionMode.Demo,
    'UsbModeDemoLabel', 'UsbModeDemoAdvantage',
    'UsbModeDemoDisadvantage', 'UsbModeDemoNotice'),
];

export function usb_projection_mode_option(mode: UsbProjectionMode): UsbProjectionModeOption {
  const normalized: UsbProjectionMode = normalize_usb_projection_mode(mode as number);
  return normalized === UsbProjectionMode.Demo ? USB_PROJECTION_MODES[1] : USB_PROJECTION_MODES[0];
}
