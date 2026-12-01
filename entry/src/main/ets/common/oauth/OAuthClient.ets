import { http } from '@kit.NetworkKit';
import { OAuthErrorKind, OAuthException, OAuthParam, OAuthProviderConfig, OAuthToken, OAuthUser } from './OAuthModels';
import { OAuthPkce } from './OAuthPkce';

interface TokenResponse {
  access_token?: string;
  refresh_token?: string;
  expires_in?: number;
  scope?: string;
  token_type?: string;
  id_token?: string;
  error?: string;
  error_description?: string;
}

interface UserInfoResponse {
  sub?: string;
  email?: string;
  email_verified?: boolean;
  preferred_username?: string;
  name?: string;
  upn?: string;
  mail?: string;
}

interface IdTokenPayload {
  sub?: string;
  email?: string;
  preferred_username?: string;
  name?: string;
  upn?: string;
}

interface ErrorBody {
  error?: string;
  error_description?: string;
}

/**
 * OAuth 2.0 authorization-code + PKCE client.
 *
 * Token requests use application/x-www-form-urlencoded and are sent over
 * HTTPS. No client secret is involved.
 */
export class OAuthClient {
  static buildAuthUrl(config: OAuthProviderConfig, redirectUri: string, state: string,
    challenge: string, loginHint: string, freshSignIn: boolean = false): string {
    const params: OAuthParam[] = [];
    params.push(new OAuthParam('client_id', config.clientId));
    params.push(new OAuthParam('redirect_uri', redirectUri));
    params.push(new OAuthParam('response_type', 'code'));
    params.push(new OAuthParam('response_mode', 'query'));
    params.push(new OAuthParam('scope', config.scopes.join(' ')));
    params.push(new OAuthParam('state', state));
    params.push(new OAuthParam('code_challenge', challenge));
    params.push(new OAuthParam('code_challenge_method', 'S256'));
    if (freshSignIn) {
      params.push(new OAuthParam('prompt', 'login'));
    } else if (loginHint.trim().length > 0) {
      params.push(new OAuthParam('login_hint', loginHint.trim()));
    }
    for (let i = 0; i < config.extraAuthParams.length; i++) {
      const param = config.extraAuthParams[i];
      if (!freshSignIn || param.key !== 'prompt') {
        params.push(param);
      }
    }
    return `${config.authEndpoint}?${OAuthClient.encode(params)}`;
  }

  static async exchangeCode(config: OAuthProviderConfig, code: string, verifier: string,
    redirectUri: string): Promise<OAuthToken> {
    const params: OAuthParam[] = [];
    params.push(new OAuthParam('client_id', config.clientId));
    params.push(new OAuthParam('grant_type', 'authorization_code'));
    params.push(new OAuthParam('code', code));
    params.push(new OAuthParam('redirect_uri', redirectUri));
    params.push(new OAuthParam('code_verifier', verifier));
    params.push(new OAuthParam('scope', config.scopes.join(' ')));

    const body: string = await OAuthClient.postForm(config.tokenEndpoint, OAuthClient.encode(params));
    return OAuthClient.parseToken(body, config, '');
  }

  static async refresh(config: OAuthProviderConfig, refreshToken: string): Promise<OAuthToken> {
    const params: OAuthParam[] = [];
    params.push(new OAuthParam('client_id', config.clientId));
    params.push(new OAuthParam('grant_type', 'refresh_token'));
    params.push(new OAuthParam('refresh_token', refreshToken));
    params.push(new OAuthParam('scope', config.scopes.join(' ')));

    const body: string = await OAuthClient.postForm(config.tokenEndpoint, OAuthClient.encode(params));
    const token: OAuthToken = OAuthClient.parseToken(body, config, refreshToken);
    return token;
  }

  static async fetchUserInfo(config: OAuthProviderConfig, token: OAuthToken): Promise<OAuthUser> {
    // Microsoft issues an id_token because the request asks for openid/email.
    // Reading it first also avoids calling Microsoft Graph with an Outlook
    // audience access token, which Graph would reject.
    const fromIdToken: OAuthUser = OAuthClient.decodeIdToken(token.idToken);
    if (fromIdToken.email.length > 0) {
      return fromIdToken;
    }
    if (config.userInfoEndpoint.length === 0) {
      return fromIdToken;
    }

    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(config.userInfoEndpoint, {
        method: http.RequestMethod.GET,
        header: {
          'Authorization': `Bearer ${token.accessToken}`,
          'Accept': 'application/json'
        },
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 20000,
        readTimeout: 20000,
        usingCache: false
      });
      const body: string = OAuthClient.resultText(response);
      if (response.responseCode !== 200) {
        if (fromIdToken.email.length > 0) {
          return fromIdToken;
        }
        throw new OAuthException(OAuthErrorKind.UserInfo,
          '已获取令牌，但无法读取邮箱地址，请重试。', `HTTP ${response.responseCode}: ${body}`);
      }
      const info: UserInfoResponse = JSON.parse(body) as UserInfoResponse;
      const user: OAuthUser = new OAuthUser();
      user.email = OAuthClient.firstNonEmpty([
        info.email ?? '',
        info.preferred_username ?? '',
        info.upn ?? '',
        info.mail ?? ''
      ]);
      user.displayName = info.name ?? '';
      user.subject = info.sub ?? '';
      if (user.email.length === 0) {
        if (fromIdToken.email.length > 0) {
          return fromIdToken;
        }
        throw new OAuthException(OAuthErrorKind.UserInfo,
          '登录成功，但账号未返回邮箱地址。请确认已授权 email 权限。', body);
      }
      return user;
    } catch (error) {
      if (error instanceof OAuthException) {
        throw new OAuthException(error.kind, error.message, error.detail);
      }
      if (fromIdToken.email.length > 0) {
        return fromIdToken;
      }
      throw new OAuthException(OAuthErrorKind.UserInfo,
        '无法获取邮箱地址，请检查网络后重试。', `${error}`);
    } finally {
      request.destroy();
    }
  }

  private static parseToken(body: string, config: OAuthProviderConfig, previousRefreshToken: string): OAuthToken {
    let response: TokenResponse = {};
    try {
      response = JSON.parse(body) as TokenResponse;
    } catch (error) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        '服务器返回了无法解析的令牌响应。', body.substring(0, 300));
    }

    if ((response.error ?? '').length > 0) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        OAuthClient.providerMessage(response.error ?? '', response.error_description ?? ''),
        response.error_description ?? '');
    }

    const accessToken: string = response.access_token ?? '';
    if (accessToken.length === 0) {
      throw new OAuthException(OAuthErrorKind.TokenExchange,
        '服务器未返回访问令牌，请重试。', body.substring(0, 300));
    }

    const token: OAuthToken = new OAuthToken();
    token.accessToken = accessToken;
    token.refreshToken = (response.refresh_token ?? '').length > 0 ?
      (response.refresh_token ?? '') : previousRefreshToken;
    token.expiresAt = Date.now() + ((response.expires_in ?? 3600) * 1000) - 60000;
    token.scope = response.scope ?? config.scopes.join(' ');
    token.tokenType = response.token_type ?? 'Bearer';
    token.provider = config.key;
    token.idToken = response.id_token ?? '';
    return token;
  }

  private static async postForm(url: string, form: string): Promise<string> {
    const request: http.HttpRequest = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'Accept': 'application/json'
        },
        extraData: form,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 20000,
        readTimeout: 20000,
        usingCache: false
      });
      const body: string = OAuthClient.resultText(response);
      if (response.responseCode !== 200) {
        let errorBody: ErrorBody = {};
        try {
          errorBody = JSON.parse(body) as ErrorBody;
        } catch (parseError) {
          errorBody = {};
        }
        throw new OAuthException(OAuthErrorKind.TokenExchange,
          OAuthClient.providerMessage(errorBody.error ?? '', errorBody.error_description ?? ''),
          `HTTP ${response.responseCode}: ${body.substring(0, 300)}`);
      }
      return body;
    } catch (error) {
      if (error instanceof OAuthException) {
        throw new OAuthException(error.kind, error.message, error.detail);
      }
      throw new OAuthException(OAuthErrorKind.Network,
        '无法连接授权服务器，请检查网络后重试。', `${error}`);
    } finally {
      request.destroy();
    }
  }

  private static encode(params: OAuthParam[]): string {
    const parts: string[] = [];
    for (let i = 0; i < params.length; i++) {
      const param: OAuthParam = params[i];
      parts.push(`${encodeURIComponent(param.key)}=${encodeURIComponent(param.value)}`);
    }
    return parts.join('&');
  }

  private static resultText(response: http.HttpResponse): string {
    if (typeof response.result === 'string') {
      return response.result;
    }
    return JSON.stringify(response.result);
  }

  private static firstNonEmpty(values: string[]): string {
    for (let i = 0; i < values.length; i++) {
      if (values[i].trim().length > 0) {
        return values[i].trim();
      }
    }
    return '';
  }

  private static providerMessage(error: string, description: string): string {
    if (error === 'invalid_grant') {
      return '授权已失效或已被使用，请重新登录。';
    }
    if (error === 'invalid_client') {
      return 'OAuth 客户端配置不正确，请检查 Client ID 与重定向地址。';
    }
    if (error === 'access_denied') {
      return '你取消了授权，未添加账户。';
    }
    if (error === 'invalid_scope' || error === 'consent_required') {
      return 'OAuth 权限未授予：请在 Entra 添加 Microsoft Graph 的 User.Read / Mail.ReadWrite / Mail.Send。';
    }
    if (description.trim().length > 0) {
      return `授权失败：${description}`;
    }
    if (error.trim().length > 0) {
      return `授权失败：${error}`;
    }
    return '授权失败，请稍后重试。';
  }

  /**
   * Reads the id_token payload for display/email fallback only. The token was
   * just received over TLS from the provider's token endpoint; signature
   * verification is not needed to read the email claim.
   */
  private static decodeIdToken(idToken: string): OAuthUser {
    const user: OAuthUser = new OAuthUser();
    if (idToken.length === 0) {
      return user;
    }
    const parts: string[] = idToken.split('.');
    if (parts.length < 2) {
      return user;
    }
    try {
      const payloadText: string = OAuthPkce.decodeBase64Url(parts[1]);
      const payload: IdTokenPayload = JSON.parse(payloadText) as IdTokenPayload;
      user.email = OAuthClient.firstNonEmpty([
        payload.email ?? '',
        payload.preferred_username ?? '',
        payload.upn ?? ''
      ]);
      user.displayName = payload.name ?? '';
      user.subject = payload.sub ?? '';
    } catch (error) {
      console.info(`PureMail id_token parse failed: ${error}`);
    }
    return user;
  }
}
