import { AiTodo } from '../core/common/MailAi';

@Component
export struct AiInsightCard {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop highlights: AiTodo[] = [];
  @Prop todos: AiTodo[] = [];
  @Prop aiMode: string = '本地规则提取';
  @State expanded: boolean = false;
  onOpen: (id: string) => void = (id: string): void => {};

  @Builder
  private entryRow(item: AiTodo) {
    Row({ space: 8 }) {
      Column({ space: 3 }) {
        Text(item.fromName)
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.text)
          .fontSize(14)
          .fontColor($r('app.color.text_main'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([$r('app.color.text_sec')])
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ top: 8, bottom: 8 })
    .onClick((): void => { this.onOpen(item.mailId); })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.star_badge_list'))
          .fontSize(18)
          .fontColor([this.accentColor])
        Text('邮件重点')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
        Text(this.todos.length > 0 ? `${this.todos.length} 项待办` : `${this.highlights.length} 封邮件`)
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
          .textAlign(TextAlign.End)
          .layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_sec')])
          .rotate({ angle: this.expanded ? -90 : 90 })
      }
      .width('100%')
      .constraintSize({ minHeight: 48 })
      .accessibilityGroup(true)
      .accessibilityText((this.expanded ? '收起' : '展开') + '邮件重点，' + this.todos.length + ' 项待办')
      .onClick((): void => { this.expanded = !this.expanded; })

      if (this.expanded) {
        ForEach(this.todos, (item: AiTodo) => {
          this.entryRow(item)
        }, (item: AiTodo) => item.mailId + item.text)
        Text('邮件摘要 · ' + this.aiMode)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_sec'))
          .width('100%')
          .padding({ top: 6, bottom: 4 })
        ForEach(this.highlights, (item: AiTodo) => {
          this.entryRow(item)
        }, (item: AiTodo) => item.mailId + item.text)
      }
    }
    .width('calc(100% - 32vp)')
    .padding({ left: 14, right: 14, bottom: this.expanded ? 8 : 0 })
    .backgroundColor($r('app.color.input_bg'))
    .borderRadius(14)
    .margin({ left: 16, right: 16, top: 8, bottom: 4 })
  }
}
