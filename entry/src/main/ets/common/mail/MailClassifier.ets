import { MailItem } from '../../model/MailModels';

/** Uses HarmonyOS on-device analysis when available and local rules otherwise. */
export class MailClassifier {
  private static readonly ACTION_RE: RegExp =
    /(action required|please respond|please confirm|payment due|invoice due|verify your|security alert|password reset|截止|待处理|待确认|请回复|请确认|需要操作|付款提醒|缴费|逾期)/i;
  private static readonly BILL_RE: RegExp =
    /(invoice|receipt|billing|bill|payment|subscription|renewal|refund|transaction|账单|发票|缴费|话费|扣款|退款|订单)/i;
  private static readonly PROMO_RE: RegExp =
    /(unsubscribe|newsletter|special offer|limited time|coupon|promo(?:tion)?|discount|sale ends|marketing|优惠|促销|折扣|特价|新品|限时|订阅资讯|退订)/i;
  private static readonly SOCIAL_RE: RegExp =
    /(facebook|instagram|linkedin|twitter|x\.com|tiktok|discord|reddit|好友|关注了你|评论了你|提及了你)/i;
  private static readonly AUTOMATED_SENDER_RE: RegExp =
    /(^|[._-])(no.?reply|do.?not.?reply|mailer-daemon|newsletter|marketing|notifications?)([._@-]|$)/i;

  static category(mail: MailItem): string {
    if (mail.localAiAnalyzed && mail.localAiCategory.length > 0) {
      return mail.localAiCategory;
    }
    const source: string = `${mail.subject}\n${mail.preview}\n${mail.body}`;
    const sender: string = `${mail.fromName} ${mail.fromAddr}`;
    if (MailClassifier.BILL_RE.test(source)) return '账单';
    if (MailClassifier.PROMO_RE.test(source)) return '推广';
    if (MailClassifier.SOCIAL_RE.test(source) || MailClassifier.SOCIAL_RE.test(sender)) return '社交';
    if (MailClassifier.AUTOMATED_SENDER_RE.test(sender)) return '通知';
    return '工作';
  }

  static isFocused(mail: MailItem): boolean {
    if (mail.localAiAnalyzed) {
      return mail.localAiFocus === '重点';
    }
    if (mail.isStarred) return true;
    const content: string = `${mail.subject}\n${mail.preview}\n${mail.body}`;
    if (MailClassifier.ACTION_RE.test(content)) return true;
    const category: string = MailClassifier.category(mail);
    return category !== '推广' && category !== '社交' && category !== '通知';
  }
}
