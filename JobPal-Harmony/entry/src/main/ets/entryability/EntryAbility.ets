import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { huaweiIAPService } from '../services/HuaweiIAPService';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(0x0000, 'JobPal', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err) ?? '');
        return;
      }
      hilog.info(0x0000, 'JobPal', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onForeground');
    // 应用回到前台时，检查未完成的 IAP 购买并补发货
    this.checkIAPPurchases();
  }

  private async checkIAPPurchases(): Promise<void> {
    try {
      const ready = await huaweiIAPService.initialize();
      if (ready) {
        await huaweiIAPService.checkUnfinishedPurchases();
      }
    } catch (error) {
      hilog.error(0x0000, 'JobPal', 'IAP check failed: %{public}s', JSON.stringify(error));
    }
  }

  onBackground(): void {
    hilog.info(0x0000, 'JobPal', '%{public}s', 'Ability onBackground');
  }
}
