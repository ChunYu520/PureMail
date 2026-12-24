import { GlassMaterial } from '../common/GlassMaterial';
import { SettingsCard, settingsMenu } from '../components/SettingsCard';
import { AccentColors } from '../core/common/AccentColors';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';
import { SettingsStore } from '../core/common/SettingsStore';
import { MailSync } from '../core/common/mail/MailSync';

@Builder
export function SyncSettingsBuilder() {
  SyncSettings()
}

@Component
struct SyncSettings {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Consume('pageInfos') pageInfos: NavPathStack;
  @StorageProp('puremail_schedule_status') scheduleStatus: string = '正在检查后台任务';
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
          .systemMaterial(GlassMaterial.button())
          .fontSize(13)
          .fontColor((isLimit ? this.limit : this.months) === value ? AccentColors.foreground(this.accentColor) : $r('app.color.text_main'))
          .backgroundColor((isLimit ? this.limit : this.months) === value ? this.accentColor : $r('app.color.card_bg'))
          .height(44)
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
      List({ space: 8, scroller: this.scroller }) {
        ListItem() {
          Column() {
            this.sectionTitle('每个文件夹的同步数量')
            this.scopeOptions(true)
            this.sectionTitle('历史邮件范围')
            this.scopeOptions(false)
            Text('每个文件夹优先同步最新邮件。范围和数量在下次同步时生效。')
              .fontSize(13)
              .fontColor($r('app.color.text_weak'))
              .width('100%')
              .padding({ left: 4, top: 2 })
          }
          .width('100%')
        }
        ListItem() {
          Column() {
            this.sectionTitle('前台同步频率')
            Text(this.scheduleStatus)
              .fontSize(13)
              .fontColor($r('app.color.text_sec'))
              .width('100%')
              .padding({ left: 4, right: 4, bottom: 6 })
              .onClick((): void => { MailSync.configureBackgroundSync(); })
          }
        }
        ForEach(this.options(), (minutes: number) => {
          ListItem() {
            SettingsCard({
              title: SettingsStore.syncLabel(minutes),
              kind: 'radio',
              checked: this.interval === minutes,
              onSelect: (): void => { if (this.interval !== minutes) this.pick(minutes); }
            })
          }
        }, (minutes: number) => minutes.toString())
        ListItem() {
          Text('打开应用或回到前台时自动刷新，也可下拉刷新。后台仅检查收件箱，受系统调度和网络影响，无法保证实时通知。')
            .fontSize(13)
            .fontColor($r('app.color.text_weak'))
            .width('100%')
            .padding({ left: 4, top: 6, bottom: SafeArea.bottomVp() + 28 })
        }
      }
      .width('100%')
      .height('100%')
      .padding({ left: 12, right: 12, top: 12 })
      .scrollBar(BarState.Off)
      .chainAnimation(true)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .clip(false)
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
          mainTitle: '同步设置'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
