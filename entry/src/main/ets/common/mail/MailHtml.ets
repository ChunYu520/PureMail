export class MailHtml {
  static document(source: string): string {
    let body: string = source
      .replace(/<script\b[^>]*>[\s\S]*?<\/script\s*>/gi, '')
      .replace(/<(iframe|object|embed|applet)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, '')
      .replace(/<(iframe|object|embed|applet)\b[^>]*\/?>/gi, '')
      .replace(/<form\b[^>]*>/gi, '')
      .replace(/<\/form\s*>/gi, '')
      .replace(/<base\b[^>]*>/gi, '')
      .replace(/<meta\b[^>]*>/gi, '')
      .replace(/<link\b[^>]*>/gi, '')
      .replace(/\s+on[a-z]+\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)/gi, '')
      .replace(/\s+target\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)/gi, '')
      .replace(/\s+srcdoc\s*=\s*("[^"]*"|'[^']*'|[^\s>]+)/gi, '')
      .replace(/\s+(href|xlink:href)\s*=\s*("|')\s*(javascript|vbscript):[\s\S]*?\2/gi, '')
      .replace(/\s+(href|xlink:href)\s*=\s*javascript:[^\s>]*/gi, '')
      .replace(/<!doctype[^>]*>/gi, '')
      .replace(/<\/?html\b[^>]*>/gi, '')
      .replace(/<\/?head\b[^>]*>/gi, '')
      .replace(/<body\b[^>]*>/gi, '')
      .replace(/<\/body\s*>/gi, '');
    const policy: string = "default-src 'none'; img-src https: http: data:; style-src 'unsafe-inline'; " +
      "font-src https: data:; base-uri 'none'; form-action 'none'; connect-src 'none'; frame-src 'none'";
    const styles: string = '<style>' +
      ':root{color-scheme:light dark}' +
      'html,body{margin:0;padding:0;min-width:0;max-width:100%;background:#fff;color:#202124;' +
      'font-family:Arial,Helvetica,sans-serif;font-size:16px;line-height:1.6;' +
      '-webkit-text-size-adjust:100%;text-size-adjust:100%;overflow-wrap:anywhere;word-break:break-word}' +
      'body{padding:12px;box-sizing:border-box}' +
      'img,video,svg{max-width:100%!important;height:auto!important}' +
      'table{max-width:100%!important}td,th{overflow-wrap:anywhere;word-break:break-word}' +
      'pre{max-width:100%;white-space:pre-wrap;overflow-wrap:anywhere}' +
      'blockquote{margin-left:12px;margin-right:0}' +
      '@media(max-width:500px){body{padding:10px}table[width]{width:100%!important}' +
      'table,div,section,td,th{min-width:0!important;max-width:100%!important}' +
      'td[nowrap],th[nowrap]{white-space:normal!important}}' +
      '@media(prefers-color-scheme:dark){html,body{background:#1d2026!important;color:#e5e7eb!important}' +
      'a{color:#8ab4f8!important}blockquote{border-left-color:#555d6b!important}}' +
      '</style>';
    return '<!doctype html><html><head><meta charset="utf-8">' +
      '<meta name="viewport" content="width=device-width, initial-scale=1.0, minimum-scale=0.5, maximum-scale=5, user-scalable=yes, viewport-fit=cover">' +
      `<meta http-equiv="Content-Security-Policy" content="${policy}">` + styles +
      '</head><body>' + body + '</body></html>';
  }
}
