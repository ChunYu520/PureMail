import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

export class DeveloperPreference {
  private static readonly KEY: string = 'useEnterpriseClientId';

  private static store(context: common.Context): Promise<preferences.Preferences> {
    return preferences.getPreferences(context, { name: 'puremail_host_prefs' });
  }

  static async enterpriseLogin(context: common.Context): Promise<boolean> {
    const store = await DeveloperPreference.store(context);
    return store.getSync(DeveloperPreference.KEY, false) === true;
  }

  static async setEnterpriseLogin(context: common.Context, enabled: boolean): Promise<void> {
    const store = await DeveloperPreference.store(context);
    const previous = store.getSync(DeveloperPreference.KEY, false) === true;
    store.putSync(DeveloperPreference.KEY, enabled);
    try {
      await store.flush();
    } catch (_) {
      store.putSync(DeveloperPreference.KEY, previous);
      throw new Error('开发者设置保存失败');
    }
  }
}
