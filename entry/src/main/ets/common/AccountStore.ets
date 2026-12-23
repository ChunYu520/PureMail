import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { AuthType, FolderInfo, Folders, MailAccount, MailAttachment, MailItem, MockData } from '../model/MailModels';
import { HuksCrypto } from './HuksCrypto';
import { OAuthToken } from './oauth/OAuthModels';
import { OutgoingMail } from './mail/OutgoingMail';

export class AccountStore {
  private static store: relationalStore.RdbStore | null = null;
  private static initPromise: Promise<void> | null = null;
  private static uiCachePromise: Promise<void> | null = null;

  static get hasUiCache(): boolean {
    return AccountStore.uiCachePromise !== null;
  }

  static init(context: common.Context, initializeUiCache: boolean = true): Promise<void> {
    if (AccountStore.initPromise === null) {
      AccountStore.initPromise = AccountStore.doInit(context).catch((error: Error): never => {
        AccountStore.initPromise = null;
        throw error;
      });
    }
    if (!initializeUiCache) return AccountStore.initPromise;
    if (AccountStore.uiCachePromise === null) {
      AccountStore.uiCachePromise = AccountStore.initPromise.then(async (): Promise<void> => {
        await AccountStore.loadIntoMock();
        await AccountStore.loadCachedMails();
        await AccountStore.loadCachedFolders();
      }).catch((error: Error): never => {
        AccountStore.uiCachePromise = null;
        throw error;
      });
    }
    return AccountStore.uiCachePromise;
  }

  private static async doInit(context: common.Context): Promise<void> {
    const config: relationalStore.StoreConfig = {
      name: 'puremail.db',
      securityLevel: relationalStore.SecurityLevel.S2
    };
    const db: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await db.executeSql(`CREATE TABLE IF NOT EXISTS account (
      id TEXT PRIMARY KEY,
      address TEXT NOT NULL,
      display_name TEXT,
      provider_key TEXT,
      provider_label TEXT,
      imap_server TEXT,
      imap_port INTEGER,
      smtp_server TEXT,
      smtp_port INTEGER,
      color TEXT,
      credential TEXT,
      notify_enabled INTEGER,
      is_active INTEGER,
      auth_type INTEGER DEFAULT 0,
      oauth_provider TEXT DEFAULT '',
      created_at INTEGER)`);
    await db.executeSql(`CREATE TABLE IF NOT EXISTS account_avatar (
      account_id TEXT PRIMARY KEY,
      data BLOB NOT NULL)`);
    // Migration for databases created by 1.0.0. ALTER TABLE throws when the
    // column already exists, which is expected and safe to ignore.
    await AccountStore.addColumnIfMissing(db, 'account', 'auth_type INTEGER DEFAULT 0');
    await AccountStore.addColumnIfMissing(db, 'account', "oauth_provider TEXT DEFAULT ''");
    await db.executeSql(`CREATE TABLE IF NOT EXISTS oauth_token (
      account_id TEXT PRIMARY KEY,
      provider TEXT,
      access_token TEXT,
      refresh_token TEXT,
      expires_at INTEGER,
      scope TEXT,
      token_type TEXT,
      updated_at INTEGER)`);
    await db.executeSql(`CREATE TABLE IF NOT EXISTS cached_mail (
      id TEXT PRIMARY KEY, account_id TEXT NOT NULL, folder TEXT NOT NULL, uid INTEGER, server_id TEXT,
      from_name TEXT, from_addr TEXT, to_addr TEXT, subject TEXT, preview TEXT, body TEXT, date_text TEXT,
      body_html TEXT, date_epoch INTEGER, summary TEXT, category TEXT, inference_classification TEXT DEFAULT '',
      is_read INTEGER, is_starred INTEGER,
      has_attachment INTEGER, attachments TEXT)`);
    await AccountStore.addColumnIfMissing(db, 'cached_mail', 'body_html TEXT');
    await AccountStore.addColumnIfMissing(db, 'cached_mail', "inference_classification TEXT DEFAULT ''");
    await db.executeSql('CREATE INDEX IF NOT EXISTS cached_mail_account_folder ON cached_mail(account_id, folder)');
    await db.executeSql('CREATE TABLE IF NOT EXISTS cached_folders (account_id TEXT PRIMARY KEY, folders TEXT NOT NULL)');
    await db.executeSql('CREATE TABLE IF NOT EXISTS inbox_sync_state (account_id TEXT PRIMARY KEY, latest INTEGER NOT NULL)');
    await db.executeSql('CREATE TABLE IF NOT EXISTS compose_draft (account_id TEXT PRIMARY KEY, contents TEXT NOT NULL)');
    AccountStore.store = db;
  }

  private static async addColumnIfMissing(db: relationalStore.RdbStore, table: string,
    definition: string): Promise<void> {
    try {
      await db.executeSql(`ALTER TABLE ${table} ADD COLUMN ${definition}`);
    } catch (error) {
      // Duplicate column name: the database was already migrated.
      console.info(`PureMail migration skip ${table} ${definition}`);
    }
  }

  static async loadIntoMock(loadAvatars: boolean = true): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      return;
    }
    const avatarRows: Map<string, Uint8Array> = new Map<string, Uint8Array>();
    if (loadAvatars) {
      const avatarResult: relationalStore.ResultSet = await db.query(
        new relationalStore.RdbPredicates('account_avatar'));
      while (avatarResult.goToNextRow()) {
        avatarRows.set(avatarResult.getString(avatarResult.getColumnIndex('account_id')),
          avatarResult.getBlob(avatarResult.getColumnIndex('data')));
      }
      avatarResult.close();
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account');
    predicates.orderByAsc('created_at');
    const rs: relationalStore.ResultSet = await db.query(predicates);
    while (rs.goToNextRow()) {
      const id: string = rs.getString(rs.getColumnIndex('id'));
      const acc: MailAccount = new MailAccount();
      acc.id = id;
      acc.address = rs.getString(rs.getColumnIndex('address'));
      acc.displayName = rs.getString(rs.getColumnIndex('display_name'));
      acc.providerKey = rs.getString(rs.getColumnIndex('provider_key'));
      acc.providerLabel = rs.getString(rs.getColumnIndex('provider_label'));
      acc.imapServer = rs.getString(rs.getColumnIndex('imap_server'));
      acc.imapPort = rs.getLong(rs.getColumnIndex('imap_port'));
      acc.smtpServer = rs.getString(rs.getColumnIndex('smtp_server'));
      acc.smtpPort = rs.getLong(rs.getColumnIndex('smtp_port'));
      acc.color = rs.getString(rs.getColumnIndex('color'));
      acc.notifyEnabled = rs.getLong(rs.getColumnIndex('notify_enabled')) === 1;
      acc.isActive = rs.getLong(rs.getColumnIndex('is_active')) === 1;
      const authIndex: number = rs.getColumnIndex('auth_type');
      acc.authType = authIndex >= 0 && rs.getLong(authIndex) === 1 ? AuthType.OAuth2 : AuthType.Password;
      const providerIndex: number = rs.getColumnIndex('oauth_provider');
      acc.oauthProvider = providerIndex >= 0 ? rs.getString(providerIndex).trim() : '';
      if (acc.oauthProvider.length === 0) {
        if (acc.providerKey === 'outlook') {
          acc.oauthProvider = 'microsoft';
        }
      }
      // The product now supports Microsoft OAuth only. Keep legacy non-
      // Microsoft rows untouched in RDB, but do not expose or sync them.
      // Keep old Outlook rows visible so users can remove and re-add them with OAuth.
      if (acc.providerKey !== 'outlook' &&
        (acc.authType !== AuthType.OAuth2 || acc.oauthProvider !== 'microsoft')) {
        continue;
      }
      acc.isReal = true;
      const avatarBytes: Uint8Array | undefined = avatarRows.get(id);
      if (avatarBytes !== undefined && avatarBytes.length > 0) {
        try {
          const avatarBuffer: ArrayBuffer = avatarBytes.buffer.slice(
            avatarBytes.byteOffset, avatarBytes.byteOffset + avatarBytes.byteLength) as ArrayBuffer;
          const source: image.ImageSource = image.createImageSource(avatarBuffer);
          try {
            acc.avatarPixelMap = await source.createPixelMap();
          } finally {
            await source.release();
          }
        } catch (error) {
          console.info(`PureMail cached account avatar restore failed: ${error}`);
        }
      }
      if (MockData.findAccountById(id) === undefined) {
        MockData.accounts.push(acc);
      }
    }
    rs.close();
    if (!loadAvatars) return;
    let activeCount: number = 0;
    let firstId: string = '';
    let activeId: string = '';
    for (let i = 0; i < MockData.accounts.length; i++) {
      if (!MockData.accounts[i].isReal) continue;
      if (firstId.length === 0) firstId = MockData.accounts[i].id;
      if (MockData.accounts[i].isActive) {
        activeCount++;
        if (activeId.length === 0) activeId = MockData.accounts[i].id;
      }
    }
    if (firstId.length > 0 && activeCount !== 1) {
      await AccountStore.setActive(activeCount === 0 ? firstId : activeId);
      MockData.setAccountActive(activeCount === 0 ? firstId : activeId);
    }
  }

  static async saveProfilePhoto(accountId: string, bytes: ArrayBuffer): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null || bytes.byteLength === 0) return;
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account_avatar');
    predicates.equalTo('account_id', accountId);
    await db.delete(predicates);
    const data: Uint8Array = new Uint8Array(bytes.slice(0));
    const bucket: relationalStore.ValuesBucket = { 'account_id': accountId, 'data': data };
    await db.insert('account_avatar', bucket);
  }

  static async readComposeDraft(accountId: string): Promise<OutgoingMail | null> {
    const db = AccountStore.store;
    if (db === null) return null;
    const filter = new relationalStore.RdbPredicates('compose_draft');
    filter.equalTo('account_id', accountId);
    const result = await db.query(filter, ['contents']);
    try {
      return result.goToFirstRow() ? JSON.parse(result.getString(0)) as OutgoingMail : null;
    } finally {
      result.close();
    }
  }

  static async saveComposeDraft(accountId: string, mail: OutgoingMail): Promise<void> {
    const db = AccountStore.store;
    if (db === null) throw new Error('账户存储尚未初始化');
    await db.executeSql('INSERT OR REPLACE INTO compose_draft (account_id, contents) VALUES (?, ?)',
      [accountId, JSON.stringify(mail)]);
  }

  static async removeComposeDraft(accountId: string): Promise<void> {
    const db = AccountStore.store;
    if (db === null) return;
    await db.executeSql('DELETE FROM compose_draft WHERE account_id = ?', [accountId]);
  }

  private static mailBucket(mail: MailItem): relationalStore.ValuesBucket {
    return {
      'id': mail.id, 'account_id': mail.accountId, 'folder': mail.folder, 'uid': mail.uid,
      'server_id': mail.serverId, 'from_name': mail.fromName, 'from_addr': mail.fromAddr,
      'to_addr': mail.toAddr, 'subject': mail.subject, 'preview': mail.preview, 'body': mail.body,
      'body_html': mail.bodyHtml,
      'date_text': mail.dateText, 'date_epoch': mail.dateEpoch, 'summary': mail.summary,
      'category': mail.category, 'inference_classification': mail.inferenceClassification,
      'is_read': mail.isRead ? 1 : 0, 'is_starred': mail.isStarred ? 1 : 0,
      'has_attachment': mail.hasAttachment ? 1 : 0, 'attachments': JSON.stringify(mail.attachments)
    };
  }

  static async loadCachedMails(inboxOnly: boolean = false): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) return;
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
    if (inboxOnly) predicates.equalTo('folder', Folders.INBOX);
    predicates.orderByDesc('date_epoch');
    const rs: relationalStore.ResultSet = await db.query(predicates);
    const mails: MailItem[] = [];
    while (rs.goToNextRow()) {
      const mail: MailItem = new MailItem();
      mail.id = rs.getString(rs.getColumnIndex('id'));
      mail.accountId = rs.getString(rs.getColumnIndex('account_id'));
      mail.folder = rs.getString(rs.getColumnIndex('folder'));
      mail.uid = rs.getLong(rs.getColumnIndex('uid'));
      mail.serverId = rs.getString(rs.getColumnIndex('server_id'));
      mail.fromName = rs.getString(rs.getColumnIndex('from_name'));
      mail.fromAddr = rs.getString(rs.getColumnIndex('from_addr'));
      mail.toAddr = rs.getString(rs.getColumnIndex('to_addr'));
      mail.subject = rs.getString(rs.getColumnIndex('subject'));
      mail.preview = rs.getString(rs.getColumnIndex('preview'));
      mail.body = rs.getString(rs.getColumnIndex('body'));
      const bodyHtmlIndex: number = rs.getColumnIndex('body_html');
      mail.bodyHtml = bodyHtmlIndex >= 0 ? rs.getString(bodyHtmlIndex) : '';
      mail.dateText = rs.getString(rs.getColumnIndex('date_text'));
      mail.dateEpoch = rs.getLong(rs.getColumnIndex('date_epoch'));
      mail.summary = rs.getString(rs.getColumnIndex('summary'));
      mail.category = rs.getString(rs.getColumnIndex('category'));
      const classificationIndex: number = rs.getColumnIndex('inference_classification');
      mail.inferenceClassification = classificationIndex >= 0 ? rs.getString(classificationIndex) : '';
      mail.isRead = rs.getLong(rs.getColumnIndex('is_read')) === 1;
      mail.isStarred = rs.getLong(rs.getColumnIndex('is_starred')) === 1;
      mail.hasAttachment = rs.getLong(rs.getColumnIndex('has_attachment')) === 1;
      try {
        mail.attachments = JSON.parse(rs.getString(rs.getColumnIndex('attachments'))) as MailAttachment[];
      } catch (error) {
        mail.attachments = [];
      }
      mails.push(mail);
    }
    rs.close();
    const visible: MailItem[] = [];
    for (let i = 0; i < mails.length; i++) {
      const account: MailAccount | undefined = MockData.findAccountById(mails[i].accountId);
      if (account !== undefined && account.isReal &&
        (account.oauthProvider === 'microsoft' || account.providerKey === 'outlook')) {
        visible.push(mails[i]);
      }
    }
    if (!inboxOnly || !AccountStore.hasUiCache) MockData.mails = visible;
  }

  private static async loadCachedFolders(): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) return;
    const rows: relationalStore.ResultSet = await db.query(new relationalStore.RdbPredicates('cached_folders'));
    try {
      while (rows.goToNextRow()) {
        const accountId: string = rows.getString(rows.getColumnIndex('account_id'));
        const folders: FolderInfo[] = JSON.parse(rows.getString(rows.getColumnIndex('folders'))) as FolderInfo[];
        Folders.setSynced(accountId, folders);
      }
    } finally {
      rows.close();
    }
  }

  private static accountExists(tx: relationalStore.Transaction, accountId: string): boolean {
    const account: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account');
    account.equalTo('id', accountId);
    const rows: relationalStore.ResultSet = tx.querySync(account, ['id']);
    try {
      return rows.goToNextRow();
    } finally {
      rows.close();
    }
  }

  static async saveFolderList(accountId: string, folders: FolderInfo[]): Promise<boolean> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) throw new Error('AccountStore not initialized');
    const tx: relationalStore.Transaction = await db.createTransaction();
    try {
      if (!AccountStore.accountExists(tx, accountId)) {
        await tx.rollback();
        return false;
      }
      const rows: relationalStore.ResultSet = tx.querySync(
        new relationalStore.RdbPredicates('cached_folders').equalTo('account_id', accountId));
      let previous: FolderInfo[] = [];
      try {
        if (rows.goToNextRow()) previous = JSON.parse(rows.getString(rows.getColumnIndex('folders'))) as FolderInfo[];
      } finally {
        rows.close();
      }
      const current: Set<string> = new Set<string>(folders.map((folder: FolderInfo): string => folder.key));
      for (const folder of previous) {
        if (!current.has(folder.key)) {
          tx.executeSync('DELETE FROM cached_mail WHERE account_id = ? AND folder = ? ' +
            "AND COALESCE(server_id, '') <> ''", [accountId, folder.key]);
        }
      }
      await tx.insert('cached_folders', { 'account_id': accountId, 'folders': JSON.stringify(folders) },
        relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      await tx.commit();
      return true;
    } catch (error) {
      await tx.rollback();
      throw new Error('保存邮箱目录失败：' + error);
    }
  }

  static async replaceFolderCache(accountId: string, folder: string, mails: MailItem[],
    startedAt: number): Promise<number | null> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) throw new Error('AccountStore not initialized');
    const tx: relationalStore.Transaction = await db.createTransaction();
    try {
      if (!AccountStore.accountExists(tx, accountId)) {
        await tx.rollback();
        return null;
      }
      const newUnread: number = folder === Folders.INBOX ?
        await AccountStore.recordInboxSync(tx, accountId, mails, startedAt) : 0;
      tx.executeSync("DELETE FROM cached_mail WHERE account_id = ? AND folder = ? AND " +
        "(COALESCE(server_id, '') <> '' OR (folder <> 'drafts' AND date_epoch < ?))",
        [accountId, folder, startedAt]);
      const batch: relationalStore.ValuesBucket[] = [];
      const keys: string[] = [];
      for (const mail of mails) {
        keys.push(mail.id);
        batch.push(AccountStore.mailBucket(mail));
        if (batch.length === 100) {
          await AccountStore.insertFolderBatch(tx, keys, batch);
          keys.length = 0;
          batch.length = 0;
        }
      }
      if (batch.length > 0) await AccountStore.insertFolderBatch(tx, keys, batch);
      await tx.commit();
      return newUnread;
    } catch (error) {
      await tx.rollback();
      throw new Error('保存邮件缓存失败：' + error);
    }
  }

  private static async recordInboxSync(tx: relationalStore.Transaction, accountId: string, mails: MailItem[],
    startedAt: number): Promise<number> {
    const state = new relationalStore.RdbPredicates('inbox_sync_state').equalTo('account_id', accountId);
    const stored: relationalStore.ResultSet = tx.querySync(state, ['latest']);
    let latest: number = 0;
    try {
      if (stored.goToNextRow()) latest = stored.getLong(0);
    } finally {
      stored.close();
    }

    const inbox = new relationalStore.RdbPredicates('cached_mail').equalTo('account_id', accountId)
      .equalTo('folder', Folders.INBOX).greaterThanOrEqualTo('date_epoch', latest);
    const previous: relationalStore.ResultSet = tx.querySync(inbox, ['id', 'date_epoch']);
    const previousIds: Set<string> = new Set<string>();
    try {
      while (previous.goToNextRow()) {
        previousIds.add(previous.getString(0));
        latest = Math.max(latest, previous.getLong(1));
      }
    } finally {
      previous.close();
    }

    let newUnread: number = 0;
    let nextLatest: number = latest;
    for (const mail of mails) {
      nextLatest = Math.max(nextLatest, mail.dateEpoch);
      if (latest > 0 && !mail.isRead && mail.dateEpoch >= latest && !previousIds.has(mail.id)) newUnread++;
    }
    // An initial empty inbox still establishes a baseline for the next sync.
    await tx.insert('inbox_sync_state', { 'account_id': accountId, 'latest': nextLatest || startedAt },
      relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
    return newUnread;
  }

  private static async insertFolderBatch(tx: relationalStore.Transaction, ids: string[],
    batch: relationalStore.ValuesBucket[]): Promise<void> {
    const existing: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
    existing.in('id', ids);
    tx.deleteSync(existing);
    await tx.batchInsert('cached_mail', batch);
  }

  static async saveMovedMail(previousId: string, mail: MailItem): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) throw new Error('AccountStore not initialized');
    const tx: relationalStore.Transaction = await db.createTransaction();
    try {
      if (!AccountStore.accountExists(tx, mail.accountId)) {
        await tx.rollback();
        return;
      }
      const previous: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
      previous.equalTo('id', previousId);
      tx.deleteSync(previous);
      await tx.insert('cached_mail', AccountStore.mailBucket(mail), relationalStore.ConflictResolution.ON_CONFLICT_REPLACE);
      await tx.commit();
    } catch (error) {
      await tx.rollback();
      throw new Error('更新已移动邮件失败：' + error);
    }
  }

  static async saveCachedMail(mail: MailItem): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) throw new Error('AccountStore not initialized');
    db.beginTransaction();
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
      predicates.equalTo('id', mail.id);
      await db.delete(predicates);
      await db.insert('cached_mail', AccountStore.mailBucket(mail));
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`保存邮件失败：${error}`);
    }
  }

  static async deleteCachedMail(id: string): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) return;
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
    predicates.equalTo('id', id);
    await db.delete(predicates);
  }

  static async clearMailCache(): Promise<number> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) return 0;
    const rs: relationalStore.ResultSet = await db.query(new relationalStore.RdbPredicates('cached_mail'));
    const count: number = rs.rowCount;
    rs.close();
    await db.delete(new relationalStore.RdbPredicates('cached_mail'));
    MockData.mails = [];
    return count;
  }

  static async addAccount(acc: MailAccount, credential: string): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      throw new Error('AccountStore not initialized');
    }
    const encrypted: string = credential.length > 0 ? await HuksCrypto.encrypt(credential) : '';
    const bucket: relationalStore.ValuesBucket = {
      'id': acc.id,
      'address': acc.address,
      'display_name': acc.displayName,
      'provider_key': acc.providerKey,
      'provider_label': acc.providerLabel,
      'imap_server': acc.imapServer,
      'imap_port': acc.imapPort,
      'smtp_server': acc.smtpServer,
      'smtp_port': acc.smtpPort,
      'color': acc.color,
      'credential': encrypted,
      'notify_enabled': acc.notifyEnabled ? 1 : 0,
      'is_active': acc.isActive ? 1 : 0,
      'auth_type': acc.authType === AuthType.OAuth2 ? 1 : 0,
      'oauth_provider': acc.oauthProvider,
      'created_at': Date.now()
    };
    db.beginTransaction();
    try {
      if (acc.isActive) {
        await db.update({ 'is_active': 0 }, new relationalStore.RdbPredicates('account'));
      }
      await db.insert('account', bucket);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`保存账户失败：${error}`);
    }
  }

  /**
   * Inserts an OAuth account and its encrypted tokens in a single transaction.
   * The account row never stores the access/refresh token in the credential
   * column; tokens live in oauth_token so they can be refreshed separately.
   */
  static async addOAuthAccount(acc: MailAccount, token: OAuthToken): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      throw new Error('AccountStore not initialized');
    }
    const encryptedAccess: string = await HuksCrypto.encrypt(token.accessToken);
    const encryptedRefresh: string = token.refreshToken.length > 0 ?
      await HuksCrypto.encrypt(token.refreshToken) : '';
    const accountBucket: relationalStore.ValuesBucket = {
      'id': acc.id,
      'address': acc.address,
      'display_name': acc.displayName,
      'provider_key': acc.providerKey,
      'provider_label': acc.providerLabel,
      'imap_server': acc.imapServer,
      'imap_port': acc.imapPort,
      'smtp_server': acc.smtpServer,
      'smtp_port': acc.smtpPort,
      'color': acc.color,
      'credential': '',
      'notify_enabled': acc.notifyEnabled ? 1 : 0,
      'is_active': acc.isActive ? 1 : 0,
      'auth_type': 1,
      'oauth_provider': acc.oauthProvider,
      'created_at': Date.now()
    };
    const tokenBucket: relationalStore.ValuesBucket = {
      'account_id': acc.id,
      'provider': token.provider,
      'access_token': encryptedAccess,
      'refresh_token': encryptedRefresh,
      'expires_at': token.expiresAt,
      'scope': token.scope,
      'token_type': token.tokenType,
      'updated_at': Date.now()
    };
    db.beginTransaction();
    try {
      if (acc.isActive) {
        await db.update({ 'is_active': 0 }, new relationalStore.RdbPredicates('account'));
      }
      await db.insert('account', accountBucket);
      await db.insert('oauth_token', tokenBucket);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`${error}`);
    }
  }

  /** Replaces a legacy password account with Microsoft OAuth credentials. */
  static async upgradeAccountToOAuth(acc: MailAccount, token: OAuthToken): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) throw new Error('AccountStore not initialized');
    const encryptedAccess: string = await HuksCrypto.encrypt(token.accessToken);
    const encryptedRefresh: string = token.refreshToken.length > 0 ?
      await HuksCrypto.encrypt(token.refreshToken) : '';
    const accountPredicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('account');
    accountPredicates.equalTo('id', acc.id);
    const tokenPredicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('oauth_token');
    tokenPredicates.equalTo('account_id', acc.id);
    const tokenBucket: relationalStore.ValuesBucket = {
      'account_id': acc.id,
      'provider': token.provider,
      'access_token': encryptedAccess,
      'refresh_token': encryptedRefresh,
      'expires_at': token.expiresAt,
      'scope': token.scope,
      'token_type': token.tokenType,
      'updated_at': Date.now()
    };
    db.beginTransaction();
    try {
      await db.update({
        'display_name': acc.displayName,
        'provider_key': acc.providerKey,
        'provider_label': acc.providerLabel,
        'credential': '',
        'auth_type': 1,
        'oauth_provider': 'microsoft',
        'is_active': acc.isActive ? 1 : 0
      }, accountPredicates);
      await db.delete(tokenPredicates);
      await db.insert('oauth_token', tokenBucket);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`升级账户登录方式失败：${error}`);
    }
  }

  static async deleteAccount(id: string): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      return;
    }
    db.beginTransaction();
    try {
      const mailPredicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_mail');
      mailPredicates.equalTo('account_id', id);
      await db.delete(mailPredicates);
      const folders: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('cached_folders');
      folders.equalTo('account_id', id);
      await db.delete(folders);
      await db.executeSql('DELETE FROM inbox_sync_state WHERE account_id = ?', [id]);
      const tokenPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('oauth_token');
      tokenPredicates.equalTo('account_id', id);
      await db.delete(tokenPredicates);
      const avatarPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('account_avatar');
      avatarPredicates.equalTo('account_id', id);
      await db.delete(avatarPredicates);
      await AccountStore.removeComposeDraft(id);
      const accountPredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('account');
      accountPredicates.equalTo('id', id);
      await db.delete(accountPredicates);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`${error}`);
    }
    const removedAccount: MailAccount | undefined = MockData.findAccountById(id);
    const removedWasActive: boolean = removedAccount !== undefined && removedAccount.isActive;
    MockData.removeAccount(id);
    Folders.setSynced(id, []);
    let activeFound: boolean = false;
    for (let i = 0; i < MockData.accounts.length; i++) {
      if (MockData.accounts[i].isActive) activeFound = true;
    }
    if ((removedWasActive || !activeFound) && MockData.accounts.length > 0) {
      await AccountStore.setActive(MockData.accounts[0].id);
      MockData.setAccountActive(MockData.accounts[0].id);
    }
  }

  static async saveOAuthToken(accountId: string, token: OAuthToken): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      throw new Error('AccountStore not initialized');
    }
    if (token.accessToken.length === 0) {
      throw new Error('OAuth access token is empty');
    }
    const encryptedAccess: string = await HuksCrypto.encrypt(token.accessToken);
    const encryptedRefresh: string = token.refreshToken.length > 0 ?
      await HuksCrypto.encrypt(token.refreshToken) : '';
    const bucket: relationalStore.ValuesBucket = {
      'account_id': accountId,
      'provider': token.provider,
      'access_token': encryptedAccess,
      'refresh_token': encryptedRefresh,
      'expires_at': token.expiresAt,
      'scope': token.scope,
      'token_type': token.tokenType,
      'updated_at': Date.now()
    };
    db.beginTransaction();
    try {
      const predicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('oauth_token');
      predicates.equalTo('account_id', accountId);
      await db.delete(predicates);
      await db.insert('oauth_token', bucket);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`${error}`);
    }
  }

  static async getOAuthToken(accountId: string): Promise<OAuthToken | null> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      return null;
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('oauth_token');
    predicates.equalTo('account_id', accountId);
    const rs: relationalStore.ResultSet = await db.query(predicates);
    if (!rs.goToNextRow()) {
      rs.close();
      return null;
    }
    const token: OAuthToken = new OAuthToken();
    try {
      token.accessToken = await HuksCrypto.decrypt(rs.getString(rs.getColumnIndex('access_token')));
      const refresh: string = rs.getString(rs.getColumnIndex('refresh_token'));
      token.refreshToken = refresh.length > 0 ? await HuksCrypto.decrypt(refresh) : '';
    } catch (error) {
      // HUKS keys do not survive every debug reinstall. Treat an undecryptable
      // token as expired so the UI can ask for a fresh authorization instead of
      // surfacing a raw 401.
      console.info(`PureMail oauth token decrypt failed: ${error}`);
      rs.close();
      return null;
    }
    token.expiresAt = rs.getLong(rs.getColumnIndex('expires_at'));
    token.scope = rs.getString(rs.getColumnIndex('scope'));
    token.tokenType = rs.getString(rs.getColumnIndex('token_type'));
    token.provider = rs.getString(rs.getColumnIndex('provider'));
    rs.close();
    return token;
  }

  static async clearOAuthToken(accountId: string): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      return;
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('oauth_token');
    predicates.equalTo('account_id', accountId);
    await db.delete(predicates);
  }

  static async setNotifyEnabled(id: string, enabled: boolean): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      throw new Error('账户存储尚未就绪');
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account');
    predicates.equalTo('id', id);
    const bucket: relationalStore.ValuesBucket = {
      'notify_enabled': enabled ? 1 : 0
    };
    if (await db.update(bucket, predicates) !== 1) throw new Error('未找到邮箱账户');
  }

  static async setActive(id: string): Promise<void> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      return;
    }
    db.beginTransaction();
    try {
      await db.update({ 'is_active': 0 }, new relationalStore.RdbPredicates('account'));
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account');
      predicates.equalTo('id', id);
      await db.update({ 'is_active': 1 }, predicates);
      db.commit();
    } catch (error) {
      db.rollBack();
      throw new Error(`切换账户失败：${error}`);
    }
  }

  static async getCredential(id: string): Promise<string> {
    const db: relationalStore.RdbStore | null = AccountStore.store;
    if (db === null) {
      throw new Error('AccountStore not initialized');
    }
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('account');
    predicates.equalTo('id', id);
    const rs: relationalStore.ResultSet = await db.query(predicates);
    let stored: string = '';
    if (rs.goToNextRow()) {
      stored = rs.getString(rs.getColumnIndex('credential'));
    }
    rs.close();
    if (stored.length === 0) {
      throw new Error('账户凭证不存在');
    }
    return HuksCrypto.decrypt(stored);
  }

  static realAccounts(): MailAccount[] {
    const result: MailAccount[] = [];
    for (let i = 0; i < MockData.accounts.length; i++) {
      if (MockData.accounts[i].isReal) {
        result.push(MockData.accounts[i]);
      }
    }
    return result;
  }
}
