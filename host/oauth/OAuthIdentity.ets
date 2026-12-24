import { OAuthProviderConfig, OAuthToken, OAuthUser } from './OAuthModels';
import { OAuthPkce } from './OAuthPkce';

interface IdTokenPayload {
  sub?: string;
  email?: string;
  preferred_username?: string;
  name?: string;
  upn?: string;
}
export class OAuthIdentity {
  static async fetchUserInfo(config: OAuthProviderConfig, token: OAuthToken): Promise<OAuthUser> {
    return OAuthIdentity.decodeIdToken(token.idToken);
  }
  private static firstNonEmpty(values: string[]): string {
    for (let i = 0; i < values.length; i++) {
      if (values[i].trim().length > 0) {
        return values[i].trim();
      }
    }
    return '';
  }

  static providerMessage(error: string, description: string): string {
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
      user.email = OAuthIdentity.firstNonEmpty([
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
