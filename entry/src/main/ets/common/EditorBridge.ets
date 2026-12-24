// 个人版宿主：在不修改 Core 编辑器文件的前提下，运行时扩展正文编辑器，
// 使其支持插入超链接与正文内图片，并在读写 HTML 时保留 <a>/<img>。
export const EDITOR_ENHANCE_JS: string = `(function () {
  var allowed = ['P', 'DIV', 'BR', 'H1', 'H2', 'H3', 'B', 'I', 'U', 'STRONG', 'EM',
    'SPAN', 'FONT', 'UL', 'OL', 'LI', 'BLOCKQUOTE', 'A', 'IMG'];
  var styleNames = ['color', 'background-color', 'font-weight', 'font-style',
    'font-size', 'text-decoration', 'text-align', 'margin-left', 'margin-right'];
  var imgStyleNames = ['width', 'max-width', 'height', 'max-height', 'margin', 'border-radius', 'display'];
  var fontSizes = ['10px', '13px', '16px', '18px', '24px', '32px', '48px'];
  function safeValue(value) {
    return value && /^[#a-zA-Z0-9#(), .%+-]+$/.test(value) &&
      !/\\b(?:url|var|attr|inherit|initial|revert|unset)\\b/i.test(value);
  }
  function copyEnhanced(source, target) {
    for (var i = 0; i < source.childNodes.length; i++) {
      var child = source.childNodes[i];
      if (child.nodeType === Node.TEXT_NODE) {
        target.append(child.textContent);
        continue;
      }
      if (child.nodeType !== Node.ELEMENT_NODE) continue;
      var tag = child.tagName;
      if (allowed.indexOf(tag) < 0) continue;
      if (tag === 'IMG') {
        var src = child.getAttribute('src') || '';
        if (!/^(https?:|data:image\\/)/i.test(src)) continue;
        var img = document.createElement('img');
        img.setAttribute('src', src);
        img.setAttribute('alt', child.getAttribute('alt') || '');
        img.style.maxWidth = '100%';
        img.style.height = 'auto';
        for (var n = 0; n < imgStyleNames.length; n++) {
          var name = imgStyleNames[n];
          var value = child.style.getPropertyValue(name);
          if (safeValue(value)) img.style.setProperty(name, value);
        }
        target.append(img);
        continue;
      }
      var element = document.createElement(tag === 'FONT' ? 'span' : tag);
      for (var s = 0; s < styleNames.length; s++) {
        var prop = styleNames[s];
        var styleValue = child.style.getPropertyValue(prop);
        if (safeValue(styleValue)) element.style.setProperty(prop, styleValue);
      }
      if (['left', 'center', 'right'].indexOf(child.getAttribute('align')) >= 0) {
        element.style.textAlign = child.getAttribute('align');
      }
      if (tag === 'A') {
        var href = child.getAttribute('href') || '';
        if (/^(https?:|mailto:)/i.test(href)) {
          element.setAttribute('href', href);
          element.setAttribute('target', '_blank');
          element.setAttribute('rel', 'noopener noreferrer');
        }
      }
      if (tag === 'FONT') {
        var size = fontSizes[Number(child.getAttribute('size')) - 1];
        if (size) element.style.fontSize = size;
        var color = child.getAttribute('color');
        if (color && /^#[0-9a-f]{6}$/i.test(color)) element.style.color = color;
      }
      copyEnhanced(child, element);
      target.append(element);
    }
  }
  copyFormatted = copyEnhanced;
  function insertNode(node) {
    editor.focus();
    var selection = window.getSelection();
    if (selection && selection.rangeCount > 0 &&
        editor.contains(selection.getRangeAt(0).commonAncestorContainer)) {
      var range = selection.getRangeAt(0);
      range.deleteContents();
      range.insertNode(node);
      range.setStartAfter(node);
      range.collapse(true);
      selection.removeAllRanges();
      selection.addRange(range);
    } else {
      editor.append(node);
    }
  }
  window.__pmInsertLink = function (text, url) {
    var a = document.createElement('a');
    a.setAttribute('href', url);
    a.setAttribute('target', '_blank');
    a.setAttribute('rel', 'noopener noreferrer');
    a.textContent = text && text.length > 0 ? text : url;
    a.style.color = '#2B5CE6';
    a.style.textDecoration = 'underline';
    insertNode(a);
    return true;
  };
  window.__pmInsertImage = function (src, alt, width) {
    var img = document.createElement('img');
    img.setAttribute('src', src);
    img.setAttribute('alt', alt || '');
    img.style.maxWidth = '100%';
    img.style.height = 'auto';
    img.style.display = 'block';
    img.style.margin = '6px 0';
    if (width > 0) img.style.width = width + 'px';
    insertNode(img);
    return true;
  };
  return true;
})()`;

export function insertLinkScript(text: string, url: string): string {
  return `window.__pmInsertLink(${JSON.stringify(text)}, ${JSON.stringify(url)})`;
}

export function insertImageScript(src: string, alt: string, width: number): string {
  return `window.__pmInsertImage(${JSON.stringify(src)}, ${JSON.stringify(alt)}, ${width})`;
}
