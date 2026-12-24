// 个人版宿主：回复/转发时生成可安全发送的原邮件富文本引用。
// 不修改 Core；引用正文在发送时直接拼入 HTML，不再经过编辑器白名单裁剪。
import { ComposeParams } from '../core/common/RouteParams';

export interface ComposeRouteParams extends ComposeParams {
  bodyHtml?: string;
}

export class MailQuoteHtml {
  static escape(text: string): string {
    return text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
  }

  static plainToHtml(text: string): string {
    const escaped: string = MailQuoteHtml.escape(text).replace(/\r\n/g, '\n').replace(/\n/g, '<br>');
    return `<div>${escaped}</div>`;
  }

  private static cleanStyle(style: string): string {
    const parts: string[] = style.split(';');
    const kept: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const part: string = parts[i];
      const split: number = part.indexOf(':');
      if (split <= 0) continue;
      const name: string = part.substring(0, split).trim().toLowerCase();
      const value: string = part.substring(split + 1).trim();
      if (!/^[a-z-]+$/.test(name)) continue;
      if (!/^[#a-zA-Z0-9(),.%\s'"+-]+$/.test(value)) continue;
      if (/\b(?:url|expression|javascript|behavior|binding|@import)\b/i.test(value)) continue;
      kept.push(`${name}:${value}`);
    }
    return kept.join(';');
  }

  private static extractAttr(attrs: string, name: string): string {
    let match: RegExpMatchArray | null = null;
    if (name === 'href') {
      match = attrs.match(/href\s*=\s*"([^"]*)"/i) ?? attrs.match(/href\s*=\s*'([^']*)'/i);
    } else if (name === 'src') {
      match = attrs.match(/src\s*=\s*"([^"]*)"/i) ?? attrs.match(/src\s*=\s*'([^']*)'/i);
    } else if (name === 'style') {
      match = attrs.match(/style\s*=\s*"([^"]*)"/i) ?? attrs.match(/style\s*=\s*'([^']*)'/i);
    } else if (name === 'alt') {
      match = attrs.match(/alt\s*=\s*"([^"]*)"/i) ?? attrs.match(/alt\s*=\s*'([^']*)'/i);
    } else if (name === 'width') {
      match = attrs.match(/width\s*=\s*"([^"]*)"/i) ?? attrs.match(/width\s*=\s*'([^']*)'/i);
    } else if (name === 'height') {
      match = attrs.match(/height\s*=\s*"([^"]*)"/i) ?? attrs.match(/height\s*=\s*'([^']*)'/i);
    } else if (name === 'class') {
      match = attrs.match(/class\s*=\s*"([^"]*)"/i) ?? attrs.match(/class\s*=\s*'([^']*)'/i);
    } else if (name === 'align') {
      match = attrs.match(/align\s*=\s*"([^"]*)"/i) ?? attrs.match(/align\s*=\s*'([^']*)'/i);
    } else if (name === 'colspan') {
      match = attrs.match(/colspan\s*=\s*"([^"]*)"/i) ?? attrs.match(/colspan\s*=\s*'([^']*)'/i);
    }
    return match !== null && match.length > 1 ? match[1] : '';
  }

  private static safeUrl(url: string, allowImageData: boolean): boolean {
    const value: string = url.trim().toLowerCase();
    if (value.startsWith('http://') || value.startsWith('https://') ||
      value.startsWith('mailto:') || value.startsWith('tel:')) return true;
    if (allowImageData && value.startsWith('data:image/')) return true;
    return false;
  }

  private static cleanTag(match: string, slash: string, tag: string, attrs: string): string {
    const lower: string = tag.toLowerCase();
    if (slash.length > 0) return `</${lower}>`;
    if (lower === 'br') return '<br>';
    if (lower === 'img') {
      const src: string = MailQuoteHtml.extractAttr(attrs, 'src');
      if (!MailQuoteHtml.safeUrl(src, true)) return '';
      const alt: string = MailQuoteHtml.escape(MailQuoteHtml.extractAttr(attrs, 'alt'));
      let out: string = `<img src="${MailQuoteHtml.escape(src)}" alt="${alt}"`;
      const style: string = MailQuoteHtml.cleanStyle(MailQuoteHtml.extractAttr(attrs, 'style'));
      if (style.length > 0) out += ` style="${style}"`;
      const width: string = MailQuoteHtml.extractAttr(attrs, 'width');
      if (/^\d{1,4}(px|%)?$/.test(width)) out += ` width="${width}"`;
      const height: string = MailQuoteHtml.extractAttr(attrs, 'height');
      if (/^\d{1,4}(px|%)?$/.test(height)) out += ` height="${height}"`;
      return out + '>';
    }
    let out: string = `<${lower}`;
    const style: string = MailQuoteHtml.cleanStyle(MailQuoteHtml.extractAttr(attrs, 'style'));
    if (style.length > 0) out += ` style="${style}"`;
    const cls: string = MailQuoteHtml.extractAttr(attrs, 'class');
    if (/^[a-zA-Z0-9_ -]+$/.test(cls)) out += ` class="${cls}"`;
    const align: string = MailQuoteHtml.extractAttr(attrs, 'align').toLowerCase();
    if (align === 'left' || align === 'center' || align === 'right') out += ` align="${align}"`;
    const colspan: string = MailQuoteHtml.extractAttr(attrs, 'colspan');
    if (/^[1-9]\d?$/.test(colspan)) out += ` colspan="${colspan}"`;
    if (lower === 'a') {
      const href: string = MailQuoteHtml.extractAttr(attrs, 'href');
      if (MailQuoteHtml.safeUrl(href, false)) {
        out += ` href="${MailQuoteHtml.escape(href)}" target="_blank" rel="noopener noreferrer"`;
      }
    }
    if (lower === 'td' || lower === 'th') {
      const width: string = MailQuoteHtml.extractAttr(attrs, 'width');
      if (/^\d{1,4}(px|%)?$/.test(width)) out += ` width="${width}"`;
    }
    return out + '>';
  }

  private static cleanStyleBlocks(html: string): string {
    return html.replace(/<style\b[^>]*>([\s\S]*?)<\/style>/gi, (match: string, css: string): string => {
      let safe: string = css.replace(/@import[^;]*;/gi, '');
      safe = safe.replace(/expression\s*\([^)]*\)/gi, '');
      safe = safe.replace(/url\s*\([^)]*\)/gi, 'none');
      safe = safe.replace(/javascript\s*:/gi, '');
      return `<style>${safe}</style>`;
    });
  }

  /** Rich HTML sanitizer for the quoted original mail (sent + previewed below the editor). */
  static sanitizeRich(source: string): string {
    let html: string = source ?? '';
    if (html.length > 400000) html = html.substring(0, 400000);
    html = html.replace(/<!--[\s\S]*?-->/g, '');
    html = html.replace(/<(script|iframe|object|embed|form|input|button|textarea|select|noscript|template|xml|svg|math)[^>]*>[\s\S]*?<\/\1>/gi, '');
    html = html.replace(/<(script|iframe|object|embed|form|input|button|textarea|select|noscript|template|xml|svg|math|meta|link|base)[^>]*\/?>/gi, '');
    html = MailQuoteHtml.cleanStyleBlocks(html);
    const bodyMatch: RegExpMatchArray | null = html.match(/<body[^>]*>([\s\S]*?)<\/body>/i);
    if (bodyMatch !== null && bodyMatch.length > 1) html = bodyMatch[1];
    html = html.replace(/<(\/?)([a-zA-Z][a-zA-Z0-9:-]*)([^>]*)>/g,
      (match: string, slash: string, tag: string, attrs: string): string =>
        MailQuoteHtml.cleanTag(match, slash, tag, attrs));
    return html.trim();
  }

  static buildQuotedHtml(mode: string, fromName: string, fromAddr: string, dateText: string,
    bodyHtml: string, bodyText: string): string {
    const header: string = mode === 'reply' ?
      `<div><br></div><div>--- 原邮件 ---</div><div>${MailQuoteHtml.escape(fromName)} 写道：</div>` :
      `<div><br></div><div>--- 转发邮件 ---</div>` +
      `<div>发件人：${MailQuoteHtml.escape(fromName)} &lt;${MailQuoteHtml.escape(fromAddr)}&gt;</div>` +
      `<div>时间：${MailQuoteHtml.escape(dateText)}</div><div><br></div>`;
    let content: string = bodyHtml.trim().length > 0 ? MailQuoteHtml.sanitizeRich(bodyHtml) :
      MailQuoteHtml.plainToHtml(bodyText);
    if (content.length === 0) content = MailQuoteHtml.plainToHtml(bodyText);
    return header + (mode === 'reply' ?
      `<blockquote style="margin:0 0 0 12px;padding-left:12px;border-left:2px solid #d0d7e2;">${content}</blockquote>` :
      content);
  }

  static isRichText(html: string): boolean {
    return /<[a-z][\s\S]*>/i.test(html);
  }

  /** Human-readable plain text fallback for the compose quote preview. */
  static plainFromHtml(html: string): string {
    let text: string = html.replace(/<(style|script|head|title)[^>]*>[\s\S]*?<\/\1>/gi, '');
    text = text.replace(/<br\s*\/?>/gi, '\n');
    text = text.replace(/<\/(p|div|tr|li|h[1-6]|blockquote)>/gi, '\n');
    text = text.replace(/<[^>]+>/g, '');
    text = text.replace(/&nbsp;/gi, ' ').replace(/&amp;/gi, '&').replace(/&lt;/gi, '<')
      .replace(/&gt;/gi, '>').replace(/&quot;/gi, '"').replace(/&#39;/gi, '\'');
    text = text.replace(/[ \t]+\n/g, '\n').replace(/\n{3,}/g, '\n\n');
    return text.trim();
  }

  static previewDocument(html: string): string {
    return '<!doctype html><html><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width, initial-scale=1">' +
      '<style>html,body{margin:0;padding:0;background:transparent;color:#1f2937;' +
      'font-family:system-ui,-apple-system,sans-serif;font-size:14px;line-height:1.55;word-break:break-word;}' +
      'img{max-width:100%;height:auto;}a{color:#2B5CE6;}table{max-width:100%;border-collapse:collapse;}' +
      'blockquote{margin:0 0 0 12px;padding-left:12px;border-left:2px solid #d0d7e2;}</style>' +
      '</head><body>' + html + '</body></html>';
  }
}
