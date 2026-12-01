import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { bundleManager } from '@kit.AbilityKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';

@Builder
export function AboutBuilder() {
  About()
}

@Component
struct About {
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State versionText: string = '';
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.versionText = info.versionName === '2.0.0.1' ? '2.0.0 SP1' : info.versionName;
    } catch (error) {
      console.info(`PureMail version lookup failed: ${error}`);
    }
  }

  private infoRows(): string[][] {
    return [
      ['版本', this.versionText || '暂不可用'],
      ['邮件接口', 'Microsoft Graph'],
      ['登录方式', 'Microsoft OAuth 2.0（PKCE）'],
      ['支持邮箱', 'Microsoft 365 / Outlook.com']
    ];
  }

  @Builder
  private linkRow(title: string, route: string, document: string | null) {
    Row() {
      Text(title)
        .fontSize(15)
        .fontColor($r('app.color.text_main'))
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([$r('app.color.text_weak')])
        .accessibilityLevel('no')
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ top: 10, bottom: 10 })
    .onClick(() => { this.pageInfos.pushPathByName(route, document); })
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          Column({ space: 8 }) {
            Image($r('app.media.puremail_mark'))
              .width(72)
              .height(72)
              .objectFit(ImageFit.Contain)
              .margin({ top: 12 })
              .accessibilityLevel('no')
            Text('PureMail')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))
            Text('原生多邮箱客户端 · HarmonyOS NEXT')
              .fontSize(12)
              .fontColor($r('app.color.text_sec'))
          }
          .width('100%')
          .padding(20)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)

          Column() {
            ForEach(this.infoRows(), (row: string[]) => {
              Row() {
                Text(row[0])
                  .fontSize(14)
                  .fontColor($r('app.color.text_sec'))
                Blank()
                Text(row[1])
                  .fontSize(14)
                  .fontColor($r('app.color.text_main'))
              }
              .width('100%')
              .constraintSize({ minHeight: 48 })
            }, (row: string[]) => row[0])
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)

          Column() {
            this.linkRow('隐私政策', 'LegalDocument', 'privacy')
            Divider().color($r('app.color.divider_color'))
            this.linkRow('使用条款', 'LegalDocument', 'terms')
            Divider().color($r('app.color.divider_color'))
            this.linkRow('用户反馈', 'HelpCenter', null)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)

          Text('豫ICP备2026007315号-2A')
            .width('100%')
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
            .textAlign(TextAlign.Center)
            .padding({ top: 8 })

        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: SafeArea.bottomVp() + 40 })
      }
      .width('100%')
      .height('100%')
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
          mainTitle: '关于'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
