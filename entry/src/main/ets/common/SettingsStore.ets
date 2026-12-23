import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant } from '@kit.AbilityKit';

export const THEME_SYSTEM: number = 0;
export const THEME_LIGHT: number = 1;
export const THEME_DARK: number = 2;

export class MailSignature {
  id: string = '';
  title: string = '';
  content: string = '';

  static of(id: string, title: string, content: string): MailSignature {
    const s = new MailSignature();
    s.id = id;
    s.title = title;
    s.content = content;
    return s;
  }
}

export class SettingsStore {
  static readonly USE_DEFAULT_SIGNATURE: string = 'default';
  private static readonly WELCOME_AGREEMENT_VERSION: string = '2026.11.29';
  private static prefs: preferences.Preferences | null = null;
  static themeMode: number = THEME_SYSTEM;
  static accentColor: string = '#2B5CE6';
  static welcomeAccepted: boolean = false;
  static showHomeAccounts: boolean = false;
  static mailInsightsEnabled: boolean = false;
  static notifyEnabled: boolean = false;
  static dndEnabled: boolean = false;
  static dndStart: number = 22 * 60;
  static dndEnd: number = 8 * 60;
  static syncLimit: number = 50;
  static syncMonths: number = 0;
  static syncInterval: number = 30;
  static signatures: MailSignature[] = [];
  static defaultSignatureId: string = '';

  static async init(context: common.Context, initializeUiState: boolean = true): Promise<void> {
    if (SettingsStore.prefs !== null) {
      return;
    }
    const options: preferences.Options = { name: 'puremail_settings' };
    const p: preferences.Preferences = await preferences.getPreferences(context, options);
    if (SettingsStore.prefs !== null) return;
    SettingsStore.prefs = p;
    SettingsStore.welcomeAccepted =
      p.getSync('acceptedWelcomeAgreementVersion', '') === SettingsStore.WELCOME_AGREEMENT_VERSION;
    SettingsStore.themeMode = p.getSync('themeMode', THEME_SYSTEM) as number;
    if (initializeUiState) {
      AppStorage.setOrCreate('puremail_theme_mode', SettingsStore.themeMode);
    }
    SettingsStore.accentColor = p.getSync('accentColor', '#2B5CE6') as string;
    if (initializeUiState) {
      AppStorage.setOrCreate('puremail_accent_color', SettingsStore.accentColor);
    }
    SettingsStore.showHomeAccounts = p.getSync('showHomeAccounts', false) === true;
    SettingsStore.mailInsightsEnabled = p.getSync('mailInsightsEnabled', false) === true;
    if (initializeUiState) {
      AppStorage.setOrCreate('puremail_show_home_accounts', SettingsStore.showHomeAccounts);
      AppStorage.setOrCreate('puremail_mail_insights_enabled', SettingsStore.mailInsightsEnabled);
    }
    SettingsStore.loadSyncPreferences(p);
    if (initializeUiState) {
      AppStorage.setOrCreate('puremail_notify_enabled', SettingsStore.notifyEnabled);
    }
    SettingsStore.defaultSignatureId = p.getSync('defaultSignatureId', '') as string;
    SettingsStore.signatures = SettingsStore.loadSignatures(p);
    if (initializeUiState) {
      SettingsStore.applyTheme(context);
    }
  }

  static async reloadBackgroundPreferences(context: common.Context): Promise<void> {
    // Never invalidate the preference handle of a live UI in the same runtime.
    if (SettingsStore.prefs !== null) {
      SettingsStore.loadSyncPreferences(SettingsStore.prefs);
      return;
    }
    const name: string = 'puremail_settings';
    await preferences.removePreferencesFromCache(context, name);
    SettingsStore.loadSyncPreferences(await preferences.getPreferences(context, name));
  }

  private static loadSyncPreferences(p: preferences.Preferences): void {
    SettingsStore.notifyEnabled = p.getSync('notifyEnabled', false) === true;
    SettingsStore.dndEnabled = p.getSync('dndEnabled', false) === true;
    SettingsStore.dndStart = p.getSync('dndStart', 22 * 60) as number;
    SettingsStore.dndEnd = p.getSync('dndEnd', 8 * 60) as number;
    const limit: number = p.getSync('syncLimit', 50) as number;
    const months: number = p.getSync('syncMonths', 0) as number;
    SettingsStore.syncLimit = [50, 100, 200, 0].includes(limit) ? limit : 50;
    SettingsStore.syncMonths = [1, 6, 12, 24, 0].includes(months) ? months : 0;
    SettingsStore.syncInterval = p.getSync('syncInterval', 30) as number;
  }

  private static loadSignatures(p: preferences.Preferences): MailSignature[] {
    const idsRaw: string = p.getSync('signatureIds', '') as string;
    const result: MailSignature[] = [];
    if (idsRaw.length === 0) {
      return result;
    }
    const ids: string[] = idsRaw.split(',');
    for (let i = 0; i < ids.length; i++) {
      const title: string = p.getSync(`sig_${ids[i]}_title`, '') as string;
      const content: string = p.getSync(`sig_${ids[i]}_content`, '') as string;
      if (title.length > 0 || content.length > 0) {
        result.push(MailSignature.of(ids[i], title, content));
      }
    }
    return result;
  }

  private static saveSignatures(): void {
    const p: preferences.Preferences | null = SettingsStore.prefs;
    if (p === null) {
      return;
    }
    const ids: string[] = [];
    for (let i = 0; i < SettingsStore.signatures.length; i++) {
      const s: MailSignature = SettingsStore.signatures[i];
      ids.push(s.id);
      p.putSync(`sig_${s.id}_title`, s.title);
      p.putSync(`sig_${s.id}_content`, s.content);
    }
    p.putSync('signatureIds', ids.join(','));
    p.flush();
  }

  static themeLabel(mode: number): string {
    if (mode === THEME_LIGHT) {
      return '浅色';
    }
    if (mode === THEME_DARK) {
      return '深色';
    }
    return '跟随系统';
  }

  static applyTheme(context: common.Context): void {
    const appContext: common.ApplicationContext = context.getApplicationContext();
    if (SettingsStore.themeMode === THEME_DARK) {
      appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } else if (SettingsStore.themeMode === THEME_LIGHT) {
      appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    } else {
      appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    }
  }

  static setThemeMode(context: common.Context, mode: number): void {
    SettingsStore.themeMode = mode;
    AppStorage.setOrCreate('puremail_theme_mode', mode);
    AppStorage.set('puremail_theme_mode', mode);
    SettingsStore.prefs?.putSync('themeMode', mode);
    SettingsStore.prefs?.flush();
    SettingsStore.applyTheme(context);
  }

  static setAccentColor(color: string): void {
    SettingsStore.accentColor = color;
    SettingsStore.prefs?.putSync('accentColor', color);
    SettingsStore.prefs?.flush();
    AppStorage.setOrCreate('puremail_accent_color', color);
  }

  static acceptWelcome(): boolean {
    if (SettingsStore.welcomeAccepted) return true;
    const prefs = SettingsStore.prefs;
    if (prefs === null) return false;
    try {
      prefs.putSync('acceptedWelcomeAgreementVersion', SettingsStore.WELCOME_AGREEMENT_VERSION);
      prefs.flushSync();
      SettingsStore.welcomeAccepted = true;
      return true;
    } catch (error) {
      console.info('PureMail agreement preference save failed: ' + error);
      return false;
    }
  }

  static lastMarketCheck(): number {
    try {
      return (SettingsStore.prefs?.getSync('lastMarketCheck', 0) as number) || 0;
    } catch (_) {
      return 0;
    }
  }

  static recordMarketCheck(): void {
    try {
      SettingsStore.prefs?.putSync('lastMarketCheck', Date.now());
      SettingsStore.prefs?.flushSync();
    } catch (_) {
      console.info('PureMail update check time not saved');
    }
  }

  static setShowHomeAccounts(enabled: boolean): void {
    SettingsStore.prefs?.putSync('showHomeAccounts', enabled);
    SettingsStore.prefs?.flushSync();
    SettingsStore.showHomeAccounts = enabled;
    AppStorage.setOrCreate('puremail_show_home_accounts', enabled);
  }

  static setNotifyEnabled(enabled: boolean): boolean {
    const prefs = SettingsStore.prefs;
    if (prefs === null) return false;
    const previous = SettingsStore.notifyEnabled;
    try {
      prefs.putSync('notifyEnabled', enabled);
      prefs.flushSync();
    } catch (_) {
      try {
        prefs.putSync('notifyEnabled', previous);
        prefs.flushSync();
      } catch (_) {
        console.info('PureMail notification preference rollback failed');
      }
      return false;
    }
    SettingsStore.notifyEnabled = enabled;
    AppStorage.setOrCreate('puremail_notify_enabled', enabled);
    return true;
  }

  static setMailInsightsEnabled(enabled: boolean): void {
    SettingsStore.prefs?.putSync('mailInsightsEnabled', enabled);
    SettingsStore.prefs?.flushSync();
    SettingsStore.mailInsightsEnabled = enabled;
    AppStorage.setOrCreate('puremail_mail_insights_enabled', enabled);
  }

  static setDndEnabled(enabled: boolean): void {
    SettingsStore.dndEnabled = enabled;
    SettingsStore.prefs?.putSync('dndEnabled', enabled);
    SettingsStore.prefs?.flushSync();
  }

  static setDndRange(start: number, end: number): void {
    SettingsStore.dndStart = start;
    SettingsStore.dndEnd = end;
    SettingsStore.prefs?.putSync('dndStart', start);
    SettingsStore.prefs?.putSync('dndEnd', end);
    SettingsStore.prefs?.flushSync();
  }

  static setSyncScope(limit: number, months: number): void {
    SettingsStore.syncLimit = limit;
    SettingsStore.syncMonths = months;
    SettingsStore.prefs?.putSync('syncLimit', limit);
    SettingsStore.prefs?.putSync('syncMonths', months);
    SettingsStore.prefs?.flushSync();
  }

  static syncSince(months: number): string {
    if (months === 0) return '';
    const date: Date = new Date();
    const day: number = date.getDate();
    date.setDate(1);
    date.setMonth(date.getMonth() - months);
    const lastDay: number = new Date(date.getFullYear(), date.getMonth() + 1, 0).getDate();
    date.setDate(Math.min(day, lastDay));
    return date.toISOString();
  }

  static setSyncInterval(minutes: number): void {
    SettingsStore.syncInterval = minutes;
    SettingsStore.prefs?.putSync('syncInterval', minutes);
    SettingsStore.prefs?.flushSync();
  }

  static addSignature(title: string, content: string): MailSignature {
    const s: MailSignature = MailSignature.of(`sig${Date.now()}`, title, content);
    SettingsStore.signatures.push(s);
    if (SettingsStore.signatures.length === 1) {
      SettingsStore.defaultSignatureId = s.id;
      SettingsStore.prefs?.putSync('defaultSignatureId', s.id);
    }
    SettingsStore.saveSignatures();
    return s;
  }

  static updateSignature(id: string, title: string, content: string): void {
    for (let i = 0; i < SettingsStore.signatures.length; i++) {
      if (SettingsStore.signatures[i].id === id) {
        SettingsStore.signatures[i].title = title;
        SettingsStore.signatures[i].content = content;
        break;
      }
    }
    SettingsStore.saveSignatures();
  }

  static removeSignature(id: string): void {
    const next: MailSignature[] = [];
    for (let i = 0; i < SettingsStore.signatures.length; i++) {
      if (SettingsStore.signatures[i].id !== id) {
        next.push(SettingsStore.signatures[i]);
      }
    }
    SettingsStore.signatures = next;
    if (SettingsStore.defaultSignatureId === id) {
      SettingsStore.defaultSignatureId = next.length > 0 ? next[0].id : '';
      SettingsStore.prefs?.putSync('defaultSignatureId', SettingsStore.defaultSignatureId);
    }
    SettingsStore.saveSignatures();
  }

  static setDefaultSignature(id: string): void {
    SettingsStore.defaultSignatureId = id;
    SettingsStore.prefs?.putSync('defaultSignatureId', id);
    SettingsStore.prefs?.flush();
  }

  static accountSignatureId(accountId: string): string {
    const useDefault: string = SettingsStore.USE_DEFAULT_SIGNATURE;
    const id = (SettingsStore.prefs?.getSync(`account_signature_${accountId}`, useDefault) ?? useDefault) as string;
    if (id === useDefault) return id;
    return SettingsStore.signatures.some((signature: MailSignature): boolean => signature.id === id) ? id : '';
  }

  static setAccountSignature(accountId: string, signatureId: string): void {
    SettingsStore.prefs?.putSync(`account_signature_${accountId}`, signatureId);
    SettingsStore.prefs?.flushSync();
  }

  static signatureForAccount(accountId: string): MailSignature | null {
    const assignedId: string = SettingsStore.accountSignatureId(accountId);
    const id: string = assignedId === SettingsStore.USE_DEFAULT_SIGNATURE ? SettingsStore.defaultSignatureId : assignedId;
    return SettingsStore.signatures.find((signature: MailSignature): boolean => signature.id === id) ?? null;
  }

  static dndRangeText(): string {
    return `${SettingsStore.minuteText(SettingsStore.dndStart)} - ${SettingsStore.minuteText(SettingsStore.dndEnd)}`;
  }

  static minuteText(minute: number): string {
    const h: number = Math.floor(minute / 60);
    const m: number = minute % 60;
    const hh: string = h < 10 ? `0${h}` : `${h}`;
    const mm: string = m < 10 ? `0${m}` : `${m}`;
    return `${hh}:${mm}`;
  }

  static syncLabel(minutes: number): string {
    if (minutes === 15) {
      return '每 15 分钟';
    }
    if (minutes === 30) {
      return '每 30 分钟';
    }
    if (minutes === 60) {
      return '每 1 小时';
    }
    if (minutes === 180) {
      return '每 3 小时';
    }
    return '手动同步';
  }
}
