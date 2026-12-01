import { image } from '@kit.ImageKit';

export enum AuthType {
  Password = 0,
  OAuth2 = 1
}

export class MailAttachment {
  serverId: string = '';
  isReference: boolean = false;
  name: string = '';
  sizeText: string = '';

  static of(name: string, sizeText: string): MailAttachment {
    const a = new MailAttachment();
    a.name = name;
    a.sizeText = sizeText;
    return a;
  }
}

export class MailItem {
  id: string = '';
  accountId: string = '';
  fromName: string = '';
  fromAddr: string = '';
  toAddr: string = '';
  subject: string = '';
  preview: string = '';
  body: string = '';
  bodyHtml: string = '';
  dateText: string = '';
  dateEpoch: number = 0;
  summary: string = '';
  category: string = '';
  inferenceClassification: string = '';
  localAiCategory: string = '';
  localAiFocus: string = '';
  localAiSummary: string = '';
  localAiTodo: string = '';
  localAiAnalyzed: boolean = false;
  folder: string = 'inbox';
  isRead: boolean = false;
  isStarred: boolean = false;
  hasAttachment: boolean = false;
  attachments: MailAttachment[] = [];
  uid: number = 0;
  serverId: string = '';

  static of(id: string, accountId: string, fromName: string, fromAddr: string,
    subject: string, body: string, dateText: string, summary: string,
    category: string, isRead: boolean, isStarred: boolean,
    attachments: MailAttachment[], folderIn?: string): MailItem {
    const m = new MailItem();
    m.id = id;
    m.accountId = accountId;
    m.fromName = fromName;
    m.fromAddr = fromAddr;
    m.subject = subject;
    m.body = body;
    m.preview = body.length > 42 ? `${body.substring(0, 42)}...` : body;
    m.dateText = dateText;
    m.summary = summary;
    m.category = category;
    m.folder = folderIn ?? 'inbox';
    m.isRead = isRead;
    m.isStarred = isStarred;
    m.hasAttachment = attachments.length > 0;
    m.attachments = attachments;
    return m;
  }
}

export class MailAccount {
  id: string = '';
  address: string = '';
  displayName: string = '';
  avatarPixelMap: image.PixelMap | null = null;
  avatarChecked: boolean = false;
  providerLabel: string = '';
  color: string = '#3478F6';
  unreadCount: number = 0;
  isActive: boolean = false;
  providerKey: string = '';
  imapServer: string = '';
  imapPort: number = 993;
  smtpServer: string = '';
  smtpPort: number = 465;
  isReal: boolean = false;
  notifyEnabled: boolean = true;
  authType: AuthType = AuthType.Password;
  oauthProvider: string = '';

  static of(id: string, address: string, displayName: string, providerLabel: string,
    color: string, unreadCount: number, isActive: boolean): MailAccount {
    const a = new MailAccount();
    a.id = id;
    a.address = address;
    a.displayName = displayName;
    a.providerLabel = providerLabel;
    a.color = color;
    a.unreadCount = unreadCount;
    a.isActive = isActive;
    return a;
  }
}

export class FolderInfo {
  key: string = '';
  label: string = '';
  symbol: string = '';
  depth: number = 0;

  static of(key: string, label: string, symbol: string, depth: number = 0): FolderInfo {
    const f = new FolderInfo();
    f.key = key;
    f.label = label;
    f.symbol = symbol;
    f.depth = depth;
    return f;
  }
}

export class Folders {
  static readonly INBOX: string = 'inbox';
  static readonly STARRED: string = 'starred';
  static readonly SENT: string = 'sent';
  static readonly DRAFTS: string = 'drafts';
  static readonly ARCHIVE: string = 'archive';
  static readonly TRASH: string = 'trash';

  static list: FolderInfo[] = [
    FolderInfo.of('inbox', '收件箱', 'envelope'),
    FolderInfo.of('starred', '星标邮件', 'star'),
    FolderInfo.of('sent', '已发送', 'paperplane'),
    FolderInfo.of('drafts', '草稿箱', 'doc_text'),
    FolderInfo.of('archive', '已存档邮件', 'archivebox'),
    FolderInfo.of('trash', '已删除邮件', 'trash'),
  ];

  private static synced: Map<string, FolderInfo[]> = new Map<string, FolderInfo[]>();

  static setSynced(accountId: string, folders: FolderInfo[]): void {
    if (folders.length === 0) {
      Folders.synced.delete(accountId);
    } else {
      Folders.synced.set(accountId, folders);
    }
  }

  static cached(accountId: string): FolderInfo[] {
    return Folders.synced.get(accountId) ?? [];
  }

  static forAccount(accountId: string): FolderInfo[] {
    const synced: FolderInfo[] = Folders.cached(accountId);
    if (synced.length === 0) return Folders.list;
    const groups: FolderInfo[][] = [];
    for (const folder of synced) {
      if (folder.depth === 0 || groups.length === 0) groups.push([]);
      groups[groups.length - 1].push(folder);
    }
    const result: FolderInfo[] = [];
    for (const standard of Folders.list) {
      const group: FolderInfo[] | undefined = groups.find((items: FolderInfo[]): boolean => items[0].key === standard.key);
      result.push(group === undefined ? standard : group[0]);
      if (group !== undefined) result.push(...group.slice(1));
    }
    const standardKeys: Set<string> = new Set<string>(Folders.list.map((folder: FolderInfo): string => folder.key));
    for (const group of groups) {
      if (!standardKeys.has(group[0].key)) result.push(...group);
    }
    return result;
  }

  static labelOf(key: string, accountId: string = ''): string {
    const list = Folders.forAccount(accountId);
    for (let i = 0; i < list.length; i++) {
      if (list[i].key === key) {
        return list[i].label;
      }
    }
    return '邮件';
  }
}

export class ProviderPreset {
  key: string = '';
  label: string = '';
  imapServer: string = '';
  imapPort: number = 0;
  smtpServer: string = '';
  smtpPort: number = 0;
  authType: AuthType = AuthType.Password;

  static of(key: string, label: string, imapServer: string, imapPort: number,
    smtpServer: string, smtpPort: number, authType: AuthType): ProviderPreset {
    const p = new ProviderPreset();
    p.key = key;
    p.label = label;
    p.imapServer = imapServer;
    p.imapPort = imapPort;
    p.smtpServer = smtpServer;
    p.smtpPort = smtpPort;
    p.authType = authType;
    return p;
  }
}

export class MockData {
  static providers: ProviderPreset[] = [
    ProviderPreset.of('outlook', 'Microsoft 365 / Outlook', 'outlook.office365.com', 993,
      'smtp.office365.com', 587, AuthType.OAuth2)
  ];

  static accounts: MailAccount[] = [];

  static mails: MailItem[] = [];

  static findMailById(id: string): MailItem | undefined {
    const list = MockData.mails;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return list[i];
      }
    }
    return undefined;
  }

  static findAccountById(id: string): MailAccount | undefined {
    const list = MockData.accounts;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return list[i];
      }
    }
    return undefined;
  }

  static findProvider(key: string): ProviderPreset | undefined {
    const list = MockData.providers;
    for (let i = 0; i < list.length; i++) {
      if (list[i].key === key) {
        return list[i];
      }
    }
    return undefined;
  }

  static removeMail(id: string): void {
    const list = MockData.mails;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        list.splice(i, 1);
        break;
      }
    }
  }

  static trashMail(id: string): boolean {
    const m: MailItem | undefined = MockData.findMailById(id);
    if (m === undefined) {
      return false;
    }
    if (m.folder === 'trash') {
      MockData.removeMail(id);
      return true;
    }
    m.folder = 'trash';
    return false;
  }

  static removeAccount(id: string): void {
    const list = MockData.accounts;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        list.splice(i, 1);
        break;
      }
    }
    const kept: MailItem[] = [];
    for (let i = 0; i < MockData.mails.length; i++) {
      if (MockData.mails[i].accountId !== id) kept.push(MockData.mails[i]);
    }
    MockData.mails = kept;
  }

  static totalUnread(): number {
    const list = MockData.mails;
    let count = 0;
    for (let i = 0; i < list.length; i++) {
      if (!list[i].isRead) {
        count++;
      }
    }
    return count;
  }

  static accountColor(accountId: string): string {
    const acc: MailAccount | undefined = MockData.findAccountById(accountId);
    return acc?.color ?? '#3478F6';
  }

  static senderColor(sender: string): string {
    const palette: string[] = ['#7C4DFF', '#00897B', '#E76F51', '#D17B0F', '#3977D5',
      '#C44569', '#557B45', '#7655A6', '#0F8B8D', '#A64B2A'];
    let hash: number = 0;
    for (let i = 0; i < sender.length; i++) {
      hash = (hash * 31 + sender.charCodeAt(i)) | 0;
    }
    const index: number = Math.abs(hash) % palette.length;
    return palette[index];
  }

  static accountLabel(accountId: string): string {
    const acc: MailAccount | undefined = MockData.findAccountById(accountId);
    return acc?.displayName ?? '未知账户';
  }

  static avatarChar(name: string): string {
    return name.length > 0 ? name.substring(0, 1) : '#';
  }

  static mailsByFolder(folder: string, accountId: string = ''): MailItem[] {
    const list = MockData.mails;
    const result: MailItem[] = [];
    for (let i = 0; i < list.length; i++) {
      const m: MailItem = list[i];
      if (accountId.length > 0 && m.accountId !== accountId) {
        continue;
      }
      if (folder === 'starred') {
        if (m.isStarred) {
          result.push(m);
        }
      } else if (m.folder === folder) {
        result.push(m);
      }
    }
    result.sort((left: MailItem, right: MailItem): number => right.dateEpoch - left.dateEpoch);
    return result;
  }

  static folderUnread(folder: string, accountId: string = ''): number {
    const list = MockData.mails;
    let count = 0;
    for (let i = 0; i < list.length; i++) {
      const m: MailItem = list[i];
      if (accountId.length > 0 && m.accountId !== accountId) continue;
      const match: boolean = folder === 'starred' ? m.isStarred : m.folder === folder;
      if (match && !m.isRead) {
        count++;
      }
    }
    return count;
  }

  static categoryColor(category: string): string {
    if (category === '工作') {
      return '#2B5CE6';
    }
    if (category === '账单') {
      return '#F08C2E';
    }
    if (category === '社交') {
      return '#0E9F6E';
    }
    return '#8A8F9C';
  }

  static markAllRead(folder: string, accountId: string = ''): void {
    const list = MockData.mails;
    for (let i = 0; i < list.length; i++) {
      const m: MailItem = list[i];
      if (accountId.length > 0 && m.accountId !== accountId) continue;
      const match: boolean = folder === 'starred' ? m.isStarred : m.folder === folder;
      if (match) {
        m.isRead = true;
      }
    }
  }

  static setAccountActive(id: string): void {
    const list = MockData.accounts;
    for (let i = 0; i < list.length; i++) {
      list[i].isActive = list[i].id === id;
    }
  }

  static clearCaches(): number {
    const removed: number = MockData.mails.length;
    MockData.mails = [];
    return removed;
  }

  /**
   * Release builds must not ship with the a1/a2/a3 demo accounts or the mock
   * inbox. Real accounts loaded from RDB are kept. Call after AccountStore.init.
   */
  static clearDemoData(): void {
    const real: MailAccount[] = [];
    const realIds: string[] = [];
    for (let i = 0; i < MockData.accounts.length; i++) {
      if (MockData.accounts[i].isReal) {
        real.push(MockData.accounts[i]);
        realIds.push(MockData.accounts[i].id);
      }
    }
    MockData.accounts = real;
    const cached: MailItem[] = [];
    for (let i = 0; i < MockData.mails.length; i++) {
      if (realIds.indexOf(MockData.mails[i].accountId) >= 0) {
        cached.push(MockData.mails[i]);
      }
    }
    MockData.mails = cached;
  }


  static removeMissingFolderMails(accountId: string, previous: FolderInfo[], folders: FolderInfo[]): void {
    const retained: Set<string> = new Set<string>(folders.map((folder: FolderInfo): string => folder.key));
    const removed: Set<string> = new Set<string>();
    for (const folder of previous) {
      if (!retained.has(folder.key) && folder.key !== Folders.STARRED) removed.add(folder.key);
    }
    MockData.mails = MockData.mails.filter((mail: MailItem): boolean =>
      mail.accountId !== accountId || mail.serverId.length === 0 || !removed.has(mail.folder));
  }

  static replaceFolderMails(accountId: string, folder: string, mails: MailItem[], startedAt: number): void {
    const ids: Set<string> = new Set<string>(mails.map((mail: MailItem): string => mail.id));
    const kept: MailItem[] = [];
    for (const old of MockData.mails) {
      if (old.accountId !== accountId || (!ids.has(old.id) &&
        (old.folder !== folder ||
          (old.serverId.length === 0 && (old.folder === Folders.DRAFTS || old.dateEpoch >= startedAt))))) {
        kept.push(old);
      }
    }
    for (let i = 0; i < mails.length; i++) {
      kept.push(mails[i]);
    }
    MockData.mails = kept;
  }
}
