import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { FolderInfo, Folders, MailAttachment, MailItem } from '../../model/MailModels';
import { OutgoingAttachment, OutgoingMail } from './OutgoingMail';

interface GraphEmailAddress {
  name?: string;
  address?: string;
}

interface GraphRecipient {
  emailAddress?: GraphEmailAddress;
}

interface GraphFileAttachment {
  '@odata.type': string;
  name: string;
  contentType: string;
  contentBytes: string;
}

interface GraphOutgoingMessage {
  subject: string;
  body: GraphBody;
  toRecipients: GraphRecipient[];
  ccRecipients?: GraphRecipient[];
  bccRecipients?: GraphRecipient[];
  attachments?: GraphFileAttachment[];
}

interface GraphOutgoingRequest {
  message: GraphOutgoingMessage;
  saveToSentItems: boolean;
}

interface GraphBody {
  contentType?: string;
  content?: string;
}

interface GraphFlag {
  flagStatus?: string;
}

interface GraphAttachment {
  id?: string;
  name?: string;
  size?: number;
  contentType?: string;
  contentBytes?: string;
  contentId?: string;
  isInline?: boolean;
}

interface GraphAttachmentList {
  value?: GraphAttachment[];
}

interface GraphMessage {
  id?: string;
  subject?: string;
  from?: GraphRecipient;
  toRecipients?: GraphRecipient[];
  ccRecipients?: GraphRecipient[];
  receivedDateTime?: string;
  sentDateTime?: string;
  lastModifiedDateTime?: string;
  isRead?: boolean;
  hasAttachments?: boolean;
  bodyPreview?: string;
  body?: GraphBody;
  flag?: GraphFlag;
  inferenceClassification?: string;
}

interface GraphPage<T> {
  value: T[];
}

interface GraphFolder {
  id: string;
  displayName: string;
  childFolderCount: number;
}

export class GraphFolderTarget {
  id: string;
  info: FolderInfo;

  constructor(id: string, info: FolderInfo) {
    this.id = id;
    this.info = info;
  }
}

interface GraphErrorDetail {
  code?: string;
  message?: string;
}

interface GraphErrorBody {
  error?: GraphErrorDetail;
}

/**
 * Outlook.com / Microsoft 365 mail through Microsoft Graph.
 *
 * All supported accounts use Graph so personal Outlook.com mailboxes and
 * Exchange Online mailboxes follow the same API path. Tenant policy can still
 * restrict delegated Graph permissions.
 */
export class GraphMailService {
  private static readonly BASE: string = 'https://graph.microsoft.com/v1.0';
  private static readonly MAX_ATTACHMENT_BYTES: number = 100 * 1024 * 1024;

  static async test(accessToken: string): Promise<void> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(
        `${GraphMailService.BASE}/me/mailFolders/inbox/messages?$top=1&$select=id`, {
          method: http.RequestMethod.GET,
          header: {
            'Authorization': `Bearer ${accessToken}`,
            'Accept': 'application/json'
          },
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 20000,
          readTimeout: 20000,
          usingCache: false
        });
      if (response.responseCode !== 200) {
        throw new Error(GraphMailService.errorText(response));
      }
    } finally {
      request.destroy();
    }
  }

  static async fetchProfilePhoto(accessToken: string): Promise<image.PixelMap | null> {
    const bytes: ArrayBuffer | null = await GraphMailService.fetchProfilePhotoBytes(accessToken);
    if (bytes === null) return null;
    const source: image.ImageSource = image.createImageSource(bytes);
    try {
      return await source.createPixelMap();
    } finally {
      await source.release();
    }
  }

  static async fetchProfilePhotoBytes(accessToken: string): Promise<ArrayBuffer | null> {
    const sized: ArrayBuffer | null = await GraphMailService.requestProfilePhoto(accessToken,
      '/me/photos/64x64/$value', true);
    return sized ?? GraphMailService.requestProfilePhoto(accessToken, '/me/photo/$value', false);
  }

  private static async requestProfilePhoto(accessToken: string, path: string,
    allowUnsupportedSize: boolean): Promise<ArrayBuffer | null> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(
        GraphMailService.BASE + path, {
          method: http.RequestMethod.GET,
          header: {
            'Authorization': `Bearer ${accessToken}`,
            'Accept': '*/*'
          },
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          connectTimeout: 10000,
          readTimeout: 10000,
          usingCache: false
        });
      if (response.responseCode === 404 || (allowUnsupportedSize && response.responseCode === 400)) return null;
      if (response.responseCode !== 200) {
        throw new Error('Microsoft Graph profile photo HTTP ' + response.responseCode);
      }
      const bytes: ArrayBuffer = response.result as ArrayBuffer;
      if (bytes.byteLength === 0) return null;
      return bytes;
    } finally {
      request.destroy();
    }
  }

  private static async getJson(url: string, accessToken: string, optional: boolean = false): Promise<string> {
    if (!url.startsWith(GraphMailService.BASE + '/')) throw new Error('无效的 Microsoft Graph 分页地址');
    const response = await GraphMailService.read(url, accessToken);
    if (optional && response.responseCode === 404) return '';
    if (response.responseCode !== 200) throw new Error(GraphMailService.errorText(response));
    return typeof response.result === 'string' ? response.result : JSON.stringify(response.result);
  }

  private static async read(url: string, accessToken: string,
    binary: boolean = false): Promise<http.HttpResponse> {
    for (let attempt = 0; ; attempt++) {
      const request = http.createHttp();
      let response: http.HttpResponse;
      try {
        response = await request.request(url, {
          method: http.RequestMethod.GET,
          header: { 'Authorization': 'Bearer ' + accessToken, 'Accept': binary ? '*/*' : 'application/json' },
          expectDataType: binary ? http.HttpDataType.ARRAY_BUFFER : http.HttpDataType.STRING,
          connectTimeout: 20000,
          readTimeout: binary ? 90000 : 30000,
          maxLimit: binary ? GraphMailService.MAX_ATTACHMENT_BYTES : 20 * 1024 * 1024,
          usingCache: false
        });
      } finally {
        request.destroy();
      }
      const concurrencyError = typeof response.result === 'string' &&
        response.responseCode >= 400 && /MailboxConcurrency/i.test(response.result);
      if (response.responseCode !== 429 && response.responseCode !== 503 && !concurrencyError) return response;
      const delay = GraphMailService.retryDelay(response, attempt);
      if (attempt >= 2 || delay > 30000) {
        throw new Error('Outlook 暂时限制了邮箱请求，请稍后重试');
      }
      await new Promise<void>((resolve: () => void) => { setTimeout(resolve, delay); });
    }
  }

  private static retryDelay(response: http.HttpResponse, attempt: number): number {
    const headers = (response.header ?? {}) as Record<string, string>;
    const name = Object.keys(headers).find((key: string): boolean => key.toLowerCase() === 'retry-after');
    if (name !== undefined) {
      const value = headers[name];
      const seconds = Number(value);
      if (Number.isFinite(seconds)) return Math.max(1000, seconds * 1000);
      const date = Date.parse(value);
      if (Number.isFinite(date)) return Math.max(1000, date - Date.now());
    }
    return 1000 * Math.pow(2, attempt);
  }

  static async fetchFolders(accessToken: string): Promise<GraphFolderTarget[]> {
    const known: Map<string, string> = new Map<string, string>();
    const keys: string[] = [Folders.INBOX, Folders.SENT, Folders.DRAFTS, Folders.ARCHIVE, Folders.TRASH];
    const names: string[] = ['inbox', 'sentitems', 'drafts', 'archive', 'deleteditems'];
    const root: string = GraphMailService.BASE + '/me/mailFolders';
    for (let index = 0; index < keys.length; index++) {
      const key = keys[index];
      const body: string = await GraphMailService.getJson(root + '/' + names[index] + '?$select=id',
        accessToken, key === Folders.ARCHIVE);
      if (body.length > 0) known.set((JSON.parse(body) as GraphFolder).id, key);
    }
    const folders: GraphFolderTarget[] = [];
    await GraphMailService.collectFolders(root, accessToken, known, 0, folders);
    return folders;
  }

  private static async collectFolders(endpoint: string, accessToken: string, known: Map<string, string>,
    depth: number, result: GraphFolderTarget[]): Promise<void> {
    let url: string = endpoint + '?$top=100';
    while (url.length > 0) {
      const page: GraphPage<GraphFolder> = JSON.parse(await GraphMailService.getJson(url, accessToken));
      const folders: GraphFolder[] = page.value;
      for (const folder of folders) {
        // Search folders are virtual and can contain messages already listed elsewhere.
        if ((folder as Object as Record<string, string>)['@odata.type'] === '#microsoft.graph.mailSearchFolder') continue;
        const standard: string | undefined = known.get(folder.id);
        const info: FolderInfo = FolderInfo.of(standard ?? ('graph:' + folder.id),
          standard === undefined ? folder.displayName : Folders.labelOf(standard), 'folder', depth);
        result.push(new GraphFolderTarget(folder.id, info));
        if (folder.childFolderCount > 0) {
          const children: string = GraphMailService.BASE + '/me/mailFolders/' +
            encodeURIComponent(folder.id) + '/childFolders';
          await GraphMailService.collectFolders(children, accessToken, known, depth + 1, result);
        }
      }
      url = (page as Object as Record<string, string>)['@odata.nextLink'] ?? '';
    }
  }

  static async fetchFolder(accountId: string, accessToken: string, folder: GraphFolderTarget,
    limit: number, since: string, cached: Map<string, MailItem>): Promise<MailItem[]> {
    const dateField: string = folder.info.key === Folders.DRAFTS ? 'lastModifiedDateTime' :
      (folder.info.key === Folders.SENT ? 'sentDateTime' : 'receivedDateTime');
    const select: string = 'id,subject,from,toRecipients,ccRecipients,receivedDateTime,sentDateTime,lastModifiedDateTime,' +
      'isRead,hasAttachments,bodyPreview,body,flag,inferenceClassification';
    // Cold sync uses bulk pages. Warm sync reconciles IDs and flags without fetching cached bodies.
    const fields = cached.size === 0 ? select : 'id,isRead,flag,inferenceClassification,' + dateField;
    const pageSize: number = limit === 0 ? 50 : Math.min(limit, 50);
    let url: string = GraphMailService.BASE + '/me/mailFolders/' + encodeURIComponent(folder.id) +
      '/messages?$top=' + pageSize + '&$orderby=' + dateField + '%20desc&$select=' + fields;
    if (since.length > 0) url += '&$filter=' + encodeURIComponent(dateField + ' ge ' + since);
    const result: MailItem[] = [];
    const seen: Set<string> = new Set<string>();
    while (url.length > 0 && (limit === 0 || result.length < limit)) {
      const page: GraphPage<GraphMessage> = JSON.parse(await GraphMailService.getJson(url, accessToken));
      const pending: Promise<MailItem>[] = [];
      for (const message of page.value) {
        if (limit > 0 && seen.size >= limit) break;
        if (!message.id || seen.has(message.id)) continue;
        seen.add(message.id);
        pending.push(GraphMailService.resolveMessage(accountId, accessToken, folder.info.key,
          message, cached, select));
        if (pending.length === 4) {
          result.push(...await Promise.all(pending));
          pending.length = 0;
        }
      }
      if (pending.length > 0) result.push(...await Promise.all(pending));
      url = (page as Object as Record<string, string>)['@odata.nextLink'] ?? '';
    }
    return result;
  }

  private static async resolveMessage(accountId: string, token: string, folder: string,
    message: GraphMessage, cached: Map<string, MailItem>, select: string): Promise<MailItem> {
    if (cached.size === 0) return GraphMailService.toMailItem(accountId, message, folder);
    const id = message.id ?? '';
    const old = cached.get(id);
    // Drafts can change content without changing their Graph ID.
    if (old === undefined || (folder === Folders.DRAFTS &&
      Date.parse(message.lastModifiedDateTime ?? '') !== old.dateEpoch)) {
      const url = GraphMailService.BASE + '/me/messages/' + encodeURIComponent(id) + '?$select=' + select;
      const full: GraphMessage = JSON.parse(await GraphMailService.getJson(url, token));
      if (full.id !== id) throw new Error('邮件数据不完整，请重试');
      return GraphMailService.toMailItem(accountId, full, folder);
    }
    const read = message.isRead ?? old.isRead;
    const starred = (message.flag?.flagStatus ?? '') === 'flagged';
    const classification = message.inferenceClassification ?? old.inferenceClassification;
    const dateText = GraphMailService.formatDate(old.dateEpoch);
    if (old.isRead === read && old.isStarred === starred &&
      old.inferenceClassification === classification && old.dateText === dateText) return old;

    // Keep the live cache untouched until every page succeeds.
    const updated = new MailItem();
    updated.id = old.id;
    updated.accountId = old.accountId;
    updated.fromName = old.fromName;
    updated.fromAddr = old.fromAddr;
    updated.toAddr = old.toAddr;
    updated.subject = old.subject;
    updated.preview = old.preview;
    updated.body = old.body;
    updated.bodyHtml = old.bodyHtml;
    updated.dateEpoch = old.dateEpoch;
    updated.summary = old.summary;
    updated.category = old.category;
    updated.localAiCategory = old.localAiCategory;
    updated.localAiFocus = old.localAiFocus;
    updated.localAiSummary = old.localAiSummary;
    updated.localAiTodo = old.localAiTodo;
    updated.localAiAnalyzed = old.localAiAnalyzed;
    updated.folder = old.folder;
    updated.hasAttachment = old.hasAttachment;
    updated.attachments = old.attachments;
    updated.uid = old.uid;
    updated.serverId = old.serverId;
    updated.isRead = read;
    updated.isStarred = starred;
    updated.inferenceClassification = classification;
    updated.dateText = dateText;
    return updated;
  }

  static async moveMessage(accessToken: string, messageId: string, destinationId: string): Promise<string> {
    const body: Record<string, string> = { 'destinationId': destinationId };
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(
        `${GraphMailService.BASE}/me/messages/${encodeURIComponent(messageId)}/move`, {
          method: http.RequestMethod.POST,
          header: {
            'Authorization': 'Bearer ' + accessToken,
            'Content-Type': 'application/json'
          },
          extraData: JSON.stringify(body),
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 15000,
          readTimeout: 30000,
          usingCache: false
        });
      if (response.responseCode !== 201) throw new Error(GraphMailService.errorText(response));
      const moved: GraphMessage = JSON.parse(typeof response.result === 'string' ?
        response.result : JSON.stringify(response.result));
      if (!moved.id) throw new Error('邮件已在服务器移动，请刷新确认');
      return moved.id;
    } finally {
      request.destroy();
    }
  }

  static async send(accessToken: string, mail: OutgoingMail): Promise<void> {
    const graphAttachments: GraphFileAttachment[] = [];
    for (let i = 0; i < mail.attachments.length; i++) {
      const attachment: OutgoingAttachment = mail.attachments[i];
      graphAttachments.push({
        '@odata.type': '#microsoft.graph.fileAttachment',
        name: attachment.name,
        contentType: attachment.contentType,
        contentBytes: attachment.contentBytes
      });
    }
    const messageObject: GraphOutgoingRequest = {
      message: {
        subject: mail.subject,
        body: mail.bodyHtml.length > 0 ?
          { contentType: 'HTML', content: mail.bodyHtml } : { contentType: 'Text', content: mail.body },
        toRecipients: JSON.parse(GraphMailService.recipients(mail.to)) as GraphRecipient[],
        ccRecipients: mail.cc.trim().length > 0 ?
          JSON.parse(GraphMailService.recipients(mail.cc)) as GraphRecipient[] : undefined,
        bccRecipients: mail.bcc.trim().length > 0 ?
          JSON.parse(GraphMailService.recipients(mail.bcc)) as GraphRecipient[] : undefined,
        attachments: graphAttachments.length > 0 ? graphAttachments : undefined
      },
      saveToSentItems: true
    };
    const message: string = JSON.stringify(messageObject);
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(`${GraphMailService.BASE}/me/sendMail`, {
        method: http.RequestMethod.POST,
        header: {
          'Authorization': `Bearer ${accessToken}`,
          'Content-Type': 'application/json',
          'Accept': 'application/json'
        },
        extraData: message,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 20000,
        readTimeout: 30000,
        usingCache: false
      });
      if (response.responseCode !== 202 && response.responseCode !== 200) {
        throw new Error(GraphMailService.errorText(response));
      }
    } finally {
      request.destroy();
    }
  }

  private static toMailItem(accountId: string, message: GraphMessage, folder: string): MailItem {
    const item: MailItem = new MailItem();
    item.id = `${accountId}:${message.id ?? `${Date.now()}`}`;
    item.serverId = message.id ?? '';
    item.accountId = accountId;
    item.folder = folder;
    item.subject = message.subject ?? '(无主题)';
    const from: GraphEmailAddress | undefined = message.from?.emailAddress;
    item.fromName = from?.name ?? from?.address ?? '未知发件人';
    item.fromAddr = from?.address ?? '';
    item.toAddr = GraphMailService.addressList(message.toRecipients);
    item.isRead = message.isRead ?? false;
    item.isStarred = (message.flag?.flagStatus ?? '') === 'flagged';
    item.inferenceClassification = message.inferenceClassification ?? '';
    item.hasAttachment = message.hasAttachments ?? false;
    const dateText: string = (folder === Folders.DRAFTS ? message.lastModifiedDateTime :
      (folder === Folders.SENT ? message.sentDateTime : message.receivedDateTime)) ?? '';
    const epoch: number = dateText.length > 0 ? Date.parse(dateText) : Date.now();
    item.dateEpoch = Number.isFinite(epoch) ? epoch : Date.now();
    item.dateText = GraphMailService.formatDate(item.dateEpoch);
    const content: string = message.body?.content ?? message.bodyPreview ?? '';
    const isHtml: boolean = (message.body?.contentType ?? '').toLowerCase() === 'html';
    item.bodyHtml = isHtml ? content : '';
    item.body = isHtml ? GraphMailService.stripHtml(content) : content;
    item.preview = (message.bodyPreview ?? item.body).replace(/\s+/g, ' ').trim();
    if (item.preview.length > 48) {
      item.preview = `${item.preview.substring(0, 48)}...`;
    }
    return item;
  }

  static async listAttachments(accessToken: string, messageId: string): Promise<MailAttachment[]> {
    const result: MailAttachment[] = [];
    const pages: Set<string> = new Set<string>();
    let url = GraphMailService.attachmentUrl(messageId) + '?$select=id,name,size,isInline,contentType';
    while (url.length > 0) {
      if (pages.has(url)) throw new Error('附件列表的分页地址无效');
      pages.add(url);
      const page = JSON.parse(await GraphMailService.getJson(url, accessToken)) as GraphAttachmentList;
      for (const item of page.value ?? []) {
        if (item.isInline || !item.id) continue;
        const attachment = MailAttachment.of(item.name || '未命名附件', GraphMailService.attachmentSize(item.size));
        attachment.serverId = item.id;
        const type = (item as Object as Record<string, string>)['@odata.type'] ?? '';
        attachment.isReference = type.endsWith('.referenceAttachment');
        result.push(attachment);
      }
      url = (page as Object as Record<string, string>)['@odata.nextLink'] ?? '';
    }
    return result;
  }

  static async downloadAttachment(accessToken: string, messageId: string, attachmentId: string):
    Promise<ArrayBuffer> {
    const url = `${GraphMailService.attachmentUrl(messageId)}/${encodeURIComponent(attachmentId)}/$value`;
    const response = await GraphMailService.read(url, accessToken, true);
    if (response.responseCode === 405) throw new Error('此附件是云端链接，请在邮件正文或 Outlook 中打开');
    if (response.responseCode !== 200) throw new Error(GraphMailService.errorText(response));
    if (!(response.result instanceof ArrayBuffer)) throw new Error('附件下载未返回文件内容');
    return response.result;
  }

  private static attachmentUrl(messageId: string): string {
    return `${GraphMailService.BASE}/me/messages/${encodeURIComponent(messageId)}/attachments`;
  }

  private static attachmentSize(bytes: number | undefined): string {
    if (bytes === undefined || !Number.isFinite(bytes) || bytes < 0) return '';
    if (bytes < 1024) return `${bytes} B`;
    if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }

  static async resolveInlineImages(accessToken: string, messageId: string, html: string): Promise<string> {
    if (html.indexOf('cid:') < 0 || messageId.length === 0) return html;
    const request: http.HttpRequest = http.createHttp();
    try {
      const url: string = GraphMailService.attachmentUrl(messageId) + '?$select=contentType,contentBytes,contentId,isInline';
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Authorization': `Bearer ${accessToken}`,
          'Accept': 'application/json'
        },
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 20000,
        readTimeout: 20000,
        usingCache: false
      });
      if (response.responseCode !== 200) return html;
      const responseBody: string = typeof response.result === 'string' ?
        response.result : JSON.stringify(response.result);
      const list: GraphAttachmentList = JSON.parse(responseBody) as GraphAttachmentList;
      const attachments: GraphAttachment[] = list.value ?? [];
      let resolved: string = html;
      for (let i = 0; i < attachments.length; i++) {
        const attachment: GraphAttachment = attachments[i];
        const contentId: string = (attachment.contentId ?? '').replace(/[<>]/g, '').trim();
        const contentType: string = (attachment.contentType ?? '').toLowerCase();
        const bytes: string = attachment.contentBytes ?? '';
        if (!attachment.isInline || contentId.length === 0 || bytes.length === 0 ||
          contentType.indexOf('image/') !== 0) continue;
        const escapedId: string = contentId.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
        const cidPattern: RegExp = new RegExp(`cid:\\s*<?${escapedId}>?`, 'gi');
        resolved = resolved.replace(cidPattern, `data:${contentType};base64,${bytes}`);
      }
      return resolved;
    } catch (error) {
      console.info(`PureMail inline image load skipped: ${error}`);
      return html;
    } finally {
      request.destroy();
    }
  }

  private static addressList(recipients: GraphRecipient[] | undefined): string {
    if (recipients === undefined) {
      return '';
    }
    const addresses: string[] = [];
    for (let i = 0; i < recipients.length; i++) {
      const address: string = recipients[i].emailAddress?.address ?? '';
      if (address.length > 0) {
        addresses.push(address);
      }
    }
    return addresses.join(', ');
  }

  private static recipients(value: string): string {
    const parts: string[] = value.split(/[;,]/);
    const result: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const address: string = parts[i].trim();
      if (address.length > 0 && address.indexOf('@') > 0) {
        result.push(`{"emailAddress":{"address":${JSON.stringify(address)}}}`);
      }
    }
    return `[${result.join(',')}]`;
  }

  private static errorText(response: http.HttpResponse): string {
    if (response.responseCode === 401) {
      return '登录已过期，请重新登录';
    }
    const body: string = typeof response.result === 'string' ?
      response.result : JSON.stringify(response.result);
    try {
      const parsed: GraphErrorBody = JSON.parse(body) as GraphErrorBody;
      const code: string = parsed.error?.code ?? '';
      if (code === 'ErrorAccessDenied' || code === 'Authorization_RequestDenied') {
        return 'Microsoft Graph 权限不足：请在 Entra 添加 Mail.ReadWrite / Mail.Send';
      }
      const message: string = parsed.error?.message ?? '';
      if (message.length > 0) {
        return message;
      }
    } catch (error) {
      // fall through
    }
    return `Microsoft Graph 请求失败（HTTP ${response.responseCode}）`;
  }

  private static stripHtml(value: string): string {
    let text: string = value
      .replace(/<style[\s\S]*?<\/style>/gi, ' ')
      .replace(/<script[\s\S]*?<\/script>/gi, ' ')
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/p>/gi, '\n')
      .replace(/<[^>]+>/g, ' ')
      .replace(/&nbsp;/gi, ' ')
      .replace(/&amp;/gi, '&')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"');
    return text.replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n\n').trim();
  }

  private static formatDate(epoch: number): string {
    const date: Date = new Date(epoch);
    const now: Date = new Date();
    if (date.getFullYear() === now.getFullYear() && date.getMonth() === now.getMonth() &&
      date.getDate() === now.getDate()) {
      return `${GraphMailService.pad(date.getHours())}:${GraphMailService.pad(date.getMinutes())}`;
    }
    const yesterday: Date = new Date(now.getTime() - 86400000);
    if (date.getFullYear() === yesterday.getFullYear() && date.getMonth() === yesterday.getMonth() &&
      date.getDate() === yesterday.getDate()) {
      return '昨天';
    }
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }

  private static pad(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}
