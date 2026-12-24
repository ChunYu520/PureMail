import { GlassMaterial } from '../common/GlassMaterial';
import { MailSync } from '../core/common/mail/MailSync';
import { SettingsCard, settingsMenu } from '../components/SettingsCard';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';
import { MailAccount, MockData } from '../core/model/MailModels';
import { SettingsStore } from '../core/common/SettingsStore';
import { AccountStore } from '../core/common/AccountStore';
import { common } from '@kit.AbilityKit';
import { NotificationService } from '../core/common/NotificationService';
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
  @StorageProp('puremail_schedule_status') scheduleStatus: string = '正在检查后台任务';
  @State testing: boolean = false;
  @State preferenceVersion: number = 0;
  @State savingAccounts: string[] = [];
  @State systemPermission: boolean | undefined = undefined;
  @State checkingPermission: boolean = false;
  @State dndOn: boolean = false;
  @State dndStart: number = 22 * 60;
  @State dndEnd: number = 8 * 60;
  @State accounts: MailAccount[] = [];
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    MailSync.configureBackgroundSync();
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

  private async toggleAccount(acc: MailAccount, on: boolean): Promise<void> {
    if (acc.notifyEnabled === on || this.savingAccounts.includes(acc.id)) return;
    this.savingAccounts = this.savingAccounts.concat([acc.id]);
    try {
      if (acc.isReal) await AccountStore.setNotifyEnabled(acc.id, on);
      acc.notifyEnabled = on;
      this.reloadAccounts();
    } catch (_) {
      this.preferenceVersion++;
      this.getUIContext().getPromptAction().showToast({ message: '该账户的通知设置未保存，请重试' });
    } finally {
      this.savingAccounts = this.savingAccounts.filter((id: string): boolean => id !== acc.id);
    }
  }

  private async testNotification(): Promise<void> {
    if (this.testing) return;
    const account = this.accounts.find((acc: MailAccount): boolean => acc.isActive);
    if (!account) return;
    this.testing = true;
    try {
      await NotificationService.test(account.id);
      this.getUIContext().getPromptAction().showToast({ message: '已发送本机测试通知，请在通知中心点按查看' });
    } catch (_) {
      await this.refreshPermission();
      this.getUIContext().getPromptAction().showToast({ message: '测试通知发送失败，请检查系统通知设置' });
    } finally {
      this.testing = false;
    }
  }

  @Builder
  private accountRow(acc: MailAccount, index: number) {
    Row() {
      AccountAvatar(acc, 36)
      Column({ space: 2 }) {
        Text(acc.displayName)
          .fontSize(15)
          .fontColor($r('app.color.text_main'))
        Text(acc.address)
          .fontSize(13)
          .fontColor($r('app.color.text_sec'))
          .maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })
      Toggle({ type: ToggleType.Switch, isOn: this.accounts[index].notifyEnabled })
        .enabled(!this.savingAccounts.includes(acc.id))
        .accessibilityText(acc.address + ' 的新邮件通知')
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

  }

  build() {
    HdsNavDestination() {
      Scroll(this.scroller) {
        Column({ space: 8 }) {
          ForEach([this.preferenceVersion], (version: number) => {
            SettingsCard({
              title: '新邮件通知',
              subtitle: '同步到未读新邮件时提醒',
              icon: $r('sys.symbol.bell'),
              kind: 'switch',
              checked: this.notifyOn,
              onToggle: (on: boolean): void => {
                if (!SettingsStore.setNotifyEnabled(on)) {
                  this.preferenceVersion++;
                  this.getUIContext().getPromptAction().showToast({ message: '通知设置未保存，请重试' });
                  return;
                }
                if (on) this.updatePermission(false);
              }
            })
          }, (version: number) => version.toString())
          if (this.notifyOn && this.systemPermission === false && !this.checkingPermission) {
            SettingsCard({
              title: '允许系统通知',
              subtitle: '系统通知未开启，点按前往设置',
              onSelect: (): void => { this.updatePermission(true); }
            })
          }
          if (this.notifyOn && this.systemPermission === true) {
            SettingsCard({
              title: this.testing ? '正在发送…' : '发送测试通知',
              subtitle: '系统通知已允许，仅测试本机显示与跳转',
              onSelect: (): void => { this.testNotification(); }
            })
          }
          Text(this.scheduleStatus)
            .fontSize(13)
            .fontColor($r('app.color.text_sec'))
            .width('100%')
            .padding({ left: 8, right: 8, top: 4, bottom: 8 })
            .onClick((): void => { MailSync.configureBackgroundSync(); })
          SettingsCard({
            title: '免打扰',
            subtitle: '指定时段内暂停新邮件提醒',
            icon: $r('sys.symbol.moon'),
            kind: 'switch',
            checked: this.dndOn,
            onToggle: (on: boolean): void => {
              this.dndOn = on;
              SettingsStore.setDndEnabled(on);
            }
          })
          if (this.dndOn) {
            SettingsCard({
              title: '开始时间',
              value: SettingsStore.minuteText(this.dndStart),
              onSelect: (): void => { this.pickTime(true); }
            })
            SettingsCard({
              title: '结束时间',
              value: (this.dndEnd < this.dndStart ? '次日 ' : '') + SettingsStore.minuteText(this.dndEnd),
              onSelect: (): void => { this.pickTime(false); }
            })
          }
          Text(this.notifyOn ? '分账户提醒' : '分账户提醒（新邮件通知已关闭）')
            .fontSize(14)
            .fontColor($r('app.color.text_sec'))
            .width('100%')
            .padding({ top: 12, left: 4 })
          ForEach(this.accounts, (acc: MailAccount, index: number) => {
            this.accountRow(acc, index)
          }, (acc: MailAccount, index: number) => `${acc.id}-${index}-${acc.avatarPixelMap !== null}-${this.preferenceVersion}`)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: SafeArea.bottomVp() + 40 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .backgroundColor($r('app.color.page_bg'))
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .clip(true)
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
          mainTitle: '通知设置'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onShown(() => { this.refreshPermission(); })
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
