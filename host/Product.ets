import { CoreFeatures } from './CoreFeatures';

export class Product {
  static readonly organizationOnly: boolean = CoreFeatures.organization;
  static readonly reminders: boolean = CoreFeatures.reminders;
  static readonly bundle: string = 'com.yuki.puremail';
  static readonly displayName: string = 'PureMail';
  static readonly graph: string = 'https://graph.microsoft.com';
  static readonly accent: string = '#2B5CE6';
  static readonly agreement: string = '2026.11.29';
  static readonly mailbox: string = 'Outlook / Microsoft 365';
  static readonly addHint: string = '点击上方 + 添加邮箱';
  static readonly loginHint: string = '请先登录邮箱';
}
