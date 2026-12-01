import { OAuthCallback } from './OAuthModels';

/**
 * Parses the redirect URL that the embedded WebView is about to navigate to.
 * Query values are decoded once; the provider encodes them as query params.
 */
export class OAuthUrl {
  static isRedirect(url: string, redirectUri: string): boolean {
    const base: string = redirectUri.endsWith('/') ?
      redirectUri.substring(0, redirectUri.length - 1) : redirectUri;
    return url === base || url.startsWith(`${base}/`) ||
      url.startsWith(`${base}?`) || url.startsWith(`${base}#`);
  }

  static parse(url: string): OAuthCallback {
    const callback: OAuthCallback = new OAuthCallback();
    const queryIndex: number = url.indexOf('?');
    if (queryIndex < 0 || queryIndex >= url.length - 1) {
      return callback;
    }
    let query: string = url.substring(queryIndex + 1);
    const fragmentIndex: number = query.indexOf('#');
    if (fragmentIndex >= 0) {
      query = query.substring(0, fragmentIndex);
    }
    const params: Map<string, string> = new Map<string, string>();
    const pairs: string[] = query.split('&');
    for (let i = 0; i < pairs.length; i++) {
      const pair: string = pairs[i];
      if (pair.length === 0) {
        continue;
      }
      const eq: number = pair.indexOf('=');
      const key: string = eq >= 0 ? pair.substring(0, eq) : pair;
      const value: string = eq >= 0 ? pair.substring(eq + 1) : '';
      params.set(OAuthUrl.decode(key), OAuthUrl.decode(value));
    }
    callback.code = params.get('code') ?? '';
    callback.state = params.get('state') ?? '';
    callback.error = params.get('error') ?? '';
    callback.errorDescription = params.get('error_description') ?? '';
    return callback;
  }

  private static decode(value: string): string {
    try {
      return decodeURIComponent(value.replace(/\+/g, ' '));
    } catch (error) {
      return value;
    }
  }
}
