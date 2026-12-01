/**
 * Cross-page notification that the account/mail store changed.
 *
 * NavPathStack.pop() does not reliably trigger onPageShow on every device, so
 * the root page listens to an AppStorage version key instead of relying on
 * navigation callbacks.
 *
 * One sync can publish dozens of changes (one per folder), and every publish
 * re-renders the home page including the title bar segment control. Bursts are
 * therefore coalesced into a single AppStorage write: writing the key twice
 * (for example once to 0 and then to the new sequence) fires @Watch twice and
 * makes the header visibly flash.
 */
export class MailEvents {
  static readonly KEY: string = 'puremail_mail_version';
  private static sequence: number = Date.now();
  private static flushTimer: number = -1;

  static notify(): void {
    if (MailEvents.flushTimer >= 0) return;
    MailEvents.flushTimer = setTimeout((): void => {
      MailEvents.flushTimer = -1;
      MailEvents.sequence++;
      AppStorage.setOrCreate(MailEvents.KEY, MailEvents.sequence);
    }, 150);
  }
}
