/**
 * OAuth 2.0 domain models shared by the login flow.
 *
 * Only public-client data lives here. Access and refresh tokens must never be
 * logged or written to Preferences in plain text.
 */

export enum OAuthErrorKind {
  Unknown = 0,
  NotConfigured = 1,
  Browser = 2,
  Timeout = 3,
  StateMismatch = 4,
  Provider = 5,
  Network = 6,
  TokenExchange = 7,
  UserInfo = 8,
  Imap = 9,
  Cancelled = 10
}

export class OAuthException extends Error {
  kind: OAuthErrorKind = OAuthErrorKind.Unknown;
  detail: string = '';

  constructor(kind: OAuthErrorKind, message: string, detail: string = '') {
    super(message);
    this.name = 'OAuthException';
    this.kind = kind;
    this.detail = detail;
  }
}

export class OAuthParam {
  key: string = '';
  value: string = '';

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

export class OAuthProviderConfig {
  key: string = '';
  label: string = '';
  clientId: string = '';
  authEndpoint: string = '';
  tokenEndpoint: string = '';
  userInfoEndpoint: string = '';
  scopes: string[] = [];
  imapHost: string = '';
  imapPort: number = 993;
  smtpHost: string = '';
  smtpPort: number = 587;
  extraAuthParams: OAuthParam[] = [];
}

export class OAuthToken {
  accessToken: string = '';
  refreshToken: string = '';
  expiresAt: number = 0;
  scope: string = '';
  tokenType: string = 'Bearer';
  provider: string = '';
  idToken: string = '';

  isValid(): boolean {
    return this.accessToken.length > 0 && this.expiresAt > Date.now() + 60000;
  }

  static copy(source: OAuthToken): OAuthToken {
    const token = new OAuthToken();
    token.accessToken = source.accessToken;
    token.refreshToken = source.refreshToken;
    token.expiresAt = source.expiresAt;
    token.scope = source.scope;
    token.tokenType = source.tokenType;
    token.provider = source.provider;
    token.idToken = source.idToken;
    return token;
  }
}

export class OAuthUser {
  email: string = '';
  displayName: string = '';
  subject: string = '';
}

export class OAuthCallback {
  code: string = '';
  state: string = '';
  error: string = '';
  errorDescription: string = '';
}

/**
 * A prepared authorization request. The embedded WebView loads authUrl and
 * intercepts the redirect; complete() then exchanges the code for tokens.
 */
export class OAuthFlow {
  config: OAuthProviderConfig = new OAuthProviderConfig();
  authUrl: string = '';
  redirectUri: string = '';
  state: string = '';
  verifier: string = '';
  provider: string = '';
}

export class OAuthLoginResult {
  token: OAuthToken = new OAuthToken();
  user: OAuthUser = new OAuthUser();
  config: OAuthProviderConfig = new OAuthProviderConfig();
  email: string = '';
  displayName: string = '';
  provider: string = '';
}
