/* 刷题 App：AI 回复富文本渲染（Markdown + 表格 + 代码 + KaTeX 公式）
 * iOS (WKWebView) 与 Android (WebView) 共用。为兼容 iOS 14 / Android 7，只使用 ES5 语法。 */
(function () {
  'use strict';

  var root = document.getElementById('root');
  var lastHeight = -1;
  var lastText = null, lastLiteral = false;
  var codeStore = [];

  // ---------- 与原生通信 ----------
  function send(msg) {
    try {
      if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.native) {
        window.webkit.messageHandlers.native.postMessage(msg);
      } else if (window.NativeBridge) {
        window.NativeBridge.post(JSON.stringify(msg));
      }
    } catch (e) { /* ignore */ }
  }

  function reportHeight() {
    var h = Math.ceil(root.getBoundingClientRect().height);
    if (h !== lastHeight) {
      lastHeight = h;
      send({ type: 'height', value: h });
    }
  }

  if (window.ResizeObserver) {
    new ResizeObserver(reportHeight).observe(root);
  }
  window.addEventListener('load', reportHeight);
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(reportHeight);
  }

  // ---------- 工具 ----------
  function escapeHtml(s) {
    return String(s)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function renderMath(tex, display) {
    try {
      return katex.renderToString(tex, {
        displayMode: display,
        throwOnError: false,
        strict: 'ignore',
        output: 'html',
        trust: false
      });
    } catch (e) {
      return '<code>' + escapeHtml(tex) + '</code>';
    }
  }

  // ---------- 公式提取（先保护代码，避免把代码里的 $ 当成公式）----------
  function extract(text) {
    var codes = [];
    var maths = [];

    // 1. 代码块（含流式输出中尚未闭合的代码块）与行内代码
    text = text.replace(/(^|\n)([ \t]*)(```|~~~)[^\n]*\n[\s\S]*?(?:\n[ \t]*\3[ \t]*(?=\n|$)|$)/g, function (m) {
      codes.push(m);
      return 'QZCODE' + (codes.length - 1) + 'QZ';
    });
    text = text.replace(/`[^`\n]+`/g, function (m) {
      codes.push(m);
      return 'QZCODE' + (codes.length - 1) + 'QZ';
    });

    function mathToken(tex, display) {
      maths.push({ tex: tex, display: display });
      return (display ? 'QZMATHD' : 'QZMATHI') + (maths.length - 1) + 'QZ';
    }

    // 2. 独立公式：$$...$$、\[...\]、\begin{env}...\end{env}
    text = text.replace(/\$\$([\s\S]+?)\$\$/g, function (m, tex) { return mathToken(tex.trim(), true); });
    text = text.replace(/\\\[([\s\S]+?)\\\]/g, function (m, tex) { return mathToken(tex.trim(), true); });
    text = text.replace(/\\begin\{([a-zA-Z]+\*?)\}[\s\S]*?\\end\{\1\}/g, function (m) { return mathToken(m, true); });

    // 3. 行内公式：\(...\)、$...$
    text = text.replace(/\\\(([\s\S]+?)\\\)/g, function (m, tex) { return mathToken(tex.trim(), false); });
    text = text.replace(/\$([^\$\n]+?)\$/g, function (m, tex, offset, all) {
      // 排除 "$5 和 $6" 这类金额：开头/结尾不能是空白，结尾后不能紧跟数字
      if (/^\s/.test(tex) || /\s$/.test(tex)) return m;
      var next = all.charAt(offset + m.length);
      if (/[0-9]/.test(next)) return m;
      return mathToken(tex, false);
    });

    // 4. 还原代码
    text = text.replace(/QZCODE(\d+)QZ/g, function (m, i) { return codes[+i]; });
    return { text: text, maths: maths };
  }

  // ---------- Markdown ----------
  var renderer = new marked.Renderer();
  // 不渲染原始 HTML，防止注入
  renderer.html = function (html) { return escapeHtml(html); };
  renderer.code = function (code, lang) {
    var i = codeStore.length;
    codeStore.push(code);
    var label = lang ? '<span class="lang">' + escapeHtml(lang) + '</span>' : '<span class="lang">代码</span>';
    return '<div class="code"><div class="code-head">' + label +
      '<button class="copy" data-i="' + i + '">复制</button></div><pre><code>' +
      escapeHtml(code) + '</code></pre></div>';
  };
  renderer.table = function (header, body) {
    return '<div class="tw"><table><thead>' + header + '</thead><tbody>' + body + '</tbody></table></div>';
  };
  renderer.link = function (href, title, text) {
    var safe = /^(https?:|mailto:)/i.test(href || '') ? href : '#';
    return '<a href="' + escapeHtml(safe) + '"' + (title ? ' title="' + escapeHtml(title) + '"' : '') + '>' + text + '</a>';
  };
  renderer.image = function (href, title, text) {
    return text ? escapeHtml(text) : '';
  };

  marked.setOptions({
    renderer: renderer,
    gfm: true,
    breaks: true,
    headerIds: false,
    mangle: false
  });

  function render(text, literal) {
    codeStore = [];
    var ex = extract(text || '');
    // For typeset bank fields, preserve prose, line breaks and fill-in blanks
    // verbatim. Never interpret the original text as Markdown or HTML.
    var html = literal ? '<span style="white-space: pre-wrap">' + escapeHtml(ex.text) + '</span>' : marked.parse(ex.text);
    html = html.replace(/QZMATH([DI])(\d+)QZ/g, function (m, kind, i) {
      var x = ex.maths[+i];
      if (!x) return m;
      return kind === 'D' ? '<span class="math-block">' + renderMath(x.tex, true) + '</span>' : renderMath(x.tex, false);
    });
    return html;
  }

  // ---------- 对外接口 ----------
  window.setContent = function (text, opts) {
    opts = opts || {};
    var cls = document.documentElement.classList;
    if (opts.dark) cls.add('dark'); else cls.remove('dark');
    if (opts.fontSize) document.documentElement.style.fontSize = opts.fontSize + 'px';
    if (opts.compact) cls.add('compact'); else cls.remove('compact');
    if (text !== lastText || lastLiteral !== !!opts.literal) {
      lastLiteral = !!opts.literal;
      lastText = text;
      root.innerHTML = render(text, lastLiteral);
    }
    if (opts.streaming) root.classList.add('streaming'); else root.classList.remove('streaming');
    reportHeight();
    setTimeout(reportHeight, 60);
  };

  document.addEventListener('click', function (e) {
    var t = e.target;
    while (t && t !== document.body) {
      if (t.tagName === 'BUTTON' && t.className === 'copy') {
        var code = codeStore[+t.getAttribute('data-i')] || '';
        send({ type: 'copy', text: code });
        t.textContent = '已复制';
        (function (b) { setTimeout(function () { b.textContent = '复制'; }, 1500); })(t);
        e.preventDefault();
        return;
      }
      if (t.tagName === 'A') {
        var href = t.getAttribute('href');
        e.preventDefault();
        if (href && href !== '#') send({ type: 'link', url: href });
        return;
      }
      t = t.parentNode;
    }
  }, true);

  send({ type: 'ready' });
})();
