import { MailItem, MockData } from '../core/model/MailModels';

@Component
export struct MailCard {
  @StorageProp('puremail_mail_insights_enabled') insightsEnabled: boolean = false;
  @Prop mail: MailItem = new MailItem();
  @Prop read: boolean = false;
  @Prop showAccount: boolean = false;
  onOpen: (id: string) => void = (id: string): void => {};

  build() {
    Row({ space: 12 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Stack() {
          Circle()
            .width(40)
            .height(40)
            .fill(MockData.senderColor(this.mail.fromAddr || this.mail.fromName))
          Text(MockData.avatarChar(this.mail.fromName || this.mail.fromAddr))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        if (!this.read) {
          Circle()
            .width(12)
            .height(12)
            .fill($r('app.color.primary'))
            .stroke($r('app.color.card_bg'))
            .strokeWidth(2)
        }
      }

      Column({ space: 4 }) {
        Row() {
          Text(this.mail.fromName || this.mail.fromAddr)
            .fontSize(15)
            .fontWeight(this.read ? FontWeight.Normal : FontWeight.Bold)
            .fontColor(this.read ? $r('app.color.text_sec') : $r('app.color.text_main'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Text(this.mail.dateText)
            .fontSize(12)
            .maxLines(1)
            .constraintSize({ maxWidth: '45%' })
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.text_weak'))
            .margin({ left: 8 })
        }
        .width('100%')

        Row() {
          Text(this.mail.subject || '（无主题）')
            .fontSize(16)
            .fontWeight(this.read ? FontWeight.Medium : FontWeight.Bold)
            .fontColor($r('app.color.text_main'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          if (this.mail.hasAttachment) {
            SymbolGlyph($r('sys.symbol.paperclip'))
              .fontSize(16)
              .fontColor([$r('app.color.text_sec')])
              .margin({ left: 6 })
          }
          if (this.mail.isStarred) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(13)
              .fontColor([$r('app.color.star_color')])
              .margin({ left: 6 })
          }
        }
        .width('100%')

        if (this.mail.preview.length > 0) {
          Text(this.mail.preview)
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        if (this.showAccount || this.insightsEnabled) {
          Text((this.insightsEnabled ? this.mail.category : '') +
            (this.showAccount && this.insightsEnabled ? ' · ' : '') +
            (this.showAccount ? MockData.accountLabel(this.mail.accountId) : ''))
            .fontSize(12)
            .fontColor($r('app.color.text_weak'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 16, right: 0, top: 14, bottom: 14 })
    .backgroundColor($r('app.color.card_bg'))
    .accessibilityGroup(true)
    .accessibilityText((this.read ? '已读，' : '未读，') +
      (this.mail.fromName || this.mail.fromAddr) + '，' + (this.mail.subject || '无主题') +
      (this.mail.hasAttachment ? '，有附件' : '') + (this.mail.isStarred ? '，已加星标' : '') +
      '，' + this.mail.dateText + '，' + MockData.accountLabel(this.mail.accountId))
    .onClick(() => {
      this.onOpen(this.mail.id);
    })
  }
}
