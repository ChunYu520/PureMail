// 个人版宿主偏好：控制点击写信时是否默认打开独立新窗口。
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

export class ComposeWindowPreference {
  private static prefs: preferences.Preferences | null = null;
  private static readonly STORE_NAME: string = 'puremail_host_prefs';
  private static readonly KEY: string = 'composeOpenInNewWindow';
  static enabled: boolean = false;

  static async init(context: common.Context): Promise<void> {
    if (ComposeWindowPreference.prefs === null) {
      const options: preferences.Options = { name: ComposeWindowPreference.STORE_NAME };
      ComposeWindowPreference.prefs = await preferences.getPreferences(context, options);
    }
    ComposeWindowPreference.enabled =
      ComposeWindowPreference.prefs.getSync(ComposeWindowPreference.KEY, false) === true;
    AppStorage.setOrCreate('puremail_compose_new_window', ComposeWindowPreference.enabled);
  }

  static async setEnabled(context: common.Context, enabled: boolean): Promise<void> {
    ComposeWindowPreference.enabled = enabled;
    AppStorage.setOrCreate('puremail_compose_new_window', enabled);
    if (ComposeWindowPreference.prefs === null) {
      const options: preferences.Options = { name: ComposeWindowPreference.STORE_NAME };
      ComposeWindowPreference.prefs = await preferences.getPreferences(context, options);
    }
    ComposeWindowPreference.prefs.putSync(ComposeWindowPreference.KEY, enabled);
    await ComposeWindowPreference.prefs.flush();
  }
}
