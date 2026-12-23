import { NotificationService } from '../common/NotificationService';
import { AppUpdate } from '../common/AppUpdate';
import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeArea } from '../common/SafeArea';
import { AccountStore } from '../common/AccountStore';
import { SettingsStore } from '../common/SettingsStore';
import { MockData } from '../model/MailModels';
import { MailEvents } from '../common/MailEvents';
import { MailSync } from '../common/mail/MailSync';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private inForeground: boolean = false;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    NotificationService.captureLaunch(want);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    // Clear demo data before any async initialization so a slow or failing DB
    // never exposes the a1/a2/a3 demo accounts in a release build.
    MockData.clearDemoData();
    AppStorage.setOrCreate(MailEvents.KEY, 0);
    AppStorage.setOrCreate('puremail_foreground_tick', 0);
    // Every new ability instance gets a distinct launch generation. The home
    // page uses it to discard any page stack restored by the UI framework.
    AppStorage.setOrCreate('puremail_launch_tick', Date.now());
    AppStorage.setOrCreate('puremail_current_folder', 'inbox');
    AppStorage.set('puremail_current_folder', 'inbox');
    SettingsStore.init(this.context).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'SettingsStore init fail: %{public}s', JSON.stringify(err));
    });
    AccountStore.init(this.context).then((): void => {
      // Real accounts are merged into the now-empty list by AccountStore.
      MockData.clearDemoData();
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'AccountStore init fail: %{public}s', JSON.stringify(err));
    });
  }

  onDestroy(): void {
    AppUpdate.foreground = false;
    this.inForeground = false;
    MailSync.stopForegroundPolling();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    const win: window.Window = windowStage.getMainWindowSync();
    win.setWindowLayoutFullScreen(true).then(() => {
      hilog.info(DOMAIN, 'testTag', 'Succeeded in setting the window layout to full-screen mode.');
      const sysArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      SafeArea.topPx = sysArea.topRect.height;
      const navArea: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const navSys: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      SafeArea.bottomPx = Math.max(navArea.bottomRect.height, navSys.bottomRect.height);
      hilog.info(DOMAIN, 'testTag', 'avoid top=%{public}d bottom=%{public}d', SafeArea.topPx, SafeArea.bottomPx);
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000'
      }).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'setSystemBar fail: %{public}s', JSON.stringify(err));
      });
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'Failed to set full-screen. Cause: %{public}s', JSON.stringify(err));
    });

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    AppUpdate.foreground = true;
    this.inForeground = true;
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    AppStorage.set('puremail_foreground_tick', Date.now());
    Promise.all([SettingsStore.init(this.context), AccountStore.init(this.context)]).then((): void => {
      MockData.clearDemoData();
      MailSync.configureBackgroundSync();
      if (this.inForeground) MailSync.startForegroundPolling();
    }).catch((error: Error): void => {
      hilog.error(DOMAIN, 'testTag', 'Foreground sync setup failed: %{public}s', error.message);
    });
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    NotificationService.captureLaunch(want);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onNewWant');
    // The ability is a singleton. Launching the desktop icon again can arrive
    // here instead of onCreate, so explicitly start a fresh home session.
    AppStorage.set('puremail_launch_tick', Date.now());
    AppStorage.set('puremail_current_folder', 'inbox');
  }

  onBackground(): void {
    AppUpdate.foreground = false;
    this.inForeground = false;
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    MailSync.stopForegroundPolling();
  }
}
