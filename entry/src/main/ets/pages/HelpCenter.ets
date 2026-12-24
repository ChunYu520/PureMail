import { GlassMaterial } from '../common/GlassMaterial';
import { settingsMenu } from '../components/SettingsCard';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';

@Builder
export function HelpCenterBuilder() {
  HelpCenter()
}

@Component
struct HelpCenter {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Consume('pageInfos') pageInfos: NavPathStack;
  private scroller: Scroller = new Scroller();

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          Column({ space: 12 }) {
            Stack({ alignContent: Alignment.Center }) {
              Circle()
                .width(58)
                .height(58)
                .fill('#142B5CE6')
              SymbolGlyph($r('sys.symbol.questionmark_circle'))
                .fontSize(28)
                .fontColor([this.accentColor])
            }

            Text('需要帮助？')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))

            Text('如果你在使用 PureMail 时遇到问题或有改进建议，欢迎通过邮箱联系我们。')
              .fontSize(14)
              .lineHeight(22)
              .fontColor($r('app.color.text_sec'))
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 20, right: 20, top: 28, bottom: 24 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(20)

          Column({ space: 10 }) {
            Text('反馈邮箱')
              .fontSize(13)
              .fontColor($r('app.color.text_sec'))

            Row({ space: 10 }) {
              SymbolGlyph($r('sys.symbol.envelope'))
                .fontSize(20)
                .fontColor([this.accentColor])
              Text('xingyou163@outlook.com')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_main'))
                .layoutWeight(1)
            }
            .width('100%')
            .padding({ top: 14, bottom: 14, left: 14, right: 14 })
            .backgroundColor($r('app.color.input_bg'))
            .borderRadius(14)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding(16)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(20)

          Text('我们会通过邮件回复你的反馈。')
            .fontSize(12)
            .fontColor($r('app.color.text_weak'))
            .width('100%')
            .padding({ left: 4, top: 2 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: SafeArea.bottomVp() + 32 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .backgroundColor($r('app.color.page_bg'))
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .backgroundColor($r('app.color.page_bg'))
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(),
      content: {
        menu: settingsMenu(this.pageInfos),
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { NavigationBack.pop(this.pageInfos); }
        },
        title: {
          mainTitle: '帮助中心'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
