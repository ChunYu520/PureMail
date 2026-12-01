import { AiTodo } from '../common/MailAi';

@Component
export struct AiInsightCard {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop summary: string = '';
  @Prop todos: AiTodo[] = [];
  @Prop aiMode: string = '本地规则提取';
  @State expanded: boolean = false;
  onOpen: (id: string) => void = (id: string): void => {};

  build() {
    Column({ space: 10 }) {
      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.star_badge_list'))
          .fontSize(16)
          .fontColor([this.accentColor])
        Text('邮件重点')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
        Blank()
        Text(this.aiMode)
          .fontSize(10)
          .fontColor(this.accentColor)
          .maxLines(1)
      }
      .width('100%')

      Text(this.summary)
        .fontSize(12)
        .fontColor($r('app.color.text_main'))
        .lineHeight(19)
        .maxLines(this.expanded ? 100 : 3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (this.summary.length > 100) {
        Text(this.expanded ? '收起' : '展开全部重点')
          .fontSize(11)
          .fontColor(this.accentColor)
          .onClick((): void => { this.expanded = !this.expanded; })
      }

      if (this.todos.length > 0) {
        Divider()
          .color($r('app.color.divider_color'))

        Row({ space: 6 }) {
          SymbolGlyph($r('sys.symbol.checkmark_circle'))
            .fontSize(15)
            .fontColor([this.accentColor])
          Text('待办提取')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_main'))
        }
        .width('100%')

        ForEach(this.todos, (t: AiTodo) => {
          Row({ space: 6 }) {
            Text('·')
              .fontSize(12)
              .fontColor(this.accentColor)
            Text(t.text)
              .fontSize(12)
              .fontColor($r('app.color.text_sec'))
              .lineHeight(19)
              .layoutWeight(1)
          }
          .width('100%')
          .onClick(() => {
            this.onOpen(t.mailId);
          })
        }, (t: AiTodo) => `${t.mailId}-${t.text}`)
      }
    }
    .width('100%')
    .padding(14)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[$r('app.color.grad_top'), 0], [$r('app.color.grad_bottom'), 1]]
    })
    .borderRadius(20)
    .shadow({ radius: 12, color: '#10000000', offsetY: 3 })
  }
}
