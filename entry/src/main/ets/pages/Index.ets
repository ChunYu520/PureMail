import { ReadPresentation } from '../common/ReadPresentation';
import { AdaptiveLayout } from '../core/common/harmony/AdaptiveLayout';
import { NotificationService } from '../core/common/NotificationService';
import { AppUpdate } from '../core/common/AppUpdate';
import { AccentColors } from '../core/common/AccentColors';
import { BlurStrategy, HdsNavigation, HdsNavigationMenuContentOptions, HdsNavigationMenuItemOptions, HdsNavigationTitleMode, HdsSideBar, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { Want, common } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { WindowLauncher } from '../core/common/harmony/WindowLauncher';
import { FormHostPublisher } from '../core/common/harmony/FormHostPublisher';
import { VisualService } from '../core/common/harmony/VisualService';
import { ComposeParams } from '../core/common/RouteParams';
import { ComposeWindowPreference } from '../common/ComposeWindowPreference';
import { GlassMaterial } from '../common/GlassMaterial';
import { CapsuleSegmentButtonV2, ColorMetrics, display, LengthMetrics, SegmentButtonV2Items, SymbolGlyphModifier } from '@kit.ArkUI';
import { SettingsPanel } from './Settings';
import { SettingsStore } from '../core/common/SettingsStore';
import { SafeArea } from '../core/common/SafeArea';
import { AccountSwitcher } from '../components/AccountSwitcher';
import { SideBarPanel } from '../components/SideBarPanel';
import { MailListPanel } from '../components/MailListPanel';
import { AuthType, FolderInfo, Folders, MailAccount, MailItem, MockData } from '../core/model/MailModels';
import { MailDetailParams } from '../core/common/RouteParams';
import { AccountStore } from '../core/common/AccountStore';
import { MailActions } from '../core/common/mail/MailActions';
import { MailSync } from '../core/common/mail/MailSync';

@Entry
@Component
struct Index {
  @Provide('pageInfos') pageInfos: NavPathStack = new NavPathStack();
  @State showSideBar: boolean = false;
  @State menuResetTick: number = 0;
  // Share the active folder with the ability so every app launch can replace
  // a restored ArkUI state before HDS navigation is rendered.
  @StorageLink('puremail_current_folder') @Watch('onCurrentFolderChanged') currentFolder: string = Folders.INBOX;
  @State private folderNavigationUnlocked: boolean = false;
  @State refreshTick: number = 0;
  @State sidebarTick: number = 0;
  @State pageIn: boolean = false;
  @State onlyUnread: boolean = false;
  @State mailSegment: number = 0;
  @State inboxLaunchTick: number = 0;
  @State searchTick: number = 0;
  @State syncError: string = '';
  @State syncing: boolean = false;
  private manualSyncPending: boolean = false;
  @State storeReady: boolean = false;
  @State private termsAccepted: boolean = false;
  @State private agreementChecked: boolean = false;
  @State showSettings: boolean = false;
  @State private viewportWidth: number = 0;
  @State private viewportHeight: number = 0;
  @State private hdsMultiWindowVisible: boolean = false;
  @State showSettingsDetail: boolean = false;
  @State storeError: string = '';
  @State hasMicrosoftAccount: boolean = false;
  @State activeAccountId: string = '';
  @State folders: FolderInfo[] = Folders.list;
  @State private accountSwitchProgress: number = 1;
  @State private accountSwitchOffset: number = 0;
  private switchingAccount: boolean = false;
  private accountSwitchFrame: number = -1;
  @StorageProp('puremail_show_home_accounts') showHomeAccounts: boolean = false;
  @StorageProp('puremail_accent_color') @Watch('onAccentColorChanged') accentColor: string = '#2B5CE6';
  @State materialLevel: hdsMaterial.MaterialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  @StorageLink('puremail_mail_version') @Watch('onMailVersion') mailVersion: number = 0;
  @StorageLink('puremail_foreground_tick') @Watch('onForegroundTick') foregroundTick: number = 0;
  @StorageLink('puremail_launch_tick') @Watch('onLaunchTick') launchTick: number = 0;
  private homeScroller: Scroller = new Scroller();
  private segmentItems: SegmentButtonV2Items = new SegmentButtonV2Items([
    { text: '重点' },
    { text: '其他' }
  ]);
  // Keep the ColorMetrics instance stable. Rebuilding it on every page update
  // makes CapsuleSegmentButtonV2 treat the selected capsule color as changed and
  // replay its state animation, which reads as a flicker in the title bar.
  private segmentSelectedColor: ColorMetrics = ColorMetrics.numeric(0x2B5CE6);

  private onAccentColorChanged(): void {
    this.segmentSelectedColor = ColorMetrics.numeric(parseInt(this.accentColor.replace('#', ''), 16));
  }

  private isNavigableFolder(key: string): boolean {
    return this.folders.some((folder: FolderInfo): boolean => folder.key === key);
  }

  private onCurrentFolderChanged(): void {
    // A restored HDS/ArkUI selection is not a user folder choice. Keep startup
    // locked to inbox until the user explicitly selects a folder in the menu.
    if (!this.folderNavigationUnlocked && this.currentFolder !== Folders.INBOX) {
      this.currentFolder = Folders.INBOX;
      this.refreshTick = this.refreshTick + 1;
      return;
    }
    if (this.isNavigableFolder(this.currentFolder)) return;
    this.currentFolder = Folders.INBOX;
    this.refreshTick = this.refreshTick + 1;
  }

  private resetInboxState(resetSidebar: boolean = true): void {
    this.currentFolder = Folders.INBOX;
    this.onlyUnread = false;
    if (resetSidebar) this.showSideBar = this.isWide();
    setTimeout((): void => {
      this.homeScroller.scrollToIndex(0);
    }, 0);
  }

  private resetHomeEntry(resetSidebar: boolean = true): void {
    // Keep HdsNavigation's own stack intact; only reset the mail view state.
    // Clearing its stack while the sidebar is mounted can restore a stale
    // selected folder from the HDS menu.
    this.folderNavigationUnlocked = false;
    this.menuResetTick = this.menuResetTick + 1;
    this.resetInboxState(resetSidebar);
    this.refreshTick = this.refreshTick + 1;
    this.sidebarTick = this.sidebarTick + 1;
  }

  private onLaunchTick(): void {
    if (this.launchTick <= 0) return;
    this.resetHomeEntry();
    this.openNotificationInbox();
  }

  private async openNotificationInbox(): Promise<void> {
    if (!this.storeReady) return;
    const target = NotificationService.takeLaunch();
    const id = target.accountId;
    if (!id) return;
    const account = MockData.findAccountById(id);
    if (!account || !account.isReal) return;
    if (this.pageInfos.getAllPathName().includes('Compose')) {
      this.getUIContext().getPromptAction().showToast({ message: '有新邮件，当前写信内容已保留' });
      return;
    }
    this.showSettingsDetail = false;
    this.showSettings = false;
    this.showSideBar = false;
    this.pageInfos.clear();
    this.mailSegment = 0;
    this.inboxLaunchTick++;
    this.resetInboxState(false);
    if (id !== this.activeAccountId) await this.switchAccount(id);
    else this.refreshCurrentMailbox();
    if (!target.mailId || id !== this.activeAccountId || this.pageInfos.size() > 0) return;
    const mail = MockData.findMailById(target.mailId);
    if (mail && mail.accountId === id && mail.folder === Folders.INBOX) this.openMail(mail.id);
  }

  private openMail(id: string): void {
    const mail = MockData.findMailById(id);
    if (!mail || mail.accountId !== this.activeAccountId || this.pageInfos.size() > 0) return;
    this.showSideBar = false;
    const params: MailDetailParams = {
      mailId: id,
      accountId: mail.accountId,
      onChanged: (): void => {
        if (this.activeAccountId !== mail.accountId) return;
        this.refreshTick++;
        this.sidebarTick++;
      }
    };
    this.pageInfos.pushPathByName('MailDetail', params);
  }

  private onForegroundTick(): void {
    if (this.foregroundTick <= 0) return;
    this.refreshCurrentMailbox();
    this.checkMarketUpdate();
  }

  private checkMarketUpdate(): void {
    if (!this.storeReady || !this.termsAccepted || this.showSettings || this.pageInfos.size() > 0) return;
    AppUpdate.check(this.getUIContext(), false, (): boolean => !this.showSettings && this.pageInfos.size() === 0);
  }

  private onMailVersion(): void {
    const previousAccountId: string = this.activeAccountId;
    this.syncAccountSession();
    if (CoreFeatures.forms) {
      try {
        FormHostPublisher.schedule(this.getUIContext().getHostContext() as common.Context);
      } catch (_) {}
    }
    if (this.activeAccountId !== previousAccountId) {
      this.pageInfos.clear();
      this.resetHomeEntry();
      this.refreshCurrentMailbox();
      return;
    }
    if (!this.isNavigableFolder(this.currentFolder)) this.currentFolder = Folders.INBOX;
    this.sidebarTick = this.sidebarTick + 1;
    this.refreshTick = this.refreshTick + 1;
  }

  private syncAccountSession(): void {
    const wasSignedIn: boolean = this.hasMicrosoftAccount;
    this.updateMicrosoftAccountState();
    if (!wasSignedIn && this.hasMicrosoftAccount) {
      this.resetInboxState();
    } else if (wasSignedIn && !this.hasMicrosoftAccount) {
      this.resetInboxState();
      this.pageInfos.clear();
    }
  }

  private updateMicrosoftAccountState(): void {
    let found: boolean = false;
    for (let i = 0; i < MockData.accounts.length; i++) {
      const account = MockData.accounts[i];
      if (account.isReal && account.authType === AuthType.OAuth2 &&
        account.oauthProvider === 'microsoft') {
        found = true;
        break;
      }
    }
    this.hasMicrosoftAccount = found;
    const active: MailAccount | undefined = MockData.accounts.find((account: MailAccount): boolean => account.isActive);
    this.activeAccountId = active?.id ?? '';
    this.syncError = active?.syncStatus ?? '';
    const folders = Folders.forAccount(this.activeAccountId);
    if (folders.length !== this.folders.length ||
      folders.some((item: FolderInfo, i: number): boolean => item.key !== this.folders[i].key ||
        item.label !== this.folders[i].label || item.depth !== this.folders[i].depth ||
        item.symbol !== this.folders[i].symbol)) {
      this.folders = folders;
    }
    if (this.viewportWidth > 0) this.refreshHdsEntry(this.viewportWidth, this.viewportHeight);
  }

  private async initializeAccountState(): Promise<void> {
    this.storeError = '';
    try {
      const context = getContext(this);
      await Promise.all([
        AccountStore.init(context),
        SettingsStore.init(context).catch((error: Error): void => {
          console.info('PureMail welcome preference load failed: ' + error.message);
        })
      ]);
      MockData.clearDemoData();
      this.syncAccountSession();
      this.resetInboxState();
      this.termsAccepted = SettingsStore.welcomeAccepted;
      this.storeReady = true;
      this.checkMarketUpdate();
      if (CoreFeatures.forms) FormHostPublisher.schedule(context);
      if (this.hasMicrosoftAccount) {
        await this.openNotificationInbox();
        await this.refreshCurrentMailbox();
        if (CoreFeatures.forms) FormHostPublisher.schedule(context);
      }
    } catch (error) {
      this.storeReady = false;
      this.storeError = error instanceof Error ? error.message : `${error}`;
      console.info(`PureMail startup initialization failed: ${this.storeError}`);
    }
  }

  private async refreshCurrentMailbox(): Promise<void> {
    if (!this.storeReady || !this.hasMicrosoftAccount || this.syncing) return;
    this.syncing = true;
    try {
      await MailSync.syncAll();
      this.syncError = MockData.findAccountById(this.activeAccountId)?.syncStatus ?? '';
    } catch (error) {
      this.syncError = '同步失败，请检查网络';
    } finally {
      this.syncing = false;
    }
  }

  aboutToAppear(): void {
    this.segmentSelectedColor = ColorMetrics.numeric(parseInt(this.accentColor.replace('#', ''), 16));
    this.resetHomeEntry();
    this.showSideBar = this.isWide();
    const types: Array<hdsMaterial.MaterialType> = hdsMaterial.getSystemMaterialTypes();
    if (types.indexOf(hdsMaterial.MaterialType.IMMERSIVE) < 0) {
      this.materialLevel = hdsMaterial.MaterialLevel.SMOOTH;
    } else {
      this.materialLevel = hdsMaterial.MaterialLevel.EXQUISITE;
    }
    animateTo({ curve: Curve.EaseOut,
      duration: CoreFeatures.hdsVisual ? VisualService.motionMs(400) : 400 }, () => {
      this.pageIn = true;
    });
    this.initializeAccountState();
  }

  private isWide(): boolean {
    if (this.viewportWidth > 0) return this.viewportWidth >= AdaptiveLayout.MEDIUM_MIN_VP;
    const d: display.Display = display.getDefaultDisplaySync();
    const wVp: number = d.width / d.densityPixels;
    return wVp >= AdaptiveLayout.MEDIUM_MIN_VP;
  }

  private refreshHdsEntry(width: number, height: number): void {
    const landscape: boolean = width > height && width >= 600;
    this.hdsMultiWindowVisible = CoreFeatures.multiWindow && this.hasMicrosoftAccount &&
      deviceInfo.deviceType === 'tablet' && landscape;
  }

  private composeWindowWant(): Want {
    return WindowLauncher.composeWant(this.activeAccountId, '', 'hds');
  }

  private async openNewComposeWindow(): Promise<void> {
    if (!this.hasMicrosoftAccount) {
      this.requestFirstConnection();
      return;
    }
    try {
      const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const opened: boolean = await WindowLauncher.openCompose(context, this.activeAccountId, '', true);
      if (!opened) {
        const composeParams: ComposeParams = {
          subject: '',
          accountId: this.activeAccountId,
          freshCompose: true
        };
        this.pageInfos.pushPathByName('Compose', composeParams);
        this.getUIContext().getPromptAction().showToast({ message: '当前设备不支持独立窗口，已转为应用内分栏' });
      }
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '无法打开新窗口' });
    }
  }

  private navigationMenu(): HdsNavigationMenuContentOptions {
    const items: HdsNavigationMenuItemOptions[] = this.hasMicrosoftAccount ? [
      {
        content: {
          icon: $r('sys.symbol.arrow_2_circlepath'),
          action: (): void => {
            this.syncNow();
          }
        }
      },
      {
        content: {
          icon: $r('sys.symbol.magnifyingglass'),
          label: '搜索',
          action: (): void => {
            this.searchTick = this.searchTick + 1;
          }
        }
      },
      {
        content: {
          icon: $r('sys.symbol.checkmark_circle'),
          label: '全部标为已读',
          action: (): void => { this.markAllRead(); }
        }
      },
      {
        content: {
          icon: $r('sys.symbol.envelope_badge_dot'),
          label: this.onlyUnread ? '显示全部邮件' : '仅看未读',
          action: (): void => { this.toggleOnlyUnread(); }
        }
      },
      {
        content: {
          icon: $r('sys.symbol.gearshape'),
          label: '设置',
          action: (): void => {
            this.showSideBar = false;
            this.showSettings = true;
          }
        }
      }
    ] : [];
    if (this.hasMicrosoftAccount && CoreFeatures.multiWindow) {
      items.push({
        content: {
          icon: $r('sys.symbol.square_and_pencil'),
          label: '新窗口写信',
          action: (): void => { this.openNewComposeWindow(); }
        }
      });
    }
    const menu: HdsNavigationMenuContentOptions = {
      value: items,
      maxCount: this.hdsMultiWindowVisible ? 3 : 2
    };
    if (this.hdsMultiWindowVisible && this.activeAccountId.length > 0) {
      menu.multiWindowEntryInAPPMenu = { want: this.composeWindowWant() };
    }
    return menu;
  }

  private unreadText(tick: number): string {
    const n: number = ReadPresentation.unread(this.currentFolder, this.activeAccountId);
    return n > 0 ? `${n} 封未读` : '';
  }

  private toggleSideBar(): void {
    this.showSideBar = !this.showSideBar;
  }

  private async switchAccount(id: string): Promise<void> {
    if (this.switchingAccount || id === this.activeAccountId) return;
    this.switchingAccount = true;
    const currentIndex: number = MockData.accounts.findIndex((account: MailAccount): boolean =>
      account.id === this.activeAccountId);
    const nextIndex: number = MockData.accounts.findIndex((account: MailAccount): boolean => account.id === id);
    try {
      await AccountStore.setActive(id);
      this.accountSwitchOffset = nextIndex > currentIndex ? 18 : -18;
      this.accountSwitchProgress = 0;
      MockData.setAccountActive(id);
      this.pageInfos.clear();
      this.syncAccountSession();
      this.resetHomeEntry(false);
      this.animateAccountSwitch();
      this.refreshCurrentMailbox();
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '无法切换邮箱账户' });
    } finally {
      this.switchingAccount = false;
    }
  }

  private animateAccountSwitch(): void {
    if (this.accountSwitchFrame >= 0) clearTimeout(this.accountSwitchFrame);
    this.accountSwitchFrame = setTimeout((): void => {
      this.accountSwitchFrame = -1;
      this.getUIContext().animateTo({ duration: 210, curve: Curve.EaseOut }, (): void => {
        this.accountSwitchProgress = 1;
      });
    }, 16);
  }

  private selectFolder(key: string): void {
    if (!this.showSideBar || !this.isNavigableFolder(key)) return;
    this.folderNavigationUnlocked = true;
    this.currentFolder = key;
    if (!this.isWide()) this.showSideBar = false;
  }

  private async syncNow(fromPull: boolean = false): Promise<void> {
    if (this.manualSyncPending || this.syncing) return;
    this.manualSyncPending = true;
    if (!fromPull) this.getUIContext().getPromptAction().showToast({ message: '正在同步邮件…' });
    this.syncing = true;
    try {
      const count: number = await MailSync.syncAll();
      this.syncing = false;
      this.syncError = MockData.findAccountById(this.activeAccountId)?.syncStatus ?? '';
      this.getUIContext().getPromptAction().showToast({
        message: this.syncError.length > 0 && count > 0 ? `收到 ${count} 封新邮件，${this.syncError}` :
          this.syncError.length > 0 ? `同步失败：${this.syncError}` :
          (count > 0 ? `收到 ${count} 封新邮件` : '没有新的邮件')
      });
    } catch (error) {
      this.syncing = false;
      this.getUIContext().getPromptAction().showToast({ message: '同步失败，请检查网络' });
    } finally {
      this.manualSyncPending = false;
    }
  }

  private markingRead: boolean = false;

  private markAllRead(): void {
    if (this.markingRead || !this.activeAccountId) return;
    const unread = MockData.mailsByFolder(this.currentFolder, this.activeAccountId)
      .filter((mail: MailItem): boolean => !ReadPresentation.isRead(mail));
    if (unread.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '当前文件夹没有未读邮件' });
      return;
    }
    const label = Folders.labelOf(this.currentFolder, this.activeAccountId);
    this.getUIContext().showAlertDialog({
      title: '全部标为已读？',
      message: `将「${label}」中已同步的 ${unread.length} 封未读邮件标为已读，包括被筛选隐藏的邮件。`,
      primaryButton: { value: '取消', action: (): void => {} },
      secondaryButton: { value: '标为已读', action: (): void => { this.applyRead(unread); } }
    });
  }

  private async applyRead(unread: MailItem[]): Promise<void> {
    if (this.markingRead) return;
    this.markingRead = true;
    const prompt = this.getUIContext().getPromptAction();
    let completed = 0;
    let cacheOk = true;
    try {
      for (const mail of unread) {
        if (!await MailActions.setFlag(mail, 'read', true)) cacheOk = false;
        completed++;
      }
      prompt.showToast({ message: cacheOk ? '已全部标为已读' : '已标为已读，请刷新本机缓存' });
    } catch (_) {
      prompt.showToast({ message: `已完成 ${completed}/${unread.length} 封，请刷新后重试` });
    } finally {
      this.markingRead = false;
    }
  }

  private toggleOnlyUnread(): void {
    this.onlyUnread = !this.onlyUnread;
  }

  private selectMailSegment(index: number): void {
    if (this.mailSegment === index) return;
    // CapsuleSegmentButtonV2 animates the selected capsule itself
    // (enableStateAnimation). Wrapping the state change in animateTo starts a
    // second animation on the same property, which makes the capsule blink.
    this.mailSegment = index;
  }

  @Builder
  private mailTitleBarBottomBuilder() {
    Column() {
      if (this.hasMicrosoftAccount && this.showHomeAccounts) {
        AccountSwitcher({
          refreshTick: this.sidebarTick,
          accountId: this.activeAccountId,
          showNames: true,
          onSwitchAccount: (id: string): void => { this.switchAccount(id); },
          onAddAccount: (): void => { this.pageInfos.pushPathByName('AddAccount', null); }
        })
      }
      if (this.hasMicrosoftAccount && this.currentFolder === Folders.INBOX) {
        CapsuleSegmentButtonV2({
          items: this.segmentItems,
          selectedIndex: this.mailSegment,
          $selectedIndex: (index: number): void => { this.selectMailSegment(index); },
          enableStateAnimation: true,
          itemSelectedBackgroundColor: this.segmentSelectedColor
        })
          .width('100%')
          .height(44)
      }
    }
    .width('100%')
  }

  @Builder
  private startupLoadingContent() {
    Column({ space: 14 }) {
      LoadingProgress()
        .width(28)
        .height(28)
        .color(this.accentColor)
      if (this.storeError.length > 0) {
        Text('账户信息读取失败，请重试')
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
        Text('重试')
          .fontSize(14)
          .fontColor(this.accentColor)
          .padding(8)
          .onClick(() => this.initializeAccountState())
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.page_bg'))
  }

  private requestFirstConnection(): void {
    if (!this.termsAccepted) {
      if (!this.agreementChecked) return;
      if (!SettingsStore.acceptWelcome()) {
        this.getUIContext().getPromptAction().showToast({ message: '无法保存同意状态，请重试' });
        return;
      }
      this.termsAccepted = true;
    }
    this.pageInfos.pushPathByName('AddAccount', null);
  }

  @Builder
  private loginAgreement() {
    // Center the whole consent line (checkbox + text + links) under the
    // centered login copy. The previous Row + layoutWeight(1) pinned the links
    // to the left edge once the agreement had been accepted.
    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center, alignItems: ItemAlign.Center,
      space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(4) } }) {
      if (!this.termsAccepted) {
        Checkbox({ name: 'loginTerms' })
          .width(22)
          .height(22)
          .select(this.agreementChecked)
          .selectedColor(this.accentColor)
          .accessibilityText('我已阅读并同意使用条款')
          .onChange((checked: boolean): void => { this.agreementChecked = checked; })
      }
      if (!this.termsAccepted) {
        Text('我已阅读并同意')
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
          .onClick((): void => { this.agreementChecked = !this.agreementChecked; })
      }
      Text('《使用条款》')
        .fontSize(13)
        .fontColor(this.accentColor)
        .decoration({ type: TextDecorationType.Underline })
        .onClick((): void => { this.pageInfos.pushPathByName('LegalDocument', 'terms'); })
      Text('《隐私政策》')
        .fontSize(13)
        .fontColor(this.accentColor)
        .decoration({ type: TextDecorationType.Underline })
        .onClick((): void => { this.pageInfos.pushPathByName('LegalDocument', 'privacy'); })
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
  }

  @Builder
  private loginRequiredContent() {
    Scroll() {
      Column() {
        Row({ space: 10 }) {
          Image($r('app.media.puremail_icon'))
            .width(42)
            .height(42)
            .borderRadius(10)
            .objectFit(ImageFit.Contain)
            .accessibilityLevel('no')
          Text('PureMail')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_main'))
        }
        .width('100%')
        .justifyContent(this.isWideViewport(this.viewportWidth) ? FlexAlign.Center : FlexAlign.Start)

        Column({ space: 18 }) {
          Column({ space: 12 }) {
            Text('登录邮箱')
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))
            Text('连接 Outlook.com 或 Microsoft 365 邮箱，同步邮件、文件夹和子目录。')
              .fontSize(15)
              .fontColor($r('app.color.text_sec'))
              .textAlign(TextAlign.Center)
              .lineHeight(23)
              .constraintSize({ maxWidth: 360 })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)

          if (this.storeError.length > 0) {
            Text(`账户数据读取失败：${this.storeError}`)
              .width('100%')
              .fontSize(13)
              .fontColor($r('app.color.danger'))
              .textAlign(TextAlign.Center)
          }
          if (!this.storeReady) {
            LoadingProgress().width(24).height(24).color(this.accentColor)
          } else {
            this.loginAgreement()
            Button('连接 Microsoft 邮箱')
              .systemMaterial(GlassMaterial.button())
              .width('100%')
              .height(54)
              .borderRadius(16)
              .buttonStyle(ButtonStyleMode.EMPHASIZED)
              .backgroundColor(this.accentColor)
              .fontColor(AccentColors.foreground(this.accentColor))
              .enabled(this.termsAccepted || this.agreementChecked)
              .onClick((): void => { this.requestFirstConnection(); })
          }
          if (this.storeError.length > 0) {
            Text('重试')
              .fontSize(14)
              .fontColor(this.accentColor)
              .padding(8)
              .onClick((): void => { this.initializeAccountState(); })
          }
          Text('支持使用自定义域名的 Microsoft 365 邮箱')
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
            .textAlign(TextAlign.Center)
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: this.isWideViewport(this.viewportWidth) ? 28 : 76, bottom: 24 })
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .constraintSize({ maxWidth: 460 })
      .padding({ left: 28, right: 28, top: SafeArea.topVp() + 20, bottom: SafeArea.bottomVp() + 24 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor($r('app.color.page_bg'))
  }

  private isWideViewport(width: number): boolean {
    return width > 0 ? width >= AdaptiveLayout.MEDIUM_MIN_VP : this.isWide();
  }

  @Builder
  private settingsContent() {
    SettingsPanel({
      accountId: this.activeAccountId,
      refreshTick: this.sidebarTick,
      detailOpen: this.$showSettingsDetail,
      onClose: (): void => {
        this.showSettings = false;
        this.showSettingsDetail = false;
      }
    })
  }

  @Builder
  private sideBarPanelBuilder() {
    SideBarPanel({
      currentFolder: this.currentFolder,
      accountId: this.activeAccountId,
      folders: this.folders,
      showAccountSwitcher: !this.isWide() || !this.showHomeAccounts,
      refreshTick: this.sidebarTick,
      resetSelectionTick: this.menuResetTick,
      topInset: this.showSideBar && !this.isWide() ? SafeArea.topVp() : 0,
      onSelectFolder: (key: string): void => { this.selectFolder(key); },
      onOpenSettings: (): void => {
        this.showSideBar = false;
        this.showSettings = true;
      },
      onOpenHelp: (): void => {
        this.showSideBar = false;
        this.pageInfos.pushPathByName('HelpCenter', null);
      },
      onOpenAccounts: (): void => {
        this.showSideBar = false;
        this.pageInfos.pushPathByName('Accounts', null);
      },
      onAddAccount: (): void => {
        this.showSideBar = false;
        this.pageInfos.pushPathByName('AddAccount', null, (): void => {
          this.sidebarTick = this.sidebarTick + 1;
        });
      },
      onSwitchAccount: (id: string): void => {
        this.switchAccount(id);
      }
    })
  }

  @Builder
  private contentPanelBuilder() {
    Stack() {
      MailListPanel({
        currentFolder: this.currentFolder,
        accountId: this.activeAccountId,
        segment: this.mailSegment,
        refreshTick: this.refreshTick,
        listScroller: this.homeScroller,
        searchTick: this.searchTick,
        inboxLaunchTick: this.inboxLaunchTick,
        onlyUnread: this.onlyUnread,
        onClearUnread: (): void => { this.onlyUnread = false; },
        syncError: this.syncError,
        syncing: this.syncing,
        onPullRefresh: (): Promise<void> => this.syncNow(true),
        onRetrySync: (): void => { this.syncNow(); },
        onReauth: (): void => {
          this.pageInfos.pushPathByName('AddAccount', null, (): void => {
            this.sidebarTick = this.sidebarTick + 1;
            this.refreshTick = this.refreshTick + 1;
          });
        },
        onOpenMail: (id: string): void => { this.openMail(id); },
        onCompose: (): void => {
          if (CoreFeatures.multiWindow && ComposeWindowPreference.enabled) {
            this.openNewComposeWindow();
          } else {
            this.pageInfos.pushPathByName('Compose', null);
          }
        },
        onAddAccount: (): void => {
          this.pageInfos.pushPathByName('AddAccount', null, (): void => {
            this.sidebarTick = this.sidebarTick + 1;
            this.refreshTick = this.refreshTick + 1;
          });
        }
      })
      .opacity(0.42 + this.accountSwitchProgress * 0.58)
      .translate({ x: (1 - this.accountSwitchProgress) * this.accountSwitchOffset })
      if (this.showSideBar && !this.isWide()) {
        Column()
          .width('100%')
          .height('100%')
          .align(Alignment.Start)
          .backgroundColor('#33000000')
          .onClick((): void => { this.showSideBar = false; })
      }
    }
    .width('100%')
    .height('100%')
  }

  build() {
    HdsNavigation(this.pageInfos) {
      Stack({ alignContent: Alignment.TopStart }) {
        if (!this.storeReady) {
          this.startupLoadingContent()
        } else if (this.hasMicrosoftAccount) {
          HdsSideBar({
            sideBarPanelBuilder: (): void => { this.sideBarPanelBuilder(); },
            contentPanelBuilder: (): void => { this.contentPanelBuilder(); },
            sideBarContainerType: SideBarContainerType.AUTO,
            sideBarWidth: 300,
            isShowSideBar: this.showSideBar,
            contentAreaMask: false,
            isSideBarBlur: false,
            scaleContentEnabled: false,
            $isShowSideBar: (isShow: boolean): void => {
              this.showSideBar = isShow;
            },
            onChange: (isShow: boolean): void => {
              this.showSideBar = isShow;
            }
          })
            .width('100%')
            .height('100%')
            .backgroundColor($r('app.color.page_bg'))
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        } else {
          this.loginRequiredContent()
        }

      }
      .width('100%')
      .height('100%')
      .bindSheet($$this.showSettings, this.settingsContent(), {
        height: this.isWideViewport(this.viewportWidth) ? '82%' : SheetSize.LARGE,
        preferType: this.isWideViewport(this.viewportWidth) ? SheetType.CENTER : SheetType.BOTTOM,
        width: this.isWideViewport(this.viewportWidth) ?
          Math.min(600, (this.viewportWidth || 664) - 64) : undefined,
        dragBar: !this.isWideViewport(this.viewportWidth),
        showClose: false,
        maskColor: '#520E1524',
        backgroundColor: $r('app.color.page_bg'),
        onWillDismiss: (action: DismissSheetAction): void => {
          if (this.showSettingsDetail) {
            this.showSettingsDetail = false;
          } else {
            action.dismiss();
          }
        }
      })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: {
        blurStrategy: BlurStrategy.ENABLE,
        scrollEffectOpts: {
          enableScrollEffect: true,
          // HDS gradient blur fades top -> bottom: frosted glass behind the
          // title row, then a transparent gradient across the bottom builder.
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(56)
        },
        originalStyle: {
          backgroundStyle: {
            backgroundColor: Color.Transparent,
            maskExtraHeight: 0
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('app.color.text_main'),
              subTitleColor: $r('app.color.text_sec'),
              mainTitleShadowColor: Color.Transparent,
              subTitleShadowColor: Color.Transparent
            },
            backIconStyle: { iconColor: $r('app.color.text_main') },
            menuStyle: { iconColor: $r('app.color.text_main') }
          }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.frost_top'),
            // The mask already covers the title bar incl. the bottom builder;
            // keep only a small soft edge below the segment bar.
            maskExtraHeight: 8,
            blurRadius: 28
          },
          contentStyle: {
            titleStyle: {
              mainTitleColor: $r('app.color.text_main'),
              subTitleColor: $r('app.color.text_sec'),
              mainTitleShadowColor: Color.Transparent,
              subTitleShadowColor: Color.Transparent
            },
            backIconStyle: { iconColor: $r('app.color.text_main') },
            menuStyle: { iconColor: $r('app.color.text_main') }
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: this.materialLevel
        }
      },
      content: {
        title: {
          mainTitle: this.hasMicrosoftAccount ? this.folders.find((folder: FolderInfo): boolean => folder.key === this.currentFolder)?.label ?? '邮件' : 'PureMail',
          subTitle: this.hasMicrosoftAccount ? this.unreadText(this.refreshTick) : '登录后使用邮箱'
        },
        bottomBuilder: {
          builder: (): void => { this.mailTitleBarBottomBuilder(); },
          height: this.hasMicrosoftAccount ?
            (this.showHomeAccounts ? 48 : 0) + (this.currentFolder === Folders.INBOX ? 48 : 0) : 0
        },
        backIcon: {
          icon: new SymbolGlyphModifier(this.hasMicrosoftAccount ?
            $r('sys.symbol.line_3_horizontal') : $r('sys.symbol.envelope'))
            .fontColor([$r('app.color.text_main')]),
          label: this.hasMicrosoftAccount ? '菜单' : '登录',
          action: (): void => {
            if (this.hasMicrosoftAccount) {
              this.toggleSideBar();
            } else {
              this.requestFirstConnection();
            }
          }
        },
        menu: this.navigationMenu()
      }
    })
    .mode(this.hasMicrosoftAccount ? NavigationMode.Auto : NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .navBarWidth(this.isWide() ? 420 : 240)
    .hideTitleBar(!this.hasMicrosoftAccount || (this.showSideBar && !this.isWide()), true)
    .bindToScrollable([this.homeScroller])
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, area: Area): void => {
      const width: number = Number(area.width);
      const height: number = Number(area.height);
      if (Number.isFinite(width) && width > 0) this.viewportWidth = width;
      if (Number.isFinite(height) && height > 0) this.viewportHeight = height;
      if (this.viewportWidth > 0) this.refreshHdsEntry(this.viewportWidth, this.viewportHeight);
    })
    .backgroundColor(Color.Transparent)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .opacity(this.pageIn ? 1 : 0)
    .translate({ y: this.pageIn ? 0 : 20 })
  }
}
