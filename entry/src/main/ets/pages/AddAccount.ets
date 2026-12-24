import { GlassMaterial } from '../common/GlassMaterial';
import { settingsMenu } from '../components/SettingsCard';
import { AccentColors } from '../core/common/AccentColors';
import { HdsNavDestination } from '@kit.UIDesignKit';
import { NavigationBack } from '../core/common/NavigationBack';
import { SafeArea } from '../core/common/SafeArea';
import { AuthType, MailAccount, MockData, ProviderPreset } from '../core/model/MailModels';
import { AccountStore } from '../core/common/AccountStore';
import { OAuthManager } from '../core/common/oauth/OAuthManager';
import { OAuthProviders } from '../core/common/oauth/OAuthProviders';
import { DeveloperPreference } from '../common/DeveloperPreference';
import { OAuthException, OAuthErrorKind, OAuthFlow, OAuthLoginResult } from '../core/common/oauth/OAuthModels';
import { OAuthWebLogin } from '../components/OAuthWebLogin';
import { MailSync } from '../core/common/mail/MailSync';
import { GraphMailService } from '../core/common/mail/GraphMailService';
import { MailEvents } from '../core/common/MailEvents';

const ACCENT_COLORS: string[] = ['#3478F6', '#0E9F6E', '#F08C2E', '#8A63E8', '#E85D75'];

@Builder
export function AddAccountBuilder() {
  AddAccount()
}

@Component
struct AddAccount {
  @StorageProp('puremail_accent_color') accentColor: string = '#2B5CE6';
  @Consume('pageInfos') pageInfos: NavPathStack;
  @State preset: ProviderPreset = new ProviderPreset();
  @State emailAddr: string = '';
  @State oauthBusy: boolean = false;
  @State oauthStage: string = '';
  @State oauthError: string = '';
  @State oauthWebVisible: boolean = false;
  @State oauthWebUrl: string = '';
  @State oauthRedirectUri: string = '';
  private oauthFlow: OAuthFlow | null = null;
  private loginGeneration: number = 0;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.applyProvider();
  }

  aboutToDisappear(): void {
    this.loginGeneration++;
    this.oauthWebVisible = false;
    this.oauthFlow = null;
  }

  private applyProvider(): void {
    this.preset = MockData.findProvider('outlook') ?? new ProviderPreset();
    this.oauthError = '';
    this.oauthStage = '';
    this.oauthBusy = false;
    this.oauthWebVisible = false;
    this.oauthFlow = null;
  }

  private async startOAuth(freshSignIn: boolean = false): Promise<void> {
    if (this.oauthBusy) {
      return;
    }
    const loginHint: string = freshSignIn ? '' : this.emailAddr.trim();
    if (loginHint.length > 0 && !/^[^\s@]+@[^\s@]+$/.test(loginHint)) {
      this.oauthError = '请输入完整的邮箱地址';
      return;
    }
    this.oauthBusy = true;
    this.oauthError = '';
    this.oauthStage = '正在打开 Microsoft 登录…';
    const generation = ++this.loginGeneration;
    try {
      const context = this.getUIContext().getHostContext();
      if (!context) throw new Error('无法读取登录设置');
      const work = await DeveloperPreference.enterpriseLogin(context);
      if (generation !== this.loginGeneration) return;
      if (work) this.oauthStage = '正在打开 Microsoft 工作或学校账户登录…';
      const flow: OAuthFlow = await OAuthManager.prepare(work ? OAuthProviders.WORK_LOGIN : 'outlook',
        loginHint, freshSignIn);
      if (generation !== this.loginGeneration) return;
      this.oauthFlow = flow;
      this.oauthWebUrl = flow.authUrl;
      this.oauthRedirectUri = flow.redirectUri;
      this.oauthWebVisible = true;
      this.oauthBusy = true;
      this.oauthStage = '请在应用内完成登录…';
    } catch (error) {
      if (generation === this.loginGeneration) this.failOAuth(error);
    }
  }

  private async handleOAuthCallback(url: string): Promise<void> {
    const flow: OAuthFlow | null = this.oauthFlow;
    if (flow === null) {
      return;
    }
    this.oauthWebVisible = false;
    this.oauthFlow = null;
    this.oauthBusy = true;
    this.oauthStage = '正在验证授权结果…';
    try {
      const result: OAuthLoginResult = await OAuthManager.complete(flow, url);
      await this.finishOAuth(result);
    } catch (error) {
      this.failOAuth(error);
    }
  }

  private cancelOAuth(): void {
    this.oauthWebVisible = false;
    this.oauthFlow = null;
    this.oauthBusy = false;
    this.oauthStage = '';
    this.oauthError = '';
  }

  private async finishOAuth(result: OAuthLoginResult): Promise<void> {
    if (result.provider !== OAuthProviders.MICROSOFT && result.provider !== OAuthProviders.WORK_LOGIN) {
      throw new OAuthException(OAuthErrorKind.Provider, '仅支持 Microsoft 账号登录。');
    }
    this.emailAddr = result.email;
    this.oauthStage = '正在验证 Microsoft Graph…';
    await GraphMailService.test(result.token.accessToken);
    this.oauthStage = '正在保存账户…';
    const acc: MailAccount = await this.saveOAuthAccount(result);
    MailSync.configureBackgroundSync();
    acc.avatarChecked = false;
    this.oauthBusy = false;
    this.getUIContext().getPromptAction().showToast({ message: '登录成功，正在同步邮件和目录' });
    MailSync.syncAccount(acc, result.token.accessToken).catch((): void => {
      // Core publishes account-specific syncStatus through MailEvents.
    });
    NavigationBack.pop(this.pageInfos);
    MailEvents.notify();
  }

  private failOAuth(error: Object): void {
    this.oauthBusy = false;
    this.oauthWebVisible = false;
    this.oauthFlow = null;
    if (error instanceof OAuthException) {
      this.oauthError = error.message;
    } else if (error instanceof Error) {
      this.oauthError = `OAuth 登录失败：${error.message}`;
    } else {
      this.oauthError = `OAuth 登录失败：${JSON.stringify(error)}`;
    }
    console.info(`PureMail oauth login failed: ${JSON.stringify(error)}`);
  }

  private async saveOAuthAccount(result: OAuthLoginResult): Promise<MailAccount> {
    const email: string = result.email.trim();
    const at: number = email.indexOf('@');
    const provider: string = 'microsoft';
    for (let i = 0; i < MockData.accounts.length; i++) {
      const existing: MailAccount = MockData.accounts[i];
      if (existing.address.toLowerCase() !== email.toLowerCase()) {
        continue;
      }
      if (existing.authType !== AuthType.OAuth2) {
        if (existing.providerKey !== 'outlook') {
          throw new OAuthException(OAuthErrorKind.NotConfigured,
            '该邮箱已有旧账户记录，请先移除旧账户后再添加。');
        }
        existing.displayName = result.displayName.length > 0 ? result.displayName :
          (at > 0 ? email.substring(0, at) : email);
        existing.providerKey = this.preset.key;
        existing.providerLabel = this.preset.label;
        existing.isReal = true;
        existing.authType = AuthType.OAuth2;
        existing.oauthProvider = provider;
        existing.isActive = true;
        await AccountStore.upgradeAccountToOAuth(existing, result.token);
        await AccountStore.setActive(existing.id);
        MockData.setAccountActive(existing.id);
        return existing;
      }
      // Re-authorization of an expired account: keep its local id and refresh
      // the encrypted token instead of inserting a duplicate account.
      existing.displayName = result.displayName.length > 0 ? result.displayName :
        (at > 0 ? email.substring(0, at) : email);
      existing.providerKey = this.preset.key;
      existing.providerLabel = this.preset.label;
      existing.imapServer = result.config.imapHost;
      existing.imapPort = result.config.imapPort;
      existing.smtpServer = result.config.smtpHost;
      existing.smtpPort = result.config.smtpPort;
      existing.isReal = true;
      existing.authType = AuthType.OAuth2;
      existing.oauthProvider = provider;
      await AccountStore.saveOAuthToken(existing.id, result.token);
      await AccountStore.setActive(existing.id);
      MockData.setAccountActive(existing.id);
      return existing;
    }
    const acc: MailAccount = new MailAccount();
    acc.id = `r${Date.now()}`;
    acc.address = email;
    acc.displayName = result.displayName.length > 0 ? result.displayName :
      (at > 0 ? email.substring(0, at) : email);
    acc.providerKey = this.preset.key;
    acc.providerLabel = this.preset.label;
    acc.imapServer = result.config.imapHost;
    acc.imapPort = result.config.imapPort;
    acc.smtpServer = result.config.smtpHost;
    acc.smtpPort = result.config.smtpPort;
    acc.color = ACCENT_COLORS[MockData.accounts.length % ACCENT_COLORS.length];
    acc.isActive = true;
    acc.isReal = true;
    acc.notifyEnabled = true;
    acc.authType = AuthType.OAuth2;
    acc.oauthProvider = provider;
    await AccountStore.addOAuthAccount(acc, result.token);
    await AccountStore.setActive(acc.id);
    MockData.setAccountActive(acc.id);
    MockData.accounts.push(acc);
    return acc;
  }

  @Builder
  private appMark() {
    Image($r('app.media.puremail_icon'))
      .width(48)
      .height(48)
      .borderRadius(11)
      .objectFit(ImageFit.Contain)
      .accessibilityLevel('no')
  }

  @Builder
  private accountForm() {
    Column({ space: 16 }) {
      Column({ space: 17 }) {
        Row({ space: 12 }) {
          this.appMark()
          Column({ space: 3 }) {
            Text('Microsoft 邮箱')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_main'))
            Text('Outlook.com · Microsoft 365')
              .fontSize(13)
              .fontColor($r('app.color.text_sec'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')

        Divider().color($r('app.color.divider_color'))

        Column({ space: 8 }) {
          Row({ space: 6 }) {
            Text('邮箱地址')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_main'))
            Text('选填')
              .fontSize(12)
              .fontColor($r('app.color.text_sec'))
          }
          TextInput({ text: this.emailAddr, placeholder: 'name@example.com' })
            .type(InputType.Email)
            .width('100%')
            .height(48)
            .fontSize(15)
            .borderRadius(12)
            .padding({ left: 14, right: 14 })
            .backgroundColor($r('app.color.input_bg'))
            .enabled(!this.oauthBusy)
            .accessibilityText('邮箱地址，选填')
            .onChange((value: string): void => { this.emailAddr = value; })
            .onSubmit((): void => { this.startOAuth(); })

          if (this.oauthError.length > 0) {
            Text(this.oauthError)
              .fontSize(13)
              .lineHeight(19)
              .fontColor($r('app.color.danger'))
          }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        Button() {
          Row({ space: 8 }) {
            if (this.oauthBusy) {
              LoadingProgress().width(16).height(16).color(AccentColors.foreground(this.accentColor))
            }
            Text(this.oauthBusy ? this.oauthStage : '使用 Microsoft 登录')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(AccentColors.foreground(this.accentColor))
            if (!this.oauthBusy) {
              SymbolGlyph($r('sys.symbol.arrow_right'))
                .fontSize(15)
                .fontColor([AccentColors.foreground(this.accentColor)])
            }
          }
          .justifyContent(FlexAlign.Center)
        }
        .systemMaterial(GlassMaterial.button())
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .borderRadius(12)
        .backgroundColor(this.accentColor)
        .enabled(!this.oauthBusy)
        .onClick((): void => { this.startOAuth(); })

        Button('选择其他登录方式')
          .systemMaterial(GlassMaterial.button())
          .width('100%')
          .height(44)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .fontColor($r('app.color.text_main'))
          .enabled(!this.oauthBusy)
          .onClick((): void => { this.startOAuth(true); })
      }
      .width('100%')
      .padding(18)
      .borderRadius(24)
      .backgroundColor($r('app.color.card_bg'))

      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.lock_shield'))
          .fontSize(16)
          .fontColor([$r('app.color.text_sec')])
        Text('由 Microsoft 验证身份。连接后会同步邮件和子目录。')
          .fontSize(12)
          .lineHeight(18)
          .fontColor($r('app.color.text_sec'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 6, right: 6 })
    }
    .width('100%')
    .constraintSize({ maxWidth: 500 })
    .padding({ left: 18, right: 18, top: 18, bottom: SafeArea.bottomVp() + 20 })
  }

  build() {
    HdsNavDestination() {
      Stack() {
        Scroll(this.scroller) {
          Column() {
            this.accountForm()
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .align(Alignment.Top)
        .backgroundColor($r('app.color.page_bg'))
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .clip(false)

        if (this.oauthWebVisible) {
          OAuthWebLogin({
            authUrl: this.oauthWebUrl,
            redirectUri: this.oauthRedirectUri,
            providerLabel: this.oauthFlow?.provider === OAuthProviders.WORK_LOGIN ?
              'Microsoft 工作或学校账户' : this.preset.label,
            onCallback: (url: string): void => {
              this.handleOAuthCallback(url);
            },
            onCancel: (): void => {
              this.cancelOAuth();
            }
          })
        }
      }
      .width('100%')
      .height('100%')
    }
    .backgroundColor($r('app.color.page_bg'))
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: true,
      style: GlassMaterial.titleBar(),
      content: {
        menu: settingsMenu(this.pageInfos),
        backIcon: {
          icon: $r('sys.symbol.chevron_left'),
          label: '返回',
          action: (): void => { NavigationBack.pop(this.pageInfos); }
        },
        title: {
          mainTitle: '添加账户'
        }
      }
    })
    .bindToScrollable([this.scroller])
    .onBackPressed((): boolean => NavigationBack.pop(this.pageInfos))
  }
}
