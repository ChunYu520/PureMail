import { GlassMaterial } from '../common/GlassMaterial';
import { AccentColors } from '../core/common/AccentColors';
import { MailAccount, MockData } from '../core/model/MailModels';

@Component
export struct AccountSwitcher {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop refreshTick: number = 0;
  @Prop accountId: string = '';
  // Home header shows named account pills; the sidebar keeps the plain avatar row.
  @Prop showNames: boolean = false;
  onSwitchAccount: (id: string) => void = (id: string): void => {};
  onAddAccount: () => void = (): void => {};

  private visibleAccounts(refreshTick: number): MailAccount[] {
    return MockData.accounts;
  }

  private accountName(acc: MailAccount): string {
    return acc.displayName.length > 0 ? acc.displayName : acc.address;
  }

  @Builder
  private avatarImage(acc: MailAccount, size: number) {
    if (acc.avatarPixelMap !== null) {
      Image(acc.avatarPixelMap)
        .width(size)
        .height(size)
        .objectFit(ImageFit.Cover)
        .borderRadius(size / 2)
    } else {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(size)
          .height(size)
          .fill(acc.color)
        Text(MockData.avatarChar(acc.displayName))
          .fontSize(Math.round(size * 0.4))
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }
    }
  }

  @Builder
  private addButton(size: number) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph($r('sys.symbol.plus'))
        .fontSize(16)
        .fontColor([this.accentColor])
    }
    .width(size)
    .height(size)
    .borderRadius(size / 2)
    .systemMaterial(GlassMaterial.button())
    .accessibilityText('添加邮箱账户')
    .backgroundColor($r('app.color.input_bg'))
    .shadow({ radius: 10, color: '#14000000', offsetY: 2 })
    .onClick(() => {
      this.onAddAccount();
    })
  }

  build() {
    Scroll() {
      Row({ space: 10 }) {
        if (this.showNames) {
          ForEach(this.visibleAccounts(this.refreshTick), (acc: MailAccount) => {
            Row({ space: 8 }) {
              this.avatarImage(acc, 28)
              Text(this.accountName(acc))
                .fontSize(14)
                .fontWeight(acc.id === this.accountId ? FontWeight.Medium : FontWeight.Regular)
                .fontColor(acc.id === this.accountId ? this.accentColor : $r('app.color.text_sec'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 140 })
            }
            .height(36)
            .padding({ left: 4, right: 14 })
            .borderRadius(18)
            .backgroundColor(acc.id === this.accountId ?
              AccentColors.tint(this.accentColor, '26') : $r('app.color.input_bg'))
            .border({ width: acc.id === this.accountId ? 1 : 0,
              color: AccentColors.tint(this.accentColor, '66') })
            .accessibilityText(acc.address)
            .onClick(() => {
              this.onSwitchAccount(acc.id);
            })
          }, (acc: MailAccount) => `${acc.id}-${acc.avatarPixelMap !== null ? 1 : 0}`)

          this.addButton(36)
        } else {
          ForEach(this.visibleAccounts(this.refreshTick), (acc: MailAccount) => {
            Stack({ alignContent: Alignment.Center }) {
              if (acc.id === this.accountId) {
                Circle()
                  .width(42)
                  .height(42)
                  .fill(AccentColors.tint(this.accentColor, '33'))
                  .transition(TransitionEffect.OPACITY
                    .combine(TransitionEffect.scale({ x: 0.86, y: 0.86 }))
                    .animation({ duration: 180, curve: Curve.EaseOut }))
              }
              this.avatarImage(acc, 34)
            }
            .width(44)
            .height(44)
            .accessibilityText(acc.address)
            .onClick(() => {
              this.onSwitchAccount(acc.id);
            })
          }, (acc: MailAccount) => `${acc.id}-${acc.avatarPixelMap !== null ? 1 : 0}`)

          this.addButton(44)
        }
      }
    }
    .width('100%')
    .height(48)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.Start)
  }
}
