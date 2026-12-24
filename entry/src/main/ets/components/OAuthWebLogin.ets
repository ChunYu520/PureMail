import { GlassMaterial } from '../common/GlassMaterial';
import { webview } from '@kit.ArkWeb';
import { OAuthUrl } from '../core/common/oauth/OAuthUrl';

/**
 * In-app OAuth consent page.
 *
 * The provider's page is rendered in an ArkUI Web component. When the provider
 * redirects to the loopback URI, onLoadIntercept captures the URL before any
 * navigation happens and hands it back to the caller for the code exchange.
 */
@Component
export struct OAuthWebLogin {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Prop authUrl: string = '';
  @Prop redirectUri: string = '';
  @Prop providerLabel: string = '';
  @State progress: number = 0;
  @State failed: boolean = false;
  onCallback: (url: string) => void = (url: string): void => {};
  onCancel: () => void = (): void => {};
  private controller: webview.WebviewController = new webview.WebviewController();

  private retry(): void {
    this.failed = false;
    this.progress = 0;
    try {
      this.controller.loadUrl(this.authUrl);
    } catch (error) {
      console.info(`PureMail oauth reload failed: ${error}`);
    }
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          Circle()
            .width(36)
            .height(36)
            .fill($r('app.color.input_bg'))
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(17)
            .fontColor([$r('app.color.text_main')])
        }
        .onClick(() => {
          this.onCancel();
        })

        Column({ space: 2 }) {
          Text(`登录 ${this.providerLabel}`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_main'))
          Text('可在 Microsoft 登录选项中选择通行密钥')
            .fontSize(11)
            .fontColor($r('app.color.text_sec'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        SymbolGlyph($r('sys.symbol.lock_shield'))
          .fontSize(15)
          .fontColor([this.accentColor])
      }
      .width('100%')
      .height(58)
      .padding({ left: 16, right: 16 })

      Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(2)
        .color(this.accentColor)
        .backgroundColor($r('app.color.divider_color'))

      Stack() {
        Web({ src: this.authUrl, controller: this.controller })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            const url: string = event.data.getRequestUrl();
            if (OAuthUrl.isRedirect(url, this.redirectUri)) {
              this.onCallback(url);
              return true;
            }
            return false;
          })
          .onPageBegin((event: OnPageBeginEvent): void => {
            this.failed = false;
            if (OAuthUrl.isRedirect(event.url, this.redirectUri)) {
              this.onCallback(event.url);
            }
          })
          .onPageEnd((event: OnPageEndEvent): void => {
            this.progress = 100;
            if (OAuthUrl.isRedirect(event.url, this.redirectUri)) {
              this.onCallback(event.url);
            }
          })
          .onProgressChange((event: OnProgressChangeEvent): void => {
            this.progress = event.newProgress;
          })
          .onErrorReceive((event: OnErrorReceiveEvent): void => {
            // If the loopback redirect was not intercepted before navigation,
            // the WebView tries to load 127.0.0.1/localhost and reports a
            // network error. The failed request URL still contains the code
            // and state, so use it to finish the flow instead of showing a
            // dead "无法连接到网络" page.
            const url: string = event.request.getRequestUrl();
            if (OAuthUrl.isRedirect(url, this.redirectUri)) {
              this.onCallback(url);
              return;
            }
            if (event.request.isMainFrame()) {
              this.failed = true;
            }
          })
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .mixedMode(MixedMode.All)
          .zoomAccess(false)
          .fileAccess(false)
          .onlineImageAccess(true)
          .width('100%')
          .height('100%')

        if (this.failed) {
          Column({ space: 12 }) {
            SymbolGlyph($r('sys.symbol.exclamationmark_circle_fill'))
              .fontSize(38)
              .fontColor([$r('app.color.text_weak')])
            Text('登录页面加载失败')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_main'))
            Text('请检查网络连接后重试')
              .fontSize(12)
              .fontColor($r('app.color.text_sec'))
            Button('重新加载')
              .systemMaterial(GlassMaterial.button())
              .buttonStyle(ButtonStyleMode.NORMAL)
              .controlSize(ControlSize.NORMAL)
              .onClick(() => {
                this.retry();
              })
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .backgroundColor($r('app.color.page_bg'))
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_bg'))
  }
}
