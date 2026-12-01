import { util } from '@kit.ArkTS';
import { MailAttachment, MailItem } from '../../model/MailModels';
import { MailClassifier } from './MailClassifier';

class HeaderMap {
  private values: Map<string, string> = new Map<string, string>();

  set(key: string, value: string): void {
    const old: string | undefined = this.values.get(key);
    this.values.set(key, old === undefined ? value : `${old}, ${value}`);
  }

  get(key: string): string {
    return this.values.get(key) ?? '';
  }
}

class BodyPart {
  headers: HeaderMap = new HeaderMap();
  body: string = '';
}

/**
 * Minimal RFC822/MIME reader for the prototype.
 *
 * It handles plain text, HTML fallback, base64/quoted-printable transfer
 * encodings, RFC 2047 encoded headers and one level of multipart. Attachments
 * are listed by filename; binary attachment download is not implemented yet.
 */
export class MimeParser {
  static parse(raw: Uint8Array, accountId: string, uid: number, flagsLine: string): MailItem {
    const text: string = new util.TextDecoder('utf-8').decodeToString(raw);
    const split: string[] = MimeParser.splitHeaderBody(text);
    const headers: HeaderMap = MimeParser.parseHeaders(split[0]);
    const body: string = split.length > 1 ? split[1] : '';

    const item: MailItem = new MailItem();
    item.id = `${accountId}:${uid}`;
    item.accountId = accountId;
    item.uid = uid;
    item.folder = 'inbox';
    item.subject = MimeParser.decodeHeader(headers.get('subject'));
    const from: string[] = MimeParser.parseAddress(MimeParser.decodeHeader(headers.get('from')));
    item.fromName = from[0];
    item.fromAddr = from[1];
    item.toAddr = MimeParser.decodeHeader(headers.get('to'));
    const dateText: string = headers.get('date');
    const epoch: number = dateText.length > 0 ? Date.parse(dateText) : Date.now();
    item.dateEpoch = Number.isFinite(epoch) ? epoch : Date.now();
    item.dateText = MimeParser.formatDate(item.dateEpoch);
    item.isRead = flagsLine.indexOf('\\Seen') >= 0;
    item.isStarred = flagsLine.indexOf('\\Flagged') >= 0;

    const contentType: string = headers.get('content-type');
    const extracted: string = MimeParser.extractText(contentType, headers, body);
    item.body = extracted.trim();
    item.bodyHtml = MimeParser.extractHtml(contentType, headers, body);
    item.category = MailClassifier.category(item);
    item.preview = MimeParser.previewOf(item.body);

    const attachments: MailAttachment[] = MimeParser.extractAttachments(contentType, body);
    item.attachments = attachments;
    item.hasAttachment = attachments.length > 0;
    return item;
  }

  private static splitHeaderBody(text: string): string[] {
    let index: number = text.indexOf('\r\n\r\n');
    if (index >= 0) {
      return [text.substring(0, index), text.substring(index + 4)];
    }
    index = text.indexOf('\n\n');
    if (index >= 0) {
      return [text.substring(0, index), text.substring(index + 2)];
    }
    return [text];
  }

  private static parseHeaders(headerText: string): HeaderMap {
    const headers: HeaderMap = new HeaderMap();
    const rawLines: string[] = headerText.split(/\r?\n/);
    const unfolded: string[] = [];
    for (let i = 0; i < rawLines.length; i++) {
      const line: string = rawLines[i];
      if ((line.startsWith(' ') || line.startsWith('\t')) && unfolded.length > 0) {
        unfolded[unfolded.length - 1] += ` ${line.trim()}`;
      } else if (line.length > 0) {
        unfolded.push(line);
      }
    }
    for (let i = 0; i < unfolded.length; i++) {
      const colon: number = unfolded[i].indexOf(':');
      if (colon > 0) {
        headers.set(unfolded[i].substring(0, colon).trim().toLowerCase(),
          unfolded[i].substring(colon + 1).trim());
      }
    }
    return headers;
  }

  private static extractText(contentType: string, headers: HeaderMap, body: string): string {
    const type: string = contentType.toLowerCase();
    if (type.indexOf('multipart/') >= 0) {
      const boundary: string = MimeParser.boundaryOf(contentType);
      if (boundary.length === 0) {
        return '';
      }
      const parts: string[] = body.split(`--${boundary}`);
      let htmlFallback: string = '';
      for (let i = 0; i < parts.length; i++) {
        let partText: string = parts[i];
        if (partText.startsWith('--')) {
          continue;
        }
        partText = partText.replace(/^\r?\n/, '');
        const part: BodyPart = MimeParser.parsePart(partText);
        const partType: string = part.headers.get('content-type').toLowerCase();
        if (partType.indexOf('text/plain') >= 0) {
          const plain: string = MimeParser.decodePart(part.headers, part.body);
          if (plain.trim().length > 0) {
            return plain;
          }
        }
        if (partType.indexOf('text/html') >= 0) {
          htmlFallback = MimeParser.decodePart(part.headers, part.body);
        }
      }
      return MimeParser.stripHtml(htmlFallback);
    }
    if (type.indexOf('text/html') >= 0) {
      return MimeParser.stripHtml(MimeParser.decodePart(headers, body));
    }
    return MimeParser.decodePart(headers, body);
  }

  private static extractHtml(contentType: string, headers: HeaderMap, body: string): string {
    const type: string = contentType.toLowerCase();
    if (type.indexOf('multipart/') >= 0) {
      const boundary: string = MimeParser.boundaryOf(contentType);
      if (boundary.length === 0) return '';
      const parts: string[] = body.split(`--${boundary}`);
      let html: string = '';
      for (let i = 0; i < parts.length; i++) {
        let partText: string = parts[i];
        if (partText.startsWith('--')) continue;
        partText = partText.replace(/^\r?\n/, '');
        const part: BodyPart = MimeParser.parsePart(partText);
        if (part.headers.get('content-type').toLowerCase().indexOf('text/html') >= 0) {
          html = MimeParser.decodePart(part.headers, part.body);
        }
      }
      return html;
    }
    if (type.indexOf('text/html') >= 0) {
      return MimeParser.decodePart(headers, body);
    }
    return '';
  }

  private static extractAttachments(contentType: string, body: string): MailAttachment[] {
    const result: MailAttachment[] = [];
    if (contentType.toLowerCase().indexOf('multipart/') < 0) {
      return result;
    }
    const boundary: string = MimeParser.boundaryOf(contentType);
    if (boundary.length === 0) {
      return result;
    }
    const parts: string[] = body.split(`--${boundary}`);
    for (let i = 0; i < parts.length; i++) {
      let partText: string = parts[i].replace(/^\r?\n/, '');
      if (partText.startsWith('--')) {
        continue;
      }
      const part: BodyPart = MimeParser.parsePart(partText);
      const disposition: string = part.headers.get('content-disposition');
      const partType: string = part.headers.get('content-type');
      const filenameMatch: string[] | null =
        (/filename\*?=(?:UTF-8''|")?([^";]+)/i.exec(disposition + '; ' + partType)) as string[] | null;
      if (disposition.toLowerCase().indexOf('attachment') >= 0 ||
        (filenameMatch !== null && filenameMatch[1].length > 0)) {
        let name: string = filenameMatch !== null ? filenameMatch[1] : '附件';
        name = name.replace(/^"|"$/g, '').trim();
        result.push(MailAttachment.of(name, ''));
      }
    }
    return result;
  }

  private static parsePart(partText: string): BodyPart {
    const split: string[] = MimeParser.splitHeaderBody(partText);
    const part: BodyPart = new BodyPart();
    part.headers = MimeParser.parseHeaders(split[0]);
    part.body = split.length > 1 ? split[1] : '';
    return part;
  }

  private static decodePart(headers: HeaderMap, body: string): string {
    const encoding: string = headers.get('content-transfer-encoding').toLowerCase();
    const contentType: string = headers.get('content-type');
    const charset: string = MimeParser.charsetOf(contentType);
    if (encoding.indexOf('base64') >= 0) {
      try {
        const clean: string = body.replace(/\s+/g, '');
        const b64: util.Base64Helper = new util.Base64Helper();
        const bytes: Uint8Array = b64.decodeSync(clean);
        return MimeParser.decodeBytes(bytes, charset);
      } catch (error) {
        return body;
      }
    }
    if (encoding.indexOf('quoted-printable') >= 0) {
      const decoded: string = MimeParser.decodeQuotedPrintable(body);
      return MimeParser.decodeBytes(new util.TextEncoder().encodeInto(decoded), charset);
    }
    return MimeParser.decodeBytes(new util.TextEncoder().encodeInto(body), charset);
  }

  private static decodeBytes(bytes: Uint8Array, charset: string): string {
    try {
      return new util.TextDecoder(charset.length > 0 ? charset : 'utf-8').decodeToString(bytes);
    } catch (error) {
      return new util.TextDecoder('utf-8').decodeToString(bytes);
    }
  }

  private static decodeQuotedPrintable(value: string): string {
    const softCleaned: string = value.replace(/=\r?\n/g, '');
    const bytes: number[] = [];
    for (let i = 0; i < softCleaned.length; i++) {
      if (softCleaned[i] === '=' && i + 2 < softCleaned.length) {
        const hex: string = softCleaned.substring(i + 1, i + 3);
        if (/^[0-9A-Fa-f]{2}$/.test(hex)) {
          bytes.push(parseInt(hex, 16));
          i += 2;
          continue;
        }
      }
      const code: number = softCleaned.charCodeAt(i);
      bytes.push(code <= 255 ? code : 63);
    }
    return new util.TextDecoder('utf-8').decodeToString(new Uint8Array(bytes));
  }

  private static decodeHeader(value: string): string {
    if (value.length === 0) {
      return '';
    }
    const pattern: RegExp = /=\?([^?]+)\?([bBqQ])\?([^?]*)\?=/g;
    let result: string = value;
    let match: string[] | null = pattern.exec(value) as string[] | null;
    while (match !== null) {
      let decoded: string = '';
      try {
        const charset: string = match[1];
        const encoding: string = match[2].toLowerCase();
        const payload: string = match[3];
        if (encoding === 'b') {
          const b64: util.Base64Helper = new util.Base64Helper();
          decoded = MimeParser.decodeBytes(b64.decodeSync(payload), charset);
        } else {
          decoded = MimeParser.decodeBytes(
            new util.TextEncoder().encodeInto(MimeParser.decodeQuotedPrintable(
              payload.replace(/_/g, ' '))), charset);
        }
      } catch (error) {
        decoded = match[0];
      }
      result = result.replace(match[0], decoded);
      match = pattern.exec(value) as string[] | null;
    }
    return result;
  }

  private static parseAddress(value: string): string[] {
    const clean: string = value.trim();
    const angle: string[] | null = (/^(.*)<([^>]+)>/.exec(clean)) as string[] | null;
    if (angle !== null) {
      const name: string = angle[1].trim().replace(/^"|"$/g, '');
      const email: string = angle[2].trim();
      return [name.length > 0 ? name : email, email];
    }
    if (clean.indexOf('@') > 0) {
      const at: number = clean.indexOf('@');
      return [clean.substring(0, at), clean];
    }
    return [clean, clean];
  }

  private static boundaryOf(contentType: string): string {
    const match: string[] | null = (/boundary="?([^";]+)"?/i.exec(contentType)) as string[] | null;
    return match !== null ? match[1] : '';
  }

  private static charsetOf(contentType: string): string {
    const match: string[] | null = (/charset="?([^";]+)"?/i.exec(contentType)) as string[] | null;
    return match !== null ? match[1].trim() : 'utf-8';
  }

  private static stripHtml(value: string): string {
    let text: string = value
      .replace(/<style[\s\S]*?<\/style>/gi, ' ')
      .replace(/<script[\s\S]*?<\/script>/gi, ' ')
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/p>/gi, '\n')
      .replace(/<[^>]+>/g, ' ')
      .replace(/&nbsp;/gi, ' ')
      .replace(/&amp;/gi, '&')
      .replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>')
      .replace(/&quot;/gi, '"')
      .replace(/&#39;/gi, '\'');
    text = text.replace(/[ \t]+/g, ' ').replace(/\n\s*\n+/g, '\n\n');
    return text.trim();
  }

  private static previewOf(body: string): string {
    const flat: string = body.replace(/\s+/g, ' ').trim();
    return flat.length > 48 ? `${flat.substring(0, 48)}...` : flat;
  }

  private static formatDate(epoch: number): string {
    const date: Date = new Date(epoch);
    const now: Date = new Date();
    const sameDay: boolean = date.getFullYear() === now.getFullYear() &&
      date.getMonth() === now.getMonth() && date.getDate() === now.getDate();
    if (sameDay) {
      return `${MimeParser.pad(date.getHours())}:${MimeParser.pad(date.getMinutes())}`;
    }
    const yesterday: Date = new Date(now.getTime() - 86400000);
    if (date.getFullYear() === yesterday.getFullYear() &&
      date.getMonth() === yesterday.getMonth() && date.getDate() === yesterday.getDate()) {
      return '昨天';
    }
    return `${date.getMonth() + 1}月${date.getDate()}日`;
  }

  private static pad(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }
}
