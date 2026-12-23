import { common, Want, wantAgent } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { MailAccount } from '../model/MailModels';

export class NotificationService {
  private static readonly ACTION: string = 'com.yuki.puremail.OPEN_INBOX';
  private static pendingAccount: string = '';
  private static nextId: number = Date.now() % 2000000000;

  static captureLaunch(want: Want): void {
    const id = want.parameters?.['puremailAccountId'];
    NotificationService.pendingAccount = want.action === NotificationService.ACTION &&
      typeof id === 'string' ? id : '';
  }

  static takeLaunchAccount(): string {
    const account = NotificationService.pendingAccount;
    NotificationService.pendingAccount = '';
    return account;
  }

  static async isPermissionEnabled(): Promise<boolean> {
    return await notificationManager.isNotificationEnabled();
  }

  static async requestPermission(context: common.UIAbilityContext): Promise<void> {
    const enabled: boolean = await notificationManager.isNotificationEnabled();
    if (!enabled) {
      await notificationManager.requestEnableNotification(context);
    }
    if (!await notificationManager.isNotificationEnabled()) {
      throw new Error('系统通知权限未开启，请在系统设置中允许 PureMail 发送通知');
    }
  }

  static async openSystemSettings(context: common.UIAbilityContext): Promise<void> {
    await notificationManager.openNotificationSettingsWithResult(context);
  }

  static async publishNewMail(account: MailAccount, count: number): Promise<void> {
    if (count <= 0) return;
    try {
      if (!await NotificationService.isPermissionEnabled()) return;
      await NotificationService.publish(account.id, '收到新邮件', `${account.address} 收到 ${count} 封新邮件`);
    } catch (_) {
      console.info('PureMail new mail notification failed');
    }
  }

  static async test(accountId: string): Promise<void> {
    if (!await NotificationService.isPermissionEnabled()) throw new Error('通知权限未开启');
    await NotificationService.publish(accountId, 'PureMail 通知测试', '点按这条通知，返回收件箱。');
  }

  private static async publish(accountId: string, title: string, text: string): Promise<void> {
    const id = ++NotificationService.nextId;
    const agent = await wantAgent.getWantAgent({
      wants: [{
        bundleName: 'com.yuki.puremail',
        abilityName: 'EntryAbility',
        action: NotificationService.ACTION,
        parameters: { puremailAccountId: accountId }
      }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: id,
      actionFlags: [wantAgent.WantAgentFlags.CONSTANT_FLAG]
    });
    const request: notificationManager.NotificationRequest = {
      id: id,
      wantAgent: agent,
      tapDismissed: true,
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: text, additionalText: 'PureMail' }
      }
    };
    await notificationManager.publish(request);
  }
}
