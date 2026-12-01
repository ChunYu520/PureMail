import { MailItem, MockData } from '../model/MailModels';

@Component
export struct MailCard {
  @StorageProp('puremail_mail_insights_enabled') insightsEnabled: boolean = false;
  @Prop mail: MailItem = new MailItem();
  @State pressed: boolean = false;
  onOpen: (id: string) => void = (id: string): void => {};

  build() {
    Row({ space: 10 }) {
      if (!this.mail.isRead) {
        Column()
          .width(4)
          .height(48)
          .backgroundColor(MockData.senderColor(this.mail.fromAddr || this.mail.fromName))
          .borderRadius(2)
      }

      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(40)
          .height(40)
          .fill(MockData.senderColor(this.mail.fromAddr || this.mail.fromName))
        Text(MockData.avatarChar(this.mail.fromName))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
      }

      Column({ space: 4 }) {
        Row() {
          Text(this.mail.fromName)
            .fontSize(15)
            .fontWeight(this.mail.isRead ? FontWeight.Normal : FontWeight.Bold)
            .fontColor(this.mail.isRead ? $r('app.color.text_sec') : $r('app.color.text_main'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(this.mail.dateText)
            .fontSize(11)
            .fontColor($r('app.color.text_weak'))
            .margin({ left: 8 })
        }
        .width('100%')

        Row() {
          Text(this.mail.subject)
            .fontSize(14)
            .fontWeight(this.mail.isRead ? FontWeight.Normal : FontWeight.Medium)
            .fontColor($r('app.color.text_main'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.mail.isStarred) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(13)
              .fontColor([$r('app.color.star_color')])
              .margin({ left: 6 })
          }
        }
        .width('100%')

        Row() {
          Text(this.mail.preview)
            .fontSize(12)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.mail.hasAttachment) {
            SymbolGlyph($r('sys.symbol.paperclip'))
              .fontSize(13)
              .fontColor([$r('app.color.text_weak')])
              .margin({ left: 6 })
          }
        }
        .width('100%')

        Row({ space: 6 }) {
          if (this.insightsEnabled) {
            Circle()
              .width(6)
              .height(6)
              .fill(MockData.categoryColor(this.mail.category))
            Text(this.mail.category)
              .fontSize(10)
              .fontColor($r('app.color.text_sec'))
          }
          Text(`${this.insightsEnabled ? '· ' : ''}${MockData.accountLabel(this.mail.accountId)}`)
            .fontSize(10)
            .fontColor($r('app.color.text_weak'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(20)
    .shadow({ radius: 12, color: '#10000000', offsetY: 3 })
    .scale({ x: this.pressed ? 0.98 : 1, y: this.pressed ? 0.98 : 1 })
    .animation({ curve: Curve.Friction, duration: 120 })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      this.onOpen(this.mail.id);
    })
  }
}
