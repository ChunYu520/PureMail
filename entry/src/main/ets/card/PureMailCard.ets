// PureMail 个人版桌面服务卡片 UI（宿主品牌样式）。
// 所有数据来自 Core FormSnapshot 的脱敏 binding；本页只负责渲染与点击路由。
interface CardLine {
  label: string;
  detail: string;
  badge: string;
  mailId: string;
  accountId: string;
  folder: string;
}

@Entry
@Component
struct PureMailCard {
  @LocalStorageProp('kind') kind: string = 'unread';
  @LocalStorageProp('title') title: string = 'PureMail';
  @LocalStorageProp('subtitle') subtitle: string = '';
  @LocalStorageProp('linesJson') linesJson: string = '[]';
  @LocalStorageProp('footer') footer: string = '';
  @LocalStorageProp('emptyText') emptyText: string = '';
  @LocalStorageProp('updatedAt') updatedAt: number = 0;
  @LocalStorageProp('updatedText') updatedText: string = '';
  @LocalStorageProp('showSensitive') showSensitive: number = 0;
  @LocalStorageProp('route') route: string = '';
  @LocalStorageProp('accountId') accountId: string = '';
  @LocalStorageProp('formId') formId: string = '';
  @LocalStorageProp('formName') formName: string = 'mailOverview';
  @LocalStorageProp('dimension') dimension: number = 2;

  private lines(): CardLine[] {
    try {
      return JSON.parse(this.linesJson) as CardLine[];
    } catch (_) {
      return [];
    }
  }

  private visibleLines(): CardLine[] {
    const all: CardLine[] = this.lines();
    // 2*2 与 2*4 高度同为两行卡片，只展示 2 条；4*4 才展示 4 条。
    const max: number = this.dimension >= 4 ? 4 : 2;
    return all.slice(0, max);
  }

  private isWide(): boolean {
    return this.dimension >= 4;
  }

  private isSmall(): boolean {
    return this.dimension <= 2;
  }

  private kindLabel(): string {
    if (this.kind === 'important') return '重点';
    if (this.kind === 'meetings') return '日历';
    return '概览';
  }

  private avatarChar(text: string): string {
    const trimmed: string = text.trim();
    return trimmed.length > 0 ? trimmed.substring(0, 1).toUpperCase() : '邮';
  }

  private refreshCard(): void {
    postCardAction(this, {
      action: 'message',
      params: { 'message': 'refresh' }
    });
  }

  private openRoute(): void {
    const params: Record<string, string> = {
      'puremailRoute': this.route.length > 0 ? this.route : 'inbox',
      'puremailAccountId': this.accountId,
      'formId': this.formId,
      'formName': this.formName,
      'puremailSource': 'form'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: params
    });
  }

  private openLine(line: CardLine): void {
    let target: string = this.route.length > 0 ? this.route : 'inbox';
    if (line.mailId.length > 0) target = 'mail';
    if (this.kind === 'meetings') target = 'calendar';
    const params: Record<string, string> = {
      'puremailRoute': target,
      'puremailAccountId': line.accountId.length > 0 ? line.accountId : this.accountId,
      'puremailMailId': line.mailId,
      'puremailFolder': line.folder,
      'formId': this.formId,
      'formName': this.formName,
      'puremailSource': 'form'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: params
    });
  }

  @Builder
  private brandHeader() {
    Row({ space: 8 }) {
      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(this.isWide() ? 16 : 15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_main'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.subtitle)
          .fontSize(this.isWide() ? 12 : 11)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text(this.kindLabel())
        .fontSize(10)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.primary'))
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .backgroundColor($r('app.color.grad_top'))
        .borderRadius(10)
      Stack({ alignContent: Alignment.Center }) {
        Text('↻')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_sec'))
      }
      .width(22)
      .height(22)
      .backgroundColor($r('app.color.input_bg'))
      .borderRadius(11)
      .accessibilityText('刷新卡片')
      .hitTestBehavior(HitTestMode.Block)
      .stateStyles({
        pressed: { .opacity(0.55) },
        normal: { .opacity(1) }
      })
      .onClick((): void => { this.refreshCard(); })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private composeHero() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(this.isSmall() ? 42 : 48)
          .height(this.isSmall() ? 42 : 48)
          .fill($r('app.color.primary'))
        Text('＋')
          .fontSize(this.isSmall() ? 24 : 28)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .margin({ bottom: 2 })
      }
      Text(this.title)
        .fontSize(this.isSmall() ? 16 : 18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_main'))
        .maxLines(1)
      Text(this.subtitle)
        .fontSize(11)
        .fontColor($r('app.color.text_sec'))
        .maxLines(1)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  private accountRow(line: CardLine) {
    Row({ space: 8 }) {
      Stack({ alignContent: Alignment.Center }) {
        Circle()
          .width(24)
          .height(24)
          .fill($r('app.color.grad_top'))
        Text(this.avatarChar(line.label))
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.primary'))
      }
      .flexShrink(0)
      Column({ space: 1 }) {
        Text(line.label)
          .fontSize(this.isWide() ? 13 : 12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (line.detail.length > 0) {
          Text(line.detail)
            .fontSize(10)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (line.badge.length > 0) {
        Text(line.badge)
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.primary'))
          .borderRadius(10)
      }
      Text('›')
        .fontSize(15)
        .fontColor($r('app.color.text_weak'))
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(12)
    .onClick((): void => { this.openLine(line); })
  }

  @Builder
  private mailRow(line: CardLine) {
    Row({ space: 8 }) {
      Circle()
        .width(7)
        .height(7)
        .fill(line.badge.length > 0 ? $r('app.color.primary') : $r('app.color.divider_color'))
        .margin({ top: 4 })
        .flexShrink(0)
      Column({ space: 1 }) {
        Text(line.label)
          .fontSize(this.isWide() ? 13 : 12)
          .fontWeight(line.badge.length > 0 ? FontWeight.Medium : FontWeight.Regular)
          .fontColor($r('app.color.text_main'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (line.detail.length > 0) {
          Text(line.detail)
            .fontSize(10)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (line.badge.length > 0) {
        Text(line.badge)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.primary'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.grad_top'))
          .borderRadius(8)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(12)
    .onClick((): void => { this.openLine(line); })
  }

  @Builder
  private neutralRow(line: CardLine) {
    Row({ space: 8 }) {
      Column({ space: 1 }) {
        Text(line.label)
          .fontSize(this.isWide() ? 13 : 12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (line.detail.length > 0) {
          Text(line.detail)
            .fontSize(10)
            .fontColor($r('app.color.text_sec'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (line.badge.length > 0) {
        Text(line.badge)
          .fontSize(10)
          .fontColor($r('app.color.primary'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.grad_top'))
          .borderRadius(8)
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 34 })
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(12)
    .onClick((): void => { this.openLine(line); })
  }

  @Builder
  private lineRow(line: CardLine) {
    if (this.kind === 'unread') {
      this.accountRow(line)
    } else if (this.kind === 'important') {
      this.mailRow(line)
    } else {
      this.neutralRow(line)
    }
  }

  @Builder
  private emptyBlock() {
    Column({ space: 4 }) {
      Text(this.kind === 'important' && this.showSensitive === 0 ? '已隐藏' : '暂无内容')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_sec'))
      Text(this.emptyText)
        .fontSize(10)
        .fontColor($r('app.color.text_weak'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding({ left: 4, right: 4 })
  }

  @Builder
  private footerBar() {
    if (this.updatedText.length > 0 || this.footer.length > 0) {
      Row({ space: 6 }) {
        Text(this.updatedText.length > 0 ? this.updatedText : this.footer)
          .fontSize(9)
          .fontColor($r('app.color.text_weak'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.route.length > 0 && this.kind !== 'compose') {
          Text('查看 ›')
            .fontSize(9)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.primary'))
        }
      }
      .width('100%')
    }
  }

  build() {
    Column({ space: this.isWide() ? 6 : 5 }) {
      if (this.kind === 'compose') {
        this.composeHero()
        Row({ space: 6 }) {
          Text(this.footer)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.primary'))
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .backgroundColor($r('app.color.grad_top'))
            .borderRadius(10)
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        this.brandHeader()
        if (this.visibleLines().length > 0) {
          Column({ space: 4 }) {
            ForEach(this.visibleLines(), (line: CardLine): void => {
              this.lineRow(line)
            }, (line: CardLine, index: number): string => `${line.mailId}-${line.accountId}-${index}`)
          }
          .width('100%')
          .layoutWeight(1)
          .clip(true)
        } else {
          this.emptyBlock()
        }
        this.footerBar()
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 9 })
    .clip(true)
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [[$r('app.color.grad_top'), 0], [$r('app.color.card_bg'), 0.55], [$r('app.color.card_bg'), 1]]
    })
    .borderRadius(20)
    .border({ width: 0.8, color: $r('app.color.input_border') })
    .shadow({ radius: 12, color: '#142B5CE6', offsetX: 0, offsetY: 4 })
    .onClick((): void => { this.openRoute(); })
  }
}
