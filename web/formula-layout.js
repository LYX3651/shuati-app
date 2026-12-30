// Used by the offline scanner in JavaScriptCore, not by an HTML page.
// The provider may choose a layout, never supply replacement characters.
(function (root) {
  'use strict';
  var names = {
    'π':'pi', 'α':'alpha', 'β':'beta', 'γ':'gamma', 'δ':'delta', 'Δ':'Delta',
    'θ':'theta', 'λ':'lambda', 'μ':'mu', 'σ':'sigma', 'φ':'phi', 'ω':'omega',
    'Ω':'Omega', '∞':'infty', '∫':'int', '∑':'sum', '∏':'prod', '∂':'partial',
    '≤':'le', '≥':'ge', '≠':'ne', '≈':'approx', '±':'pm', '×':'times', '÷':'div',
    '→':'to', '∈':'in', '∉':'notin', '∪':'cup', '∩':'cap', '∅':'emptyset',
    '∇':'nabla', '∠':'angle', '⊥':'perp', '≡':'equiv', '∝':'propto', '·':'cdot'
  };
  var supers = '⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻', subs = '₀₁₂₃₄₅₆₇₈₉₊₋';
  function script(s, alphabet, op) {
    return op + '{' + s.split('').map(function (c) { return '0123456789+-'[alphabet.indexOf(c)]; }).join('') + '}';
  }

  function convert(raw) {
    // Leave prose, code, identifiers, measurements and ambiguous grouping alone.
    if (raw.length > 300 || !/[A-Za-z0-9α-ωΔΩ∞∂]/.test(raw)) return null;
    if (!/[\\=<>+\-*/^_×÷√∂∫∑∏∞≤≥≠≈±→∈∉∪∩∅∇∠⊥≡∝·⁰¹²³⁴-⁹₀-₉−⁄α-ωΔΩ]|(?:sin|cos|tan|ln|log|sqrt)\s*\(/.test(raw)) return null;
    if (/^(?:[+-]?\d+(?:\.\d+)?|\d{1,4}[-/]\d{1,2}[-/]\d{1,4})$/.test(raw)) return null;
    if (/__|\/\/|[<>=!]=[=]|[\\]{2}|[&$#]|\\(?:href|url|html|include|def|let|new|verb|text|style|color|rule|kern|raise|phantom|char|operatorname|begin|end|tag|require|global|gdef|renew|provide)/i.test(raw)) return null;
    var stack = [], pairs = {')':'(', ']':'[', '}':'{'};
    for (var i = 0; i < raw.length; i++) {
      var c = raw[i];
      if ('([{'.indexOf(c) >= 0) stack.push(c);
      if (pairs[c] && stack.pop() !== pairs[c]) return null;
      if (stack.length > 16) return null;
    }
    if (stack.length) return null;
    // Do not collapse two words or numbers to one token in TeX.
    if (/\d\s+\d/.test(raw)) return null;
    var bare = raw.replace(/\\[A-Za-z]+/g, '').replace(/\b(?:sqrt|sin|cos|tan|cot|sec|csc|arcsin|arccos|arctan|ln|log|lim|exp|max|min|pi)\b/g, '');
    if (/[A-Za-z]{4,}/.test(bare)) return null;
    var t = raw.replace(/\\sqrt\s*\(([^()]+)\)/g, '\\sqrt{$1}').replace(/−/g, '-').replace(/⁄/g, '/')
      .replace(/[⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻]+/g, function (v) { return script(v, supers, '^'); })
      .replace(/[₀₁₂₃₄₅₆₇₈₉₊₋]+/g, function (v) { return script(v, subs, '_'); })
      .replace(/\\[A-Za-z]+|[A-Za-z]+/g, function (w) {
        return /^(?:sin|cos|tan|cot|sec|csc|arcsin|arccos|arctan|ln|log|lim|exp|max|min|pi)$/.test(w) ? '\\' + w + ' ' : w;
      })
      .replace(/(^|[^\\A-Za-z])sqrt\s*\(([^()]+)\)/g, '$1\\sqrt{$2}')
      .replace(/√\s*\(([^()]+)\)/g, '\\sqrt{$1}')
      .replace(/√\s*(\d+(?:\.\d+)?|[A-Za-zπθ])/g, '\\sqrt{$1}')
      .replace(/[\^_]\s*\([^()]*\)/g, function (s) { return s[0] + '{' + s.slice(s.indexOf('(')) + '}'; })
      .replace(/([\^_])\s*([+-]?\d+(?:\.\d+)?|[A-Za-z])/g, '$1{$2}')
      .replace(/<=|>=|!=|->/g, function (op) { return {'<=':'≤','>=':'≥','!=':'≠','->':'→'}[op]; })
      .replace(/./g, function (ch) { return names[ch] ? '\\' + names[ch] + ' ' : ch; })
      .replace(/\*/g, '\\cdot ').trim();
    // TeX treats unescaped % as a comment, and unbound braces as invisible.
    if (/√|(^|[^\\])sqrt|(^|[^\\])%|\*\*|\\(?:over|atop|choose)\b/.test(t) || raw.indexOf('**') >= 0) return null;
    if (/√\s*[A-Za-zπθ0-9]+[²³⁴-⁹^]/.test(raw) || /[a-zA-Z]\s?\*\s?\*/.test(raw)) return null;
    if (raw.indexOf('{') >= 0 && !/[\\^_]/.test(raw)) return null;
    // Only use a vertical fraction for unambiguous whole operands. Never
    // reinterpret a/bc, a/b^2, chained divisions or an adjacent unary sign.
    var ratio = /(^|[=<>+,;-])\s*((?:\\(?:sin|cos|tan|ln|log)\s*|[A-Za-z])\([^()]+\)|[A-Za-z]\^\{[+-]?\d+\}|\d+(?:\.\d+)?|[A-Za-z]|\([^()]+\))\s*\/\s*(\d+(?:\.\d+)?|[A-Za-z]|\([^()]+\))(?=\s*(?:$|[=<>+,-]))/g;
    // A worked solution may contain several independent fractions on one line.
    var stacked = t.replace(ratio, function (_, prefix, a, b) {
      return prefix + '\\frac{' + a + '}{' + b + '}';
    });
    try {
      var config = {throwOnError:true, trust:false, maxExpand:100, maxSize:12, output:'html', strict:'error'};
      katex.renderToString(t, config);
      if (stacked !== t) katex.renderToString(stacked, config);
    } catch (_) { return null; }
    return {line:t, stack:stacked};
  }

  function scan(text) {
    var spans = [];
    if (text.length > 24000 || text.indexOf('QZMATH') >= 0 || text.indexOf('QZCODE') >= 0) return spans;
    // Protect existing typesetting, code, links, blanks and currency.
    var re = /(?:\x60\x60\x60|~~~)[\s\S]*?(?:\x60\x60\x60|~~~|$)|\x60[^\x60\n]*\x60|https?:\/\/\S+|\\begin\{[^}]+\}[\s\S]*?\\end\{[^}]+\}|\$\$[\s\S]*?\$\$|\\\[[\s\S]*?\\\]|\\\([^\n]*?\\\)|\$[^$\n]+\$|\$\d+(?:\.\d+)?|_{2,}|[ \t0-9A-Za-z\\{}()[\]^=<>~|!.,*+\/α-ωΔΩ∞∫∑∏∂≤≥≠≈±×÷→∈∉∪∩∅∇∠⊥≡∝·√−⁄⁰¹²³⁴-⁹⁺⁻₀-₉₊₋-]|_(?!_)/g;
    var rangeStart = -1, end = -1;
    function add(start, original, wrapper) {
      var raw = wrapper ? original.slice(wrapper, -wrapper).trim() : original;
      if (wrapper && !/[⁰¹²³⁴-⁹₀-₉√≤≥≠≈±×÷→∈∉∑∫∞α-ω\/]|[\^_][+-]?\d{2}|(?:sqrt|sin|cos|tan|log|ln)\(/.test(raw) && raw === original.slice(wrapper,-wrapper)) return;
      if (!raw || /[\x60$]/.test(raw)) return;
      var pair = convert(raw);
      if (!pair) return;
      var open = wrapper ? original.slice(0, wrapper) : '\\(';
      var close = wrapper ? original.slice(-wrapper) : '\\)';
      if (wrapper && pair.stack === raw && raw === original.slice(wrapper, -wrapper)) return;
      spans.push({start:start, raw:original, line:open + pair.line + close, stack:open + pair.stack + close});
    }
    function flush() {
      if (rangeStart < 0) return;
      var raw = text.slice(rangeStart, end).replace(/^[ \t.,]+|[ \t.,]+$/g, '');
      var pos = rangeStart + text.slice(rangeStart, end).indexOf(raw);
      if (text[pos-1] !== '$' && text[pos+raw.length] !== '$' && text[pos+raw.length] !== '%') add(pos, raw, 0);
      rangeStart = -1;
    }
    var m;
    while ((m = re.exec(text))) {
      var s = m[0];
      if (s.length === 1) {
        if (m.index !== end) flush();
        if (rangeStart < 0) rangeStart = m.index;
        end = re.lastIndex;
      } else {
        flush();
        if (/^\$[^$]+\$$/.test(s)) add(m.index, s, 1);
        if (/^\\\(/.test(s)) add(m.index, s, 2);
      }
    }
    flush();
    return spans;
  }
  root.formulaSpans = function (text) { return JSON.stringify(scan(text)); };
})(this);
