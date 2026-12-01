import { AccentColors } from '../common/AccentColors';
import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { SettingsStore } from '../common/SettingsStore';
import { MailSync } from '../common/mail/MailSync';

@Builder
export function SyncSettingsBuilder() {
  SyncSettings()
}

@Component
struct SyncSettings {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State interval: number = 30;
  @State limit: number = 50;
  @State months: number = 0;
  private readonly limits: number[] = [50, 100, 200, 0];
  private readonly ranges: number[] = [0, 1, 6, 12, 24];
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.interval = SettingsStore.syncInterval;
    this.limit = SettingsStore.syncLimit;
    this.months = SettingsStore.syncMonths;
  }

  private options(): number[] {
    return [15, 30, 60, 180, 0];
  }

  private descOf(minutes: number): string {
    if (minutes === 0) {
      return '关闭定时同步，打开或返回应用时刷新';
    }
    if (minutes === 15) {
      return '前台每 15 分钟同步；后台由系统择机同步';
    }
    return `前台每 ${SettingsStore.syncLabel(minutes).replace('每 ', '')} 同步；后台由系统择机同步`;
  }

  private pick(minutes: number): void {
    this.interval = minutes;
    SettingsStore.setSyncInterval(minutes);
    MailSync.configureBackgroundSync();
    MailSync.startForegroundPolling();
  }

  private rangeLabel(months: number): string {
    switch (months) {
      case 1: return '最近 1 个月';
      case 6: return '最近半年';
      case 12: return '最近 1 年';
      case 24: return '最近 2 年';
      default: return '不限时间';
    }
  }

  private applyScope(limit: number, months: number): void {
    SettingsStore.setSyncScope(limit, months);
    this.limit = limit;
    this.months = months;
  }

  @Builder
  private sectionTitle(title: string) {
    Text(title)
      .width('100%')
      .fontSize(13)
      .fontColor($r('app.color.text_sec'))
      .padding({ left: 4, top: 16, bottom: 8 })
  }

  @Builder
  private scopeOptions(isLimit: boolean) {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(isLimit ? this.limits : this.ranges, (value: number) => {
        Button(isLimit ? (value === 0 ? '全部' : value + ' 封') : this.rangeLabel(value))
          .fontSize(13)
          .fontColor((isLimit ? this.limit : this.months) === value ? AccentColors.foreground(this.accentColor) : $r('app.color.text_main'))
          .backgroundColor((isLimit ? this.limit : this.months) === value ? this.accentColor : $r('app.color.card_bg'))
          .height(40)
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.applyScope(isLimit ? value : this.limit, isLimit ? this.months : value);
          })
      }, (value: number) => value.toString())
    }
    .width('100%')
  }

  build() {
    HdsNavDestination() {
      List({ space: 10, scroller: this.scroller }) {
        ListItem() {
          Column() {
            this.sectionTitle('每个文件夹的同步数量')
            this.scopeOptions(true)
            this.sectionTitle('历史邮件范围')
            this.scopeOptions(false)
            Text('在所选时间范围内按时间从近到远同步，每个文件夹应用相同的数量设置。下次同步时生效。')
              .fontSize(11)
              .fontColor($r('app.color.text_weak'))
              .width('100%')
              .padding({ left: 4, top: 2 })
          }
          .width('100%')
        }
        ListItem() {
          this.sectionTitle('同步频率')
        }
        ForEach(this.options(), (minutes: number) => {
          ListItem() {
            Row() {
              Column({ space: 4 }) {
                Text(SettingsStore.syncLabel(minutes))
                  .fontSize(16)
                  .fontColor($r('app.color.text_main'))
                Text(this.descOf(minutes))
                  .fontSize(12)
                  .fontColor($r('app.color.text_sec'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              if (this.interval === minutes) {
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
            .onClick(() => {
              this.pick(minutes);
            })
          }
        }, (minutes: number) => minutes.toString())
        ListItem() {
            Text('前台按所选频率同步。退到后台后由系统延迟任务择机运行，可能受电量、网络和系统调度影响；重新打开应用会立即刷新。后台同步不保证准点，最短调度间隔约 2 小时。')
              .fontSize(11)
              .fontColor($r('app.color.text_weak'))
              .width('100%')
              .padding({ left: 4, top: 6, bottom: SafeArea.bottomVp() + 28 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 12, right: 12, top: 12 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .chainAnimation(true)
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
          mainTitle: '同步设置'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
