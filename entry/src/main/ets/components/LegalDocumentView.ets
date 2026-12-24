import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { SettingsStore, THEME_DARK, THEME_LIGHT } from '../core/common/SettingsStore';

@Component
export struct LegalDocumentView {
  @Prop isPrivacy: boolean = true;
  @Prop readerHeight: number | string = '100%';
  @StorageProp('puremail_theme_mode') themeMode: number = SettingsStore.themeMode;
  private controller: webview.WebviewController = new webview.WebviewController();

  build() {
    Web({
      src: this.isPrivacy ? $rawfile('privacy-policy.html') : $rawfile('terms-of-use.html'),
      controller: this.controller
    })
      .width('100%')
      .height(this.readerHeight)
      .backgroundColor($r('app.color.card_bg'))
      .javaScriptAccess(false)
      .fileAccess(false)
      .domStorageAccess(false)
      .blockNetwork(true)
      .darkMode(this.themeMode === THEME_DARK ? WebDarkMode.On :
        this.themeMode === THEME_LIGHT ? WebDarkMode.Off : WebDarkMode.Auto)
      .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
        const url = event.data.getRequestUrl();
        if (url !== 'https://www.microsoft.com/zh-CN/privacy/privacystatement') return false;
        const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
        context.startAbility({ action: 'ohos.want.action.viewData', uri: url }).catch((): void => {
          this.getUIContext().getPromptAction().showToast({ message: '无法打开 Microsoft 隐私声明' });
        });
        return true;
      })
  }
}
