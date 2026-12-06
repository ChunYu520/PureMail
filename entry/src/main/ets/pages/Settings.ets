import { curves } from '@kit.ArkUI';
import { HdsNavigation } from '@kit.UIDesignKit';
import { PanelRoute } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { MailAccount, MockData } from '../model/MailModels';
import { SettingsStore } from '../common/SettingsStore';
import { AccountStore } from '../common/AccountStore';
import { common } from '@kit.AbilityKit';
import { NotificationService } from '../common/NotificationService';
import { AccountAvatar } from '../components/AccountAvatar';

interface SettingItem {
  title: string;
  subtitle?: string;
  icon: Resource;
  rightText?: string;
  isToggle: boolean;
  toggleOn: boolean;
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
  @StorageProp('puremail_notify_enabled') @Watch('rebuild') notifyOn: boolean = false;
  @StorageProp('puremail_foreground_tick') @Watch('refreshNotificationPermission') foregroundTick: number = 0;
  @Prop accountId: string = '';
  @Prop refreshTick: number = 0;
  onClose: () => void = (): void => {};
  @Link @Watch('onDetailVisibilityChanged') detailOpen: boolean;
  @State private detailRoute: string = '';
  @State private detailMounted: boolean = false;
  @State private detailExpanded: boolean = false;
  @State private pressedRow: string = '';
  private sourceX: number = 0;
  private sourceY: number = 0;
  private sourceWidth: number = 0;
  private sourceHeight: number = 0;
  @State private panelWidth: number = 0;
  @State private panelHeight: number = 0;
  private openFrame: number = -1;
  @State groups: SettingGroup[] = [];
  private notificationPermissionEnabled: boolean | undefined = undefined;
  private requestingNotificationPermission: boolean = false;

  aboutToAppear(): void {
    this.rebuild();
    this.refreshNotificationPermission();
  }

  private async refreshNotificationPermission(): Promise<void> {
    this.notificationPermissionEnabled = await NotificationService.isPermissionEnabled()
      .catch((): undefined => undefined);
    this.rebuild();
  }

  private rebuild(): void {
    const sigCount: number = SettingsStore.signatures.length;
    this.groups = [
      {
        header: '账户',
        items: [
          {
            title: '首页显示账户',
            subtitle: '在首页顶部显示账户切换栏',
            icon: $r('sys.symbol.person_2'),
            isToggle: true,
            toggleOn: SettingsStore.showHomeAccounts,
            actionKey: 'showHomeAccounts'
          },
          {
            title: '账户管理',
            subtitle: `已登录 ${MockData.accounts.length} 个账户`,
            icon: $r('sys.symbol.person_2'),
            isToggle: false,
            toggleOn: false,
            routeName: 'Accounts'
          },
          {
            title: '添加账户',
            subtitle: 'Microsoft 365 / Outlook.com',
            icon: $r('sys.symbol.plus_circle'),
            isToggle: false,
            toggleOn: false,
            routeName: 'AddAccount'
          }
        ]
      },
      {
        header: '邮件',
        items: [
          {
            title: '同步设置',
            icon: $r('sys.symbol.arrow_2_circlepath'),
            rightText: SettingsStore.syncLabel(SettingsStore.syncInterval),
            isToggle: false,
            toggleOn: false,
            routeName: 'SyncSettings'
          },
          {
            title: '签名管理',
            icon: $r('sys.symbol.doc_plaintext_and_pencil'),
            rightText: sigCount > 0 ? `${sigCount} 个签名` : '未设置',
            isToggle: false,
            toggleOn: false,
            routeName: 'SignatureSettings'
          },
          {
            title: '邮件重点提取',
            subtitle: '提取邮件摘要和待办事项',
            icon: $r('sys.symbol.doc_plaintext_and_pencil'),
            isToggle: true,
            toggleOn: SettingsStore.mailInsightsEnabled,
            actionKey: 'mailInsights'
          },
          {
            title: '缓存清理',
            icon: $r('sys.symbol.trash'),
            subtitle: '清理邮件与附件缓存，保留账户配置',
            isToggle: false,
            toggleOn: false,
            actionKey: 'clearCache'
          }
        ]
      },
      {
        header: '通知',
        items: [
          {
            title: '新邮件通知',
            subtitle: this.notifyOn && this.notificationPermissionEnabled === false ? '需在系统设置中允许通知' : undefined,
            icon: $r('sys.symbol.bell'),
            isToggle: true,
            toggleOn: this.notifyOn,
            actionKey: 'notify'
          },
          {
            title: '通知设置',
            icon: $r('sys.symbol.moon'),
            rightText: SettingsStore.dndEnabled ? SettingsStore.dndRangeText() : '免打扰已关闭',
            isToggle: false,
            toggleOn: false,
            routeName: 'NotificationSettings'
          }
        ]
      },
      {
        header: '外观',
        items: [
          {
            title: '主题',
            icon: $r('sys.symbol.circle_lefthalf_inset_filled'),
            rightText: SettingsStore.themeLabel(SettingsStore.themeMode),
            isToggle: false,
            toggleOn: false,
            routeName: 'ThemeSettings'
          }
        ]
      },
      {
        header: '关于',
        items: [
          {
            title: '关于 PureMail',
            icon: $r('sys.symbol.info_circle'),
            isToggle: false,
            toggleOn: false,
            routeName: 'About'
          },
          {
            title: '帮助中心',
            icon: $r('sys.symbol.text_badge_questionmark'),
            isToggle: false,
            toggleOn: false,
            actionKey: 'help'
          }
        ]
      }
    ];
  }

  private async onNotifyToggle(isOn: boolean): Promise<void> {
    SettingsStore.setNotifyEnabled(isOn);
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

  private updateRowPress(item: SettingItem, event: TouchEvent): void {
    if (item.routeName === undefined && item.actionKey !== 'help') return;
    if (event.type === TouchType.Down) {
      this.getUIContext().animateTo({ duration: 95, curve: Curve.EaseOut }, (): void => {
        this.pressedRow = item.title;
      });
    } else if ((event.type === TouchType.Up || event.type === TouchType.Cancel) && this.pressedRow === item.title) {
      this.getUIContext().animateTo({ curve: curves.responsiveSpringMotion() }, (): void => {
        this.pressedRow = '';
      });
    }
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
    Column({ space: 8 }) {
      Stack() {
        AccountAvatar(account, 72)
      }
      .width(76)
      .height(76)
      .borderRadius(38)
      .backgroundColor($r('app.color.card_bg'))
      Text(account.displayName)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_main'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(account.address)
        .fontSize(13)
        .fontColor($r('app.color.text_sec'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 12, bottom: 10 })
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
      .padding({ top: 8, bottom: 6, left: 6 })
  }

  @Builder
  private SettingRow(item: SettingItem) {
    Row() {
      SymbolGlyph(item.icon)
        .fontSize(23)
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('app.color.text_main')])
        .width(28)
        .accessibilityLevel('no')

      Column({ space: 4 }) {
        Text(item.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
        if (item.subtitle !== undefined) {
          Text(item.subtitle)
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })

      if (item.isToggle) {
        Toggle({ type: ToggleType.Switch, isOn: item.toggleOn })
          .selectedColor(this.accentColor)
          .onChange((isOn: boolean) => {
            if (item.actionKey === 'showHomeAccounts') {
              SettingsStore.setShowHomeAccounts(isOn);
              this.rebuild();
            } else if (item.actionKey === 'notify') {
              this.onNotifyToggle(isOn);
            } else if (item.actionKey === 'mailInsights') {
              SettingsStore.setMailInsightsEnabled(isOn);
              this.rebuild();
            }
          })
      } else {
        if (item.rightText !== undefined) {
          Text(item.rightText)
            .fontSize(13)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .margin({ right: 4 })
        }
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([$r('app.color.text_sec')])
          .accessibilityLevel('no')
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(18)
    .id('settings-row-' + item.title)
    .scale({
      x: this.pressedRow === item.title ? 0.97 : 1,
      y: this.pressedRow === item.title ? 0.95 : 1
    })
    .onTouch((event: TouchEvent): void => { this.updateRowPress(item, event); })
    .onClick(() => {
      if (!item.isToggle) {
        this.openItem(item);
      }
    })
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
      Row() {
        Text('设置')
          .fontSize(25)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_main'))
        Blank()
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor([$r('app.color.text_main')])
        }
        .width(42)
        .height(42)
        .backgroundColor($r('app.color.card_bg'))
        .accessibilityText('关闭设置')
        .onClick((): void => { this.onClose(); })
      }
      .width('100%')
      .constraintSize({ maxWidth: 600 })
      .padding({ left: 20, right: 20, top: 16, bottom: 8 })

      List({ space: 10 }) {
        ForEach(this.activeProfile(this.accountId, this.refreshTick), (account: MailAccount) => {
          ListItem() {
            this.profile(account)
          }
        }, (account: MailAccount) => account.id + ':' + (account.avatarPixelMap !== null ? 'photo' : 'initial'))

        ForEach(this.groups, (group: SettingGroup) => {
          ListItem() {
            this.GroupHeader(group.header)
          }
          ForEach(group.items, (item: SettingItem) => {
            ListItem() {
              this.SettingRow(item)
            }
          }, (item: SettingItem) => `${item.title}:${item.rightText ?? ''}:${item.subtitle ?? ''}:${item.toggleOn}`)
        }, (group: SettingGroup) => group.header)

        ListItem() {
          Column().height(Math.max(10, SafeArea.bottomVp()))
        }
      }
      .width('100%')
      .constraintSize({ maxWidth: 600 })
      .layoutWeight(1)
      .padding({ left: 20, right: 20 })
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .chainAnimation(true)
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
    this.pageInfos.pushPathByName(this.route, new PanelRoute(this.onBack), false);
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      HdsNavigation(this.pageInfos) {
        Column()
      }
      .mode(NavigationMode.Stack)
      .hideNavBar(true)
      .width('100%')
      .height('100%')

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(18)
          .fontColor([$r('app.color.text_main')])
      }
      .width(42)
      .height(42)
      .backgroundColor($r('app.color.card_bg'))
      .margin({ top: SafeArea.topVp() + 4, right: 20 })
      .accessibilityText('关闭设置')
      .onClick((): void => { this.onClose(); })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
