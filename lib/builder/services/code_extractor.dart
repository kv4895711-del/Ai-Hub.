/// Builder ke liye: AI ke jawab mein se website ka code nikalta hai.
///
/// Ye file sirf text ka kaam karti hai (koi Flutter ya package nahi chahiye).
///
/// Kya samajhta hai:
///  - ek ```html block (poora document ya chhota tukda)
///  - alag-alag blocks: index.html, style.css, script.js (sab ek HTML mein jod deta hai)
///  - jawab beech mein kat gaya ho (band na hua ```), to use theek karke deta hai
///  - fence ke bina seedha likha HTML bhi
/// Code ke bahar likha text ignore hota hai (use [CodeExtractor.explanation] se milta hai).
library;

/// [CodeExtractor.extract] ka natija.
class ExtractedCode {
  const ExtractedCode({
    required this.html,
    required this.found,
    required this.isComplete,
    this.wasRepaired = false,
  });

  /// Preview mein dikhane layak poora HTML. Code na mile to ''.
  final String html;

  /// Jawab mein code mila?
  final bool found;

  /// false = jawab abhi likha ja raha hai ya beech mein kat gaya.
  /// Likhte waqt preview tabhi badlo jab ye true ho.
  final bool isComplete;

  /// true = kata hua code band tags jodkar theek kiya gaya.
  final bool wasRepaired;

  static const ExtractedCode none = ExtractedCode(
    html: '',
    found: false,
    isComplete: true,
  );
}

enum _Kind { html, css, js, other }

class _Fence {
  const _Fence(this.ticks, this.info);
  final int ticks;
  final String info;
}

class _Block {
  const _Block({
    required this.kind,
    required this.code,
    required this.closed,
  });

  final _Kind kind;
  final String code;
  final bool closed;
}

class CodeExtractor {
  CodeExtractor._();

  static final RegExp _fenceOpenRe = RegExp(r'^\s{0,3}(`{3,})\s*([^`]*)$');
  static final RegExp _fenceCloseRe = RegExp(r'^\s{0,3}(`{3,})\s*$');
  static final RegExp _strayTicksRe = RegExp(r'^\s*`{1,2}\s*$');

  static final RegExp _fullDocRe = RegExp(
    r'<!doctype\s+html|<html[\s>]',
    caseSensitive: false,
  );
  static final RegExp _htmlEndRe = RegExp(r'</html\s*>', caseSensitive: false);
  static final RegExp _headCloseRe = RegExp(r'</head\s*>', caseSensitive: false);
  static final RegExp _bodyCloseRe = RegExp(r'</body\s*>', caseSensitive: false);
  static final RegExp _bodyOpenRe = RegExp(r'<body\b', caseSensitive: false);

  static final RegExp _linkTagRe = RegExp(r'<link\b[^>]*>', caseSensitive: false);
  static final RegExp _hrefRe = RegExp(
    r'''href\s*=\s*["']?([^"'\s>]+)''',
    caseSensitive: false,
  );
  static final RegExp _scriptSrcRe = RegExp(
    r'''<script\b[^>]*?\bsrc\s*=\s*["']?([^"'\s>]+)["']?[^>]*>\s*</script\s*>''',
    caseSensitive: false,
  );

  // ---------- Main kaam ----------

  /// AI ke poore (ya adhoore) jawab se website ka HTML nikalta hai.
  static ExtractedCode extract(String reply) {
    final text = reply.replaceAll('\r\n', '\n');
    final blocks = _parseBlocks(text);

    final htmlBlocks = <_Block>[];
    final cssParts = <String>[];
    final jsParts = <String>[];
    var allClosed = true;

    for (final b in blocks) {
      if (b.kind == _Kind.other) continue;
      if (b.code.trim().isEmpty) continue;
      if (!b.closed) allClosed = false;
      if (b.kind == _Kind.html) {
        htmlBlocks.add(b);
      } else if (b.kind == _Kind.css) {
        cssParts.add(b.code);
      } else if (b.kind == _Kind.js) {
        jsParts.add(b.code);
      }
    }

    // Sabse achha html block: poora document ho to wahi, warna sabse lamba.
    _Block? chosen;
    var chosenFull = false;
    for (final b in htmlBlocks) {
      final full = _fullDocRe.hasMatch(b.code);
      if (chosen == null ||
          (full && !chosenFull) ||
          (full == chosenFull && b.code.length >= chosen.code.length)) {
        chosen = b;
        chosenFull = full;
      }
    }

    String html;
    var cutOff = !allClosed;

    if (chosen != null) {
      html = chosenFull ? chosen.code : _wrapDocument(chosen.code);
    } else if (cssParts.isNotEmpty || jsParts.isNotEmpty) {
      html = _wrapDocument('');
    } else {
      // Fence nahi mile: shayad AI ne seedha HTML likh diya.
      final start = _fullDocRe.firstMatch(text);
      if (start == null) return ExtractedCode.none;
      final tail = text.substring(start.start);
      final ends = _htmlEndRe.allMatches(tail).toList();
      if (ends.isEmpty) {
        html = tail;
        cutOff = true;
      } else {
        html = tail.substring(0, ends.last.end);
      }
    }

    if (cssParts.isNotEmpty || jsParts.isNotEmpty) {
      html = _inlineAssets(html, cssParts.join('\n\n'), jsParts.join('\n\n'));
    }

    var repaired = false;
    if (cutOff) {
      final fixed = _repair(html);
      repaired = fixed != html;
      html = fixed;
    }

    return ExtractedCode(
      html: html,
      found: true,
      isComplete: !cutOff,
      wasRepaired: repaired,
    );
  }

  /// Jawab ka wo text jo code ke bahar hai (chat mein dikhane ke liye).
  static String explanation(String reply) {
    final text = reply.replaceAll('\r\n', '\n');
    final lines = text.split('\n');
    final out = <String>[];
    var inFence = false;
    var ticks = 0;
    var sawFence = false;

    for (final line in lines) {
      if (!inFence) {
        final open = _openFence(line);
        if (open != null) {
          inFence = true;
          sawFence = true;
          ticks = open.ticks;
          continue;
        }
        out.add(line);
      } else if (_isClosing(line, ticks)) {
        inFence = false;
      }
    }

    // Fence ke bina seedha HTML likha ho to uske pehle ka text hi lo.
    if (!sawFence) {
      final start = _fullDocRe.firstMatch(text);
      if (start != null) return text.substring(0, start.start).trim();
    }

    return out.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  // ---------- Blocks padhna ----------

  static _Fence? _openFence(String line) {
    final m = _fenceOpenRe.firstMatch(line);
    if (m == null) return null;
    return _Fence(m.group(1)!.length, (m.group(2) ?? '').trim());
  }

  static bool _isClosing(String line, int ticks) {
    final m = _fenceCloseRe.firstMatch(line);
    return m != null && m.group(1)!.length >= ticks;
  }

  static List<_Block> _parseBlocks(String text) {
    final lines = text.split('\n');
    final blocks = <_Block>[];
    var i = 0;

    while (i < lines.length) {
      final open = _openFence(lines[i]);
      if (open == null) {
        i++;
        continue;
      }

      final buf = <String>[];
      var j = i + 1;
      var closed = false;
      while (j < lines.length) {
        if (_isClosing(lines[j], open.ticks)) {
          closed = true;
          break;
        }
        buf.add(lines[j]);
        j++;
      }

      // Likhte waqt aakhri line mein adhoori "``" aa sakti hai.
      if (!closed) {
        while (buf.isNotEmpty && _strayTicksRe.hasMatch(buf.last)) {
          buf.removeLast();
        }
      }

      final code = buf.join('\n');
      blocks.add(_Block(
        kind: _kindOf(open.info, code),
        code: code,
        closed: closed,
      ));
      i = closed ? j + 1 : lines.length;
    }
    return blocks;
  }

  static _Kind _kindOf(String info, String code) {
    final tokens = info
        .toLowerCase()
        .split(RegExp(r'[\s,:=]+'))
        .where((t) => t.isNotEmpty)
        .toList();

    for (final t in tokens) {
      if (t == 'html' || t == 'htm' || t.endsWith('.html') || t.endsWith('.htm')) {
        return _Kind.html;
      }
      if (t == 'css' || t.endsWith('.css')) return _Kind.css;
      if (t == 'js' ||
          t == 'javascript' ||
          t == 'mjs' ||
          t.endsWith('.js') ||
          t.endsWith('.mjs')) {
        return _Kind.js;
      }
    }

    // Fence par koi naam nahi likha: code dekhkar pehchano.
    if (tokens.isEmpty) {
      final head = code.trimLeft().toLowerCase();
      if (head.startsWith('<!doctype html') || head.startsWith('<html')) {
        return _Kind.html;
      }
    }
    return _Kind.other;
  }

  // ---------- Document banana aur jodna ----------

  static String _wrapDocument(String body) {
    return '<!DOCTYPE html>\n'
        '<html lang="en">\n'
        '<head>\n'
        '<meta charset="UTF-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        '<title>Orbit page</title>\n'
        '</head>\n'
        '<body>\n'
        '$body\n'
        '</body>\n'
        '</html>';
  }

  static bool _isRemote(String url) {
    final u = url.toLowerCase();
    return u.startsWith('http://') ||
        u.startsWith('https://') ||
        u.startsWith('//') ||
        u.startsWith('data:') ||
        u.startsWith('blob:');
  }

  /// Alag CSS/JS blocks ko HTML ke andar jodta hai.
  /// HTML mein <link href="style.css"> ya <script src="script.js"> ho to wahin,
  /// warna </head> se pehle (CSS) aur </body> se pehle (JS).
  static String _inlineAssets(String html, String css, String js) {
    var out = html;

    if (css.trim().isNotEmpty) {
      final styleTag = '<style>\n$css\n</style>';
      var placed = false;
      out = out.replaceAllMapped(_linkTagRe, (m) {
        final tag = m.group(0) ?? '';
        if (!tag.toLowerCase().contains('stylesheet')) return tag;
        final href = _hrefRe.firstMatch(tag)?.group(1) ?? '';
        if (href.isEmpty || _isRemote(href)) return tag;
        if (placed) return '';
        placed = true;
        return styleTag;
      });
      if (!placed) out = _insertBefore(out, _headCloseRe, styleTag);
    }

    if (js.trim().isNotEmpty) {
      final safeJs = js.replaceAll(
        RegExp(r'</script', caseSensitive: false),
        r'<\/script',
      );
      final scriptTag = '<script>\n$safeJs\n</script>';
      var placed = false;
      out = out.replaceAllMapped(_scriptSrcRe, (m) {
        final src = m.group(1) ?? '';
        if (src.isEmpty || _isRemote(src)) return m.group(0) ?? '';
        if (placed) return '';
        placed = true;
        return scriptTag;
      });
      if (!placed) out = _insertBefore(out, _bodyCloseRe, scriptTag);
    }

    return out;
  }

  /// [re] ki aakhri jagah se pehle [text] jodta hai. Na mile to sabse end mein.
  static String _insertBefore(String html, RegExp re, String text) {
    final matches = re.allMatches(html).toList();
    if (matches.isEmpty) return '$html\n$text';
    final i = matches.last.start;
    return '${html.substring(0, i)}$text\n${html.substring(i)}';
  }

  // ---------- Kata hua code theek karna ----------

  static String _repair(String html) {
    var out = html;

    // Aakhri adhoora tag (jaise "<di") hata do.
    final lt = out.lastIndexOf('<');
    final gt = out.lastIndexOf('>');
    if (lt > gt) out = out.substring(0, lt);

    int count(RegExp re) => re.allMatches(out).length;

    final scriptOpen = RegExp(r'<script\b', caseSensitive: false);
    final scriptClose = RegExp(r'</script\s*>', caseSensitive: false);
    final styleOpen = RegExp(r'<style\b', caseSensitive: false);
    final styleClose = RegExp(r'</style\s*>', caseSensitive: false);

    if (count(scriptOpen) > count(scriptClose)) out = '$out\n</script>';
    if (count(styleOpen) > count(styleClose)) out = '$out\n</style>';
    if (_bodyOpenRe.hasMatch(out) && !_bodyCloseRe.hasMatch(out)) {
      out = '$out\n</body>';
    }
    if (!_htmlEndRe.hasMatch(out)) out = '$out\n</html>';
    return out;
  }
}
