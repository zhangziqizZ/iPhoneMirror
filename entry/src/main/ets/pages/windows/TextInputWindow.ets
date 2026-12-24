// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/TextInputWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec,
  RoundedTextBox, PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';

export const WINDOW_NAME: string = 'TextInputWindow';
export const PAGE_PATH: string = 'pages/windows/TextInputWindow';

export class TextInputRequest {
  titleKey: string = 'DeviceBindingRenameTitle';
  promptKey: string = 'DeviceBindingRenamePrompt';
  initialValue: string = '';
  previewOnly: boolean = false;
  onResult: (value: string | null) => void = () => {};

  constructor(titleKey: string, promptKey: string, initialValue: string,
              previewOnly: boolean, onResult: (value: string | null) => void) {
    this.titleKey = titleKey;
    this.promptKey = promptKey;
    this.initialValue = initialValue;
    this.previewOnly = previewOnly;
    this.onResult = onResult;
  }
}

let pending_request: TextInputRequest | null = null;

export function open_text_input(ctx: common.Context, titleKey: string, promptKey: string,
  value: string, onResult: (value: string | null) => void): void {
  pending_request = new TextInputRequest(titleKey, promptKey, value, false, onResult);
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key(titleKey), 522, 260, true, 342, 220));
}

/** 对应上游 ShowDeveloperPreview(Window owner)。 */
export function open_text_input_preview(ctx: common.Context): void {
  pending_request = new TextInputRequest('DeviceBindingRenameTitle', 'DeviceBindingRenamePrompt', 'iPhone', true, () => {});
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('DeviceBindingRenameTitle'), 522, 260, true, 342, 220));
}

@Entry
@Component
export default struct TextInputWindowPage {
  @State inputText: string = '';
  @State titleKey: string = 'DeviceBindingRenameTitle';
  @State promptKey: string = 'DeviceBindingRenamePrompt';
  private previewOnly: boolean = false;
  private onResult: (value: string | null) => void = () => {};
  private finished: boolean = false;

  aboutToAppear(): void {
    const p: TextInputRequest | null = pending_request;
    if (p !== null) {
      this.titleKey = p.titleKey;
      this.promptKey = p.promptKey;
      this.inputText = p.initialValue;
      this.previewOnly = p.previewOnly;
      this.onResult = p.onResult;
      pending_request = null;
    }
  }

  private finish(value: string | null): void {
    if (this.finished) return;
    this.finished = true;
    const cb: (value: string | null) => void = this.onResult;
    if (value !== null) cb(value.trim());
    else cb(null);
    SubWindowHost.close(WINDOW_NAME);
  }

  @Builder
  body() {
    Column() {
      RoundedTextBox({
        label: t_key(this.promptKey),
        text: this.inputText,
        boxHeight: 40,
        on_text_change: (v: string): void => { this.inputText = v; }
      })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actions() {
    Row() {
      Blank().layoutWeight(1)
      SecondaryButton({
        label: t_key('Cancel'), minButtonWidth: 88,
        on_action: (): void => { this.finish(null); }
      })
      Blank().width(10)
      PrimaryButton({
        label: t_key('Apply'), minButtonWidth: 88,
        actionEnabled: this.inputText.trim().length > 0,
        on_action: (): void => { this.finish(this.inputText); }
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key(this.titleKey),
        subtitle: '',
        gap: 12,
        hasNotice: false,
        hasFooter: false,
        hasActions: true,
        actionGap: 16,
        actionsSplit: false,
        content: (): void => { this.body(); },
        actions: (): void => { this.actions(); }
      })
    }
  }
}
