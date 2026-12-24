import { AccountStore } from '../core/common/AccountStore';
import { MailEvents } from '../core/common/MailEvents';
import { ReadPresentation } from '../common/ReadPresentation';
import { GlassMaterial } from '../common/GlassMaterial';
import { HdsNavDestination, HdsNavigationMenuContentOptions, HdsNavigationMenuItemOptions, HdsTabs, HdsTabsController, hdsMaterial } from '@kit.UIDesignKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { WindowLauncher } from '../core/common/harmony/WindowLauncher';
import { NavigationBack } from '../core/common/NavigationBack';
import { SymbolGlyphModifier } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { MailAi } from '../core/common/MailAi';
import { MailClassifier } from '../core/common/mail/MailClassifier';
import { MailHtml } from '../core/common/mail/MailHtml';
import { GraphMailService } from '../core/common/mail/GraphMailService';
import { OAuthManager } from '../core/common/oauth/OAuthManager';
import { Folders, MailAttachment, MailItem, MockData } from '../core/model/MailModels';
import { MailDetailParams } from '../core/common/RouteParams';
import { MailActions } from '../core/common/mail/MailActions';
import { SettingsStore, THEME_DARK, THEME_LIGHT } from '../core/common/SettingsStore';
import { common } from '@kit.AbilityKit';
import { AttachmentFiles } from '../core/common/mail/AttachmentFiles';
import { ComposeRouteParams, MailQuoteHtml } from '../common/MailQuoteHtml';

@Builder
export function MailDetailBuilder() {
  MailDetail()
}

@Component
struct MailDetail {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_mail_insights_enabled') insightsEnabled: boolean = false;
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State mail: MailItem = new MailItem();
  @State found: boolean = false;
  @State htmlBody: string = '';
  @State htmlViewReady: boolean = false;
  @State htmlLoadStarted: boolean = false;
  @State htmlRenderFailed: boolean = false;
  @State showHtmlBody: boolean = true;
  @State summaryExpanded: boolean = false;
  @State readerHeight: number = 480;
  @State compactReader: boolean = false;
  @State attachments: MailAttachment[] = [];
  @State attachmentsLoading: boolean = false;
  @State attachmentError: string = '';
  @State downloadingAttachment: string = '';
  @StorageLink('puremail_theme_mode') themeMode: number = SettingsStore.themeMode;
  private scroller: Scroller = new Scroller();
  private tabsController: HdsTabsController = new HdsTabsController();
  private bodyController: webview.WebviewController = new webview.WebviewController();

  private deleting: boolean = false;
  @State private starred: boolean = false;
  private starring: boolean = false;
  private visible: boolean = false;
  @State private standalone: boolean = false;

  private closeDetail(): void {
    if (this.standalone) {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      context.terminateSelf();
    } else {
      NavigationBack.pop(this.pageInfos);
    }
  }

  private async openReaderWindow(): Promise<void> {
    if (!CoreFeatures.multiWindow || !this.found) return;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const opened: boolean = await WindowLauncher.openReader(context, this.mail.accountId, this.mail.id, true);
      if (!opened) {
        this.getUIContext().getPromptAction().showToast({ message: '当前设备不支持独立窗口，已使用应用内分栏阅读' });
      }
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开独立阅读窗口' });
    }
  }

  private readerMenu(): HdsNavigationMenuContentOptions {
    const items: HdsNavigationMenuItemOptions[] = [];
    if (CoreFeatures.multiWindow && this.found) {
      items.push({
        content: {
          icon: $r('sys.symbol.square_and_pencil'),
          label: '在新窗口阅读',
          action: (): void => { this.openReaderWindow(); }
        }
      });
    }
    const menu: HdsNavigationMenuContentOptions = {
      value: items,
      maxCount: items.length > 0 ? items.length : 1
    };
    if (CoreFeatures.multiWindow && deviceInfo.deviceType === 'tablet' && this.found) {
      menu.multiWindowEntryInAPPMenu = {
        want: WindowLauncher.readWant(this.mail.accountId, this.mail.id, 'hds')
      };
      menu.maxCount = items.length + 1;
    }
    return menu;
  }

  private async setStar(enabled: boolean): Promise<void> {
    if (this.starring) return;
    this.starring = true;
    try {
      const saved = await MailActions.setFlag(this.mail, 'star', enabled);
      this.starred = enabled;
      if (!saved && this.visible) {
        this.getUIContext().getPromptAction().showToast({ message: '本机缓存更新失败，请重新同步' });
      }
    } catch (_) {
      if (this.visible) {
        this.getUIContext().getPromptAction().showToast({
          message: '星标更新失败，请重试'
        });
      }
    } finally {
      this.starring = false;
    }
  }

  private loadMail(id: string, invalidate: () => void): void {
    const m: MailItem | undefined = MockData.findMailById(id);
    if (m !== undefined) {
      this.mail = m;
      this.starred = m.isStarred;
      this.attachments = m.attachments;
      this.htmlBody = m.bodyHtml;
      this.showHtmlBody = true;
      this.htmlRenderFailed = false;
      this.htmlLoadStarted = false;
      this.found = true;
      const prompt = this.getUIContext().getPromptAction();
      ReadPresentation.opened(m, invalidate, (message: string): void => {
        if (MockData.findAccountById(m.accountId)?.isActive) prompt.showToast({ message: message });
      });
    }
  }

  private loadHtmlBody(): void {
    if (!this.htmlViewReady || this.htmlLoadStarted || this.htmlBody.length === 0) return;
    try {
      this.htmlLoadStarted = true;
      this.bodyController.loadData(MailHtml.document(this.htmlBody), 'text/html', 'UTF-8',
        'https://puremail.invalid/');
    } catch (error) {
      this.htmlLoadStarted = false;
      this.htmlRenderFailed = true;
      console.info(`PureMail mail HTML render failed: ${error}`);
    }
  }

  private async openWebLink(link: string): Promise<void> {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(link, { appLinkingOnly: false });
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开此网页链接' });
    }
  }

  private handleNavigation(request: WebResourceRequest): boolean {
    if (!request.isMainFrame()) return false;
    const link = request.getRequestUrl();
    if (link === 'about:blank' || link === 'https://puremail.invalid/' ||
      link.startsWith('https://puremail.invalid/#')) return false;
    if (!request.isRequestGesture()) return true;
    if (/^https?:\/\/[^\s/]+[^\s]*$/i.test(link) && !link.startsWith('https://puremail.invalid/')) {
      this.openWebLink(link);
    } else {
      this.getUIContext().getPromptAction().showToast({ message: '仅支持打开完整的网页链接' });
    }
    return true;
  }

  private zoomBody(factor: number): void {
    try {
      this.bodyController.zoom(factor);
    } catch (_) {
      this.getUIContext().getPromptAction().showToast({ message: '暂时无法缩放，请稍后重试' });
    }
  }

  private webDarkMode(): WebDarkMode {
    if (this.themeMode === THEME_DARK) return WebDarkMode.On;
    if (this.themeMode === THEME_LIGHT) return WebDarkMode.Off;
    return WebDarkMode.Auto;
  }

  private toggleHtmlBody(): void {
    if (this.showHtmlBody) {
      this.showHtmlBody = false;
      this.htmlViewReady = false;
      this.htmlLoadStarted = false;
      return;
    }
    // The Web component is conditionally mounted. Give each mount a fresh
    // load handshake so switching back from plain text cannot leave a blank
    // WebView with a stale "already loaded" flag.
    this.bodyController = new webview.WebviewController();
    this.htmlViewReady = false;
    this.htmlLoadStarted = false;
    this.htmlRenderFailed = false;
    this.showHtmlBody = true;
  }

  private loadInlineImages(): void {
    if (this.mail.serverId.length === 0 || this.htmlBody.indexOf('cid:') < 0) return;
    const account = MockData.findAccountById(this.mail.accountId);
    if (account === undefined) return;
    OAuthManager.getAccessToken(account).then((token: string): void => {
      GraphMailService.resolveInlineImages(token, this.mail.serverId, this.htmlBody)
        .then((resolved: string): void => {
          if (resolved !== this.htmlBody) {
            this.htmlBody = resolved;
            this.htmlLoadStarted = false;
            this.loadHtmlBody();
          }
        }).catch((): void => {
          console.info('PureMail inline image loading failed');
        });
    }).catch((): void => {
      console.info('PureMail inline image authentication unavailable');
    });
  }

  private async loadAttachments(): Promise<void> {
    if (this.attachmentsLoading || !this.mail.hasAttachment || this.mail.serverId.length === 0) return;
    const account = MockData.findAccountById(this.mail.accountId);
    if (account === undefined) return;
    this.attachmentsLoading = true;
    this.attachmentError = '';
    try {
      const token = await OAuthManager.getAccessToken(account);
      const id = this.mail.id;
      const serverId = this.mail.serverId;
      const attachments = await GraphMailService.listAttachments(token, serverId);
      const current = MockData.findMailById(id);
      if (!current || current.serverId !== serverId || this.mail.id !== id) return;
      this.attachments = attachments;
      if (JSON.stringify(current.attachments) !== JSON.stringify(attachments)) {
        current.attachments = attachments;
        MailEvents.notify();
        AccountStore.cacheAttachmentNames(current).catch((): void => {
          console.info('PureMail attachment name cache unavailable');
        });
      }
    } catch (error) {
      this.attachmentError = error instanceof Error ? error.message : '请检查网络连接后重试';
    } finally {
      this.attachmentsLoading = false;
    }
  }

  private async saveAttachment(attachment: MailAttachment): Promise<void> {
    if (this.downloadingAttachment.length > 0) return;
    const account = MockData.findAccountById(this.mail.accountId);
    if (account === undefined || attachment.serverId.length === 0) return;
    this.downloadingAttachment = attachment.serverId;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (!await AttachmentFiles.save(context, this.mail, attachment)) return;
      this.getUIContext().getPromptAction().showToast({ message: '附件已保存' });
    } catch (error) {
      const message = error instanceof Error ? error.message : '请检查网络或文件保存位置';
      this.getUIContext().getPromptAction().showToast({ message: `保存附件失败：${message}` });
    } finally {
      this.downloadingAttachment = '';
    }
  }

  private openCompose(mode: string): void {
    const prefix: string = mode === 'reply' ? 'Re: ' : 'Fwd: ';
    const subject: string = this.mail.subject.startsWith(prefix) ?
      this.mail.subject : `${prefix}${this.mail.subject}`;
    const quoted: string = mode === 'reply' ?
      `\n\n--- 原邮件 ---\n${this.mail.fromName} 写道：\n${this.mail.body}` :
      `\n\n--- 转发邮件 ---\n发件人：${this.mail.fromName} <${this.mail.fromAddr}>\n时间：${this.mail.dateText}\n\n${this.mail.body}`;
    const quotedHtml: string = MailQuoteHtml.buildQuotedHtml(mode, this.mail.fromName,
      this.mail.fromAddr, this.mail.dateText, this.mail.bodyHtml, this.mail.body);
    const p: ComposeRouteParams = {
      subject: subject,
      accountId: this.mail.accountId,
      to: mode === 'reply' ? this.mail.fromAddr : '',
      body: quoted,
      bodyHtml: quotedHtml
    };
    this.pageInfos.pushPathByName('Compose', p);
  }

  private async deleteMail(confirmed: boolean = false): Promise<void> {
    if (this.deleting) return;
    if (this.mail.folder === 'trash' && !confirmed) {
      this.getUIContext().showAlertDialog({
        title: '彻底删除这封邮件？',
        message: '删除后无法恢复。',
        primaryButton: { value: '取消', action: (): void => {} },
        secondaryButton: {
          value: '彻底删除', fontColor: $r('app.color.danger'),
          action: (): void => { this.deleteMail(true); }
        }
      });
      return;
    }
    this.deleting = true;
    try {
      const saved = await MailActions.fileMail(this.mail, Folders.TRASH, confirmed);
      if (!this.visible) return;
      this.getUIContext().getPromptAction().showToast({
        message: !saved ? '已从服务器删除，请刷新本机缓存' : confirmed ? '已彻底删除' : '已移入已删除邮件'
      });
      this.closeDetail();
    } catch (_) {
      if (this.visible) this.getUIContext().getPromptAction().showToast({ message: '删除失败，请刷新后重试' });
    } finally {
      this.deleting = false;
    }
  }

  private actionIcon(icon: Resource, color: ResourceColor): SymbolGlyphModifier {
    return new SymbolGlyphModifier(icon)
      .renderingStrategy(SymbolRenderingStrategy.SINGLE)
      .fontColor([color]);
  }

  build() {
    HdsNavDestination() {
      HdsTabs({ controller: this.tabsController }) {
        TabContent() {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              if (!this.found) {
                Text('邮件不存在或已被删除')
                  .fontSize(14)
                  .fontColor($r('app.color.text_sec'))
                  .padding({ top: 40 })
              } else {
                Text(this.mail.subject || '（无主题）')
                  .fontSize(this.compactReader ? 21 : 24)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.text_main'))
                  .width('100%')
                  .lineHeight(this.compactReader ? 30 : 34)

                Row({ space: 10 }) {
                  Stack({ alignContent: Alignment.Center }) {
                    Circle()
                      .width(44)
                      .height(44)
                      .fill(MockData.senderColor(this.mail.fromAddr || this.mail.fromName))
                    Text(MockData.avatarChar(this.mail.fromName))
                      .fontSize(16)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(Color.White)
                  }
                  Column({ space: 3 }) {
                    Text(this.mail.fromName || this.mail.fromAddr)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_main'))
                      .maxLines(1)
                    Text(this.mail.fromAddr)
                      .fontSize(12)
                      .fontColor($r('app.color.text_sec'))
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${MockData.accountLabel(this.mail.accountId)} · ${this.mail.dateText}` +
                      (this.insightsEnabled ? ` · ${MailClassifier.category(this.mail)}` : ''))
                      .fontSize(13)
                      .fontColor($r('app.color.text_weak'))
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')

                if (this.insightsEnabled) {
                  Column({ space: 6 }) {
                    if (this.compactReader) {
                      Button(this.summaryExpanded ? '收起邮件重点' : '查看邮件重点')
                        .systemMaterial(GlassMaterial.button())
                        .height(40)
                        .buttonStyle(ButtonStyleMode.TEXTUAL)
                        .fontSize(13)
                        .fontColor(this.accentColor)
                        .onClick(() => { this.summaryExpanded = !this.summaryExpanded; })
                    } else {
                      Text('邮件重点 · 规则提取（试验）')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.accentColor)
                    }
                    if (!this.compactReader || this.summaryExpanded) {
                      Text(MailAi.summarize(this.mail))
                        .fontSize(13)
                        .fontColor($r('app.color.text_main'))
                        .lineHeight(20)
                        .maxLines(this.summaryExpanded ? 100 : 4)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                    }
                    if (!this.compactReader && MailAi.summarize(this.mail).length > 120) {
                      Text(this.summaryExpanded ? '收起' : '展开重点内容')
                        .fontSize(12)
                        .fontColor(this.accentColor)
                        .onClick((): void => { this.summaryExpanded = !this.summaryExpanded; })
                    }
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .padding(this.compactReader ? 6 : 14)
                  .linearGradient({
                    direction: GradientDirection.RightBottom,
                    colors: [[$r('app.color.grad_top'), 0], [$r('app.color.grad_bottom'), 1]]
                  })
                  .borderRadius(18)
                }

                if (this.mail.hasAttachment || this.attachments.length > 0) {
                  Column({ space: 10 }) {
                    Text(this.attachments.length > 0 ? `附件 · ${this.attachments.length} 个` : '附件')
                      .fontSize(12)
                      .fontColor($r('app.color.text_sec'))
                    if (this.attachmentsLoading) {
                      Text('正在加载附件…').fontSize(13).fontColor($r('app.color.text_sec'))
                    } else if (this.attachmentError.length > 0) {
                      Text(this.attachmentError).fontSize(13).fontColor($r('app.color.text_sec'))
                      Button('重试加载')
                        .systemMaterial(GlassMaterial.button())
                        .buttonStyle(ButtonStyleMode.TEXTUAL)
                        .fontColor(this.accentColor)
                        .onClick(() => { this.loadAttachments(); })
                    } else if (this.attachments.length === 0) {
                      Text('服务器未返回可保存的附件').fontSize(13).fontColor($r('app.color.text_sec'))
                    }
                    ForEach(this.attachments, (att: MailAttachment) => {
                      Row({ space: 10 }) {
                        Stack({ alignContent: Alignment.Center }) {
                          Circle()
                            .width(34)
                            .height(34)
                            .fill($r('app.color.input_bg'))
                          SymbolGlyph($r('sys.symbol.paperclip'))
                            .fontSize(16)
                            .fontColor([$r('app.color.text_sec')])
                        }
                        Column({ space: 2 }) {
                          Text(att.name)
                            .fontSize(13)
                            .fontColor($r('app.color.text_main'))
                            .maxLines(1)
                            .textOverflow({ overflow: TextOverflow.Ellipsis })
                          Text(att.sizeText)
                            .fontSize(11)
                            .fontColor($r('app.color.text_weak'))
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        if (att.isReference) {
                          Text('云端链接').fontSize(12).fontColor($r('app.color.text_sec'))
                        } else if (att.serverId) {
                          Button(this.downloadingAttachment === att.serverId ? '正在保存…' : '保存')
                            .systemMaterial(GlassMaterial.button())
                            .buttonStyle(ButtonStyleMode.TEXTUAL)
                            .fontSize(13)
                            .fontColor(this.accentColor)
                            .enabled(this.downloadingAttachment.length === 0)
                            .onClick(() => { this.saveAttachment(att); })
                        }
                      }
                      .width('100%')
                    }, (att: MailAttachment, index: number) => att.serverId || `${index}-${att.name}`)
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .padding(14)
                  .backgroundColor($r('app.color.card_bg'))
                  .borderRadius(18)
                }

                Column() {
                  if (this.htmlBody.length > 0) {
                    Row() {
                      if (this.showHtmlBody && !this.htmlRenderFailed) {
                        Button('−', { type: ButtonType.Circle })
                          .systemMaterial(GlassMaterial.button())
                          .buttonStyle(ButtonStyleMode.TEXTUAL)
                          .fontSize(22)
                          .width(44)
                          .height(44)
                          .accessibilityText('缩小邮件正文')
                          .onClick((): void => { this.zoomBody(0.8); })
                        Button('+', { type: ButtonType.Circle })
                          .systemMaterial(GlassMaterial.button())
                          .buttonStyle(ButtonStyleMode.TEXTUAL)
                          .fontSize(22)
                          .width(44)
                          .height(44)
                          .accessibilityText('放大邮件正文')
                          .onClick((): void => { this.zoomBody(1.25); })
                      }
                      Blank()
                      Text(this.showHtmlBody ? '显示纯文本' : '查看邮件图文版')
                        .height(44)
                        .fontSize(14)
                        .fontColor(this.accentColor)
                        .onClick((): void => { this.toggleHtmlBody(); })
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.End)
                    .margin({ bottom: 8 })
                  }
                  if (this.showHtmlBody && this.htmlBody.length > 0 && !this.htmlRenderFailed) {
                    Web({ src: 'about:blank', controller: this.bodyController, renderMode: RenderMode.ASYNC_RENDER })
                      .width('100%')
                      .textZoomRatio(this.compactReader ? 120 : 100)
                      .zoomAccess(true)
                      .height(this.readerHeight)
                      .nestedScroll({
                        scrollForward: NestedScrollMode.PARENT_FIRST,
                        scrollBackward: NestedScrollMode.SELF_FIRST
                      })
                      .onOverrideUrlLoading((request: WebResourceRequest): boolean => this.handleNavigation(request))
                      .overScrollMode(OverScrollMode.NEVER)
                      .darkMode(this.webDarkMode())
                      .forceDarkAccess(true)
                      .backgroundColor($r('app.color.card_bg'))
                      .imageAccess(true)
                      .onlineImageAccess(true)
                      .javaScriptAccess(false)
                      .domStorageAccess(false)
                      .fileAccess(false)
                      .onControllerAttached((): void => {
                        this.htmlViewReady = true;
                        // Wait for the initial about:blank page to finish before replacing it.
                        setTimeout((): void => { this.loadHtmlBody(); }, 300);
                      })
                      .onPageEnd((): void => { this.loadHtmlBody(); })
                      .onErrorReceive((event): void => {
                        if (event.request.isMainFrame()) {
                          this.htmlRenderFailed = true;
                        }
                      })
                  } else {
                    if (this.htmlRenderFailed) {
                      Text('邮件图文版暂不可用，以下显示正文文本')
                        .fontSize(11)
                        .fontColor($r('app.color.text_sec'))
                        .margin({ bottom: 6 })
                    }
                    Text(this.mail.body)
                      .fontSize(this.compactReader ? 17 : 18)
                      .fontColor($r('app.color.text_main'))
                      .lineHeight(this.compactReader ? 28 : 30)
                      .width('100%')
                      .padding(this.compactReader ? { left: 10, right: 10 } : {})
                  }
                }
                .width('100%')
                .alignItems(HorizontalAlign.Start)
                .padding(this.compactReader ? { left: 0, right: 0, top: 10, bottom: 12 } :
                  { left: 16, right: 16, top: 16, bottom: 16 })
                .backgroundColor($r('app.color.card_bg'))
                .borderRadius(18)
                .clip(true)
              }
            }
            .width('100%')
            .constraintSize({ maxWidth: 760 })
            .padding({ left: this.compactReader ? 8 : 12, right: this.compactReader ? 8 : 12, top: 12, bottom: 140 })
          }
          .width('100%')
          .height('100%')
          .onAreaChange((_oldArea: Area, area: Area): void => {
            const width = Number(area.width);
            const height = Number(area.height);
            if (height > 0) this.readerHeight = Math.max(160, height - 156);
            if (width > 0) this.compactReader = width < 500;
          })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .clip(true)
        }
        .tabBar(new BottomTabBarStyle({
          normal: this.actionIcon($r('sys.symbol.arrowshape_turn_up_left'), $r('app.color.text_sec')),
          selected: this.actionIcon($r('sys.symbol.arrowshape_turn_up_left'), this.accentColor)
        }, '回复'))

        TabContent() {
          Column().width('100%').height('100%')
        }
        .tabBar(new BottomTabBarStyle({
          normal: this.actionIcon($r('sys.symbol.arrowshape_turn_up_right'), $r('app.color.text_sec')),
          selected: this.actionIcon($r('sys.symbol.arrowshape_turn_up_right'), this.accentColor)
        }, '转发'))

        TabContent() {
          Column().width('100%').height('100%')
        }
        .tabBar(new BottomTabBarStyle({
          normal: this.actionIcon(this.starred ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'),
            this.starred ? $r('app.color.star_color') : $r('app.color.text_sec')),
          selected: this.actionIcon($r('sys.symbol.star_fill'), $r('app.color.star_color'))
        }, '星标'))

        TabContent() {
          Column().width('100%').height('100%')
        }
        .tabBar(new BottomTabBarStyle({
          normal: this.actionIcon($r('sys.symbol.trash'), $r('app.color.danger')),
          selected: this.actionIcon($r('sys.symbol.trash'), $r('app.color.danger'))
        }, '删除'))
      }
      .barPosition(BarPosition.End)
      .vertical(false)
      .scrollable(false)
      .barOverlap(true)
      .barFloatingStyle({
        barWidth: { smallWidth: 348, mediumWidth: 420, largeWidth: 480 },
        barBottomMargin: 12,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
        }
      })
      .onTabBarClick((index: number) => {
        if (!this.found || this.deleting) return;
        if (index === 0) {
          this.openCompose('reply');
        } else if (index === 1) {
          this.openCompose('forward');
        } else if (index === 2) {
          this.setStar(!this.starred);
        } else if (index === 3) {
          this.deleteMail();
        }
      })
      .onContentWillChange(() => false)
      .backgroundColor($r('app.color.page_bg'))
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(),
      content: {
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { this.closeDetail(); }
        },
        title: {
          mainTitle: '邮件详情'
        },
        menu: this.readerMenu()
      }
    })
    .bindToScrollable([this.scroller])
    .onReady((ctx: NavDestinationContext) => {
      const p = ctx.pathInfo.param as MailDetailParams;
      if (p) {
        this.standalone = p.standalone === true;
        this.loadMail(p.mailId, p.onChanged);
        this.loadInlineImages();
        if (!this.attachments.length) this.loadAttachments();
      }
    })
    .onShown(() => { this.visible = true; })
    .onHidden(() => { this.visible = false; })
    .onWillDisappear(() => { this.visible = false; })
    .onBackPressed((): boolean => {
      this.closeDetail();
      return true;
    })
  }
}
