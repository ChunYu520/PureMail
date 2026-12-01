import { OAuthParam, OAuthProviderConfig } from './OAuthModels';
import { MICROSOFT_CLIENT_ID } from './OAuthSecrets';

/**
 * OAuth provider presets.
 *
 * Microsoft uses a public-client OAuth flow with PKCE and no client secret.
 */
export class OAuthProviders {
  static readonly MICROSOFT: string = 'microsoft';

  static isOAuthProvider(key: string): boolean {
    return key === OAuthProviders.MICROSOFT || key === 'outlook';
  }

  static byKey(key: string): OAuthProviderConfig | null {
    if (key === OAuthProviders.MICROSOFT || key === 'outlook') {
      return OAuthProviders.microsoft();
    }
    return null;
  }

  static isConfigured(config: OAuthProviderConfig): boolean {
    const id: string = config.clientId.trim();
    return id.length > 0 && id.indexOf('YOUR_') < 0 && id.indexOf('PASTE_') < 0;
  }

  static redirectUri(providerKey: string, port: number): string {
    // Microsoft Entra public clients use a localhost loopback redirect.
    return `http://localhost:${port}/`;
  }

  private static microsoft(): OAuthProviderConfig {
    const config: OAuthProviderConfig = new OAuthProviderConfig();
    config.key = OAuthProviders.MICROSOFT;
    config.label = 'Microsoft';
    config.clientId = MICROSOFT_CLIENT_ID.trim();
    config.authEndpoint = 'https://login.microsoftonline.com/common/oauth2/v2.0/authorize';
    config.tokenEndpoint = 'https://login.microsoftonline.com/common/oauth2/v2.0/token';
    // The Outlook IMAP/SMTP access token has an outlook.office.com audience,
    // so it cannot call Microsoft Graph. The email comes from the id_token.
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
