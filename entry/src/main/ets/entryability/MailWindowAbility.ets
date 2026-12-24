// PureMail · PM-HM-04 独立窗口入口。只加载 ComposeWindow / ReaderWindow，
// 不重置主页状态、不启动额外同步；草稿与阅读状态完全按窗口隔离。
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { AccountStore } from '../core/common/AccountStore';
import { SettingsStore } from '../core/common/SettingsStore';
import { MockData } from '../core/model/MailModels';
import { HarmonySettings } from '../core/common/harmony/HarmonySettings';
import { ComposeDraftStore } from '../core/common/harmony/ComposeDraftStore';
import { WindowIntent, WindowKind, WindowRegistry, WindowRequest } from '../core/common/harmony/WindowIntent';
import { WindowPresence } from '../core/common/harmony/WindowPresence';

const DOMAIN = 0x0000;
const TAG = 'PureMailWindow';

export default class MailWindowAbility extends UIAbility {
  private request: WindowRequest | null = null;
  private windowKey: string = '';
  private storage: LocalStorage = new LocalStorage();
  private windowStage: window.WindowStage | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const request: WindowRequest | null = WindowIntent.parse(want.parameters);
    if (request === null) {
      hilog.error(DOMAIN, TAG, 'Invalid MailWindowAbility request');
      this.context.terminateSelf();
      return;
    }
    this.request = request;
    this.windowKey = `window:${request.requestId}`;
    WindowRegistry.register(request);
    this.storage.setOrCreate('windowRequestId', request.requestId);
    this.storage.setOrCreate('windowKind', request.kind);
    SettingsStore.init(this.context).catch((error: Error): void => {
      hilog.info(DOMAIN, TAG, 'window settings init: %{public}s', error.message);
    });
    HarmonySettings.init(this.context).catch((): void => {});
    Promise.all([AccountStore.init(this.context), ComposeDraftStore.init(this.context)])
      .then((): void => {
        MockData.clearDemoData();
      }).catch((error: Error): void => {
        hilog.error(DOMAIN, TAG, 'window account init: %{public}s', error.message);
      });
    hilog.info(DOMAIN, TAG, 'onCreate window=%{public}s kind=%{public}s',
      request.requestId, request.kind);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    this.windowStage = windowStage;
    this.prepareWindow(windowStage);
    const page: string = this.request !== null && this.request.kind === WindowKind.Read ?
      'pages/ReaderWindow' : 'pages/ComposeWindow';
    windowStage.loadContent(page, this.storage, (err: BusinessError): void => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'load window content failed: %{public}s', JSON.stringify(err));
      }
    });
  }

  private prepareWindow(windowStage: window.WindowStage): void {
    try {
      const win: window.Window = windowStage.getMainWindowSync();
      win.setWindowLayoutFullScreen(true).catch((): void => {});
    } catch (error) {
      hilog.info(DOMAIN, TAG, 'window chrome setup failed: %{public}s', JSON.stringify(error));
    }
  }

  onForeground(): void {
    if (this.windowKey.length > 0) WindowPresence.enter(this.windowKey);
  }

  onBackground(): void {
    if (this.windowKey.length > 0) WindowPresence.leave(this.windowKey);
  }

  onDestroy(): void {
    if (this.windowKey.length > 0) WindowPresence.leave(this.windowKey);
    if (this.request !== null) WindowRegistry.remove(this.request.requestId);
    hilog.info(DOMAIN, TAG, 'onDestroy');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const request: WindowRequest | null = WindowIntent.parse(want.parameters);
    if (request === null || this.windowStage === null) return;
    // multiton normally creates a new Ability; if the framework reuses one,
    // reload with the new window-scoped storage instead of mutating old state.
    this.request = request;
    this.windowKey = `window:${request.requestId}`;
    WindowRegistry.register(request);
    const storage: LocalStorage = new LocalStorage();
    storage.setOrCreate('windowRequestId', request.requestId);
    storage.setOrCreate('windowKind', request.kind);
    this.storage = storage;
    const page: string = request.kind === WindowKind.Read ? 'pages/ReaderWindow' : 'pages/ComposeWindow';
    this.windowStage.loadContent(page, storage, (err: BusinessError): void => {
      if (err.code) hilog.error(DOMAIN, TAG, 'reload window failed: %{public}s', JSON.stringify(err));
    });
  }
}
