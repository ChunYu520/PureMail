import { ReadPresentation } from '../common/ReadPresentation';
import { GlassMaterial } from '../common/GlassMaterial';
import { AccentColors } from '../core/common/AccentColors';
import { SafeArea } from '../core/common/SafeArea';
import { AccountSwitcher } from './AccountSwitcher';
import { FolderInfo, MailAccount, MockData } from '../core/model/MailModels';

const SIDEBAR_SUBMENU_TRANSITION: TransitionEffect = TransitionEffect.OPACITY
  .combine(TransitionEffect.translate({ y: 10 }))
  .animation({ duration: 210, curve: Curve.EaseOut });

@Component
export struct SideBarPanel {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop currentFolder: string = 'inbox';
  @Prop refreshTick: number = 0;
  @Prop folders: FolderInfo[] = [];
  @Prop showAccountSwitcher: boolean = false;
  @Prop @Watch('onResetSelection') resetSelectionTick: number = 0;
  @Prop accountId: string = '';
  @Prop topInset: number = 0;
  @State expandedMenuId: string = 'mail';
  onSelectFolder: (key: string) => void = (key: string): void => {};
  onOpenSettings: () => void = (): void => {};
  onOpenHelp: () => void = (): void => {};
  onOpenAccounts: () => void = (): void => {};
  onAddAccount: () => void = (): void => {};
  onSwitchAccount: (id: string) => void = (id: string): void => {};
  private activeAccount(): MailAccount {
    const list: MailAccount[] = MockData.accounts;
    for (let i = 0; i < list.length; i++) {
      if (this.accountId.length > 0 && list[i].id === this.accountId) {
        return list[i];
      }
    }
    for (let i = 0; i < list.length; i++) {
      if (list[i].isActive) return list[i];
    }
    return list.length > 0 ? list[0] : new MailAccount();
  }

  private onResetSelection(): void {
    this.expandedMenuId = 'mail';
  }

  private toggleMenu(menuId: string): void {
    this.expandedMenuId = this.expandedMenuId === menuId ? '' : menuId;
  }

  @Builder
  private menuHeader(menuId: string, label: string, icon: Resource) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(19)
        .fontColor([this.expandedMenuId === menuId ? this.accentColor : $r('app.color.text_sec')])
        .width(24)
      Text(label)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_main'))
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(13)
        .fontColor([$r('app.color.text_weak')])
        .rotate({ angle: this.expandedMenuId === menuId ? 90 : 0 })
        .animation({ duration: 230, curve: Curve.EaseInOut })
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
    .borderRadius(14)
    .backgroundColor(this.expandedMenuId === menuId ? AccentColors.tint(this.accentColor, '14') : Color.Transparent)
    .onClick(() => this.toggleMenu(menuId))
  }

  private unread(key: string, tick: number): number {
    return ReadPresentation.unread(key, this.accountId);
  }

  @Builder
  private folderMenuRow(folder: FolderInfo) {
    Row() {
      Text(folder.label)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontSize(14)
        .fontColor(this.currentFolder === folder.key ? this.accentColor : $r('app.color.text_sec'))
        .layoutWeight(1)
      if (this.unread(folder.key, this.refreshTick) > 0) {
        Text(this.unread(folder.key, this.refreshTick) > 99 ? '99+' :
          `${this.unread(folder.key, this.refreshTick)}`)
          .fontSize(11)
          .fontColor($r('app.color.text_sec'))
      }
    }
    .width('100%')
    .height(42)
    .padding({ left: 28 + Math.min(folder.depth, 8) * 14, right: 14 })
    .borderRadius(12)
    .backgroundColor(this.currentFolder === folder.key ? AccentColors.tint(this.accentColor, '14') : Color.Transparent)
    .onClick(() => this.onSelectFolder(folder.key))
  }

  @Builder
  private actionMenuRow(label: string, icon: Resource, action: () => void) {
    Row({ space: 10 }) {
      SymbolGlyph(icon)
        .fontSize(16)
        .fontColor([$r('app.color.text_sec')])
        .width(20)
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.text_sec'))
    }
    .width('100%')
    .height(42)
    .padding({ left: 50, right: 14 })
    .borderRadius(12)
    .onClick(action)
  }

  build() {
    Column() {
      if (this.showAccountSwitcher) {
        AccountSwitcher({
          refreshTick: this.refreshTick,
          accountId: this.accountId,
          onSwitchAccount: this.onSwitchAccount,
          onAddAccount: this.onAddAccount
        })
      }

      if (MockData.accounts.length > 0) {
        Row() {
          Column({ space: 2 }) {
            Text(this.activeAccount().displayName)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))
              .maxLines(1)
            Text(this.activeAccount().address)
              .fontSize(11)
              .fontColor($r('app.color.text_sec'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)

          Text('管理')
            .fontSize(12)
            .fontColor(this.accentColor)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .borderRadius(18)
            .systemMaterial(GlassMaterial.button())
            .onClick(() => {
              this.onOpenAccounts();
            })
        }
        .width('100%')
        .margin({ top: 12 })
      } else {
        Column({ space: 4 }) {
          Text('还没有邮箱账户')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_main'))
      Text('点击上方 + 添加 Microsoft 365 或 Outlook 邮箱')
            .fontSize(11)
            .fontColor($r('app.color.text_sec'))
            .lineHeight(17)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .margin({ top: 12 })
      }

      Scroll() {
        Column({ space: 4 }) {
          this.menuHeader('mail', '邮件', $r('sys.symbol.envelope'))
          if (this.expandedMenuId === 'mail') {
            Column({ space: 2 }) {
              ForEach(this.folders, (folder: FolderInfo) => {
                this.folderMenuRow(folder)
              }, (folder: FolderInfo) => folder.key + ':' + folder.label + ':' + folder.depth)
            }
            .width('100%')
            .transition(SIDEBAR_SUBMENU_TRANSITION)
          }

          this.menuHeader('accounts', '账户', $r('sys.symbol.person_2'))
          if (this.expandedMenuId === 'accounts') {
            Column({ space: 2 }) {
              this.actionMenuRow('账户管理', $r('sys.symbol.person_2'), () => this.onOpenAccounts())
              this.actionMenuRow('添加邮箱账户', $r('sys.symbol.plus_circle'), () => this.onAddAccount())
              ForEach(MockData.accounts, (account: MailAccount) => {
                this.actionMenuRow(account.isActive ? `${account.displayName}（当前）` : account.displayName,
                  $r('sys.symbol.envelope'), () => this.onSwitchAccount(account.id))
              }, (account: MailAccount) => `${account.id}-${account.isActive ? 1 : 0}`)
            }
            .width('100%')
            .transition(SIDEBAR_SUBMENU_TRANSITION)
          }

          this.menuHeader('system', '更多', $r('sys.symbol.gearshape'))
          if (this.expandedMenuId === 'system') {
            Column({ space: 2 }) {
              this.actionMenuRow('设置', $r('sys.symbol.gearshape'), () => this.onOpenSettings())
              this.actionMenuRow('帮助中心', $r('sys.symbol.questionmark_circle'), () => this.onOpenHelp())
            }
            .width('100%')
            .transition(SIDEBAR_SUBMENU_TRANSITION)
          }
        }
        .width('100%')
        .animation({ duration: 230, curve: Curve.EaseInOut })
      }
      .width('100%')
      .align(Alignment.Top)
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .margin({ top: 16 })

    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: this.topInset + 16, bottom: SafeArea.bottomVp() + 12 })
    .linearGradient({
      direction: GradientDirection.Right,
      colors: [[$r('app.color.frost_top'), 0], [$r('app.color.frost_top'), 0.85], [$r('app.color.frost_bottom'), 1]]
    })
  }

}
