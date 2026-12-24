import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { AccountStore } from '../core/common/AccountStore';
import { SettingsStore } from '../core/common/SettingsStore';
import { MailSync } from '../core/common/mail/MailSync';
import { MockData } from '../core/model/MailModels';

export default class MailSyncSchedulerExtension extends WorkSchedulerExtensionAbility {
  private syncing: boolean = false;

  onWorkStart(work: workScheduler.WorkInfo): void {
    this.syncMailInBackground();
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    console.info(`PureMail background sync stopped: ${work.workId}`);
  }

  private async syncMailInBackground(): Promise<void> {
    if (this.syncing) return;
    this.syncing = true;
    try {
      await SettingsStore.reloadBackgroundPreferences(this.context);
      if (SettingsStore.syncInterval <= 0) return;
      await AccountStore.init(this.context, false);
      if (!AccountStore.hasUiCache) {
        MockData.accounts = [];
        await AccountStore.loadIntoMock(false);
        await AccountStore.loadCachedMails(true);
      }
      await MailSync.syncAll(false);
    } catch (error) {
      console.info(`PureMail background sync failed: ${error}`);
    } finally {
      this.syncing = false;
    }
  }
}
