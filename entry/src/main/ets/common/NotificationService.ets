import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { MailAccount } from '../model/MailModels';

export class NotificationService {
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
    const request: notificationManager.NotificationRequest = {
      id: Date.now() % 2000000000,
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: '收到新邮件',
          text: `${account.address} 收到 ${count} 封新邮件`,
          additionalText: 'PureMail'
        }
      }
    };
    try {
      if (await NotificationService.isPermissionEnabled()) await notificationManager.publish(request);
    } catch (error) {
      console.info(`PureMail notification failed: ${error}`);
    }
  }
}
