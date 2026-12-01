import { http } from '@kit.NetworkKit';
import { Folders, MailAccount, MailItem, MockData } from '../../model/MailModels';
import { OAuthManager } from '../oauth/OAuthManager';
import { AccountStore } from '../AccountStore';
import { MailEvents } from '../MailEvents';
import { GraphMailService } from './GraphMailService';

/**
 * Persists local state immediately, then mirrors supported operations to the
 * provider. IMAP supports read/star; Graph also supports archive and delete.
 */
export class MailActions {
  private static readonly BASE: string = 'https://graph.microsoft.com/v1.0';

  static async markRead(account: MailAccount | undefined, mail: MailItem, read: boolean): Promise<void> {
    await AccountStore.saveCachedMail(mail);
    if (account === undefined) {
      return;
    }
    if ((account.oauthProvider === 'microsoft' || account.providerKey === 'outlook') && mail.serverId.length > 0) {
      await MailActions.patch(account, mail.serverId, `{"isRead":${read ? 'true' : 'false'}}`);
      return;
    }
  }

  static async setStar(account: MailAccount | undefined, mail: MailItem, starred: boolean): Promise<void> {
    await AccountStore.saveCachedMail(mail);
    if (account === undefined) {
      return;
    }
    if ((account.oauthProvider === 'microsoft' || account.providerKey === 'outlook') && mail.serverId.length > 0) {
      const status: string = starred ? 'flagged' : 'notFlagged';
      await MailActions.patch(account, mail.serverId, `{"flag":{"flagStatus":"${status}"}}`);
      return;
    }
  }

  static async archive(account: MailAccount | undefined, mail: MailItem): Promise<void> {
    mail.folder = 'archive';
    await AccountStore.saveCachedMail(mail);
    if (account === undefined || account.oauthProvider !== 'microsoft' || mail.serverId.length === 0) {
      return;
    }
    await MailActions.move(account, mail.serverId, 'archive');
  }

  static async delete(account: MailAccount | undefined, mail: MailItem, permanent: boolean): Promise<void> {
    if (permanent) {
      await AccountStore.deleteCachedMail(mail.id);
    } else {
      mail.folder = 'trash';
      await AccountStore.saveCachedMail(mail);
    }
    if (account === undefined || account.oauthProvider !== 'microsoft' || mail.serverId.length === 0) {
      return;
    }
    if (permanent) {
      await MailActions.remove(account, mail.serverId);
      return;
    }
    await MailActions.move(account, mail.serverId, 'deleteditems');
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

  private static async patch(account: MailAccount, id: string, body: string): Promise<void> {
    try {
      const token: string = await OAuthManager.getAccessToken(account);
      const request: http.HttpRequest = http.createHttp();
      try {
        await request.request(`${MailActions.BASE}/me/messages/${encodeURIComponent(id)}`, {
          method: http.RequestMethod.PATCH,
          header: {
            'Authorization': `Bearer ${token}`,
            'Content-Type': 'application/json'
          },
          extraData: body,
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 15000,
          readTimeout: 15000,
          usingCache: false
        });
      } finally {
        request.destroy();
      }
    } catch (error) {
      console.info(`PureMail mail action patch failed: ${error}`);
    }
  }

  private static async move(account: MailAccount, id: string, destination: string): Promise<void> {
    try {
      const token: string = await OAuthManager.getAccessToken(account);
      await GraphMailService.moveMessage(token, id, destination);
    } catch (error) {
      console.info('PureMail mail action move failed: ' + error);
    }
  }

  private static async remove(account: MailAccount, id: string): Promise<void> {
    try {
      const token: string = await OAuthManager.getAccessToken(account);
      const request: http.HttpRequest = http.createHttp();
      try {
        await request.request(`${MailActions.BASE}/me/messages/${encodeURIComponent(id)}`, {
          method: http.RequestMethod.DELETE,
          header: {
            'Authorization': `Bearer ${token}`
          },
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 15000,
          readTimeout: 15000,
          usingCache: false
        });
      } finally {
        request.destroy();
      }
    } catch (error) {
      console.info(`PureMail mail action delete failed: ${error}`);
    }
  }
}
