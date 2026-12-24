// SPDX-License-Identifier: GPL-3.0-only
//
// DeviceTrustAbility.ets —— 「确认设备信任状态」独立窗口的专属 UIAbility
//
// 为什么要独立 Ability（与 StandalonePreviewAbility.ets 文件头同一条理由）：
// 子窗口由 mainWindow.createSubWindowWithOptions() 建，生命周期挂在主窗口上，
// 主窗口最小化/切后台时子窗口跟着不显示。用户要的是「可以独立于主窗口」的
// 正常窗口，所以再开一个 UIAbility —— 它在系统里是独立的一条 mission，
// 主窗口最小化甚至销毁都不影响它继续显示。
//
// 刻意不声明 process ⇒ 跑默认进程，AppStorage 与主窗口共享：
// 用户在本窗口点选的答案写进 AppStorage，主窗口的 @Watch 直接收到。

import { UIAbility } from '@kit.AbilityKit';
import { window, display } from '@kit.ArkUI';
import { BusinessError } from '@ohos.base';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DEVICE_TRUST_PAGE } from '../common/WindowServices';

const TAG: string = 'im_device_trust_ability';
const DOMAIN: number = 0x0101;
const WIDTH_VP: number = 620;
const HEIGHT_VP: number = 520;

export default class DeviceTrustAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent(DEVICE_TRUST_PAGE, (err: BusinessError): void => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '加载页面失败: %{public}s', JSON.stringify(err));
        return;
      }
      // 初始尺寸只在 FLOATING 形态下生效；失败无害（系统给默认尺寸），只记日志。
      try {
        const win: window.Window = windowStage.getMainWindowSync();
        const density: number = display.getDefaultDisplaySync().densityPixels;
        const ratio: number = density > 0 ? density : 1;
        win.resizeAsync(Math.round(WIDTH_VP * ratio), Math.round(HEIGHT_VP * ratio))
          .catch((error: BusinessError): void => {
            hilog.warn(DOMAIN, TAG, 'resizeAsync 失败: %{public}s', error.message);
          });
      } catch (error) {
        hilog.warn(DOMAIN, TAG, '设置初始尺寸异常: %{public}s',
          (error as BusinessError).message);
      }
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, '窗口已销毁');
  }
}
