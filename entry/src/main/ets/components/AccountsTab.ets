import { ReadPresentation } from '../common/ReadPresentation';
import { GlassMaterial } from '../common/GlassMaterial';
import { SafeArea } from '../core/common/SafeArea';
import { MailAccount, MockData } from '../core/model/MailModels';
import { AccountStore } from '../core/common/AccountStore';
import { MailEvents } from '../core/common/MailEvents';
import { MailSync } from '../core/common/mail/MailSync';
import { AccountAvatar } from './AccountAvatar';

@Component
export struct AccountsTab {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_mail_version') @Watch('reload') mailVersion: number = 0;
  @Prop @Watch('reload') refreshTick: number = 0;
  @State accounts: MailAccount[] = [];
  @State showDelete: boolean = false;
  @State deleteAnim: boolean = false;
  @State deleteId: string = '';
  @State updating: boolean = false;
  scroller: Scroller = new Scroller();
  onAddAccount: () => void = (): void => {};

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.accounts = MockData.accounts.slice();
  }

  private setActive(id: string): void {
    if (this.updating) return;
    this.updating = true;
    AccountStore.setActive(id).then((): void => {
      MockData.setAccountActive(id);
      this.reload();
      MailEvents.notify();
      this.getUIContext().getPromptAction().showToast({ message: '已切换邮箱账户' });
    }).catch((error: Error): void => {
      console.info(`PureMail account active persist failed: ${error.message}`);
      this.getUIContext().getPromptAction().showToast({ message: '切换账户失败，请重试' });
    }).finally((): void => { this.updating = false; });
  }

  private requestDelete(id: string): void {
    this.deleteId = id;
    this.showDelete = true;
    animateTo({ curve: Curve.EaseOut, duration: 180 }, () => {
      this.deleteAnim = true;
    });
  }

  private closeDelete(): void {
    if (this.updating) return;
    animateTo({ curve: Curve.EaseIn, duration: 150, onFinish: () => {
      this.showDelete = false;
    } }, () => {
      this.deleteAnim = false;
    });
  }

  private doDelete(): void {
    if (this.updating) return;
    this.updating = true;
    const id: string = this.deleteId;
    AccountStore.deleteAccount(id).then((): void => {
      MailSync.configureBackgroundSync();
      this.deleteId = '';
      this.showDelete = false;
      this.deleteAnim = false;
      this.reload();
      MailEvents.notify();
      this.getUIContext().getPromptAction().showToast({ message: '账户及本地缓存已清除' });
    }).catch((error: Error): void => {
      this.updating = false;
      this.closeDelete();
      console.info(`PureMail account delete failed: ${error.message}`);
      this.getUIContext().getPromptAction().showToast({ message: '删除账户失败，请重试' });
    }).finally((): void => { this.updating = false; });
  }

  build() {
    Stack() {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          if (this.accounts.length === 0) {
            Text('还没有添加邮箱账户')
              .fontSize(15)
              .fontColor($r('app.color.text_sec'))
              .padding({ top: 12, bottom: 12 })
          }
          ForEach(this.accounts.filter((acc: MailAccount): boolean => acc.isActive), (acc: MailAccount) => {
            this.sectionTitle('当前账户')
            this.accountCard(acc)
          }, (acc: MailAccount) => `${acc.id}-${acc.avatarPixelMap !== null}-${ReadPresentation.unread('inbox', acc.id)}`)
          if (this.accounts.some((acc: MailAccount): boolean => !acc.isActive)) {
            this.sectionTitle('其他账户')
            ForEach(this.accounts.filter((acc: MailAccount): boolean => !acc.isActive), (acc: MailAccount) => {
              this.accountCard(acc)
            }, (acc: MailAccount) => `${acc.id}-${acc.avatarPixelMap !== null}-${ReadPresentation.unread('inbox', acc.id)}`)
          }

          Button({ type: ButtonType.ROUNDED_RECTANGLE }) {
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(18)
                .fontColor([$r('app.color.text_main')])
              Text('添加邮箱账户')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_main'))
            }
          }
          .systemMaterial(GlassMaterial.button())
          .width('100%')
          .height(52)
          .backgroundColor($r('app.color.input_bg'))
          .borderRadius(18)
          .enabled(!this.updating)
          .onClick(() => {
            this.onAddAccount();
          })
        }
        .width('100%')
        .constraintSize({ maxWidth: 496 })
        .padding({ left: 20, right: 20, top: 20, bottom: 24 + SafeArea.bottomVp() })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.showDelete) {
        Column() {
          Column({ space: 14 }) {
            Text('删除账户')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))
            Text(`将清除 ${MockData.findAccountById(this.deleteId)?.address ?? ''} 的本地邮件缓存与加密令牌`)
              .fontSize(13)
              .fontColor($r('app.color.text_sec'))
              .textAlign(TextAlign.Center)
            Row({ space: 12 }) {
              Button('取消')
                .systemMaterial(GlassMaterial.button())
                .layoutWeight(1)
                .buttonStyle(ButtonStyleMode.NORMAL)
                .controlSize(ControlSize.NORMAL)
                .enabled(!this.updating)
                .onClick(() => {
                  this.closeDelete();
                })
              Button('删除')
                .systemMaterial(GlassMaterial.button())
                .layoutWeight(1)
                .buttonStyle(ButtonStyleMode.EMPHASIZED)
                .controlSize(ControlSize.NORMAL)
                .backgroundColor($r('app.color.danger'))
                .fontColor(Color.White)
                .enabled(!this.updating)
                .onClick(() => {
                  this.doDelete();
                })
            }
            .width('100%')
          }
          .width('80%')
          .constraintSize({ maxWidth: 360 })
          .padding(20)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(24)
          .scale({ x: this.deleteAnim ? 1 : 0.85, y: this.deleteAnim ? 1 : 0.85 })
          .opacity(this.deleteAnim ? 1 : 0)
          .onClick(() => {
          })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('rgba(0,0,0,0.35)')
        .opacity(this.deleteAnim ? 1 : 0)
        .onClick(() => {
          this.closeDelete();
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private sectionTitle(title: string) {
    Text(title)
      .width('100%')
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.text_sec'))
      .padding({ left: 4, top: 6 })
  }

  @Builder
  private accountCard(acc: MailAccount) {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        AccountAvatar(acc, acc.isActive ? 56 : 44)
        Column({ space: 4 }) {
          Text(acc.displayName || acc.address)
            .fontSize(acc.isActive ? 19 : 16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_main'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (acc.displayName.length > 0 && acc.displayName !== acc.address) {
            Text(acc.address)
              .fontSize(13)
              .fontColor($r('app.color.text_sec'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (acc.isActive) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(22)
            .fontColor([this.accentColor])
            .accessibilityLevel('no')
        }
      }
      .width('100%')

      Divider().color($r('app.color.input_bg'))
      Row({ space: 8 }) {
        Text(`${acc.providerLabel} · 未读 ${ReadPresentation.unread('inbox', acc.id)} 封`)
          .layoutWeight(1)
          .fontSize(12)
          .fontColor($r('app.color.text_sec'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!acc.isActive) {
          Button('切换账户')
            .systemMaterial(GlassMaterial.button())
            .height(40)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .fontColor(this.accentColor)
            .fontSize(13)
            .enabled(!this.updating)
            .onClick(() => { this.setActive(acc.id); })
        }
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.trash'))
            .fontSize(17)
            .fontColor([$r('app.color.text_sec')])
        }
        .systemMaterial(GlassMaterial.button())
        .width(40)
        .height(40)
        .backgroundColor($r('app.color.input_bg'))
        .accessibilityText('删除账户')
        .enabled(!this.updating)
        .onClick(() => {
          this.requestDelete(acc.id);
        })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(22)
  }
}
