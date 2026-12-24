// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/PreviewToolbarSettingsWindow.xaml(.cs) 的 ArkTS 翻译
// 覆盖顶部工具栏自定义（ToolbarCustomize）与底部状态栏自定义（StatusBarCustomize，IsStatusBar=true）。
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, make_subwindow_spec
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';
import {
  TEXT, MUTED_TEXT, ACCENT, ON_ACCENT, CONTROL_FILL, CONTROL_HOVER, BORDER_SOFT,
  WORKSPACE_ITEM_SELECTED, WARNING
} from '../../common/Theme';

export const WINDOW_NAME: string = 'PreviewToolbarSettingsWindow';
export const PAGE_PATH: string = 'pages/windows/PreviewToolbarSettingsWindow';

class CatalogItem {
  id: string = '';
  nameKey: string = '';
  constructor(id: string, nameKey: string) {
    this.id = id;
    this.nameKey = nameKey;
  }
}

const TOOLBAR_CATALOG: CatalogItem[] = [
  new CatalogItem('WirelessControlButton', 'WirelessControlLabel'),
  new CatalogItem('UsbControlButton', 'WiredControlLabel'),
  new CatalogItem('BluetoothControlButton', 'BluetoothControlLabel'),
  new CatalogItem('QuickMediaOutputButton', 'MediaOutputButton'),
  new CatalogItem('QuickImageSettingsButton', 'IndependentWindowImageSettings'),
  new CatalogItem('QuickPreviewWindowButton', 'SeparateWindow'),
  new CatalogItem('QuickScreenshotButton', 'Screenshot'),
  new CatalogItem('QuickCopyScreenTextButton', 'CopyScreenText'),
  new CatalogItem('QuickSendPreviewFilesButton', 'PreviewFilesSend'),
  new CatalogItem('QuickFullScreenButton', 'FullScreenPreview')
];
const TOOLBAR_AVAILABLE: string[] = [
  'WirelessControlButton', 'UsbControlButton', 'BluetoothControlButton',
  'QuickMediaOutputButton', 'QuickImageSettingsButton', 'QuickPreviewWindowButton', 'QuickScreenshotButton',
  'QuickCopyScreenTextButton', 'QuickSendPreviewFilesButton', 'QuickFullScreenButton'
];
const TOOLBAR_DEFAULT: string[] = [
  'UsbControlButton', 'WirelessControlButton', 'BluetoothControlButton',
  'QuickPreviewWindowButton', 'QuickScreenshotButton', 'QuickFullScreenButton'
];
const STATUS_CATALOG: CatalogItem[] = [
  new CatalogItem('Resolution', 'ResolutionLabel'),
  new CatalogItem('FrameRate', 'FrameRateLabel'),
  new CatalogItem('PreviewRate', 'PreviewRateLabel'),
  new CatalogItem('Latency', 'LatencyLabel'),
  new CatalogItem('Audio', 'AudioLabel'),
  new CatalogItem('Battery', 'StatusBarBattery'),
  new CatalogItem('Temperature', 'StatusBarTemperature')
];
const STATUS_ITEMS: string[] = [
  'Resolution', 'FrameRate', 'PreviewRate', 'Latency', 'Audio', 'Battery', 'Temperature'
];

export class ToolbarSettingsDraft {
  items: string[] = [];
  iconsOnly: boolean = false;
  isStatusBar: boolean = false;
  constructor(items: string[], iconsOnly: boolean, isStatusBar: boolean) {
    this.items = items;
    this.iconsOnly = iconsOnly;
    this.isStatusBar = isStatusBar;
  }
}

function normalize_draft(d: ToolbarSettingsDraft): ToolbarSettingsDraft {
  const available: string[] = d.isStatusBar ? STATUS_ITEMS : TOOLBAR_AVAILABLE;
  const defaults: string[] = d.isStatusBar ? STATUS_ITEMS : TOOLBAR_DEFAULT;
  const valid: string[] = [];
  for (const id of d.items) {
    if (available.indexOf(id) >= 0 && valid.indexOf(id) < 0) valid.push(id);
  }
  const out: string[] = (d.items.length > 0 && valid.length === 0) ? defaults.slice() : valid;
  return new ToolbarSettingsDraft(out, d.iconsOnly, d.isStatusBar);
}

export function default_toolbar_draft_json(statusBar: boolean): string {
  const d: ToolbarSettingsDraft = statusBar
    ? new ToolbarSettingsDraft(STATUS_ITEMS.slice(), false, true)
    : new ToolbarSettingsDraft(TOOLBAR_DEFAULT.slice(), false, false);
  return JSON.stringify({ Items: d.items, IconsOnly: d.iconsOnly });
}

class ToolbarEditorRequest {
  draft: ToolbarSettingsDraft = new ToolbarSettingsDraft(TOOLBAR_DEFAULT.slice(), false, false);
  onPreview: (draftJson: string) => void = () => {};
  onSave: (draftJson: string) => boolean = () => true;
}

let pending_req: ToolbarEditorRequest | null = null;

/** 解析 {Items:[], IconsOnly:boolean} 或纯 id 数组 JSON；非法输入回退默认。 */
function parse_draft_json(json: string, statusBar: boolean): ToolbarSettingsDraft {
  try {
    const obj: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
    let ids: string[] = [];
    const rawItems: Object | undefined = obj['Items'];
    if (Array.isArray(rawItems)) {
      const arr = rawItems as Object[];
      for (const it of arr) {
        if (typeof it === 'string') ids.push(it);
      }
    }
    const iconsOnly: boolean = obj['IconsOnly'] === true;
    return normalize_draft(new ToolbarSettingsDraft(ids, iconsOnly, statusBar));
  } catch (e) {
    return normalize_draft(new ToolbarSettingsDraft([], false, statusBar));
  }
}

export function open_preview_toolbar_settings(ctx: common.Context, statusBar: boolean,
  initialJson: string, onPreview: (draftJson: string) => void,
  onSave: (draftJson: string) => boolean): void {
  const req: ToolbarEditorRequest = new ToolbarEditorRequest();
  req.draft = initialJson.length > 0 ? parse_draft_json(initialJson, statusBar)
    : normalize_draft(new ToolbarSettingsDraft([], false, statusBar));
  req.onPreview = onPreview;
  req.onSave = onSave;
  pending_req = req;
  const title: string = t_key(statusBar ? 'StatusBarCustomize' : 'ToolbarCustomize');
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, title, 1180, 740, false, 900, 620));
}

@Entry
@Component
export default struct PreviewToolbarSettingsWindowPage {
  @State isStatusBar: boolean = false;
  @State draftItems: string[] = [];
  @State iconsOnly: boolean = false;
  @State libraryOpen: boolean = false;
  @State selectedId: string = '';
  @State feedbackText: string = '';
  private baseline: ToolbarSettingsDraft = new ToolbarSettingsDraft([], false, false);
  private onPreview: (draftJson: string) => void = () => {};
  private onSave: (draftJson: string) => boolean = () => true;

  aboutToAppear(): void {
    const r: ToolbarEditorRequest | null = pending_req;
    if (r !== null) {
      this.isStatusBar = r.draft.isStatusBar;
      this.draftItems = r.draft.items.slice();
      this.iconsOnly = r.draft.iconsOnly;
      this.baseline = new ToolbarSettingsDraft(r.draft.items.slice(), r.draft.iconsOnly, r.draft.isStatusBar);
      this.onPreview = r.onPreview;
      this.onSave = r.onSave;
      pending_req = null;
    }
  }

  private catalog(): CatalogItem[] {
    return this.isStatusBar ? STATUS_CATALOG : TOOLBAR_CATALOG;
  }

  private name_key_of(id: string): string {
    for (const c of this.catalog()) {
      if (c.id === id) return c.nameKey;
    }
    return id;
  }

  private current_draft(): ToolbarSettingsDraft {
    return normalize_draft(new ToolbarSettingsDraft(this.draftItems.slice(), this.iconsOnly, this.isStatusBar));
  }

  private to_json(d: ToolbarSettingsDraft): string {
    return JSON.stringify({ Items: d.items, IconsOnly: d.iconsOnly });
  }

  private changed(nextSelected?: string): void {
    const d: ToolbarSettingsDraft = this.current_draft();
    this.draftItems = d.items.slice();
    this.feedbackText = '';
    if (nextSelected !== undefined) this.selectedId = nextSelected;
    if (this.draftItems.indexOf(this.selectedId) < 0) this.selectedId = '';
    this.onPreview(this.to_json(d));
  }

  private set_item_visible(id: string, visible: boolean): void {
    const idx: number = this.draftItems.indexOf(id);
    if (visible && idx < 0) {
      this.draftItems.push(id);
      this.draftItems = this.draftItems.slice();
      this.changed(id);
      if (this.draftItems.length === 1) this.libraryOpen = false;
    } else if (!visible && idx >= 0) {
      const next: string = this.draftItems[Math.min(idx, this.draftItems.length - 2)] ?? '';
      this.draftItems.splice(idx, 1);
      this.draftItems = this.draftItems.slice();
      this.changed(next);
    }
  }

  private move_item(id: string, delta: number): void {
    const idx: number = this.draftItems.indexOf(id);
    const target: number = idx + delta;
    if (idx < 0 || target < 0 || target >= this.draftItems.length) return;
    const copy: string[] = this.draftItems.slice();
    copy.splice(idx, 1);
    copy.splice(target, 0, id);
    this.draftItems = copy;
    this.changed(id);
  }

  private cancel_editor(): void {
    this.onPreview(this.to_json(this.baseline));
    SubWindowHost.close(WINDOW_NAME);
  }

  private save_editor(): void {
    const ok: boolean = this.onSave(this.to_json(this.current_draft()));
    if (ok) SubWindowHost.close(WINDOW_NAME);
    else this.feedbackText = t_key('ToolbarSaveFailed');
  }

  @Builder
  chip_row() {
    Row() {
      ForEach(this.draftItems, (id: string) => {
        Row() {
          if (!this.iconsOnly) {
            Text(t_key(this.name_key_of(id)))
              .fontSize(13)
              .fontColor(TEXT)
              .margin({ left: 4 })
              .maxLines(1)
          }
        }
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .margin({ left: 2, right: 2 })
        .borderRadius(12)
        .backgroundColor(this.selectedId === id ? WORKSPACE_ITEM_SELECTED : CONTROL_FILL)
        .border({ width: 1, color: this.selectedId === id ? ACCENT : Color.Transparent })
        .onClick(() => { this.selectedId = id; })
      }, (id: string) => id)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  selection_bar() {
    Row() {
      Text(t_key(this.name_key_of(this.selectedId)))
        .fontSize(12)
        .fontColor(TEXT)
        .maxLines(1)
        .margin({ right: 10 })
      Text(t_key('ToolbarHide')).fontSize(12).fontColor(ON_ACCENT).backgroundColor(ACCENT).padding({ left: 12, right: 12, top: 6, bottom: 6 }).borderRadius(6)
    }
    .padding(6)
    .borderRadius(8)
    .backgroundColor(CONTROL_FILL)
    .border({ width: 1, color: BORDER_SOFT })
    .margin({ top: this.isStatusBar ? 6 : 0, bottom: this.isStatusBar ? 0 : 6 })
    .onClick(() => { this.set_item_visible(this.selectedId, false); })
  }

  @Builder
  library_item(c: CatalogItem) {
    Row() {
      Text(t_key(c.nameKey))
        .fontSize(13)
        .fontColor(this.draftItems.indexOf(c.id) >= 0 ? MUTED_TEXT : TEXT)
        .layoutWeight(1)
      Text(this.draftItems.indexOf(c.id) >= 0 ? '✓' : '+')
        .fontSize(14)
        .fontColor(this.draftItems.indexOf(c.id) >= 0 ? MUTED_TEXT : ACCENT)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 9, bottom: 9 })
    .margin({ left: 4, right: 4, top: 3, bottom: 3 })
    .borderRadius(10)
    .backgroundColor(this.draftItems.indexOf(c.id) >= 0 ? Color.Transparent : CONTROL_FILL)
    .border({ width: 1, color: BORDER_SOFT })
    .onClick(() => {
      if (this.draftItems.indexOf(c.id) < 0) this.set_item_visible(c.id, true);
    })
  }

  @Builder
  settings_panel() {
    Column() {
      if (this.libraryOpen) {
        Column() {
          Text(t_key('ToolbarLibrary'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(TEXT)
            .margin({ bottom: 8 })
            .width('100%')
            .textAlign(TextAlign.Center)
          Scroll() {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.catalog(), (c: CatalogItem) => {
                Column() { this.library_item(c) }.width('50%')
              }, (c: CatalogItem) => c.id)
            }
          }
          .height(180)
          .scrollBar(BarState.Auto)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 12 })
        .border({ width: { bottom: 1 }, color: BORDER_SOFT })
      }

      Column() {
        if (this.feedbackText !== '') {
          Text(this.feedbackText)
            .fontSize(12)
            .fontColor(WARNING)
            .margin({ bottom: 8 })
            .width('100%')
        }
        Row() {
          Row() {
            Button(t_key('ToolbarLibrary'))
              .fontSize(13)
              .fontColor(TEXT)
              .backgroundColor(CONTROL_FILL)
              .borderRadius(8)
              .border({ width: 1, color: this.libraryOpen ? ACCENT : BORDER_SOFT })
              .height(40)
              .margin({ right: 8, bottom: 4 })
              .onClick(() => { this.libraryOpen = !this.libraryOpen; })

            Row() {
              Checkbox({ name: 'iconsOnly', group: 'toolbar' })
                .select(this.iconsOnly)
                .onChange((checked: boolean): void => {
                  this.iconsOnly = checked;
                  this.changed();
                })
              Text(this.isStatusBar ? t_key('StatusBarIcons') : t_key('ToolbarIconsOnly'))
                .fontSize(13)
                .fontColor(TEXT)
                .margin({ left: 6, right: 14 })
            }
            .height(40)

            Button(t_key('ToolbarReset'))
              .fontSize(13)
              .fontColor(TEXT)
              .backgroundColor(CONTROL_FILL)
              .borderRadius(8)
              .height(40)
              .margin({ right: 8, bottom: 4 })
              .onClick(() => {
                const d: ToolbarSettingsDraft = this.isStatusBar
                  ? new ToolbarSettingsDraft(STATUS_ITEMS.slice(), false, true)
                  : new ToolbarSettingsDraft(TOOLBAR_DEFAULT.slice(), false, false);
                this.draftItems = d.items.slice();
                this.iconsOnly = false;
                this.selectedId = '';
                this.changed();
              })
          }
          .layoutWeight(1)

          Button(t_key('ToolbarCancel'))
            .fontSize(13)
            .fontColor(TEXT)
            .backgroundColor(CONTROL_FILL)
            .borderRadius(8)
            .height(40)
            .margin({ right: 8, bottom: 4 })
            .onClick(() => { this.cancel_editor(); })
          Button(t_key('ToolbarDone'))
            .fontSize(13)
            .fontColor(ON_ACCENT)
            .backgroundColor(ACCENT)
            .borderRadius(10)
            .height(40)
            .margin({ bottom: 4 })
            .onClick(() => { this.save_editor(); })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 10, bottom: 8 })
    }
    .width('100%')
    .borderRadius(14)
    .backgroundColor(CONTROL_FILL)
    .border({ width: 1, color: BORDER_SOFT })
  }

  build() {
    Column() {
      if (!this.isStatusBar) {
        Column() {
          Column() {
            this.chip_row()
            if (this.draftItems.length === 0) {
              Text(t_key('ToolbarBasicEmpty')).fontSize(12).fontColor(MUTED_TEXT).padding(12)
            }
          }
          .width('100%')
          .padding(8)
          .borderRadius(18)
          .backgroundColor(CONTROL_FILL)
          .border({ width: 1, color: BORDER_SOFT })
          .margin({ top: 80 })

          if (this.selectedId !== '') {
            this.selection_bar()
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      } else {
        Blank().layoutWeight(1)
      }

      Blank().layoutWeight(1)

      if (this.isStatusBar) {
        Column() {
          if (this.selectedId !== '') {
            this.selection_bar()
          }
          Column() {
            this.chip_row()
            if (this.draftItems.length === 0) {
              Text(t_key('StatusBarEmpty')).fontSize(12).fontColor(MUTED_TEXT).padding(12)
            }
          }
          .width('100%')
          .padding(8)
          .borderRadius(18)
          .backgroundColor(CONTROL_FILL)
          .border({ width: 1, color: BORDER_SOFT })
          .margin({ bottom: 12 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }

      Column() {
        this.settings_panel()
      }
      .width('100%')
      .padding({ left: 24, right: 24, bottom: 28 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .onKeyEvent((e: KeyEvent) => {
      if (e.type !== KeyType.Down) return;
      if (e.keyCode === 2072) { // ESC
        if (this.libraryOpen) this.libraryOpen = false;
        else this.cancel_editor();
      } else if (this.selectedId !== '') {
        if (e.keyCode === 2055) { // Delete
          this.set_item_visible(this.selectedId, false);
        } else if (e.keyCode === 2014) { // 左方向键
          this.move_item(this.selectedId, -1);
        } else if (e.keyCode === 2015) { // 右方向键
          this.move_item(this.selectedId, 1);
        }
      }
    })
  }
}
