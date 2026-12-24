import { GlassMaterial } from '../common/GlassMaterial';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';
import { ComposeParams } from '../core/common/RouteParams';
import { ComposeRouteParams, MailQuoteHtml } from '../common/MailQuoteHtml';
import { EDITOR_ENHANCE_JS, insertImageScript, insertLinkScript } from '../common/EditorBridge';
import { AccentColors } from '../core/common/AccentColors';
import { MailAccount, MailItem, MockData } from '../core/model/MailModels';
import { AccountStore } from '../core/common/AccountStore';
import { OAuthManager } from '../core/common/oauth/OAuthManager';
import { OutgoingAttachment, OutgoingMail } from '../core/common/mail/OutgoingMail';
import { GraphMailService } from '../core/common/mail/GraphMailService';
import { MailEvents } from '../core/common/MailEvents';
import { SettingsStore, THEME_DARK, THEME_LIGHT } from '../core/common/SettingsStore';
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';
import { deviceInfo } from '@kit.BasicServicesKit';
import {
  CollaborationDeviceFilterType, CollaborationServiceFilter,
  CollaborationServiceStateDialog, createCollaborationServiceMenuItems
} from '@kit.ServiceCollaborationKit';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { ComposeDraftRecord, ComposeDraftStore, DraftSaveResult } from '../core/common/harmony/ComposeDraftStore';
import { DraftRules, SendGuard } from '../core/common/harmony/ComposeSession';
import { FormHostPublisher } from '../core/common/harmony/FormHostPublisher';
import { ScanReviewItem, ScanReviewPolicy } from '../core/common/harmony/ScanReviewPolicy';
import { ScanStagingService } from '../core/common/harmony/ScanStagingService';
import {
  RemoteCameraDecision, RemoteCameraOutcome, RemoteCameraPhase, RemoteCameraPolicy
} from '../core/common/harmony/RemoteCameraPolicy';

interface EditorContents {
  text: string;
  html: string;
}

@Builder
export function ComposeBuilder() {
  Compose()
}

@Component
struct Compose {
  @StorageProp('puremail_accent_color') @Watch('applyEditorAccent') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_theme_mode') themeMode: number = SettingsStore.themeMode;
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State senderAccountId: string = '';
  @State toAddr: string = '';
  @State ccAddr: string = '';
  @State bccAddr: string = '';
  @State subject: string = '';
  @State sending: boolean = false;
  @State savingDraft: boolean = false;
  @State editorReady: boolean = false;
  @State editingLocalDraft: boolean = false;
  @State choosingAttachments: boolean = false;
  @State showOptionalRecipients: boolean = false;
  @State attachments: OutgoingAttachment[] = [];
  @State private draftRevision: number = 0;
  @State private draftId: string = '';
  @State private standalone: boolean = false;
  @State private scanReviewVisible: boolean = false;
  @State private scanReviewItems: ScanReviewItem[] = [];
  @State private scanReviewSource: string = 'remoteCamera';
  @State private remoteCameraPhase: string = RemoteCameraPhase.Idle;
  @State private showLinkPanel: boolean = false;
  @State private linkText: string = '';
  @State private linkUrl: string = '';
  @State private inlineImageBusy: boolean = false;
  private scroller: Scroller = new Scroller();
  private editor: webview.WebviewController = new webview.WebviewController();
  private quoteHtml: string = '';
  private quotePlain: string = '';
  private initialText: string = '';
  private initialHtml: string = '';
  private composeLoaded: boolean = false;
  private editorLoaded: boolean = false;
  private editorEnhanced: boolean = false;
  private draftOwner: string = '';
  private scanSessionId: string = '';
  private remoteImageSequence: number = 0;
  private remoteCameraReceiving: boolean = false;
  private remoteCameraQueue: Promise<void> = Promise.resolve();

  aboutToAppear(): void {
    if (!CoreFeatures.remoteCamera) return;
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      ScanStagingService.cleanupOld(context).catch((): void => {});
    } catch (_) {}
  }

  private closeCompose(): void {
    if (this.scanSessionId.length > 0) {
      try {
        const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
        ScanStagingService.cleanup(context, this.scanSessionId).catch((): void => {});
        this.scanSessionId = '';
        this.scanReviewItems = [];
        this.scanReviewVisible = false;
      } catch (_) {}
    }
    if (this.standalone) {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      context.terminateSelf();
    } else {
      NavigationBack.pop(this.pageInfos);
    }
  }

  private activeAccount(): MailAccount | null {
    let fallback: MailAccount | null = null;
    for (let i = 0; i < MockData.accounts.length; i++) {
      const account: MailAccount = MockData.accounts[i];
      if (!account.isReal) {
        continue;
      }
      if (fallback === null) {
        fallback = account;
      }
      if (account.isActive) {
        return account;
      }
    }
    return fallback;
  }

  private senderAccount(): MailAccount | null {
    const account: MailAccount | undefined = MockData.findAccountById(this.senderAccountId);
    return account?.isReal ? account : null;
  }

  private async send(): Promise<void> {
    if (this.sending || this.savingDraft || this.choosingAttachments) {
      return;
    }
    if (this.toAddr.trim().length === 0 || this.toAddr.indexOf('@') < 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入有效的收件人邮箱' });
      return;
    }
    const account: MailAccount | null = this.senderAccount();
    if (account === null) {
      this.getUIContext().getPromptAction().showToast({ message: '请先添加邮箱账户' });
      return;
    }
    if (this.draftId.length === 0) this.draftId = ComposeDraftStore.newDraftId(account.id);
    const guardKey: string = `draft:${this.draftId}`;
    if (!SendGuard.tryAcquire(guardKey)) {
      this.getUIContext().getPromptAction().showToast({ message: '这封草稿正在另一个窗口发送，请稍候' });
      return;
    }
    this.sending = true;
    try {
      const draftMail = await this.captureMessage(false);
      draftMail.attachments = this.attachments.slice();
      if (!await this.saveRecord(draftMail, true, false)) {
        return;
      }
      const outgoing = await this.captureMessage(true);
      outgoing.attachments = this.attachments.slice();
      const secret: string = await OAuthManager.getAccessToken(account);
      await GraphMailService.send(secret, outgoing);
      await this.saveToSent(account, outgoing);
      try {
        const removed: DraftSaveResult = await ComposeDraftStore.removeIfRevision(this.draftId, this.draftRevision);
        if (!removed.saved) {
          console.info('PureMail sent but draft changed in another window; keeping the newer draft');
        }
      } catch (error) {
        console.info(`PureMail sent draft cleanup failed: ${error}`);
      }
      this.editingLocalDraft = false;
      if (CoreFeatures.forms) FormHostPublisher.schedule(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.getUIContext().getPromptAction().showToast({ message: '邮件已发送' });
      this.sending = false;
      this.closeCompose();
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '请检查网络和账户配置';
      this.getUIContext().getPromptAction().showToast({ message: `发送失败，草稿已保留：${message}` });
    } finally {
      this.sending = false;
      SendGuard.release(guardKey);
    }
  }

  private async captureMessage(includeQuote: boolean = false): Promise<OutgoingMail> {
    if (!this.editorReady) throw new Error('正文编辑器尚未就绪');
    const outgoing = new OutgoingMail();
    outgoing.to = this.toAddr.trim();
    outgoing.cc = this.ccAddr.trim();
    outgoing.bcc = this.bccAddr.trim();
    outgoing.subject = this.subject;
    outgoing.attachments = this.attachments.slice();
    const result = await this.editor.runJavaScript('readEditor()');
    const contents = JSON.parse(result) as EditorContents;
    if (!contents || typeof contents.text !== 'string' || typeof contents.html !== 'string') {
      throw new Error('无法读取邮件正文');
    }
    outgoing.body = contents.text;
    outgoing.bodyHtml = contents.html;
    if (includeQuote && this.quoteHtml.length > 0) {
      outgoing.bodyHtml = outgoing.bodyHtml.length > 0 ? outgoing.bodyHtml + this.quoteHtml : this.quoteHtml;
      outgoing.body = outgoing.body.length > 0 && this.quotePlain.length > 0 ?
        `${outgoing.body}\n${this.quotePlain}` : (outgoing.body.length > 0 ? outgoing.body : this.quotePlain);
    }
    return outgoing;
  }

  private async saveDraft(): Promise<void> {
    if (this.sending || this.savingDraft || this.choosingAttachments) return;
    const account = this.senderAccount();
    if (account === null) {
      this.getUIContext().getPromptAction().showToast({ message: '请先添加邮箱账户' });
      return;
    }
    if (!this.editorReady) {
      this.getUIContext().getPromptAction().showToast({ message: '正文编辑器尚未就绪' });
      return;
    }
    this.savingDraft = true;
    try {
      const outgoing = await this.captureMessage(false);
      outgoing.attachments = this.attachments.slice();
      if (await this.saveRecord(outgoing, true, false)) {
        this.getUIContext().getPromptAction().showToast({ message: '草稿已保存，其他窗口不会覆盖本次内容' });
        if (CoreFeatures.forms) FormHostPublisher.schedule(this.getUIContext().getHostContext() as common.UIAbilityContext);
      }
    } catch (error) {
      const message = error instanceof Error ? error.message : '请重试';
      this.getUIContext().getPromptAction().showToast({ message: `保存草稿失败：${message}` });
    } finally {
      this.savingDraft = false;
    }
  }

  private async discardDraft(): Promise<void> {
    if (this.sending || this.savingDraft || this.choosingAttachments) return;
    const account = this.senderAccount();
    if (account === null) return;
    this.savingDraft = true;
    try {
      const result = await this.getUIContext().getPromptAction().showDialog({
        title: '删除这份本机草稿？',
        message: '已保存的内容和附件会一起清除；未保存的新内容会直接离开。',
        buttons: [
          { text: '取消', color: this.accentColor },
          { text: '删除草稿', color: '#D63C3C' }
        ]
      });
      if (result.index === 1) {
        if (this.draftId.length > 0 && this.editingLocalDraft) {
          const removed: DraftSaveResult = await ComposeDraftStore.removeIfRevision(this.draftId, this.draftRevision);
          if (!removed.saved) {
            this.getUIContext().getPromptAction().showToast({ message: '草稿已在另一个窗口更新，未删除；请先处理冲突' });
            return;
          }
        }
        this.editingLocalDraft = false;
        this.closeCompose();
      }
    } catch (error) {
      console.info(`PureMail discard draft interrupted: ${error}`);
    } finally {
      this.savingDraft = false;
    }
  }

  private appendSignature(account: MailAccount | null): void {
    if (account === null) return;
    const signature = SettingsStore.signatureForAccount(account.id);
    if (signature !== null && signature.content.length > 0 &&
      this.initialText.indexOf(signature.content) < 0) {
      this.initialText = this.initialText.length > 0 ?
        `${this.initialText}\n\n${signature.content}` : signature.content;
      if (this.initialHtml.length > 0) {
        this.initialHtml = MailQuoteHtml.plainToHtml(signature.content) +
          '<div><br></div>' + this.initialHtml;
      }
    }
  }

  private applyDraft(record: ComposeDraftRecord): void {
    this.toAddr = record.mail.to;
    this.ccAddr = record.mail.cc;
    this.bccAddr = record.mail.bcc;
    this.subject = record.mail.subject;
    this.attachments = record.mail.attachments.slice();
    this.initialText = record.mail.body;
    this.initialHtml = record.mail.bodyHtml;
    this.draftId = record.id;
    this.draftRevision = record.revision;
    this.draftOwner = record.owner;
    this.editingLocalDraft = true;
  }

  private async latestDraftFor(accountId: string): Promise<ComposeDraftRecord | null> {
    const list: ComposeDraftRecord[] = await ComposeDraftStore.list(accountId);
    if (list.length > 0) return list[0];
    try {
      const legacy: OutgoingMail | null = await AccountStore.readComposeDraft(accountId);
      if (legacy === null) return null;
      const migrated: ComposeDraftRecord = await ComposeDraftStore.create(accountId, legacy, 'legacy-migrate');
      await AccountStore.removeComposeDraft(accountId);
      return migrated;
    } catch (error) {
      console.info(`PureMail legacy draft migration skipped: ${error}`);
      return null;
    }
  }

  private async saveRecord(outgoing: OutgoingMail, allowPrompt: boolean, force: boolean): Promise<boolean> {
    const account: MailAccount | null = this.senderAccount();
    if (account === null) return false;
    if (this.draftId.length === 0) this.draftId = ComposeDraftStore.newDraftId(account.id);
    if (this.draftOwner.length === 0) this.draftOwner = `window:${Date.now().toString(36)}`;
    let result: DraftSaveResult = await ComposeDraftStore.saveIfRevision(
      this.draftId, account.id, outgoing, this.draftRevision, force, this.draftOwner);
    if (!result.saved && result.conflict && allowPrompt) {
      const latest: ComposeDraftRecord | null = result.record;
      const choice = await this.getUIContext().getPromptAction().showDialog({
        title: '草稿已在别处更新',
        message: '另一个窗口保存了不同的内容。请选择另存副本或确认覆盖；不会静默覆盖。',
        buttons: [
          { text: '取消', color: this.accentColor },
          { text: '另存副本', color: this.accentColor },
          { text: '覆盖对方的版本', color: '#D63C3C' }
        ]
      });
      if (choice.index === 1) {
        this.draftId = ComposeDraftStore.newDraftId(account.id);
        this.draftRevision = 0;
        this.editingLocalDraft = false;
        result = await ComposeDraftStore.saveIfRevision(
          this.draftId, account.id, outgoing, 0, false, this.draftOwner);
      } else if (choice.index === 2 && latest !== null) {
        result = await ComposeDraftStore.saveIfRevision(
          this.draftId, account.id, outgoing, latest.revision, true, this.draftOwner);
      } else {
        return false;
      }
    }
    if (!result.saved) {
      if (allowPrompt) {
        this.getUIContext().getPromptAction().showToast({
          message: result.message.length > 0 ? result.message : '草稿未能保存，请重试'
        });
      }
      return false;
    }
    if (result.record !== null) {
      this.draftRevision = result.record.revision;
      this.editingLocalDraft = true;
    }
    return true;
  }

  private async loadCompose(params: ComposeRouteParams | null): Promise<void> {
    this.standalone = params?.standalone === true;
    this.senderAccountId = params?.accountId ?? this.activeAccount()?.id ?? '';
    const account = this.senderAccount();
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      await Promise.all([ComposeDraftStore.init(context), AccountStore.init(context)]);
    } catch (error) {
      console.info(`PureMail compose store init failed: ${error}`);
    }
    let loaded: ComposeDraftRecord | null = null;
    if (params?.draftId) {
      loaded = await ComposeDraftStore.get(params.draftId);
      if (loaded !== null && account !== null && loaded.accountId !== account.id) loaded = null;
      if (loaded === null) {
        this.getUIContext().getPromptAction().showToast({ message: '草稿不存在或不属于当前账号，已打开新邮件' });
      }
    } else if (!params && account !== null) {
      loaded = await this.latestDraftFor(account.id);
    }
    if (loaded !== null) {
      this.applyDraft(loaded);
    } else {
      this.toAddr = params?.to ?? '';
      this.ccAddr = params?.cc ?? '';
      this.bccAddr = '';
      this.subject = params?.subject ?? '';
      this.quoteHtml = params?.bodyHtml && MailQuoteHtml.isRichText(params.bodyHtml) ?
        params.bodyHtml : '';
      this.quotePlain = params?.body && params.body.trim().length > 0 ? params.body :
        MailQuoteHtml.plainFromHtml(this.quoteHtml);
      this.initialText = this.quoteHtml.length > 0 ? '' : (params?.body ?? '');
      this.initialHtml = '';
      this.attachments = [];
      this.draftId = account === null ? '' : ComposeDraftStore.newDraftId(account.id);
      this.draftRevision = 0;
      this.editingLocalDraft = false;
      this.draftOwner = `window:${Date.now().toString(36)}`;
      this.appendSignature(account);
    }
    this.showOptionalRecipients = this.ccAddr.length > 0 || this.bccAddr.length > 0;
    this.composeLoaded = true;
    await this.initializeEditor();
  }

  private quotePreviewText(): string {
    const plain: string = this.quotePlain.trim();
    if (plain.length > 0) return plain;
    return MailQuoteHtml.plainFromHtml(this.quoteHtml);
  }

  private async insertInlineLink(): Promise<void> {
    if (!this.editorReady) {
      this.getUIContext().getPromptAction().showToast({ message: '正文编辑器尚未就绪' });
      return;
    }
    let url: string = this.linkUrl.trim();
    if (url.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '请输入链接地址' });
      return;
    }
    if (!/^(https?:\/\/|mailto:)/i.test(url)) url = 'https://' + url;
    if (!/^(https?:\/\/[^\s]+|mailto:[^\s]+)$/i.test(url)) {
      this.getUIContext().getPromptAction().showToast({ message: '链接格式不正确' });
      return;
    }
    try {
      const text: string = this.linkText.trim().length > 0 ? this.linkText.trim() : url;
      await this.editor.runJavaScript(insertLinkScript(text, url));
      this.showLinkPanel = false;
      this.linkText = '';
      this.linkUrl = '';
      this.getUIContext().getPromptAction().showToast({ message: '已插入超链接' });
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '插入链接失败，请重试' });
    }
  }

  private async insertInlineImage(): Promise<void> {
    if (this.inlineImageBusy) return;
    if (!this.editorReady) {
      this.getUIContext().getPromptAction().showToast({ message: '正文编辑器尚未就绪' });
      return;
    }
    this.inlineImageBusy = true;
    try {
      const photoPicker: picker.PhotoViewPicker = new picker.PhotoViewPicker();
      const result = await photoPicker.select({
        maxSelectNumber: 1,
        MIMEType: picker.PhotoViewMIMETypes.IMAGE_TYPE
      });
      const uris: string[] = result.photoUris ?? [];
      if (uris.length === 0) return;
      const uri: string = uris[0];
      const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      let bytes: ArrayBuffer;
      try {
        const size: number = fileIo.statSync(file.fd).size;
        if (size <= 0) throw new Error('图片为空');
        if (size > 600 * 1024) throw new Error('正文图片不能超过 600 KB');
        bytes = new ArrayBuffer(size);
        const read: number = fileIo.readSync(file.fd, bytes);
        if (read < size) bytes = bytes.slice(0, read);
      } finally {
        fileIo.closeSync(file.fd);
      }
      const rawName: string = file.name.length > 0 ? file.name :
        decodeURIComponent(uri.substring(uri.lastIndexOf('/') + 1).split('?')[0]);
      const mime: string = this.mimeType(rawName);
      if (mime !== 'image/png' && mime !== 'image/jpeg' && mime !== 'image/gif') {
        throw new Error('仅支持 PNG / JPG / GIF 图片');
      }
      const base64: string = new util.Base64Helper().encodeToStringSync(new Uint8Array(bytes));
      const dataUri: string = `data:${mime};base64,${base64}`;
      await this.editor.runJavaScript(insertImageScript(dataUri, rawName, 0));
      this.getUIContext().getPromptAction().showToast({ message: '已插入图片' });
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '无法读取所选图片';
      this.getUIContext().getPromptAction().showToast({ message: `插入图片失败：${message}` });
    } finally {
      this.inlineImageBusy = false;
    }
  }

  private async initializeEditor(): Promise<void> {
    if (!this.composeLoaded || !this.editorLoaded || this.editorReady) return;
    try {
      const text = JSON.stringify(this.initialText);
      const html = JSON.stringify(this.initialHtml);
      this.editorReady = await this.editor.runJavaScript(`initializeEditor(${text}, ${html})`) === 'true';
      this.applyEditorAccent();
    } catch (error) {
      console.info(`PureMail compose editor init failed: ${error}`);
    }
  }

  private applyEditorAccent(): void {
    if (!this.editorReady) return;
    const color = JSON.stringify('#' + this.accentColor.slice(-6));
    this.editor.runJavaScript(`setAccentColor(${color})`).catch(() => {});
  }

  private webDarkMode(): WebDarkMode {
    if (this.themeMode === THEME_DARK) return WebDarkMode.On;
    if (this.themeMode === THEME_LIGHT) return WebDarkMode.Off;
    return WebDarkMode.Auto;
  }

  private async addAttachments(): Promise<void> {
    if (this.choosingAttachments || this.attachments.length >= 5) {
      if (this.attachments.length >= 5) {
        this.getUIContext().getPromptAction().showToast({ message: '最多添加 5 个附件' });
      }
      return;
    }
    this.choosingAttachments = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const viewPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await viewPicker.select({
        maxSelectNumber: 5 - this.attachments.length,
        fileSuffixFilters: ['All files (*.*)|.*']
      });
      for (let i = 0; i < uris.length; i++) {
        const attachment: OutgoingAttachment = await this.readAttachment(uris[i]);
        const alreadyAdded: boolean = this.attachments.some((item: OutgoingAttachment) =>
          item.name === attachment.name && item.size === attachment.size);
        if (!alreadyAdded) {
          this.attachments = [...this.attachments, attachment];
        }
      }
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '无法读取所选文件';
      this.getUIContext().getPromptAction().showToast({ message: `添加附件失败：${message}` });
    } finally {
      this.choosingAttachments = false;
    }
  }

  private async readAttachment(uri: string): Promise<OutgoingAttachment> {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const fileSize: number = fileIo.statSync(file.fd).size;
      let totalSize: number = fileSize;
      for (let i = 0; i < this.attachments.length; i++) {
        totalSize += this.attachments[i].size;
      }
      if (totalSize > 2.5 * 1024 * 1024) {
        throw new Error('附件总大小不能超过 2.5 MB');
      }
      const bytes: ArrayBuffer = new ArrayBuffer(fileSize);
      const readSize: number = fileIo.readSync(file.fd, bytes);
      const data: Uint8Array = new Uint8Array(bytes.slice(0, readSize));
      const attachment: OutgoingAttachment = new OutgoingAttachment();
      const rawName: string = file.name.length > 0 ? file.name : uri.substring(uri.lastIndexOf('/') + 1);
      attachment.name = decodeURIComponent(rawName.split('?')[0]);
      attachment.contentType = this.mimeType(attachment.name);
      attachment.contentBytes = new util.Base64Helper().encodeToStringSync(data);
      attachment.size = readSize;
      return attachment;
    } finally {
      fileIo.closeSync(file.fd);
    }
  }

  private mimeType(name: string): string {
    const extension: string = name.substring(name.lastIndexOf('.') + 1).toLowerCase();
    if (extension === 'pdf') return 'application/pdf';
    if (extension === 'png') return 'image/png';
    if (extension === 'jpg' || extension === 'jpeg') return 'image/jpeg';
    if (extension === 'gif') return 'image/gif';
    if (extension === 'txt') return 'text/plain';
    if (extension === 'doc') return 'application/msword';
    if (extension === 'docx') return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    if (extension === 'xls') return 'application/vnd.ms-excel';
    if (extension === 'xlsx') return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    if (extension === 'ppt') return 'application/vnd.ms-powerpoint';
    if (extension === 'pptx') return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    return 'application/octet-stream';
  }

  private removeAttachment(attachment: OutgoingAttachment): void {
    this.attachments = this.attachments.filter((item: OutgoingAttachment) =>
      item.name !== attachment.name || item.size !== attachment.size);
  }

  private sizeText(size: number): string {
    if (size < 1024) return `${size} B`;
    if (size < 1024 * 1024) return `${(size / 1024).toFixed(1)} KB`;
    return `${(size / (1024 * 1024)).toFixed(1)} MB`;
  }

  private async saveToSent(account: MailAccount, outgoing: OutgoingMail): Promise<void> {
    const sent: MailItem = new MailItem();
    sent.id = `sent-${Date.now()}`;
    sent.accountId = account.id;
    sent.fromName = account.displayName;
    sent.fromAddr = account.address;
    sent.toAddr = outgoing.to;
    sent.subject = outgoing.subject;
    sent.body = outgoing.body;
    sent.bodyHtml = outgoing.bodyHtml;
    sent.preview = outgoing.body.replace(/\s+/g, ' ').substring(0, 48);
    sent.dateText = '刚刚';
    sent.dateEpoch = Date.now();
    sent.folder = 'sent';
    sent.isRead = true;
    sent.hasAttachment = outgoing.attachments.length > 0;
    sent.category = '工作';
    MockData.mails.push(sent);
    try {
      await AccountStore.saveCachedMail(sent);
    } catch (error) {
      console.info(`PureMail sent mail cache failed: ${error}`);
    }
    MailEvents.notify();
  }

  private scanReviewValidCount(): number {
    return this.scanReviewItems.filter((item: ScanReviewItem): boolean =>
      ScanReviewPolicy.selectable(item) && item.error.length === 0).length;
  }

  private async cancelScanReview(): Promise<void> {
    if (this.scanReviewVisible || this.scanSessionId.length > 0) {
      try {
        if (this.scanSessionId.length > 0) {
          await ScanStagingService.cleanup(this.getUIContext().getHostContext() as common.UIAbilityContext,
            this.scanSessionId);
        }
      } catch (_) {}
    }
    this.scanReviewVisible = false;
    this.scanReviewItems = [];
    this.scanSessionId = '';
    this.remoteCameraReceiving = false;
  }

  private async rescanRemoteReview(): Promise<void> {
    await this.cancelScanReview();
    this.getUIContext().getPromptAction().showToast({ message: '请再次点击“从其他设备拍摄”选择设备' });
  }

  private reorderScan(index: number, delta: number): void {
    const target: number = index + delta;
    if (target < 0 || target >= this.scanReviewItems.length) return;
    this.scanReviewItems = ScanReviewPolicy.reorder(this.scanReviewItems, index, target);
  }

  private removeScan(index: number): void {
    this.scanReviewItems = ScanReviewPolicy.remove(this.scanReviewItems, index);
    if (this.scanReviewItems.length === 0) {
      this.cancelScanReview();
    }
  }

  private async confirmScanReview(): Promise<void> {
    if (this.sending || this.savingDraft) return;
    const prepared: ScanReviewItem[] = ScanReviewPolicy.prepare(this.scanReviewItems, this.attachments);
    this.scanReviewItems = prepared;
    const draft: OutgoingMail = new OutgoingMail();
    draft.attachments = this.attachments.slice();
    const result = ScanReviewPolicy.confirm(draft, prepared);
    if (result.added.length === 0) {
      const message: string = result.feedback.length > 0 ? result.feedback : '没有可添加的拍摄结果';
      this.getUIContext().getPromptAction().showToast({ message: message });
      return;
    }
    this.attachments = result.next.attachments;
    this.getUIContext().getPromptAction().showToast({
      message: `${result.feedback}，请预览邮件并手动发送${result.rejected.length > 0 ? '；' + result.rejected[0] : ''}`
    });
    if (CoreFeatures.forms) FormHostPublisher.schedule(this.getUIContext().getHostContext() as common.UIAbilityContext);
    await this.cancelScanReview();
  }

  private async startRemoteCameraSession(): Promise<void> {
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (this.scanSessionId.length > 0) await ScanStagingService.cleanup(context, this.scanSessionId);
    this.scanSessionId = ScanStagingService.newSession();
    this.remoteImageSequence = 0;
    this.scanReviewItems = [];
    this.scanReviewSource = 'remoteCamera';
    this.remoteCameraReceiving = true;
  }

  private async handleRemoteCameraState(stateCode: number, bufferType: string,
    buffer: ArrayBuffer): Promise<void> {
    if (!CoreFeatures.remoteCamera) return;
    const bytes: number = buffer !== undefined && buffer !== null ? buffer.byteLength : 0;
    const decision: RemoteCameraDecision = RemoteCameraPolicy.parse(stateCode, bufferType, bytes);
    this.remoteCameraPhase = RemoteCameraPolicy.phaseAfter(this.remoteCameraPhase as RemoteCameraPhase, decision);
    if (decision.consumesBuffer && bytes > 0) {
      try {
        if (!this.remoteCameraReceiving || this.scanSessionId.length === 0) {
          await this.startRemoteCameraSession();
        }
        const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
        const item: ScanReviewItem = await ScanStagingService.stageRemoteBuffer(context, this.scanSessionId,
          buffer, ++this.remoteImageSequence);
        const next: ScanReviewItem[] = this.scanReviewItems.concat([item]);
        this.scanReviewItems = ScanReviewPolicy.prepare(next, this.attachments);
        this.scanReviewVisible = true;
        this.scanReviewSource = 'remoteCamera';
        if (item.error.length > 0) {
          this.getUIContext().getPromptAction().showToast({ message: item.error });
        }
      } catch (error) {
        const message: string = error instanceof Error ? error.message : '远端图片接收失败';
        this.getUIContext().getPromptAction().showToast({ message: message });
      }
      return;
    }
    if (decision.terminal) {
      this.remoteCameraReceiving = false;
      if (decision.outcome === RemoteCameraOutcome.AllImagesSent) {
        if (this.scanReviewItems.length > 0) {
          this.getUIContext().getPromptAction().showToast({ message: '远端拍摄已完成，请预览确认添加附件' });
        } else {
          this.getUIContext().getPromptAction().showToast({ message: '远端未回传图片，请重试' });
        }
      } else {
        this.getUIContext().getPromptAction().showToast({ message: decision.message });
        if (this.scanReviewItems.length === 0) await this.cancelScanReview();
      }
    } else if (decision.outcome === RemoteCameraOutcome.Progress) {
      this.getUIContext().getPromptAction().showToast({ message: decision.message });
    } else if (decision.message.length > 0 && decision.outcome === RemoteCameraOutcome.Unknown) {
      this.getUIContext().getPromptAction().showToast({ message: decision.message });
    }
  }

  private remoteCameraAvailable(): boolean {
    return CoreFeatures.remoteCamera && canIUse('SystemCapability.Collaboration.Service') &&
      RemoteCameraPolicy.localDeviceSupported(deviceInfo.deviceType);
  }

  private remoteCameraDeviceFilter(): CollaborationDeviceFilterType[] {
    const filters: CollaborationDeviceFilterType[] = [CollaborationDeviceFilterType.PHONE];
    if (deviceInfo.deviceType === 'phone' || deviceInfo.deviceType === '2in1') {
      filters.push(CollaborationDeviceFilterType.TABLET);
    }
    return filters;
  }

  @Builder
  private remoteCameraMenu() {
    Menu() {
      createCollaborationServiceMenuItems(
        [CollaborationServiceFilter.TAKE_PHOTO, CollaborationServiceFilter.SCAN_DOCUMENT],
        RemoteCameraPolicy.MAX_IMAGES,
        this.remoteCameraDeviceFilter()
      )
    }
  }

  @Builder
  private composeCover() {
    if (this.scanReviewVisible) {
      this.scanReviewSheet()
    }
  }

  @Builder
  private scanReviewSheet() {
    Column({ space: 8 }) {
      Row() {
        Column({ space: 3 }) {
          Text('其他设备拍摄预览')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_main'))
          Text('确认后才添加到草稿；可调整顺序、移除或重新拍摄。')
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Button('取消')
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor(this.accentColor)
          .onClick((): void => { this.cancelScanReview(); })
      }
      .width('100%')
      .padding({ left: 16, right: 8, top: 12, bottom: 4 })
      if (this.scanReviewItems.length === 0) {
        Column({ space: 8 }) {
          SymbolGlyph($r('sys.symbol.doc'))
            .fontSize(36)
            .fontColor([$r('app.color.text_weak')])
          Text('没有可预览的拍摄结果')
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.scanReviewItems, (item: ScanReviewItem, index: number) => {
              Row({ space: 10 }) {
                if (item.previewable && item.stagedPath.length > 0) {
                  Image(item.stagedPath)
                    .width(58)
                    .height(76)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(8)
                    .backgroundColor($r('app.color.input_bg'))
                } else {
                  Column() {
                    SymbolGlyph($r('sys.symbol.doc'))
                      .fontSize(26)
                      .fontColor([$r('app.color.text_sec')])
                    Text('IMG')
                      .fontSize(10)
                      .fontColor($r('app.color.text_weak'))
                  }
                  .width(58)
                  .height(76)
                  .justifyContent(FlexAlign.Center)
                  .backgroundColor($r('app.color.input_bg'))
                  .borderRadius(8)
                }
                Column({ space: 3 }) {
                  Text(item.name.length > 0 ? item.name : '拍摄图片')
                    .fontSize(13)
                    .fontColor($r('app.color.text_main'))
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${item.mimeType} · ${this.sizeText(item.size)}`)
                    .fontSize(11)
                    .fontColor($r('app.color.text_weak'))
                  if (item.error.length > 0) {
                    Text(item.error)
                      .fontSize(11)
                      .fontColor($r('app.color.danger'))
                      .maxLines(2)
                  } else {
                    Text('来自其他设备')
                      .fontSize(11)
                      .fontColor($r('app.color.text_sec'))
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Column({ space: 2 }) {
                  Button('上移')
                    .buttonStyle(ButtonStyleMode.TEXTUAL)
                    .fontSize(11)
                    .height(28)
                    .enabled(index > 0)
                    .fontColor(this.accentColor)
                    .onClick((): void => { this.reorderScan(index, -1); })
                  Button('下移')
                    .buttonStyle(ButtonStyleMode.TEXTUAL)
                    .fontSize(11)
                    .height(28)
                    .enabled(index < this.scanReviewItems.length - 1)
                    .fontColor(this.accentColor)
                    .onClick((): void => { this.reorderScan(index, 1); })
                  Button('移除')
                    .buttonStyle(ButtonStyleMode.TEXTUAL)
                    .fontSize(11)
                    .height(28)
                    .fontColor($r('app.color.danger'))
                    .onClick((): void => { this.removeScan(index); })
                }
              }
              .width('100%')
              .padding(10)
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(14)
            }, (item: ScanReviewItem, index: number) => `${item.id}-${index}`)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 4, bottom: 12 })
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      Row({ space: 10 }) {
        Button('重新拍摄')
          .buttonStyle(ButtonStyleMode.NORMAL)
          .fontSize(13)
          .height(42)
          .layoutWeight(1)
          .enabled(!this.sending && !this.savingDraft)
          .onClick(async (): Promise<void> => { await this.rescanRemoteReview(); })
        Button(`添加 ${this.scanReviewValidCount()} 个附件`)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .fontSize(13)
          .height(42)
          .layoutWeight(1)
          .enabled(this.scanReviewValidCount() > 0 && !this.sending && !this.savingDraft)
          .onClick(async (): Promise<void> => { await this.confirmScanReview(); })
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: SafeArea.bottomVp() + 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          if (CoreFeatures.remoteCamera) {
            CollaborationServiceStateDialog({
              onState: (stateCode: number, bufferType: string, buffer: ArrayBuffer): void => {
                this.remoteCameraQueue = this.remoteCameraQueue.then((): Promise<void> => {
                  return this.handleRemoteCameraState(stateCode, bufferType, buffer);
                }).catch((error: Error): void => {
                  console.info(`PureMail remote camera state failed: ${error.message}`);
                });
              }
            })
          }
          if (this.editingLocalDraft) {
            Row() {
              Text('本机草稿')
                .fontSize(13)
                .fontColor($r('app.color.text_sec'))
                .layoutWeight(1)
              Button('删除草稿')
                .systemMaterial(GlassMaterial.button())
                .fontSize(13)
                .buttonStyle(ButtonStyleMode.TEXTUAL)
                .fontColor($r('app.color.danger'))
                .onClick(() => { this.discardDraft(); })
            }
            .width('100%')
            .padding({ left: 16, right: 8 })
          }
          Column() {
            Row() {
              Text('发件人')
                .width(52)
                .fontSize(13)
                .fontColor($r('app.color.text_sec'))
              Text(this.senderAccount()?.address ?? '未配置邮箱')
                .fontSize(14)
                .fontColor($r('app.color.text_main'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
            }
            .width('100%')
            .height(40)
            Divider().color($r('app.color.divider_color'))
            Row() {
              Text('收件人')
                .width(52)
                .fontSize(13)
                .fontColor($r('app.color.text_sec'))
              TextInput({ text: this.toAddr, placeholder: '输入邮箱地址' })
                .layoutWeight(1)
                .height(44)
                .backgroundColor(Color.Transparent)
                .padding({ left: 0, right: 4 })
                .fontSize(14)
                .placeholderColor($r('app.color.placeholder'))
                .onChange((value: string) => { this.toAddr = value; })
              Button(this.showOptionalRecipients ? '收起' : '抄送 / 密送')
                .systemMaterial(GlassMaterial.button())
                .fontSize(12)
                .height(36)
                .buttonStyle(ButtonStyleMode.TEXTUAL)
                .fontColor($r('app.color.text_sec'))
                .onClick(() => {
                  this.showOptionalRecipients = !this.showOptionalRecipients;
                })
            }
            if (this.showOptionalRecipients) {
              Divider().color($r('app.color.divider_color'))
              Row() {
                Text('抄送')
                  .width(52)
                  .fontSize(13)
                  .fontColor($r('app.color.text_sec'))
                TextInput({ text: this.ccAddr, placeholder: '选填' })
                  .layoutWeight(1)
                  .height(38)
                  .backgroundColor(Color.Transparent)
                  .padding({ left: 0, right: 0 })
                  .fontSize(14)
                  .placeholderColor($r('app.color.placeholder'))
                  .onChange((value: string) => { this.ccAddr = value; })
              }
              Divider().color($r('app.color.divider_color'))
              Row() {
                Text('密送')
                  .width(52)
                  .fontSize(13)
                  .fontColor($r('app.color.text_sec'))
                TextInput({ text: this.bccAddr, placeholder: '选填' })
                  .layoutWeight(1)
                  .height(38)
                  .backgroundColor(Color.Transparent)
                  .padding({ left: 0, right: 0 })
                  .fontSize(14)
                  .placeholderColor($r('app.color.placeholder'))
                  .onChange((value: string) => { this.bccAddr = value; })
              }
            }
            Divider().color($r('app.color.divider_color'))
            TextInput({ text: this.subject, placeholder: '邮件主题' })
              .width('100%')
              .height(48)
              .padding({ left: 0, right: 0 })
              .fontSize(17)
              .fontWeight(FontWeight.Medium)
              .backgroundColor(Color.Transparent)
              .placeholderColor($r('app.color.placeholder'))
              .onChange((value: string) => { this.subject = value; })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(16)

          Web({ src: $rawfile('core/compose-editor.html'), controller: this.editor })
            .width('100%')
            .height(420)
            .borderRadius(16)
            .clip(true)
            .javaScriptAccess(true)
            .domStorageAccess(false)
            .fileAccess(false)
            .blockNetwork(true)
            .darkMode(this.webDarkMode())
            .forceDarkAccess(false)
            .onPageEnd(() => {
              if (this.editorEnhanced) {
                this.editorLoaded = true;
                this.initializeEditor();
                return;
              }
              this.editor.runJavaScript(EDITOR_ENHANCE_JS).then(() => {
                this.editorEnhanced = true;
                this.editorLoaded = true;
                this.initializeEditor();
              }).catch(() => {
                this.editorLoaded = true;
                this.initializeEditor();
              });
            })

          Row({ space: 8 }) {
            Button('插入超链接')
              .systemMaterial(GlassMaterial.button())
              .height(36)
              .buttonStyle(ButtonStyleMode.TEXTUAL)
              .fontSize(12)
              .fontColor($r('app.color.text_main'))
              .enabled(this.editorReady && !this.sending && !this.savingDraft)
              .onClick((): void => {
                this.showLinkPanel = !this.showLinkPanel;
                if (!this.showLinkPanel) {
                  this.linkText = '';
                  this.linkUrl = '';
                }
              })
            Button(this.inlineImageBusy ? '正在读取…' : '插入图片')
              .systemMaterial(GlassMaterial.button())
              .height(36)
              .buttonStyle(ButtonStyleMode.TEXTUAL)
              .fontSize(12)
              .fontColor($r('app.color.text_main'))
              .enabled(!this.inlineImageBusy && this.editorReady && !this.sending && !this.savingDraft)
              .onClick((): void => { this.insertInlineImage(); })
          }
          .width('100%')
          .padding({ left: 6, right: 6 })

          if (this.showLinkPanel) {
            Column({ space: 8 }) {
              TextInput({ text: this.linkText, placeholder: '链接文字（选填，默认显示地址）' })
                .width('100%')
                .height(42)
                .fontSize(13)
                .backgroundColor($r('app.color.input_bg'))
                .borderRadius(10)
                .placeholderColor($r('app.color.placeholder'))
                .onChange((value: string): void => { this.linkText = value; })
              TextInput({ text: this.linkUrl, placeholder: '链接地址，例如 https://example.com' })
                .width('100%')
                .height(42)
                .fontSize(13)
                .backgroundColor($r('app.color.input_bg'))
                .borderRadius(10)
                .placeholderColor($r('app.color.placeholder'))
                .onChange((value: string): void => { this.linkUrl = value; })
              Row({ space: 8 }) {
                Button('取消')
                  .buttonStyle(ButtonStyleMode.TEXTUAL)
                  .fontSize(13)
                  .fontColor($r('app.color.text_sec'))
                  .onClick((): void => {
                    this.showLinkPanel = false;
                    this.linkText = '';
                    this.linkUrl = '';
                  })
                Blank()
                Button('插入链接')
                  .buttonStyle(ButtonStyleMode.EMPHASIZED)
                  .fontSize(13)
                  .height(36)
                  .backgroundColor(this.accentColor)
                  .fontColor(AccentColors.foreground(this.accentColor))
                  .onClick((): void => { this.insertInlineLink(); })
              }
              .width('100%')
            }
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(16)
          }

          if (this.quoteHtml.length > 0 || this.quotePlain.length > 0) {
            Column({ space: 6 }) {
              Row() {
                Text('原邮件引用')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.text_sec'))
                  .layoutWeight(1)
                Text('发送时保留原格式')
                  .fontSize(11)
                  .fontColor($r('app.color.text_weak'))
              }
              .width('100%')
              Scroll() {
                Text(this.quotePreviewText())
                  .fontSize(13)
                  .lineHeight(20)
                  .fontColor($r('app.color.text_sec'))
                  .width('100%')
              }
              .width('100%')
              .height(220)
              .scrollBar(BarState.Auto)
              .align(Alignment.TopStart)
            }
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(16)
          }

          Column({ space: 6 }) {
            Row() {
              Text(`附件${this.attachments.length > 0 ? `（${this.attachments.length}）` : ''}`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_main'))
                .layoutWeight(1)
              Button(this.choosingAttachments ? '正在读取…' : '＋ 添加附件')
                .systemMaterial(GlassMaterial.button())
                .height(40)
                .buttonStyle(ButtonStyleMode.TEXTUAL)
                .fontSize(13)
                .fontColor($r('app.color.text_main'))
                .enabled(!this.choosingAttachments && !this.sending && !this.savingDraft)
                .onClick(() => { this.addAttachments(); })
            }
            if (this.remoteCameraAvailable()) {
              Row({ space: 8 }) {
                Button('从其他设备拍摄')
                  .buttonStyle(ButtonStyleMode.NORMAL)
                  .height(36)
                  .fontSize(12)
                  .enabled(!this.sending && !this.savingDraft)
                  .bindMenu(this.remoteCameraMenu)
              }
              .width('100%')
              Text('需两台设备登录同一华为账号并开启 WLAN/蓝牙；在手机端拍摄或扫描后回到此页预览确认，不会后台调用摄像头。')
                .fontSize(11)
                .lineHeight(17)
                .fontColor($r('app.color.text_weak'))
                .width('100%')
            }
            ForEach(this.attachments, (attachment: OutgoingAttachment) => {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.doc'))
                  .fontSize(20)
                  .fontColor([$r('app.color.text_sec')])
                Column({ space: 3 }) {
                  Text(attachment.name)
                    .fontSize(13)
                    .fontColor($r('app.color.text_main'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.sizeText(attachment.size))
                    .fontSize(11)
                    .fontColor($r('app.color.text_weak'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                Button({ type: ButtonType.Circle }) {
                  SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
                    .fontSize(20)
                    .fontColor([$r('app.color.text_weak')])
                }
                .systemMaterial(GlassMaterial.button())
                .width(40)
                .height(40)
                .backgroundColor(Color.Transparent)
                .accessibilityText('移除附件')
                .enabled(!this.sending && !this.savingDraft)
                .onClick(() => { this.removeAttachment(attachment); })
              }
              .width('100%')
              .padding({ left: 10, right: 2, top: 3, bottom: 3 })
              .backgroundColor($r('app.color.input_bg'))
              .borderRadius(14)
            }, (attachment: OutgoingAttachment) => `${attachment.name}-${attachment.size}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 14, right: 8, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(16)
        }
        .width('100%')
        .constraintSize({ maxWidth: 796 })
        .padding({ left: 14, right: 14, top: 14, bottom: SafeArea.bottomVp() + 28 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .clip(false)
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(),
      content: {
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { this.closeCompose(); }
        },
        title: {
          mainTitle: '写邮件'
        },
        menu: {
          value: [{
            content: {
              label: this.savingDraft ? '保存中' : '保存草稿',
              icon: $r('sys.symbol.doc_plaintext_and_pencil'),
              action: (): void => { this.saveDraft(); }
            }
          }, {
            content: {
              label: this.sending ? '发送中' : '发送',
              icon: $r('sys.symbol.paperplane'),
              action: (): void => {
                this.send();
              }
            }
          }]
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onReady((ctx: NavDestinationContext) => { this.loadCompose(ctx.pathInfo.param as ComposeRouteParams | null); })
    .onBackPressed((): boolean => {
      if (this.scanReviewVisible) {
        this.cancelScanReview();
        return true;
      }
      if (this.sending) {
        this.getUIContext().getPromptAction().showToast({ message: '邮件正在发送，请稍候' });
        return true;
      }
      this.closeCompose();
      return true;
    })
    .bindContentCover(this.scanReviewVisible, this.composeCover(), {
      modalTransition: ModalTransition.DEFAULT,
      onWillDismiss: (): void => {
        if (this.scanReviewVisible) {
          this.cancelScanReview();
        }
      }
    })
  }
}
