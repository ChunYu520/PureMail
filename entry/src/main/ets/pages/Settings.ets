import { SettingsCard, SettingsHeader } from '../components/SettingsCard';
import { curves } from '@kit.ArkUI';
import { HdsNavigation } from '@kit.UIDesignKit';
import { PanelRoute } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';
import { MailAccount, MockData } from '../core/model/MailModels';
import { SettingsStore } from '../core/common/SettingsStore';
import { AccountStore } from '../core/common/AccountStore';
import { common } from '@kit.AbilityKit';
import { NotificationService } from '../core/common/NotificationService';
import { AccountAvatar } from '../components/AccountAvatar';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { HarmonySettings } from '../core/common/harmony/HarmonySettings';
import { FormHostPublisher } from '../core/common/harmony/FormHostPublisher';
import { ComposeWindowPreference } from '../common/ComposeWindowPreference';

interface SettingItem {
  title: string;
  subtitle?: string;
  icon: Resource;
  rightText?: string;
  isToggle: boolean;
  routeName?: string;
  actionKey?: string;
}

interface SettingGroup {
  header: string;
  items: SettingItem[];
}

@Component
export struct SettingsPanel {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_show_home_accounts') showHomeAccounts: boolean = false;
  @StorageProp('puremail_mail_insights_enabled') insightsEnabled: boolean = false;
  @StorageProp('puremail_notify_enabled') notifyOn: boolean = false;
  @StorageProp('puremail_foreground_tick') @Watch('refreshNotificationPermission') foregroundTick: number = 0;
  @Prop accountId: string = '';
  @Prop @Watch('rebuild') refreshTick: number = 0;
  onClose: () => void = (): void => {};
  @Link @Watch('onDetailVisibilityChanged') detailOpen: boolean;
  @State private detailRoute: string = '';
  @State private detailMounted: boolean = false;
  @State private detailExpanded: boolean = false;
  private sourceX: number = 0;
  private sourceY: number = 0;
  private sourceWidth: number = 0;
  private sourceHeight: number = 0;
  @State private panelWidth: number = 0;
  @State private panelHeight: number = 0;
  private openFrame: number = -1;
  @State groups: SettingGroup[] = [];
  @State private notificationPermissionEnabled: boolean | undefined = undefined;
  @State private cardShowSensitive: boolean = false;
  @State private cardAccountOnly: boolean = false;
  @State private composeNewWindow: boolean = false;
  private requestingNotificationPermission: boolean = false;

  aboutToAppear(): void {
    this.cardShowSensitive = HarmonySettings.cardShowSensitive;
    this.cardAccountOnly = HarmonySettings.cardAccountId.length > 0;
    this.composeNewWindow = ComposeWindowPreference.enabled;
    this.rebuild();
    this.refreshNotificationPermission();
    if (CoreFeatures.forms) {
      try {
        const context = this.getUIContext().getHostContext() as common.Context;
        HarmonySettings.init(context).then((): void => {
          this.cardShowSensitive = HarmonySettings.cardShowSensitive;
          this.cardAccountOnly = HarmonySettings.cardAccountId.length > 0;
          this.rebuild();
        }).catch((): void => {});
      } catch (_) {}
    }
  }

  private async updateCardPrivacy(showSensitive: boolean, accountOnly: boolean): Promise<void> {
    const filterAccountId: string = accountOnly ? this.accountId : '';
    this.cardShowSensitive = showSensitive;
    this.cardAccountOnly = accountOnly;
    try {
      const context = this.getUIContext().getHostContext() as common.Context;
      await HarmonySettings.init(context);
      await HarmonySettings.setCardPrivacy(showSensitive, filterAccountId);
      FormHostPublisher.schedule(context);
      this.getUIContext().getPromptAction().showToast({ message: '桌面卡片设置已更新' });
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '卡片设置保存失败，请重试' });
    }
  }

  private async refreshNotificationPermission(): Promise<void> {
    this.notificationPermissionEnabled = await NotificationService.isPermissionEnabled()
      .catch((): undefined => undefined);
  }

  private rebuild(): void {
    const sigCount: number = SettingsStore.signatures.length;
    const mailItems: SettingItem[] = [
      {
        title: '同步设置',
        icon: $r('sys.symbol.arrow_2_circlepath'),
        rightText: SettingsStore.syncLabel(SettingsStore.syncInterval),
        isToggle: false,
        routeName: 'SyncSettings'
      },
      {
        title: '签名管理',
        icon: $r('sys.symbol.doc_plaintext_and_pencil'),
        rightText: sigCount > 0 ? `${sigCount} 个签名` : '未设置',
        isToggle: false,
        routeName: 'SignatureSettings'
      },
      {
        title: '邮件重点提取',
        subtitle: '在本机提取摘要和待办事项',
        icon: $r('sys.symbol.doc_plaintext_and_pencil'),
        isToggle: true,
        actionKey: 'mailInsights'
      }
    ];
    if (CoreFeatures.multiWindow) {
      mailItems.push({
        title: '写信在新窗口打开',
        subtitle: this.composeNewWindow ? '点击写信时打开独立窗口' : '点击写信时在当前页面打开',
        icon: $r('sys.symbol.square_and_pencil'),
        isToggle: true,
        actionKey: 'composeNewWindow'
      });
    }
    const cardItems: SettingItem[] = CoreFeatures.forms ? [
      {
        title: '显示详细内容',
        subtitle: this.cardShowSensitive ? '重要卡片显示主题和发件人' : '仅显示数量，隐藏主题和发件人',
        icon: $r('sys.symbol.envelope_badge_dot'),
        isToggle: true,
        actionKey: 'cardSensitive'
      },
      {
        title: '仅显示当前账户',
        subtitle: this.cardAccountOnly ? '卡片只统计当前账户' : '卡片汇总全部账户',
        icon: $r('sys.symbol.person_2'),
        isToggle: true,
        actionKey: 'cardAccountOnly'
      }
    ] : [];
    this.groups = [
      {
        header: '账户偏好',
        items: [
          {
            title: '首页显示账户栏',
            icon: $r('sys.symbol.person_2'),
            isToggle: true,
            actionKey: 'showHomeAccounts'
          },
          {
            title: '添加账户',
            icon: $r('sys.symbol.plus_circle'),
            isToggle: false,
            routeName: 'AddAccount'
          }
        ]
      },
      {
        header: '收发邮件',
        items: mailItems
      },
      {
        header: '通知',
        items: [
          {
            title: '新邮件通知',
            icon: $r('sys.symbol.bell'),
            isToggle: true,
            actionKey: 'notify'
          },
          {
            title: '通知设置',
            icon: $r('sys.symbol.moon'),
            subtitle: SettingsStore.dndEnabled ? '免打扰 ' + SettingsStore.dndRangeText() : '免打扰与分账户提醒',
            isToggle: false,
            routeName: 'NotificationSettings'
          }
        ]
      },
      {
        header: '外观',
        items: [
          {
            title: '主题与强调色',
            icon: $r('sys.symbol.circle_lefthalf_inset_filled'),
            rightText: SettingsStore.themeLabel(SettingsStore.themeMode),
            isToggle: false,
            routeName: 'ThemeSettings'
          }
        ]
      },
      {
        header: '桌面卡片',
        items: cardItems
      },
      {
        header: '存储与支持',
        items: [
          {
            title: '清理邮件缓存',
            icon: $r('sys.symbol.trash'),
            subtitle: '仅清理本机缓存，保留账户',
            isToggle: false,
            actionKey: 'clearCache'
          },
          {
            title: '关于 PureMail',
            icon: $r('sys.symbol.info_circle'),
            isToggle: false,
            routeName: 'About'
          },
          {
            title: '帮助中心',
            icon: $r('sys.symbol.text_badge_questionmark'),
            isToggle: false,
            actionKey: 'help'
          }
        ]
      }
    ];
  }

  private async onNotifyToggle(isOn: boolean): Promise<void> {
    if (!SettingsStore.setNotifyEnabled(isOn)) {
      this.getUIContext().getPromptAction().showToast({ message: '通知设置未保存，请重试' });
      return;
    }
    if (!isOn || this.requestingNotificationPermission) return;
    this.requestingNotificationPermission = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await NotificationService.requestPermission(context);
    } catch (error) {
      console.info(`PureMail notification authorization failed: ${error}`);
    } finally {
      this.requestingNotificationPermission = false;
      await this.refreshNotificationPermission();
    }
  }

  private clearCache(): void {
    this.getUIContext().showAlertDialog({
      title: '清理缓存',
      message: '将清空本机缓存的邮件正文，账户配置与凭证不受影响。联网同步后可重新下载。',
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '清理',
        fontColor: $r('app.color.danger'),
        action: (): void => {
          AccountStore.clearMailCache().then((removed: number): void => {
            this.getUIContext().getPromptAction().showToast({ message: `已清理 ${removed} 封缓存邮件` });
            this.rebuild();
          }).catch((error: Error): void => {
            this.getUIContext().getPromptAction().showToast({ message: `清理失败：${error.message}` });
          });
        }
      },
      cancel: (): void => {
      }
    });
  }

  private onDetailVisibilityChanged(): void {
    if (this.detailOpen || !this.detailMounted) return;
    if (this.detailRoute === 'NotificationSettings') this.refreshNotificationPermission();
    if (this.openFrame >= 0) {
      clearTimeout(this.openFrame);
      this.openFrame = -1;
    }
    if (!this.detailExpanded) {
      this.detailMounted = false;
      this.rebuild();
      return;
    }
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.52, 0.88, 0.10),
      onFinish: (): void => {
        this.detailMounted = false;
        this.rebuild();
      }
    }, (): void => { this.detailExpanded = false; });
  }

  private showDetail(route: string, sourceId: string): void {
    if (this.detailMounted) return;
    const context = this.getUIContext();
    const components = context.getComponentUtils();
    const panel = components.getRectangleById('settings-panel-surface');
    const source = components.getRectangleById(sourceId);
    this.panelWidth = context.px2vp(panel.size.width);
    this.panelHeight = context.px2vp(panel.size.height);
    if (source.size.width > 0 && source.size.height > 0) {
      this.sourceX = context.px2vp(source.windowOffset.x - panel.windowOffset.x);
      this.sourceY = context.px2vp(source.windowOffset.y - panel.windowOffset.y);
      this.sourceWidth = context.px2vp(source.size.width);
      this.sourceHeight = context.px2vp(source.size.height);
    } else {
      this.sourceX = 0;
      this.sourceY = 0;
      this.sourceWidth = this.panelWidth;
      this.sourceHeight = this.panelHeight;
    }
    this.detailRoute = route;
    this.detailOpen = true;
    this.detailMounted = true;
  }

  private expandDetail(): void {
    this.openFrame = setTimeout((): void => {
      this.openFrame = -1;
      if (!this.detailOpen) return;
      this.getUIContext().animateTo({ curve: curves.springMotion(0.49, 0.78, 0.08) }, (): void => {
        this.detailExpanded = true;
      });
    }, 16);
  }

  aboutToDisappear(): void {
    if (this.openFrame >= 0) clearTimeout(this.openFrame);
  }

  private openItem(item: SettingItem): void {
    if (item.actionKey === 'clearCache') {
      this.clearCache();
      return;
    }
    if (item.actionKey === 'help') {
      this.showDetail('HelpCenter', 'settings-row-' + item.title);
      return;
    }
    if (item.routeName !== undefined && item.routeName.length > 0) {
      this.showDetail(item.routeName, 'settings-row-' + item.title);
    }
  }

  private activeProfile(accountId: string, tick: number): MailAccount[] {
    const account: MailAccount | undefined = MockData.findAccountById(accountId);
    return account === undefined ? [] : [account];
  }

  @Builder
  private profile(account: MailAccount) {
    Row({ space: 12 }) {
      AccountAvatar(account, 48)
      Column({ space: 4 }) {
        Text('账户管理 · ' + MockData.accounts.length + ' 个账户')
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
        Text(account.displayName || account.address)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (account.displayName.length > 0 && account.displayName !== account.address) {
          Text(account.address)
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.text_sec')])
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(18)
    .accessibilityGroup(true)
    .accessibilityText('管理账户，' + account.displayName + '，' + account.address)
    .id('settings-profile')
    .onClick((): void => { this.showDetail('Accounts', 'settings-profile'); })
  }

  @Builder
  private GroupHeader(title: string) {
    Text(title)
      .fontSize(14)
      .fontColor($r('app.color.text_sec'))
      .width('100%')
      .fontWeight(FontWeight.Medium)
      .padding({ top: 16, bottom: 8, left: 4 })
  }

  private switchValue(item: SettingItem): boolean {
    if (item.actionKey === 'showHomeAccounts') return this.showHomeAccounts;
    if (item.actionKey === 'mailInsights') return this.insightsEnabled;
    if (item.actionKey === 'cardSensitive') return this.cardShowSensitive;
    if (item.actionKey === 'cardAccountOnly') return this.cardAccountOnly;
    if (item.actionKey === 'composeNewWindow') return this.composeNewWindow;
    return this.notifyOn;
  }

  private async updateComposeNewWindow(enabled: boolean): Promise<void> {
    this.composeNewWindow = enabled;
    try {
      const context = this.getUIContext().getHostContext() as common.Context;
      await ComposeWindowPreference.setEnabled(context, enabled);
      this.getUIContext().getPromptAction().showToast({
        message: enabled ? '写信将在新窗口打开' : '写信将在当前页面打开'
      });
    } catch (error) {
      this.getUIContext().getPromptAction().showToast({ message: '设置保存失败，请重试' });
    }
  }

  private applyToggle(item: SettingItem, enabled: boolean): void {
    if (enabled === this.switchValue(item)) return;
    // Toggle itself animates the thumb; do not wrap the whole settings list in
    // animateTo or rebuild groups here, otherwise the entire row flashes.
    this.changeToggle(item, enabled);
  }

  private rowSubtitle(item: SettingItem): string {
    if (item.actionKey === 'cardSensitive') {
      return this.cardShowSensitive ? '重要卡片显示主题和发件人' : '仅显示数量，隐藏主题和发件人';
    }
    if (item.actionKey === 'cardAccountOnly') {
      return this.cardAccountOnly ? '卡片只统计当前账户' : '卡片汇总全部账户';
    }
    if (item.actionKey === 'composeNewWindow') {
      return this.composeNewWindow ? '点击写信时打开独立窗口' : '点击写信时在当前页面打开';
    }
    return item.subtitle ?? '';
  }

  private changeToggle(item: SettingItem, enabled: boolean): void {
    if (enabled === this.switchValue(item)) return;
    if (item.actionKey === 'showHomeAccounts') {
      SettingsStore.setShowHomeAccounts(enabled);
    } else if (item.actionKey === 'notify') {
      this.onNotifyToggle(enabled);
    } else if (item.actionKey === 'mailInsights') {
      SettingsStore.setMailInsightsEnabled(enabled);
    } else if (item.actionKey === 'cardSensitive') {
      this.updateCardPrivacy(enabled, this.cardAccountOnly);
    } else if (item.actionKey === 'cardAccountOnly') {
      if (enabled && this.accountId.length === 0) {
        this.getUIContext().getPromptAction().showToast({ message: '请先添加并选择邮箱账户' });
        return;
      }
      this.updateCardPrivacy(this.cardShowSensitive, enabled);
    } else if (item.actionKey === 'composeNewWindow') {
      this.updateComposeNewWindow(enabled);
    }
  }

  @Builder
  private SettingRow(item: SettingItem) {
    Row({ space: 12 }) {
      SymbolGlyph(item.icon)
        .fontSize(21)
        .width(24)
        .fontColor([$r('app.color.text_sec')])
        .accessibilityLevel('no')
      Column({ space: 3 }) {
        Text(item.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
        if (item.actionKey === 'notify' && this.notifyOn && this.notificationPermissionEnabled === false) {
          Text('需在系统设置中允许通知')
            .fontSize(13)
            .fontColor($r('app.color.text_sec'))
        } else if (this.rowSubtitle(item).length > 0) {
          Text(this.rowSubtitle(item))
            .fontSize(13)
            .fontColor($r('app.color.text_sec'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (item.isToggle) {
        Toggle({ type: ToggleType.Switch, isOn: this.switchValue(item) })
          .selectedColor(this.accentColor)
          .accessibilityText(item.title)
          .onChange((enabled: boolean): void => { this.applyToggle(item, enabled); })
      } else if (item.actionKey !== 'clearCache') {
        if (item.rightText) {
          Text(item.rightText)
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .constraintSize({ maxWidth: '32%' })
            .textAlign(TextAlign.End)
        }
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_weak')])
          .accessibilityLevel('no')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: item.subtitle ? 68 : 56 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .id('settings-row-' + item.title)
    .stateStyles({
      pressed: { .backgroundColor(item.isToggle ? $r('app.color.card_bg') : $r('app.color.input_bg')) },
      normal: { .backgroundColor($r('app.color.card_bg')) }
    })
    .onClick((): void => {
      if (item.isToggle) {
        this.applyToggle(item, !this.switchValue(item));
      } else {
        this.openItem(item);
      }
    })
  }

  @Builder
  private accountHeader() {
    ForEach(this.activeProfile(this.accountId, this.refreshTick), (account: MailAccount) => {
      this.profile(account)
    }, (account: MailAccount) => account.id + account.displayName + account.address +
      MockData.accounts.length + (account.avatarPixelMap !== null ? 'photo' : 'initial'))
    if (this.activeProfile(this.accountId, this.refreshTick).length === 0) {
      SettingsCard({
        title: '账户管理',
        icon: $r('sys.symbol.person_2'),
        onSelect: (): void => { this.showDetail('Accounts', 'settings-profile-fallback'); }
      })
      .id('settings-profile-fallback')
    }
  }

  @Builder
  private detailContent() {
    SettingsDetail({
      route: this.detailRoute,
      onBack: (): void => { this.detailOpen = false; },
      onClose: this.onClose
    })
    .width(this.panelWidth > 0 ? this.panelWidth : '100%')
    .height(this.panelHeight > 0 ? this.panelHeight : '100%')
    .position({ x: 0, y: 0 })
  }

  @Builder
  private settingsList() {
    Column() {
      SettingsHeader({ title: '设置', onClose: this.onClose })
        .constraintSize({ maxWidth: 600 })
        .margin({ top: 4, bottom: 8 })

      // Keep the identity in the list itself so it scrolls with the settings
      // rows instead of staying pinned above them.
      List() {
        ListItem() {
          Column() {
            this.accountHeader()
          }
          .width('100%')
          .padding({ bottom: 4 })
        }
        ForEach(this.groups, (group: SettingGroup) => {
          ListItem() {
            Column() {
              this.GroupHeader(group.header)
              Column() {
                ForEach(group.items, (item: SettingItem, index: number) => {
                  if (index > 0) {
                    Divider()
                      .color($r('app.color.divider_color'))
                      .padding({ left: 52, right: 16 })
                  }
                  this.SettingRow(item)
                }, (item: SettingItem) => item.title)
              }
              .width('100%')
              .backgroundColor($r('app.color.card_bg'))
              .borderRadius(18)
              .clip(true)
            }
            .width('100%')
          }
        }, (group: SettingGroup) => group.header + group.items.map((item: SettingItem): string =>
          `${item.rightText ?? ''}:${item.subtitle ?? ''}`).join('|'))
        ListItem() {
          Column().height(SafeArea.bottomVp() + 24)
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: 600 })
      .layoutWeight(1)
      .padding({ left: 20, right: 20 })
      .chainAnimation(true)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .clip(true)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .opacity(this.detailExpanded ? 0.16 : 1)
    .hitTestBehavior(this.detailMounted ? HitTestMode.None : HitTestMode.Default)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      this.settingsList()
      if (this.detailMounted) {
        Stack({ alignContent: Alignment.TopStart }) {
          this.detailContent()
        }
        .width(this.panelWidth <= 0 ? '100%' : (this.detailExpanded ? this.panelWidth : this.sourceWidth))
        .height(this.panelHeight <= 0 ? '100%' : (this.detailExpanded ? this.panelHeight : this.sourceHeight))
        .translate({
          x: this.detailExpanded ? 0 : this.sourceX,
          y: this.detailExpanded ? 0 : this.sourceY
        })
        .opacity(this.detailExpanded ? 1 : 0)
        .backgroundColor($r('app.color.page_bg'))
        .borderRadius(this.detailExpanded ? 0 : 18)
        .clip(true)
        .onAppear((): void => { this.expandDetail(); })
      }
    }
    .width('100%')
    .height('100%')
    .id('settings-panel-surface')
    .clip(true)
    .onAreaChange((_oldArea: Area, area: Area): void => {
      const width: number = Number(area.width);
      const height: number = Number(area.height);
      if (Number.isFinite(width) && width > 0) this.panelWidth = width;
      if (Number.isFinite(height) && height > 0) this.panelHeight = height;
    })
  }
}

@Component
struct SettingsDetail {
  @Provide({ allowOverride: 'pageInfos' }) pageInfos: NavPathStack = new NavPathStack();
  @Prop route: string = '';
  onBack: () => void = (): void => {};
  onClose: () => void = (): void => {};

  aboutToAppear(): void {
    this.pageInfos.setInterception({
      willShow: (_from: NavDestinationContext | NavBar, to: NavDestinationContext | NavBar,
        operation: NavigationOperation): void => {
        if (operation === NavigationOperation.POP && to === 'navBar') this.onBack();
      }
    });
    this.pageInfos.pushPathByName(this.route, new PanelRoute(this.onBack, this.onClose), false);
  }

  build() {
    HdsNavigation(this.pageInfos) {
      Column()
    }
    .mode(NavigationMode.Stack)
    .hideNavBar(true)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
