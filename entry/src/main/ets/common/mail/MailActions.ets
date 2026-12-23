import { http } from '@kit.NetworkKit';
import { Folders, MailAccount, MailItem, MockData } from '../../model/MailModels';
import { OAuthManager } from '../oauth/OAuthManager';
import { AccountStore } from '../AccountStore';
import { MailEvents } from '../MailEvents';
import { GraphMailService } from './GraphMailService';
import { MailSync } from './MailSync';

export class MailActions {
  private static readonly BASE: string = 'https://graph.microsoft.com/v1.0';

  static async setFlag(mail: MailItem, field: 'read' | 'star', enabled: boolean): Promise<boolean> {
    const id = mail.id;
    return MailSync.withMailboxWrite(mail.accountId, async (): Promise<boolean> => {
      // A sync may have replaced the list object while this write was queued.
      const current = MockData.findMailById(id);
      if (!current) throw new Error('邮件已变更，请刷新');
      if ((field === 'read' ? current.isRead : current.isStarred) === enabled) return true;
      if (current.serverId.length > 0) {
        const status = enabled ? 'flagged' : 'notFlagged';
        const body = field === 'read' ? `{"isRead":${enabled}}` : `{"flag":{"flagStatus":"${status}"}}`;
        await MailActions.write(current, http.RequestMethod.PATCH, body);
      }
      if (field === 'read') current.isRead = enabled;
      else current.isStarred = enabled;
      MailEvents.notify();
      try {
        await AccountStore.saveCachedMail(current);
        return true;
      } catch (_) {
        return false;
      }
    });
  }

  static async fileMail(mail: MailItem, destination: string, permanent: boolean = false): Promise<boolean> {
    const id = mail.id;
    const source = mail.folder;
    return MailSync.withMailboxWrite(mail.accountId, async (): Promise<boolean> => {
      const current = MockData.findMailById(id);
      if (!current || current.folder !== source) throw new Error('邮件位置已变更，请刷新');
      if (!permanent) {
        if (current.serverId.length > 0) return MailActions.moveToFolder(id, destination);
        const previous = current.folder;
        current.folder = destination;
        try {
          await AccountStore.saveCachedMail(current);
        } catch (error) {
          current.folder = previous;
          throw new Error('本机缓存更新失败');
        }
        MailEvents.notify();
        return true;
      }
      if (source !== Folders.TRASH || destination !== Folders.TRASH) throw new Error('请先移入已删除邮件');
      if (current.serverId.length > 0) await MailActions.write(current, http.RequestMethod.DELETE, '');
      try {
        await AccountStore.deleteCachedMail(id);
      } catch (error) {
        if (!current.serverId) throw new Error('本机缓存更新失败');
        MockData.removeMail(id);
        MailEvents.notify();
        return false;
      }
      MockData.removeMail(id);
      MailEvents.notify();
      return true;
    });
  }

  static async moveToFolder(mailId: string, folderKey: string): Promise<boolean> {
    const mail: MailItem | undefined = MockData.findMailById(mailId);
    const account: MailAccount | undefined = mail === undefined ? undefined : MockData.findAccountById(mail.accountId);
    if (mail === undefined || account === undefined || account.oauthProvider !== 'microsoft' ||
      mail.serverId.length === 0) {
      throw new Error('邮件尚未同步或已不在当前文件夹，请刷新后重试');
    }
    if (mail.folder === folderKey) return true;
    const destination: string = MailActions.destinationId(folderKey);
    const token: string = await OAuthManager.getAccessToken(account);
    const serverId: string = await GraphMailService.moveMessage(token, mail.serverId, destination);
    const previousId: string = mail.id;
    mail.serverId = serverId;
    mail.id = mail.accountId + ':' + serverId;
    mail.folder = folderKey;
    MockData.mails = MockData.mails.filter((item: MailItem): boolean => item === mail || item.id !== mail.id);
    MailEvents.notify();
    try {
      await AccountStore.saveMovedMail(previousId, mail);
      return true;
    } catch (error) {
      console.info('PureMail moved mail cache update failed: ' + error);
      return false;
    }
  }

  private static destinationId(key: string): string {
    switch (key) {
      case Folders.INBOX: return 'inbox';
      case Folders.SENT: return 'sentitems';
      case Folders.DRAFTS: return 'drafts';
      case Folders.ARCHIVE: return 'archive';
      case Folders.TRASH: return 'deleteditems';
      default:
        if (key.startsWith('graph:') && key.length > 6) return key.substring(6);
        throw new Error('无法移动到此文件夹');
    }
  }

  private static async write(mail: MailItem, method: http.RequestMethod, body: string): Promise<void> {
    const account = MockData.findAccountById(mail.accountId);
    if (!account || account.oauthProvider !== 'microsoft') throw new Error('请重新登录邮箱');
    const token = await OAuthManager.getAccessToken(account);
    const request = http.createHttp();
    try {
      const result = await request.request(MailActions.BASE + '/me/messages/' + encodeURIComponent(mail.serverId), {
        method: method,
        header: { 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' },
        extraData: body.length > 0 ? body : undefined,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 15000,
        usingCache: false
      });
      if (result.responseCode < 200 || result.responseCode >= 300) {
        throw new Error('邮件服务器未接受操作，请刷新后重试');
      }
    } finally {
      request.destroy();
    }
  }
}
