import { MailItem, MockData } from '../core/model/MailModels';
import { MailActions } from '../core/common/mail/MailActions';

// Never set MailItem.isRead here. Core uses it to decide whether to PATCH.
export class ReadPresentation {
  private static pending: Set<string> = new Set<string>();

  static isRead(mail: MailItem): boolean {
    return mail.isRead || ReadPresentation.pending.has(mail.id);
  }

  static unread(folder: string, accountId: string): number {
    const count = MockData.folderUnread(folder, accountId);
    if (!count || !ReadPresentation.pending.size) return count;
    return MockData.mailsByFolder(folder, accountId)
      .filter((mail: MailItem): boolean => !ReadPresentation.isRead(mail)).length;
  }

  static async opened(mail: MailItem, invalidate: () => void, warn: (message: string) => void): Promise<void> {
    if (ReadPresentation.isRead(mail)) return;
    const id = mail.id;
    ReadPresentation.pending.add(id);
    invalidate();
    try {
      const saved = await MailActions.setFlag(mail, 'read', true);
      if (!saved) warn('已读状态已同步，本机缓存更新失败，请刷新');
    } catch (_) {
      ReadPresentation.pending.delete(id);
      invalidate();
      warn('未能同步已读状态，请刷新后重试');
    } finally {
      ReadPresentation.pending.delete(id);
    }
  }
}
