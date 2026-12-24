// SPDX-License-Identifier: GPL-3.0-only
//
// DeveloperDetailsAbility.ets —— 「开发者详细信息」独立窗口的专属 UIAbility
//
// 与独立预览窗口同一条理由：子窗口生命周期挂在主窗口上，主窗口最小化/切后台
// 就跟着不显示。用户要的是能独立于主窗口、可缩放查看诊断的正常窗口，
// 所以再开一个 UIAbility（独立 mission + 任务项）。
//
// 刻意不声明 process ⇒ 跑默认进程，AppStorage 与主窗口共享：主窗口
// poll_status() 每轮写出的诊断文本，本窗口 @StorageLink 实时读到。

import { UIAbility } from '@kit.AbilityKit';
import { window, display } from '@kit.ArkUI';
import { BusinessError } from '@ohos.base';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DEV_DETAILS_PAGE } from '../common/WindowServices';

const TAG: string = 'im_dev_details_ability';
const DOMAIN: number = 0x0101;
const WIDTH_VP: number = 820;
const HEIGHT_VP: number = 640;

export default class DeveloperDetailsAbility extends UIAbility {
  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent(DEV_DETAILS_PAGE, (err: BusinessError): void => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '加载页面失败: %{public}s', JSON.stringify(err));
        return;
      }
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
