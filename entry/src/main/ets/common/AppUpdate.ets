import { common } from '@kit.AbilityKit';
import { updateManager } from '@kit.AppGalleryKit';
import { UIContext } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { SettingsStore } from './SettingsStore';

export class AppUpdate {
  static foreground: boolean = false;
  private static pending: Promise<string> | null = null;
  private static lastAttempt: number = 0;
  private static manual: boolean = false;

  static displayVersion(version: string): string {
    return version.replace(/^(\d+\.\d+\.\d+)\.([1-9]\d*)$/, '$1 SP$2');
  }

  static async check(ui: UIContext, manual: boolean, canPrompt: () => boolean): Promise<string> {
    if (!AppUpdate.foreground) return '请回到前台后重试';
    if (AppUpdate.pending !== null) {
      if (manual) AppUpdate.manual = true;
      return AppUpdate.pending;
    }
    const now = Date.now();
    if (!manual) {
      const elapsed = now - SettingsStore.lastMarketCheck();
      if ((elapsed >= 0 && elapsed < 24 * 60 * 60 * 1000) ||
        (now >= AppUpdate.lastAttempt && now - AppUpdate.lastAttempt < 15 * 60 * 1000)) return '';
    }
    AppUpdate.manual = manual;
    AppUpdate.lastAttempt = now;
    AppUpdate.pending = AppUpdate.query(ui, canPrompt);
    try {
      return await AppUpdate.pending;
    } finally {
      AppUpdate.pending = null;
      AppUpdate.manual = false;
    }
  }

  private static async query(ui: UIContext, canPrompt: () => boolean): Promise<string> {
    try {
      const context = ui.getHostContext() as common.UIAbilityContext;
      const result = await updateManager.checkAppUpdate(context);
      if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_NOT_EXIST) {
        SettingsStore.recordMarketCheck();
        return '应用市场暂无可用更新';
      }
      if (result.updateAvailable !== updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
        return '暂时无法确认版本，请稍后重试';
      }
      const version = result.versionName ? ' ' + AppUpdate.displayVersion(result.versionName) : '';
      const message = '发现新版本' + version;
      if (!AppUpdate.foreground || (!AppUpdate.manual && !canPrompt())) return message;
      let shown = false;
      try {
        shown = await updateManager.showUpdateDialog(context) === updateManager.ShowUpdateResultCode.SHOW_DIALOG_SUCCESS;
      } catch (_) {
        // Keep the confirmed upgrade visible even when AppGallery cannot display its dialog.
      }
      if (!shown) {
        if (!AppUpdate.foreground || (!AppUpdate.manual && !canPrompt())) return message;
        ui.showAlertDialog({
          title: message,
          message: '请在华为应用市场搜索 PureMail，查看并安装更新。',
          confirm: { value: '知道了', action: (): void => {} }
        });
      }
      SettingsStore.recordMarketCheck();
      return message;
    } catch (error) {
      const code: number = (error as BusinessError).code;
      if (code === 1009400003) return '网络不可用，请联网后重试';
      if (code === 1009400005) return '请先在应用市场确认隐私协议';
      if (code === 1009400006) return '检查过于频繁，请稍后重试';
      return '未能连接应用市场，点按重试';
    }
  }
}
