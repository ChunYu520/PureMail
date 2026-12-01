import { AccountStore } from '../AccountStore';
import { AuthType, MailAccount } from '../../model/MailModels';
import {
  OAuthCallback,
  OAuthErrorKind,
  OAuthException,
  OAuthFlow,
  OAuthLoginResult,
  OAuthProviderConfig,
  OAuthToken,
  OAuthUser
} from './OAuthModels';
import { OAuthClient } from './OAuthClient';
import { OAuthPkce } from './OAuthPkce';
import { OAuthProviders } from './OAuthProviders';
import { OAuthUrl } from './OAuthUrl';

/**
 * Builds and completes an in-app OAuth 2.0 authorization-code + PKCE flow.
 *
 * Unlike the desktop-style loopback flow, the authorization page is loaded in
 * an ArkUI Web component. The WebView intercepts the loopback redirect URL
 * before it navigates, so no local HTTP server or external browser is needed.
 */
export class OAuthManager {
  /** Microsoft Entra uses the registered localhost loopback URI. */
  private static readonly REDIRECT_PORT: number = 53682;

  static async prepare(providerKey: string, loginHint: string, freshSignIn: boolean = false): Promise<OAuthFlow> {
    const config: OAuthProviderConfig | null = OAuthProviders.byKey(providerKey);
    if (config === null) {
      throw new OAuthException(OAuthErrorKind.NotConfigured,
        '该邮箱服务商未配置 OAuth 2.0。', providerKey);
    }
    if (!OAuthProviders.isConfigured(config)) {
      throw new OAuthException(OAuthErrorKind.NotConfigured,
        `尚未配置 ${config.label} 的 OAuth 客户端 ID。请先完成应用注册并填写 OAuthSecrets.ets。`,
        'docs/OAUTH_SETUP.md');
    }

    const verifier: string = OAuthPkce.randomString(32);
    const challenge: string = await OAuthPkce.challenge(verifier);
    const state: string = OAuthPkce.randomString(24);
    const redirectUri: string = OAuthProviders.redirectUri(config.key, OAuthManager.REDIRECT_PORT);

    const flow: OAuthFlow = new OAuthFlow();
    flow.config = config;
    flow.redirectUri = redirectUri;
    flow.state = state;
    flow.verifier = verifier;
    flow.provider = config.key;
    flow.authUrl = OAuthClient.buildAuthUrl(config, redirectUri, state, challenge, loginHint, freshSignIn);
    return flow;
  }

  static async complete(flow: OAuthFlow, callbackUrl: string): Promise<OAuthLoginResult> {
    const callback: OAuthCallback = OAuthUrl.parse(callbackUrl);
    if (callback.error.length > 0) {
      throw new OAuthException(OAuthErrorKind.Provider,
        callback.errorDescription.length > 0 ? callback.errorDescription : '授权被拒绝或已取消。',
        callback.error);
    }
    if (callback.state !== flow.state) {
      throw new OAuthException(OAuthErrorKind.StateMismatch,
        '授权校验失败（state 不匹配），请重新登录。');
    }
    if (callback.code.length === 0) {
      throw new OAuthException(OAuthErrorKind.Provider,
        '授权回调缺少 code，请重新登录。');
    }

    const token: OAuthToken = await OAuthClient.exchangeCode(flow.config, callback.code,
      flow.verifier, flow.redirectUri);
    const user: OAuthUser = await OAuthClient.fetchUserInfo(flow.config, token);
    if (user.email.trim().length === 0) {
      throw new OAuthException(OAuthErrorKind.UserInfo,
        '登录成功，但无法读取邮箱地址，请重试。');
    }

    const result: OAuthLoginResult = new OAuthLoginResult();
    result.token = token;
    result.user = user;
    result.config = flow.config;
    result.email = user.email.trim();
    result.displayName = user.displayName.trim().length > 0 ? user.displayName.trim() :
      OAuthManager.localPart(result.email);
    result.provider = flow.config.key;
    return result;
  }

  /**
   * Returns a usable access token for an OAuth account, refreshing it when it
   * is within one minute of expiry. Used by Microsoft Graph mail operations.
   */
  static async getAccessToken(account: MailAccount): Promise<string> {
    if (account.authType !== AuthType.OAuth2) {
      throw new OAuthException(OAuthErrorKind.NotConfigured, '该账户不是 OAuth 2.0 账户。');
    }
    const stored: OAuthToken | null = await AccountStore.getOAuthToken(account.id);
    if (stored === null) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        '登录凭证不存在，请重新授权。');
    }
    if (stored.isValid()) {
      return stored.accessToken;
    }
    const providerKey: string = account.oauthProvider.length > 0 ?
      account.oauthProvider : account.providerKey;
    const config: OAuthProviderConfig | null = OAuthProviders.byKey(providerKey);
    if (config === null || stored.refreshToken.length === 0) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        '登录已过期，请重新授权。');
    }
    try {
      const refreshed: OAuthToken = await OAuthClient.refresh(config, stored.refreshToken);
      refreshed.provider = providerKey;
      await AccountStore.saveOAuthToken(account.id, refreshed);
      return refreshed.accessToken;
    } catch (error) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        '登录已过期，请重新授权。', `${error}`);
    }
  }

  private static localPart(email: string): string {
    const at: number = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }
}
