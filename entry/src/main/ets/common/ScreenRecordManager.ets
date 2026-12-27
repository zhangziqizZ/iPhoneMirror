// SPDX-License-Identifier: GPL-3.0-only
/**
 * ScreenRecordManager.ets —— 基于鸿蒙官方屏幕录制（MediaKit AVScreenCaptureRecorder）的录屏单例管理器。
 *
 * 为什么做成模块级单例而不是放在 MediaOutputSettingsWindow 组件里：
 *   · 录制会话由系统服务持有，用户可能在录制途中关闭「输出设置」子窗口；状态与 fd/recorder 句柄放在
 *     单例里才不会随窗口销毁而丢失，用户重新打开窗口仍能看到「正在录制」并停止保存。
 *   · 用户在系统状态栏/控制中心手动点停止时，系统会回调 stateChange，单例统一收尾（写完 moov、关 fd、释放实例）。
 *
 * 合规与权限：
 *   · AVScreenCaptureRecorder 走系统 Picker + 用户授权弹窗机制，无需 CUSTOM_SCREEN_RECORDING 受限权限；
 *     默认 setMicEnabled(false)（只录系统内声音，不申请麦克风权限、不混入环境杂音）。
 *   · 文件写入使用 DocumentViewPicker.save 返回的用户选定 file URI（自带写权限），无需任何文件系统 ACL。
 */

import { media } from '@kit.MediaKit';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'ScreenRecordManager';
const DOMAIN: number = 0x0107;

/** AppStorage 状态键：供录制窗口实时同步「录制中」状态与状态文案。 */
export const SC_REC_ACTIVE_KEY: string = 'im.screencap.active';
export const SC_REC_STATUS_KEY: string = 'im.screencap.status';

export class ScreenRecordManager {
  private static recorder: media.AVScreenCaptureRecorder | null = null;
  private static openedFile: fs.File | null = null;
  private static outputUri: string = '';
  private static outputName: string = '';
  private static activeFlag: boolean = false;
  private static cleaning: boolean = false;

  public static isRecording(): boolean {
    return ScreenRecordManager.activeFlag;
  }

  private static set_status(text: string): void {
    AppStorage.setOrCreate<string>(SC_REC_STATUS_KEY, text);
  }

  private static set_active(active: boolean): void {
    ScreenRecordManager.activeFlag = active;
    AppStorage.setOrCreate<boolean>(SC_REC_ACTIVE_KEY, active);
  }

  /** 生成默认文件名：Mirract_yyyyMMdd_HHmmss.mp4 */
  private static default_file_name(): string {
    const d: Date = new Date();
    const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    const stamp: string = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}_${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`;
    return `Mirract_${stamp}.mp4`;
  }

  /**
   * 开始录制流程：
   *   1) 弹系统保存文件选择器让用户确认 MP4 保存位置（默认定位到之前选过的输出目录）；
   *   2) 打开目标文件拿 fd，初始化官方 AVScreenCaptureRecorder；
   *   3) 调 startRecording() 触发系统录屏授权与「窗口/全屏」选择弹窗。
   */
  public static async start(ctx: common.Context, width: number, height: number,
    bitrateKbps: number, defaultDirUri: string): Promise<void> {
    if (ScreenRecordManager.activeFlag) {
      ScreenRecordManager.set_status('当前已有屏幕录制正在进行中，请先点击「停止输出」结束当前录制。');
      return;
    }

    let tempFile: fs.File | null = null;
    let tempUri: string = '';
    try {
      const saveOptions: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      const fileName: string = ScreenRecordManager.default_file_name();
      saveOptions.newFileNames = [fileName];
      saveOptions.fileSuffixChoices = ['.mp4'];
      saveOptions.autoCreateEmptyFile = true;
      if (defaultDirUri.length > 0 && defaultDirUri.startsWith('file://')) {
        saveOptions.defaultFilePathUri = defaultDirUri;
      }
      const savePicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(ctx);
      const uris: string[] = await savePicker.save(saveOptions);
      if (!uris || uris.length === 0 || uris[0].length === 0) {
        ScreenRecordManager.set_status('已取消选择录制保存文件。');
        return;
      }
      tempUri = uris[0];
      tempFile = fs.openSync(tempUri, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE);

      const recorder: media.AVScreenCaptureRecorder = await media.createAVScreenCaptureRecorder();
      ScreenRecordManager.recorder = recorder;
      ScreenRecordManager.openedFile = tempFile;
      ScreenRecordManager.outputUri = tempUri;
      ScreenRecordManager.outputName = fileName;

      recorder.on('stateChange', (code: media.AVScreenCaptureStateCode): void => {
        ScreenRecordManager.handle_state_change(code);
      });
      recorder.on('error', (err: BusinessError): void => {
        hilog.error(DOMAIN, TAG, 'recorder error: code=%{public}d msg=%{public}s', err.code, err.message);
        if (!ScreenRecordManager.cleaning && ScreenRecordManager.activeFlag) {
          ScreenRecordManager.finish_session(true, `录屏服务异常终止（${err.code}）：${err.message}`).catch(() => {});
        }
      });

      // 编码器要求宽高为偶数；码率参数单位为 bps（UI 上 kbps 乘 1000）
      const evenW: number = Math.max(160, Math.floor(width / 2) * 2);
      const evenH: number = Math.max(160, Math.floor(height / 2) * 2);
      const config: media.AVScreenCaptureRecordConfig = {
        fd: tempFile.fd,
        preset: media.AVScreenCaptureRecordPreset.SCREEN_RECORD_PRESET_H264_AAC_MP4,
        frameWidth: evenW,
        frameHeight: evenH,
        videoBitrate: Math.max(500, bitrateKbps) * 1000,
        fillMode: media.AVScreenCaptureFillMode.PRESERVE_ASPECT_RATIO,
      };

      await recorder.init(config);
      try {
        await recorder.setMicEnabled(false);
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'setMicEnabled(false) failed: %{public}s', (e as BusinessError).message);
      }
      try {
        // 仅列出应用窗口（不显示「整个屏幕」选项），用户勾选 Mirract 窗口后即只录制 Mirract 应用画面
        await recorder.setPickerMode(media.PickerMode.WINDOW_ONLY);
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'setPickerMode(WINDOW_ONLY) ignored on this device: %{public}s', (e as BusinessError).message);
      }

      ScreenRecordManager.cleaning = false;
      ScreenRecordManager.set_active(true);
      ScreenRecordManager.set_status('请在系统弹窗中勾选 Mirract 窗口并确认，只录制 Mirract 应用画面（不录其它应用）。');
      await recorder.startRecording();
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.error(DOMAIN, TAG, 'start failed: code=%{public}d msg=%{public}s', e.code, e.message);
      // 若用户在系统 Picker 中取消（stateChange 已先触发清理），不覆盖取消提示
      if (ScreenRecordManager.activeFlag || ScreenRecordManager.recorder !== null) {
        await ScreenRecordManager.finish_session(true, `录屏启动未完成（已取消或失败）：${e.message}`);
      } else if (tempFile !== null) {
        try {
          fs.closeSync(tempFile);
        } catch (_e) {}
        if (tempUri.length > 0) {
          ScreenRecordManager.safe_unlink(tempUri);
        }
        if (e.code !== undefined && e.code !== 0) {
          ScreenRecordManager.set_status(`无法开始录制：${e.message}`);
        }
      }
    }
  }

  /** 用户在窗口点「停止输出」时调用：先 stopRecording 让 mp4 写完 moov，再 release 关 fd。 */
  public static async stop(): Promise<void> {
    if (!ScreenRecordManager.activeFlag) {
      ScreenRecordManager.set_status('当前没有正在录制的任务。');
      return;
    }
    await ScreenRecordManager.finish_session(false, `录制已保存：${ScreenRecordManager.outputName}`);
  }

  private static handle_state_change(code: media.AVScreenCaptureStateCode): void {
    hilog.info(DOMAIN, TAG, 'stateChange: %{public}d', code as number);
    if (code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STARTED) {
      if (ScreenRecordManager.activeFlag) {
        ScreenRecordManager.set_status('正在录制中…可在系统录屏状态栏或本窗口「停止输出」结束并保存。');
      }
      return;
    }
    if (code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_CANCELED) {
      if (!ScreenRecordManager.cleaning) {
        ScreenRecordManager.finish_session(true, '已取消系统屏幕录制授权。').catch((): void => {});
      }
      return;
    }
    // 用户从系统状态栏/控制中心手动停止、通话打断或切用户等系统侧终止场景：自动保存收尾
    if (code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STOPPED_BY_USER ||
        code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STOPPED_BY_USER_SWITCHES ||
        code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_INTERRUPTED_BY_OTHER ||
        code === media.AVScreenCaptureStateCode.SCREENCAPTURE_STATE_STOPPED_BY_CALL) {
      if (ScreenRecordManager.activeFlag && !ScreenRecordManager.cleaning) {
        ScreenRecordManager.finish_session(false, '屏幕录制已结束（系统侧停止），视频已保存。').catch((): void => {});
      }
    }
  }

  /**
   * 统一收尾（防重入）：
   *   先解绑回调 → 正常结束（非异常/取消）先 stopRecording 写完文件结构 → release → 关闭 fd；
   *   取消授权或启动失败时删除遗留的空/残缺文件，避免用户目录里留 0KB 垃圾。
   */
  private static async finish_session(removeIncomplete: boolean, message: string): Promise<void> {
    if (ScreenRecordManager.cleaning) {
      return;
    }
    ScreenRecordManager.cleaning = true;
    const rec: media.AVScreenCaptureRecorder | null = ScreenRecordManager.recorder;
    const file: fs.File | null = ScreenRecordManager.openedFile;
    const uri: string = ScreenRecordManager.outputUri;

    ScreenRecordManager.recorder = null;
    ScreenRecordManager.openedFile = null;

    try {
      if (rec !== null) {
        try {
          rec.off('stateChange');
          rec.off('error');
        } catch (_e) {}
        if (!removeIncomplete) {
          try {
            await rec.stopRecording();
          } catch (e) {
            hilog.warn(DOMAIN, TAG, 'stopRecording warning: %{public}s', (e as BusinessError).message);
          }
        }
        try {
          await rec.release();
        } catch (e) {
          hilog.warn(DOMAIN, TAG, 'release warning: %{public}s', (e as BusinessError).message);
        }
      }
    } finally {
      if (file !== null) {
        try {
          fs.closeSync(file);
        } catch (_e) {}
      }
      ScreenRecordManager.outputUri = '';
      ScreenRecordManager.set_active(false);
      ScreenRecordManager.cleaning = false;
      if (removeIncomplete && uri.length > 0) {
        ScreenRecordManager.safe_unlink(uri);
      }
      ScreenRecordManager.set_status(message);
    }
  }

  private static safe_unlink(uri: string): void {
    try {
      fs.unlinkSync(uri);
    } catch (_e) {
      // URI 形式不支持 unlink 时静默忽略（不影响正常录制结果）
    }
  }
}
