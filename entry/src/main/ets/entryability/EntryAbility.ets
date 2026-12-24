import { ProductLifecycle } from '../core/common/ProductLifecycle';
import { NotificationService } from '../core/common/NotificationService';
import { AppUpdate } from '../core/common/AppUpdate';
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { SafeArea } from '../core/common/SafeArea';
import { AccountStore } from '../core/common/AccountStore';
import { SettingsStore } from '../core/common/SettingsStore';
import { MockData } from '../core/model/MailModels';
import { MailEvents } from '../core/common/MailEvents';
import { MailSync } from '../core/common/mail/MailSync';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { HarmonySettings } from '../core/common/harmony/HarmonySettings';
import { WindowPresence } from '../core/common/harmony/WindowPresence';
import { FormHostPublisher } from '../core/common/harmony/FormHostPublisher';
import { ComposeWindowPreference } from '../common/ComposeWindowPreference';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private settingsReady: Promise<void> = Promise.resolve();
  private windowGeneration: number = 0;
  private inForeground: boolean = false;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    ProductLifecycle.init(this.context);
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
    this.settingsReady = Promise.all([
      SettingsStore.init(this.context).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'SettingsStore init fail: %{public}s', JSON.stringify(err));
      }),
      ComposeWindowPreference.init(this.context).catch((err: BusinessError) => {
        hilog.error(DOMAIN, 'testTag', 'ComposeWindowPreference init fail: %{public}s', JSON.stringify(err));
      })
    ]).then((): void => {});
    HarmonySettings.init(this.context).catch((error: Error): void => {
      hilog.info(DOMAIN, 'testTag', 'HarmonySettings init fail: %{public}s', error.message);
    });
    AccountStore.init(this.context).then((): void => {
      // Real accounts are merged into the now-empty list by AccountStore.
      MockData.clearDemoData();
      if (CoreFeatures.forms) FormHostPublisher.schedule(this.context);
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, 'testTag', 'AccountStore init fail: %{public}s', JSON.stringify(err));
    });
  }

  onDestroy(): void {
    AppUpdate.foreground = false;
    this.inForeground = false;
    WindowPresence.leave('main');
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

    // Apply the saved appearance before mounting the first frame. A window may
    // have been destroyed while Preferences was opening.
    const generation = ++this.windowGeneration;
    this.settingsReady.then((): void => {
      if (generation !== this.windowGeneration) return;
      windowStage.loadContent('pages/Index', (err) => {
        if (err.code) hilog.error(DOMAIN, 'testTag', 'Failed to load content: %{public}d', err.code);
      });
    });
  }

  onWindowStageDestroy(): void {
    this.windowGeneration++;
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    ProductLifecycle.resume();
    AppUpdate.foreground = true;
    this.inForeground = true;
    WindowPresence.enter('main');
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    AppStorage.set('puremail_foreground_tick', Date.now());
    Promise.all([this.settingsReady, AccountStore.init(this.context),
      HarmonySettings.init(this.context)]).then((): void => {
      MockData.clearDemoData();
      MailSync.configureBackgroundSync();
      if (CoreFeatures.forms) FormHostPublisher.schedule(this.context);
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
    ProductLifecycle.suspend();
    AppUpdate.foreground = false;
    this.inForeground = false;
    WindowPresence.leave('main');
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
    MailSync.stopForegroundPolling();
  }
}
