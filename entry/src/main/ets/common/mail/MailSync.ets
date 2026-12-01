import { image } from '@kit.ImageKit';
import { AccountStore } from '../AccountStore';
import { AuthType, FolderInfo, Folders, MailAccount, MailItem, MockData } from '../../model/MailModels';
import { OAuthManager } from '../oauth/OAuthManager';
import { GraphFolderTarget, GraphMailService } from './GraphMailService';
import { MailEvents } from '../MailEvents';
import { SettingsStore } from '../SettingsStore';
import { NotificationService } from '../NotificationService';
import { workScheduler } from '@kit.BackgroundTasksKit';

/**
 * Publishes mail folders and their messages after each cache update.
 */
export class MailSync {
  static lastError: string = '';
  private static running: Promise<number> | null = null;
  private static runningScope: string = '';
  private static mailboxWrites: Map<string, Promise<boolean>> = new Map<string, Promise<boolean>>();
  private static accountsRunning: Map<string, Promise<number>> = new Map<string, Promise<number>>();
  private static foregroundTimer: number = -1;
  private static backgroundConfigVersion: number = 0;
  private static readonly BACKGROUND_WORK_ID: number = 77001;
  private static readonly BACKGROUND_ABILITY: string = 'MailSyncSchedulerExtension';

  static async configureBackgroundSync(): Promise<void> {
    const version = ++MailSync.backgroundConfigVersion;
    const enabled = SettingsStore.syncInterval > 0 && MailSync.hasSyncableAccount();
    const cycleTime: number = Math.max(SettingsStore.syncInterval * 60 * 1000, 2 * 60 * 60 * 1000);
    const workInfo: workScheduler.WorkInfo = {
      workId: MailSync.BACKGROUND_WORK_ID,
      bundleName: 'com.yuki.puremail',
      abilityName: MailSync.BACKGROUND_ABILITY,
      networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY,
      isPersisted: true,
      isRepeat: true,
      repeatCycleTime: cycleTime
    };
    try {
      const works = await workScheduler.obtainAllWorks();
      if (version !== MailSync.backgroundConfigVersion) return;
      const existing = works.find((work: workScheduler.WorkInfo): boolean => work.workId === workInfo.workId);
      if (existing !== undefined) {
        if (enabled && existing.bundleName === workInfo.bundleName && existing.repeatCycleTime === cycleTime) return;
        workScheduler.stopWork(existing, true);
      }
      if (enabled) workScheduler.startWork(workInfo);
    } catch (error) {
      console.info(`PureMail background sync registration failed: ${error}`);
    }
  }

  private static hasSyncableAccount(): boolean {
    for (let i = 0; i < MockData.accounts.length; i++) {
      const account: MailAccount = MockData.accounts[i];
      if (account.isReal && MailSync.isMicrosoft(account)) return true;
    }
    return false;
  }

  static startForegroundPolling(): void {
    MailSync.stopForegroundPolling();
    if (SettingsStore.syncInterval <= 0) return;
    MailSync.foregroundTimer = setInterval((): void => {
      MailSync.syncAll().catch((error: Error): void => {
        console.info(`PureMail scheduled sync failed: ${error.message}`);
      });
    }, SettingsStore.syncInterval * 60 * 1000);
  }

  static stopForegroundPolling(): void {
    if (MailSync.foregroundTimer >= 0) {
      clearInterval(MailSync.foregroundTimer);
      MailSync.foregroundTimer = -1;
    }
  }

  private static inDoNotDisturb(): boolean {
    if (!SettingsStore.dndEnabled) return false;
    const now: Date = new Date();
    const minute: number = now.getHours() * 60 + now.getMinutes();
    const start: number = SettingsStore.dndStart;
    const end: number = SettingsStore.dndEnd;
    return start <= end ? minute >= start && minute < end : minute >= start || minute < end;
  }

  private static isMicrosoft(account: MailAccount): boolean {
    return account.authType === AuthType.OAuth2 && account.oauthProvider === 'microsoft';
  }

  static async syncAccount(account: MailAccount, directToken: string = '', notifyUi: boolean = true,
    limit: number = SettingsStore.syncLimit, since: string = SettingsStore.syncSince(SettingsStore.syncMonths)):
    Promise<number> {
    const running: Promise<number> | undefined = MailSync.accountsRunning.get(account.id);
    if (running !== undefined) return running;
    const pending: Promise<boolean> | undefined = MailSync.mailboxWrites.get(account.id);
    const task: Promise<number> = pending === undefined ? MailSync.syncMailbox(account, directToken, notifyUi, limit, since) :
      pending.catch((): boolean => false).then((): Promise<number> =>
        MailSync.syncMailbox(account, directToken, notifyUi, limit, since));
    MailSync.accountsRunning.set(account.id, task);
    try {
      return await task;
    } finally {
      MailSync.accountsRunning.delete(account.id);
    }
  }

  static async withMailboxWrite(accountId: string, work: () => Promise<boolean>): Promise<boolean> {
    const sync: Promise<number> | undefined = MailSync.accountsRunning.get(accountId);
    const previous: Promise<boolean> | undefined = MailSync.mailboxWrites.get(accountId);
    const start: Promise<void> = Promise.resolve();
    const task: Promise<boolean> = start.then(async (): Promise<boolean> => {
      await sync?.catch((): number => 0);
      await previous?.catch((): boolean => false);
      return work();
    });
    MailSync.mailboxWrites.set(accountId, task);
    try {
      return await task;
    } finally {
      if (MailSync.mailboxWrites.get(accountId) === task) MailSync.mailboxWrites.delete(accountId);
    }
  }

  private static async syncMailbox(account: MailAccount, directToken: string, notifyUi: boolean,
    limit: number, since: string): Promise<number> {
    const startedAt: number = Date.now();
    if (!MailSync.isMicrosoft(account)) throw new Error('仅支持 Microsoft OAuth 邮箱同步');
    let secret: string = directToken;
    if (secret.length === 0) {
      secret = await OAuthManager.getAccessToken(account);
    }
    if (notifyUi) {
      MailSync.loadProfilePhoto(account, secret);
    }
    const ordered: GraphFolderTarget[] = [new GraphFolderTarget('inbox',
      FolderInfo.of(Folders.INBOX, Folders.labelOf(Folders.INBOX), 'folder'))];
    if (notifyUi) {
      const targets: GraphFolderTarget[] = await GraphMailService.fetchFolders(secret);
      const folders: FolderInfo[] = targets.map((target: GraphFolderTarget): FolderInfo => target.info);
      if (!await AccountStore.saveFolderList(account.id, folders)) return 0;
      if (MockData.findAccountById(account.id) === undefined) return 0;
      const previous: FolderInfo[] = Folders.cached(account.id);
      MockData.removeMissingFolderMails(account.id, previous, folders);
      Folders.setSynced(account.id, folders);
      ordered.push(...targets.filter((target: GraphFolderTarget): boolean => target.info.key !== Folders.INBOX));
    }
    let total: number = 0;
    let failed: number = 0;
    let firstError: string = '';
    for (const target of ordered) {
      try {
        const mails: MailItem[] = await GraphMailService.fetchFolder(account.id, secret, target, limit, since);
        const newUnread = await AccountStore.replaceFolderCache(account.id, target.info.key, mails, startedAt);
        if (newUnread === null) break;
        if (MockData.findAccountById(account.id) === undefined) break;
        MockData.replaceFolderMails(account.id, target.info.key, mails, startedAt);
        total += mails.length;
        if (target.info.key === Folders.INBOX) {
          let unread: number = 0;
          for (const mail of mails) {
            if (mail.isRead) continue;
            unread++;
          }
          account.unreadCount = unread;
          if (SettingsStore.notifyEnabled && account.notifyEnabled && !MailSync.inDoNotDisturb()) {
            await NotificationService.publishNewMail(account, newUnread);
          }
          if (notifyUi && ordered.length > 1) MailEvents.notify();
        }
      } catch (error) {
        failed++;
        const detail = (error as Error)?.message || '连接 Outlook 失败';
        if (firstError.length === 0) firstError = target.info.label + '：' + detail;
        console.info('PureMail folder sync failed: ' + detail);
      }
    }
    if (failed > 0) {
      MailSync.lastError = '有 ' + failed + ' 个文件夹未能同步，' + firstError;
    }
    // Publish once per account instead of once per folder: each publish rebuilds
    // the home header, and a per-folder burst makes the segment control flash.
    if (notifyUi) MailEvents.notify();
    return total;
  }

  private static loadProfilePhoto(account: MailAccount, accessToken: string): void {
    if (account.avatarChecked) return;
    account.avatarChecked = true;
    GraphMailService.fetchProfilePhotoBytes(accessToken).then(async (bytes: ArrayBuffer | null): Promise<void> => {
      if (bytes === null) return;
      const source: image.ImageSource = image.createImageSource(bytes);
      const current: MailAccount | undefined = MockData.findAccountById(account.id);
      try {
        if (current === undefined) return;
        current.avatarPixelMap = await source.createPixelMap();
        current.avatarChecked = true;
      } finally {
        await source.release();
      }
      MailEvents.notify();
      try {
        await AccountStore.saveProfilePhoto(account.id, bytes);
      } catch (error) {
        console.info(`PureMail account avatar cache failed: ${error}`);
      }
    }).catch((error: Error): void => {
      account.avatarChecked = false;
      console.info(`PureMail account avatar fetch failed: ${error.message}`);
    });
  }

  static async syncAll(notifyUi: boolean = true): Promise<number> {
    const limit: number = SettingsStore.syncLimit;
    const months: number = SettingsStore.syncMonths;
    const scope: string = limit + ':' + months;
    if (MailSync.running !== null) {
      if (MailSync.runningScope === scope) return MailSync.running;
      await MailSync.running;
      return MailSync.syncAll(notifyUi);
    }
    const task: Promise<number> = MailSync.syncAllAccounts(limit, SettingsStore.syncSince(months), notifyUi);
    MailSync.running = task;
    MailSync.runningScope = scope;
    try {
      return await task;
    } finally {
      MailSync.running = null;
    }
  }

  private static async syncAllAccounts(limit: number, since: string, notifyUi: boolean): Promise<number> {
    let total: number = 0;
    const accounts: MailAccount[] = MockData.accounts.slice().sort((a: MailAccount, b: MailAccount): number =>
      Number(b.isActive) - Number(a.isActive));
    MailSync.lastError = '';
    for (let i = 0; i < accounts.length; i++) {
      const account: MailAccount = accounts[i];
      if (!account.isReal || !MailSync.isMicrosoft(account)) {
        continue;
      }
      try {
        total += await MailSync.syncAccount(account, '', notifyUi, limit, since);
      } catch (error) {
        MailSync.lastError = (error as Error)?.message || '连接 Outlook 失败';
        console.info(`PureMail sync failed for ${account.address}: ${MailSync.lastError}`);
      }
    }
    return total;
  }
}
