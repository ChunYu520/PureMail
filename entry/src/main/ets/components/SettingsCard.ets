import { GlassMaterial } from '../common/GlassMaterial';
import { HdsNavigation, HdsNavigationMenuContentOptions,
  HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { PanelRoute } from '../core/common/NavigationBack';

function closeMenu(close: () => void): HdsNavigationMenuContentOptions {
  return {
    maxCount: 1,
    value: [{ content: { icon: $r('sys.symbol.xmark'), label: '关闭', action: close } }]
  };
}

export function settingsMenu(stack: NavPathStack): HdsNavigationMenuContentOptions | undefined {
  if (stack.size() === 0) return undefined;
  const root = stack.getParamByIndex(0) as PanelRoute | undefined;
  return root instanceof PanelRoute ? closeMenu(root.dismiss) : undefined;
}

@Component
export struct SettingsHeader {
  @Prop title: string = '';
  onClose: () => void = (): void => {};
  private stack: NavPathStack = new NavPathStack();

  build() {
    HdsNavigation(this.stack) {
      Column()
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .titleBar({
      avoidLayoutSafeArea: false,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(false),
      content: { title: { mainTitle: this.title }, menu: closeMenu(this.onClose) }
    })
    .width('100%')
    .height(56)
  }
}

@Component
export struct SettingsCard {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop value: string = '';
  @Prop checked: boolean = false;
  icon?: Resource;
  kind: 'link' | 'switch' | 'radio' = 'link';
  onSelect: () => void = (): void => {};
  onToggle: (enabled: boolean) => void = (_enabled: boolean): void => {};

  build() {
    Row({ space: 12 }) {
      if (this.icon) {
        SymbolGlyph(this.icon)
          .width(24)
          .fontSize(21)
          .fontColor([$r('app.color.text_sec')])
          .accessibilityLevel('no')
      }
      Column({ space: 4 }) {
        Text(this.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_main'))
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor($r('app.color.text_sec'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.kind === 'switch') {
        Toggle({ type: ToggleType.Switch, isOn: this.checked })
          .selectedColor(this.accentColor)
          .accessibilityText(this.title)
          .onChange((enabled: boolean): void => { this.onToggle(enabled); })
      } else if (this.kind === 'radio') {
        SymbolGlyph(this.checked ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
          .fontSize(22)
          .fontColor([this.checked ? this.accentColor : $r('app.color.text_weak')])
          .accessibilityText(this.checked ? '已选中' : '未选中')
      } else {
        if (this.value.length > 0) {
          Text(this.value)
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .constraintSize({ maxWidth: '42%' })
        }
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(14)
          .fontColor([$r('app.color.text_weak')])
      }
    }
    .width('100%')
    .constraintSize({ minHeight: this.subtitle.length > 0 ? 68 : 56 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .borderRadius(18)
    .stateStyles({
      pressed: { .backgroundColor($r('app.color.input_bg')) },
      normal: { .backgroundColor($r('app.color.card_bg')) }
    })
    .onClick((): void => {
      if (this.kind === 'switch') {
        this.getUIContext().animateTo({ duration: 220, curve: Curve.EaseInOut }, (): void => {
          this.onToggle(!this.checked);
        });
      } else {
        this.onSelect();
      }
    })
  }
}
