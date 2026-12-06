import { HdsNavDestination, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { NavigationBack } from '../common/NavigationBack';
import { SafeArea } from '../common/SafeArea';
import { MailAccount, MockData } from '../model/MailModels';
import { SettingsStore } from '../common/SettingsStore';
import { AccountStore } from '../common/AccountStore';
import { common } from '@kit.AbilityKit';
import { NotificationService } from '../common/NotificationService';
import { AccountAvatar } from '../components/AccountAvatar';

@Builder
export function NotificationSettingsBuilder() {
  NotificationSettings()
}

@Component
struct NotificationSettings {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @StorageProp('puremail_mail_version') @Watch('reloadAccounts') mailVersion: number = 0;
  @StorageProp('puremail_notify_enabled') notifyOn: boolean = false;
  @StorageProp('puremail_foreground_tick') @Watch('refreshPermission') foregroundTick: number = 0;
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State systemPermission: boolean = false;
  @State checkingPermission: boolean = false;
  @State dndOn: boolean = false;
  @State dndStart: number = 22 * 60;
  @State dndEnd: number = 8 * 60;
  @State accounts: MailAccount[] = [];
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.dndOn = SettingsStore.dndEnabled;
    this.dndStart = SettingsStore.dndStart;
    this.dndEnd = SettingsStore.dndEnd;
    this.reloadAccounts();
  }

  private reloadAccounts(): void {
    this.accounts = MockData.accounts.slice();
  }

  private async refreshPermission(): Promise<void> {
    this.systemPermission = await NotificationService.isPermissionEnabled().catch((): boolean => false);
  }

  private async updatePermission(openSettings: boolean): Promise<void> {
    if (this.checkingPermission) return;
    this.checkingPermission = true;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      if (openSettings) {
        await NotificationService.openSystemSettings(context);
      } else {
        await NotificationService.requestPermission(context);
      }
    } catch (error) {
      console.info(`PureMail notification authorization failed: ${error}`);
      if (openSettings) {
        this.getUIContext().getPromptAction().showToast({ message: '请在系统设置中允许 PureMail 发送通知' });
      }
    } finally {
      await this.refreshPermission();
      this.checkingPermission = false;
    }
  }

  private pickTime(isStart: boolean): void {
    const base: number = isStart ? this.dndStart : this.dndEnd;
    const d: Date = new Date();
    d.setHours(Math.floor(base / 60), base % 60, 0, 0);
    this.getUIContext().showTimePickerDialog({
      selected: d,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult): void => {
        const minute: number = value.hour * 60 + value.minute;
        if (isStart) {
          this.dndStart = minute;
        } else {
          this.dndEnd = minute;
        }
        SettingsStore.setDndRange(this.dndStart, this.dndEnd);
      },
      onCancel: (): void => {
      }
    });
  }

  private toggleAccount(acc: MailAccount, on: boolean): void {
    acc.notifyEnabled = on;
    if (acc.isReal) {
      AccountStore.setNotifyEnabled(acc.id, on);
    }
    this.reloadAccounts();
  }

  @Builder
  private accountRow(acc: MailAccount) {
    Row() {
      AccountAvatar(acc, 36)
      Column({ space: 2 }) {
        Text(acc.displayName)
          .fontSize(15)
          .fontColor($r('app.color.text_main'))
        Text(acc.address)
          .fontSize(11)
          .fontColor($r('app.color.text_sec'))
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })
      Toggle({ type: ToggleType.Switch, isOn: acc.notifyEnabled })
        .selectedColor(this.accentColor)
        .onChange((on: boolean) => {
          this.toggleAccount(acc, on);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(18)
    .margin({ bottom: 10 })
  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column() {
          Row() {
            SymbolGlyph($r('sys.symbol.bell'))
              .fontSize(24)
              .fontColor([$r('app.color.text_sec')])
              .width(24)
            Column({ space: 4 }) {
              Text('新邮件通知')
                .fontSize(16)
                .fontColor($r('app.color.text_main'))
              Text('同步发现未读新邮件时发送通知')
                .fontSize(12)
                .fontColor($r('app.color.text_sec'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 12 })
            Toggle({ type: ToggleType.Switch, isOn: this.notifyOn })
              .selectedColor(this.accentColor)
              .onChange((on: boolean) => {
                SettingsStore.setNotifyEnabled(on);
                if (on) this.updatePermission(false);
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 56 })
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)
          .margin({ bottom: 10 })

          if (this.notifyOn && !this.systemPermission && !this.checkingPermission) {
            Button('在系统设置中允许通知')
              .width('100%')
              .margin({ bottom: 10 })
              .onClick(() => { this.updatePermission(true); })
          }

          Row() {
            SymbolGlyph($r('sys.symbol.moon'))
              .fontSize(24)
              .fontColor([$r('app.color.text_sec')])
              .width(24)
            Column({ space: 4 }) {
              Text('免打扰时段')
                .fontSize(16)
                .fontColor($r('app.color.text_main'))
              Text('该时段内不发布新邮件通知')
                .fontSize(12)
                .fontColor($r('app.color.text_sec'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            .margin({ left: 12 })
            Toggle({ type: ToggleType.Switch, isOn: this.dndOn })
              .selectedColor(this.accentColor)
              .onChange((on: boolean) => {
                this.dndOn = on;
                SettingsStore.setDndEnabled(on);
              })
          }
          .width('100%')
          .constraintSize({ minHeight: 56 })
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(18)
          .margin({ bottom: 10 })

          if (this.dndOn) {
            Row() {
              Text('开始时间')
                .fontSize(15)
                .fontColor($r('app.color.text_main'))
                .layoutWeight(1)
              Text(SettingsStore.minuteText(this.dndStart))
                .fontSize(15)
                .fontColor(this.accentColor)
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(15)
                .fontColor([$r('app.color.text_weak')])
                .margin({ left: 4 })
            }
            .width('100%')
            .constraintSize({ minHeight: 52 })
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(18)
            .margin({ bottom: 10 })
            .onClick(() => {
              this.pickTime(true);
            })

            Row() {
              Text('结束时间')
                .fontSize(15)
                .fontColor($r('app.color.text_main'))
                .layoutWeight(1)
              Text(SettingsStore.minuteText(this.dndEnd))
                .fontSize(15)
                .fontColor(this.accentColor)
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(15)
                .fontColor([$r('app.color.text_weak')])
                .margin({ left: 4 })
            }
            .width('100%')
            .constraintSize({ minHeight: 52 })
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
            .backgroundColor($r('app.color.card_bg'))
            .borderRadius(18)
            .margin({ bottom: 10 })
            .onClick(() => {
              this.pickTime(false);
            })
          }

          Text('账户级通知开关')
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .width('100%')
            .padding({ top: 14, bottom: 8, left: 4 })
          ForEach(this.accounts, (acc: MailAccount) => {
            this.accountRow(acc)
          }, (acc: MailAccount) => `${acc.id}-${acc.notifyEnabled}-${acc.avatarPixelMap !== null}`)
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
          mainTitle: '通知设置'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onShown(() => { this.refreshPermission(); })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
