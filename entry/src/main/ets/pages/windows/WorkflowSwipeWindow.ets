// SPDX-License-Identifier: GPL-3.0-only
// 上游 src/App/Windows/WorkflowSwipeWindow.xaml(.cs) 的 ArkTS 翻译
import common from '@ohos.app.ability.common';
import {
  SubWindowHost, SubWindowShell, SubWindowSpec, make_subwindow_spec,
  PrimaryButton, SecondaryButton
} from '../../common/SubWindow';
import { t_key } from '../../common/i18n';
import { TEXT, MUTED_TEXT, ERROR, CARD, BORDER_SOFT, ACCENT, CONTROL_FILL } from '../../common/Theme';

export const WINDOW_NAME: string = 'WorkflowSwipeWindow';
export const PAGE_PATH: string = 'pages/windows/WorkflowSwipeWindow';

let pending_initial: string = '';
let pending_cb: ((value: string | null) => void) | null = null;

export function open_workflow_swipe(ctx: common.Context, initialValue: string,
  onResult: (value: string | null) => void): void {
  pending_initial = initialValue;
  pending_cb = onResult;
  SubWindowHost.open(ctx, make_subwindow_spec(WINDOW_NAME, PAGE_PATH, t_key('FlowEditSwipe'), 630, 420, true, 550, 380));
}

const PAD_W: number = 230;
const PAD_H: number = 290;

@Entry
@Component
export default struct WorkflowSwipeWindowPage {
  @State x1: string = '10';
  @State y1: string = '50';
  @State x2: string = '90';
  @State y2: string = '50';
  @State timeMs: string = '300';
  @State errorText: string = '';
  @State actionEnabled: boolean = true;
  private ctx2d: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private drawing: boolean = false;
  private drawStartX: number = 0;
  private drawStartY: number = 0;
  private drawCurX: number = 0;
  private drawCurY: number = 0;

  aboutToAppear(): void {
    const fields: string[] = pending_initial.replace('，', ',').split(',');
    this.x1 = (fields[0] ?? '').trim();
    this.y1 = (fields[1] ?? '').trim();
    this.x2 = (fields[2] ?? '').trim();
    this.y2 = (fields[3] ?? '').trim();
    this.timeMs = '300';
    pending_initial = '';
    this.validateRoute();
  }

  private coord(s: string): number {
    const v: number = Number(s.trim());
    return Number.isFinite(v) ? v : -1;
  }

  private valid_ms(): boolean {
    const t: string = this.timeMs.trim();
    if (!/^\d+$/.test(t)) return false;
    const ms: number = Number(t);
    return ms >= 50 && ms <= 10000;
  }

  private value_text(): string {
    return [this.x1.trim(), this.y1.trim(), this.x2.trim(), this.y2.trim(), this.timeMs.trim()].join(', ');
  }

  private validateRoute(): void {
    const coords: number[] = [this.coord(this.x1), this.coord(this.y1), this.coord(this.x2), this.coord(this.y2)];
    let ok: boolean = this.valid_ms() && this.value_text().length <= 1024;
    for (const c of coords) {
      if (c < 0 || c > 100) ok = false;
    }
    this.actionEnabled = ok;
    this.errorText = ok ? '' : t_key(this.valid_ms() ? 'FlowSwipeInvalid' : 'MappingInvalidDuration');
    this.redraw();
  }

  private redraw(): void {
    const c = this.ctx2d;
    if (!c) return;
    c.clearRect(0, 0, PAD_W, PAD_H);
    c.fillStyle = CONTROL_FILL;
    c.fillRect(0, 0, PAD_W, PAD_H);
    const sx: number = this.coord(this.x1);
    const sy: number = this.coord(this.y1);
    const ex: number = this.coord(this.x2);
    const ey: number = this.coord(this.y2);
    if (this.drawing) {
      c.strokeStyle = ACCENT;
      c.lineWidth = 2;
      c.beginPath();
      c.moveTo(this.drawStartX, this.drawStartY);
      c.lineTo(this.drawCurX, this.drawCurY);
      c.stroke();
      return;
    }
    if (!this.actionEnabled) return;
    const x1p: number = sx / 100 * PAD_W;
    const y1p: number = sy / 100 * PAD_H;
    const x2p: number = ex / 100 * PAD_W;
    const y2p: number = ey / 100 * PAD_H;
    c.strokeStyle = ACCENT;
    c.lineWidth = 2;
    c.beginPath();
    c.moveTo(x1p, y1p);
    c.lineTo(x2p, y2p);
    c.stroke();
    c.fillStyle = ACCENT;
    c.beginPath();
    c.arc(x1p, y1p, 5, 0, 6.283);
    c.fill();
    c.beginPath();
    c.arc(x2p, y2p, 5, 0, 6.283);
    c.fill();
  }

  private finish_result(val: string | null): void {
    const cb = pending_cb;
    pending_cb = null;
    if (cb !== null) cb(val);
    SubWindowHost.close(WINDOW_NAME);
  }

  @Builder
  axis_label(label: string) {
    Text(label).fontSize(12).fontColor(MUTED_TEXT).textAlign(TextAlign.Center).width('100%')
  }

  @Builder
  body() {
    Row() {
      Column() {
        Stack() {
          Canvas(this.ctx2d)
            .width(PAD_W)
            .height(PAD_H)
            .onReady(() => { this.redraw(); })
          Column().width('100%').height('100%').border({ width: 1, color: MUTED_TEXT }).opacity(0.6)
        }
        .width(PAD_W)
        .height(PAD_H)
        .borderRadius(8)
        .clip(true)
        .onTouch((e: TouchEvent) => {
          if (e.touches.length === 0) return;
          const px: number = Math.max(0, Math.min(PAD_W, e.touches[0].x));
          const py: number = Math.max(0, Math.min(PAD_H, e.touches[0].y));
          if (e.type === TouchType.Down) {
            this.drawing = true;
            this.drawStartX = px; this.drawStartY = py;
            this.drawCurX = px; this.drawCurY = py;
            this.redraw();
          } else if (e.type === TouchType.Move && this.drawing) {
            this.drawCurX = px; this.drawCurY = py;
            this.redraw();
          } else if ((e.type === TouchType.Up || e.type === TouchType.Cancel) && this.drawing) {
            this.drawing = false;
            const dx: number = this.drawCurX - this.drawStartX;
            const dy: number = this.drawCurY - this.drawStartY;
            if (Math.sqrt(dx * dx + dy * dy) >= 2) {
              this.x1 = Number((100 * this.drawStartX / PAD_W).toFixed(4)).toString();
              this.y1 = Number((100 * this.drawStartY / PAD_H).toFixed(4)).toString();
              this.x2 = Number((100 * this.drawCurX / PAD_W).toFixed(4)).toString();
              this.y2 = Number((100 * this.drawCurY / PAD_H).toFixed(4)).toString();
            }
            this.validateRoute();
          }
        })
      }
      .padding(10)
      .borderRadius(12)
      .backgroundColor(CARD)
      .border({ width: 1, color: BORDER_SOFT })
      .layoutWeight(0.85)

      Blank().width(20)

      Column() {
        Text(t_key('FlowSwipeEditorHint'))
          .fontSize(12)
          .fontColor(TEXT)
          .margin({ bottom: 12 })
          .width('100%')
        Row() {
          Column() { Text('').height(18) }.layoutWeight(1)
          Column() { this.axis_label('X (%)') }.layoutWeight(1)
          Column() { this.axis_label('Y (%)') }.layoutWeight(1)
        }
        .width('100%')
        Row() {
          Text(t_key('FlowSwipeStart')).fontSize(12).fontColor(TEXT).layoutWeight(1)
          TextInput({ text: this.x1 }).layoutWeight(1).height(36).margin(4).onChange((v: string) => { this.x1 = v; this.validateRoute(); })
          TextInput({ text: this.y1 }).layoutWeight(1).height(36).margin(4).onChange((v: string) => { this.y1 = v; this.validateRoute(); })
        }
        .width('100%')
        Row() {
          Text(t_key('FlowSwipeEnd')).fontSize(12).fontColor(TEXT).layoutWeight(1)
          TextInput({ text: this.x2 }).layoutWeight(1).height(36).margin(4).onChange((v: string) => { this.x2 = v; this.validateRoute(); })
          TextInput({ text: this.y2 }).layoutWeight(1).height(36).margin(4).onChange((v: string) => { this.y2 = v; this.validateRoute(); })
        }
        .width('100%')
        Text(t_key('MappingDuration')).fontSize(12).fontColor(TEXT).margin({ top: 12, bottom: 6 }).width('100%')
        TextInput({ text: this.timeMs }).width('100%').height(36).maxLength(5).onChange((v: string) => { this.timeMs = v; this.validateRoute(); })
        Text(this.errorText)
          .fontSize(11)
          .fontColor(ERROR)
          .margin({ top: 6 })
          .width('100%')
      }
      .alignItems(HorizontalAlign.Start)
      .justifyContent(FlexAlign.Center)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  actions() {
    Row() {
      Blank().layoutWeight(1)
      SecondaryButton({
        label: t_key('Cancel'), minButtonWidth: 88,
        on_action: (): void => { this.finish_result(null); }
      })
      Blank().width(8)
      PrimaryButton({
        label: t_key('Apply'), minButtonWidth: 88,
        actionEnabled: this.actionEnabled,
        on_action: (): void => { this.finish_result(this.value_text()); }
      })
    }
    .width('100%')
  }

  build() {
    Column() {
      SubWindowShell({
        windowName: WINDOW_NAME,
        title: t_key('FlowEditSwipe'),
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
