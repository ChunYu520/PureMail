import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

/**
 * RFC 7636 PKCE helpers.
 *
 * The verifier is 32 random bytes encoded as base64url (43 chars), and the
 * challenge is BASE64URL(SHA256(ASCII(verifier))) without padding.
 */
export class OAuthPkce {
  static randomString(byteLength: number): string {
    const random: cryptoFramework.Random = cryptoFramework.createRandom();
    const bytes: Uint8Array = random.generateRandomSync(byteLength).data;
    const base64: util.Base64Helper = new util.Base64Helper();
    return base64.encodeToStringSync(bytes, util.Type.BASIC_URL_SAFE);
  }

  static async challenge(verifier: string): Promise<string> {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
    md.updateSync({ data: encoder.encodeInto(verifier) });
    const digest: Uint8Array = md.digestSync().data;
    const base64: util.Base64Helper = new util.Base64Helper();
    return base64.encodeToStringSync(digest, util.Type.BASIC_URL_SAFE);
  }

  static decodeBase64Url(value: string): string {
    const base64: util.Base64Helper = new util.Base64Helper();
    const bytes: Uint8Array = base64.decodeSync(value, util.Type.BASIC_URL_SAFE);
    const decoder: util.TextDecoder = new util.TextDecoder('utf-8');
    return decoder.decodeToString(bytes);
  }
}
