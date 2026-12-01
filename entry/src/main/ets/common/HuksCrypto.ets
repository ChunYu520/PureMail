import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

const KEY_ALIAS: string = 'puremail_cred_key_v2';
const NONCE_LEN: number = 12;

function keyGenProps(): Array<huks.HuksParam> {
  return [
    { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
    { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
    {
      tag: huks.HuksTag.HUKS_TAG_PURPOSE,
      value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT |
        huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
    }
  ];
}

function cryptProps(purpose: huks.HuksKeyPurpose, nonce: Uint8Array,
  tag?: Uint8Array): Array<huks.HuksParam> {
  const props: Array<huks.HuksParam> = [
    { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
    { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: purpose },
    { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
    { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
    { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce }
  ];
  if (tag !== undefined) {
    props.push({ tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag });
  }
  return props;
}

export class HuksCrypto {
  static async ensureKey(): Promise<void> {
    const options: huks.HuksOptions = { properties: keyGenProps() };
    let exists: boolean = false;
    try {
      exists = await huks.isKeyItemExist(KEY_ALIAS, options);
    } catch (error) {
      // Some HUKS implementations throw HUKS_ERROR_NOT_EXIST instead of
      // returning false when the alias is absent.
      exists = false;
    }
    if (exists) {
      return;
    }
    try {
      await huks.generateKeyItem(KEY_ALIAS, options);
    } catch (error) {
      let created: boolean = false;
      try {
        created = await huks.isKeyItemExist(KEY_ALIAS, options);
      } catch (inner) {
        created = false;
      }
      if (!created) {
        throw new Error(`HUKS key generation failed: ${JSON.stringify(error)}`);
      }
    }
  }

  static async encrypt(plain: string): Promise<string> {
    await HuksCrypto.ensureKey();
    const enc: util.TextEncoder = new util.TextEncoder();
    const plainBytes: Uint8Array = enc.encodeInto(plain);
    const rand: cryptoFramework.Random = cryptoFramework.createRandom();
    const nonce: Uint8Array = rand.generateRandomSync(NONCE_LEN).data;
    const props: Array<huks.HuksParam> = cryptProps(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT, nonce);
    const initOptions: huks.HuksOptions = { properties: props };
    const session: huks.HuksSessionHandle = await huks.initSession(KEY_ALIAS, initOptions);
    const finishOptions: huks.HuksOptions = { properties: props, inData: plainBytes };
    const result: huks.HuksReturnResult = await huks.finishSession(session.handle, finishOptions);
    const cipher: Uint8Array | undefined = result.outData;
    if (cipher === undefined) {
      throw new Error('HUKS encrypt failed: no output');
    }
    // HUKS may return the GCM tag either in the AE_TAG property or appended
    // to outData. Store nonce + ciphertext + tag so decrypt can pass AE_TAG.
    let tag: Uint8Array | null = HuksCrypto.tagOf(result.properties);
    let cipherBody: Uint8Array = cipher;
    if (tag === null) {
      if (cipher.length <= 16) {
        throw new Error('HUKS encrypt failed: missing GCM tag');
      }
      tag = cipher.slice(cipher.length - 16);
      cipherBody = cipher.slice(0, cipher.length - 16);
    }
    const merged: Uint8Array = new Uint8Array(NONCE_LEN + cipherBody.length + tag.length);
    merged.set(nonce, 0);
    merged.set(cipherBody, NONCE_LEN);
    merged.set(tag, NONCE_LEN + cipherBody.length);
    const b64: util.Base64Helper = new util.Base64Helper();
    return b64.encodeToStringSync(merged);
  }

  static async decrypt(stored: string): Promise<string> {
    await HuksCrypto.ensureKey();
    const b64: util.Base64Helper = new util.Base64Helper();
    const merged: Uint8Array = b64.decodeSync(stored);
    if (merged.length <= NONCE_LEN + 16) {
      throw new Error('HUKS decrypt failed: invalid data');
    }
    const nonce: Uint8Array = merged.slice(0, NONCE_LEN);
    const cipher: Uint8Array = merged.slice(NONCE_LEN, merged.length - 16);
    const tag: Uint8Array = merged.slice(merged.length - 16);
    const props: Array<huks.HuksParam> =
      cryptProps(huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT, nonce, tag);
    const initOptions: huks.HuksOptions = { properties: props };
    const session: huks.HuksSessionHandle = await huks.initSession(KEY_ALIAS, initOptions);
    const finishOptions: huks.HuksOptions = { properties: props, inData: cipher };
    const result: huks.HuksReturnResult = await huks.finishSession(session.handle, finishOptions);
    const plain: Uint8Array | undefined = result.outData;
    if (plain === undefined) {
      throw new Error('HUKS decrypt failed: no output');
    }
    const dec: util.TextDecoder = new util.TextDecoder();
    return dec.decodeToString(plain);
  }

  private static tagOf(properties: Array<huks.HuksParam> | undefined): Uint8Array | null {
    if (properties === undefined) {
      return null;
    }
    for (let i = 0; i < properties.length; i++) {
      const param: huks.HuksParam = properties[i];
      if (param.tag === huks.HuksTag.HUKS_TAG_AE_TAG) {
        return param.value as Uint8Array;
      }
    }
    return null;
  }
}
