import { HdsColorPicker, HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { SettingsStore, THEME_DARK, THEME_LIGHT, THEME_SYSTEM } from '../common/SettingsStore';

@Builder
export function ThemeSettingsBuilder() {
  ThemeSettings()
}

@Component
struct ThemeSettings {
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State mode: number = THEME_SYSTEM;
  @State accentColor: string = '#2B5CE6';
  @StorageProp('puremail_accent_color') storedAccentColor: string = '#2B5CE6';
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.mode = SettingsStore.themeMode;
    this.accentColor = SettingsStore.accentColor;
  }

  private options(): number[] {
    return [THEME_SYSTEM, THEME_LIGHT, THEME_DARK];
  }

  private labelOf(mode: number): string {
    return SettingsStore.themeLabel(mode);
  }

  private descOf(mode: number): string {
    if (mode === THEME_LIGHT) {
      return '始终使用浅色外观';
    }
    if (mode === THEME_DARK) {
      return '始终使用深色外观';
    }
    return '跟随系统深浅色自动切换';
  }

  private iconOf(mode: number): Resource {
    if (mode === THEME_LIGHT) {
      return $r('sys.symbol.sun_max');
    }
    if (mode === THEME_DARK) {
      return $r('sys.symbol.moon');
    }
    return $r('sys.symbol.circle_lefthalf_inset_filled');
  }

  private pick(mode: number): void {
    this.mode = mode;
    SettingsStore.setThemeMode(getContext(this), mode);
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column() {
          Column({ space: 8 }) {
            Text('强调色')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_main'))
              .width('100%')
            Text('调整按钮、选中状态和重点图标的颜色')
              .fontSize(12)
              .fontColor($r('app.color.text_sec'))
              .width('100%')
            Row({ space: 10 }) {
              Circle().width(22).height(22).fill(this.storedAccentColor)
              Text(this.storedAccentColor.toUpperCase())
                .fontSize(13).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_main'))
            }
            .width('100%')
            .padding({ top: 4, bottom: 4 })
            HdsColorPicker({
              initialColor: this.accentColor,
              onColorSelected: (color: string): void => {
                this.accentColor = color;
                SettingsStore.setAccentColor(color);
              }
            })
          }
          .width('100%')
          .padding(16)
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)
          .margin({ bottom: 18 })

          ForEach(this.options(), (mode: number) => {
            Row() {
              SymbolGlyph(this.iconOf(mode))
                .fontSize(24)
                .fontColor([$r('app.color.text_sec')])
                .width(24)
              Column({ space: 4 }) {
                Text(this.labelOf(mode))
                  .fontSize(16)
                  .fontColor($r('app.color.text_main'))
                Text(this.descOf(mode))
                  .fontSize(12)
                  .fontColor($r('app.color.text_sec'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .margin({ left: 12 })
              if (this.mode === mode) {
                SymbolGlyph($r('sys.symbol.checkmark_circle_fill'))
                  .fontSize(22)
                  .fontColor([this.accentColor])
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 56 })
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(18)
            .margin({ bottom: 10 })
            .onClick(() => {
              this.pick(mode);
            })
          }, (mode: number) => `${mode}`)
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
          mainTitle: '主题'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
