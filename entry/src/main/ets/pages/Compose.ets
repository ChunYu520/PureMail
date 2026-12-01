import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { ComposeParams } from '../common/RouteParams';
import { MailAccount, MailItem, MockData } from '../model/MailModels';
import { AccountStore } from '../common/AccountStore';
import { OAuthManager } from '../common/oauth/OAuthManager';
import { OutgoingAttachment, OutgoingMail } from '../common/mail/OutgoingMail';
import { GraphMailService } from '../common/mail/GraphMailService';
import { MailEvents } from '../common/MailEvents';
import { SettingsStore, THEME_DARK, THEME_LIGHT } from '../common/SettingsStore';
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { webview } from '@kit.ArkWeb';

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
  private scroller: Scroller = new Scroller();
  private editor: webview.WebviewController = new webview.WebviewController();
  private initialText: string = '';
  private initialHtml: string = '';
  private composeLoaded: boolean = false;
  private editorLoaded: boolean = false;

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
    this.sending = true;
    try {
      const outgoing = await this.captureMessage();
      const secret: string = await OAuthManager.getAccessToken(account);
      await GraphMailService.send(secret, outgoing);
      await this.saveToSent(account, outgoing);
      if (this.editingLocalDraft) {
        try {
          await AccountStore.removeComposeDraft(account.id);
        } catch (error) {
          console.info(`PureMail sent draft cleanup failed: ${error}`);
        }
      }
      this.getUIContext().getPromptAction().showToast({ message: '邮件已发送' });
      this.sending = false;
      NavigationBack.pop(this.pageInfos);
    } catch (error) {
      this.sending = false;
      const message: string = error instanceof Error ? error.message : '请检查网络和账户配置';
      this.getUIContext().getPromptAction().showToast({ message: `发送失败：${message}` });
    }
  }

  private async captureMessage(): Promise<OutgoingMail> {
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
    return outgoing;
  }

  private async saveDraft(): Promise<void> {
    if (this.sending || this.savingDraft || this.choosingAttachments) return;
    const account = this.senderAccount();
    if (account === null) return;
    this.savingDraft = true;
    try {
      const outgoing = await this.captureMessage();
      if (!this.editingLocalDraft && await AccountStore.readComposeDraft(account.id) !== null) {
        const choice = await this.getUIContext().getPromptAction().showDialog({
          title: '替换本机草稿？',
          message: '这个账户已有一份本机草稿。',
          buttons: [
            { text: '保留原草稿', color: this.accentColor },
            { text: '替换', color: this.accentColor }
          ]
        });
        if (choice.index !== 1) return;
      }
      await AccountStore.saveComposeDraft(account.id, outgoing);
      this.editingLocalDraft = true;
      this.getUIContext().getPromptAction().showToast({ message: '已保存到本机，再次写邮件时可继续编辑' });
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
        message: '已保存的内容和附件会一起清除。',
        buttons: [
          { text: '取消', color: this.accentColor },
          { text: '删除草稿', color: '#D63C3C' }
        ]
      });
      if (result.index === 1) {
        await AccountStore.removeComposeDraft(account.id);
        this.editingLocalDraft = false;
        NavigationBack.pop(this.pageInfos);
      }
    } catch (error) {
      console.info(`PureMail discard draft interrupted: ${error}`);
    } finally {
      this.savingDraft = false;
    }
  }

  private async loadCompose(params: ComposeParams | null): Promise<void> {
    this.senderAccountId = params?.accountId ?? this.activeAccount()?.id ?? '';
    const account = this.senderAccount();
    let draft: OutgoingMail | null = null;
    if (!params && account !== null) {
      try {
        draft = await AccountStore.readComposeDraft(account.id);
      } catch (error) {
        console.info(`PureMail compose draft restore failed: ${error}`);
      }
    }
    if (draft !== null) {
      this.toAddr = draft.to;
      this.ccAddr = draft.cc;
      this.bccAddr = draft.bcc;
      this.subject = draft.subject;
      this.attachments = draft.attachments;
      this.initialText = draft.body;
      this.initialHtml = draft.bodyHtml;
      this.editingLocalDraft = true;
    } else {
      this.toAddr = params?.to ?? '';
      this.ccAddr = params?.cc ?? '';
      this.subject = params?.subject ?? '';
      this.initialText = params?.body ?? '';
      const signature = account === null ? null : SettingsStore.signatureForAccount(account.id);
      if (signature !== null && signature.content.length > 0 &&
        this.initialText.indexOf(signature.content) < 0) {
        this.initialText = this.initialText.length > 0 ?
          `${this.initialText}\n\n${signature.content}` : signature.content;
      }
    }
    this.showOptionalRecipients = this.ccAddr.length > 0 || this.bccAddr.length > 0;
    this.composeLoaded = true;
    await this.initializeEditor();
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

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          if (this.editingLocalDraft) {
            Row() {
              Text('本机草稿')
                .fontSize(13)
                .fontColor($r('app.color.text_sec'))
                .layoutWeight(1)
              Button('删除草稿')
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

          Web({ src: $rawfile('compose-editor.html'), controller: this.editor })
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
              this.editorLoaded = true;
              this.initializeEditor();
            })

          Column({ space: 6 }) {
            Row() {
              Text(`附件${this.attachments.length > 0 ? `（${this.attachments.length}）` : ''}`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_main'))
                .layoutWeight(1)
              Button(this.choosingAttachments ? '正在读取…' : '＋ 添加附件')
                .height(40)
                .buttonStyle(ButtonStyleMode.TEXTUAL)
                .fontSize(13)
                .fontColor($r('app.color.text_main'))
                .enabled(!this.choosingAttachments && !this.sending && !this.savingDraft)
                .onClick(() => { this.addAttachments(); })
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
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        originalStyle: {
          backgroundStyle: { backgroundColor: $r('app.color.frost_top') }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.frost_bottom'),
            blurRadius: 36
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      },
      content: {
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { NavigationBack.pop(this.pageInfos); }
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
    .onReady((ctx: NavDestinationContext) => { this.loadCompose(ctx.pathInfo.param as ComposeParams | null); })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
