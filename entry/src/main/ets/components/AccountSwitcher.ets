import { GlassMaterial } from '../common/GlassMaterial';
import { AccentColors } from '../core/common/AccentColors';
import { MailAccount, MockData } from '../core/model/MailModels';

@Component
export struct AccountSwitcher {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop refreshTick: number = 0;
  @Prop accountId: string = '';
  onSwitchAccount: (id: string) => void = (id: string): void => {};
  onAddAccount: () => void = (): void => {};

  private visibleAccounts(refreshTick: number): MailAccount[] {
    return MockData.accounts;
  }

  build() {
    Scroll() {
      Row({ space: 10 }) {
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
            if (acc.avatarPixelMap !== null) {
              Image(acc.avatarPixelMap)
                .width(34)
                .height(34)
                .objectFit(ImageFit.Cover)
                .borderRadius(17)
            } else {
              Circle()
                .width(34)
                .height(34)
                .fill(acc.color)
              Text(MockData.avatarChar(acc.displayName))
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
          }
          .width(44)
          .height(44)
          .accessibilityText(acc.address)
          .onClick(() => {
            this.onSwitchAccount(acc.id);
          })
        }, (acc: MailAccount) => `${acc.id}-${acc.avatarPixelMap !== null ? 1 : 0}`)

        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(16)
            .fontColor([this.accentColor])
        }
        .width(44)
        .height(44)
        .borderRadius(22)
        .systemMaterial(GlassMaterial.button())
        .accessibilityText('添加邮箱账户')
        .backgroundColor($r('app.color.input_bg'))
        .shadow({ radius: 10, color: '#14000000', offsetY: 2 })
        .onClick(() => {
          this.onAddAccount();
        })
      }
    }
    .width('100%')
    .height(48)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.Start)
  }
}
