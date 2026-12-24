import { OAuthParam, OAuthProviderConfig } from './OAuthModels';
import { MICROSOFT_CLIENT_ID } from './OAuthSecrets';

/**
 * OAuth provider presets.
 *
 * Microsoft uses a public-client OAuth flow with PKCE and no client secret.
 */
export class OAuthProviders {
  static readonly MICROSOFT: string = 'microsoft';
  static readonly WORK_LOGIN: string = 'microsoft-work';
  private static readonly WORK_CLIENT_ID: string = '4963b30a-3c71-419e-9111-bea180b130c5';

  static isOAuthProvider(key: string): boolean {
    return key === OAuthProviders.MICROSOFT || key === 'outlook' || key === OAuthProviders.WORK_LOGIN;
  }

  static byKey(key: string): OAuthProviderConfig | null {
    if (!OAuthProviders.isOAuthProvider(key)) return null;
    return OAuthProviders.microsoft(key === OAuthProviders.WORK_LOGIN);
  }

  static isConfigured(config: OAuthProviderConfig): boolean {
    const id: string = config.clientId.trim();
    return id.length > 0 && id.indexOf('YOUR_') < 0 && id.indexOf('PASTE_') < 0;
  }

  static readonly REDIRECT_URI: string = 'http://localhost:53682/';

  static acceptsToken(id: string, accountProvider: string, provider: string): boolean {
    return id.length > 0 && accountProvider === OAuthProviders.MICROSOFT &&
      OAuthProviders.isOAuthProvider(provider);
  }

  private static microsoft(work: boolean): OAuthProviderConfig {
    const config: OAuthProviderConfig = new OAuthProviderConfig();
    // Core persists config.key on the token and resolves it again on refresh.
    config.key = work ? OAuthProviders.WORK_LOGIN : OAuthProviders.MICROSOFT;
    config.label = work ? 'Microsoft 工作或学校账户' : 'Microsoft';
    config.clientId = work ? OAuthProviders.WORK_CLIENT_ID : MICROSOFT_CLIENT_ID.trim();
    const authority = 'https://login.microsoftonline.com/' + (work ? 'organizations' : 'common') + '/oauth2/v2.0';
    config.authEndpoint = authority + '/authorize';
    config.tokenEndpoint = authority + '/token';
    config.userInfoEndpoint = '';
    config.scopes = [
      'openid',
      'profile',
      'email',
      'offline_access',
      'https://graph.microsoft.com/User.Read',
      'https://graph.microsoft.com/Mail.ReadWrite',
      'https://graph.microsoft.com/Mail.Send'
    ];
    config.imapHost = 'outlook.office365.com';
    config.imapPort = 993;
    config.smtpHost = 'smtp.office365.com';
    config.smtpPort = 587;
    config.extraAuthParams = [new OAuthParam('prompt', 'select_account')];
    return config;
  }
}
