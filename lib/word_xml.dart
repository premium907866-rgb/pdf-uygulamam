part of 'word_view.dart';

// XML agaci, bicim (run/paragraf) modelleri, stiller ve numaralandirma.

const String _em2 = '  ';

class _N {
  final String t;
  final Map<String, String> a;
  final List<_N> c = <_N>[];
  String tx = '';
  int s = 0, e = 0, te = 0;
  _N(this.t, this.a);
  String? at(String k) => a[k];
  _N? first(String name) {
    for (final x in c) {
      if (x.t == name) return x;
    }
    return null;
  }

  Iterable<_N> all(String name) => c.where((x) => x.t == name);
  _N? deep(String name) {
    for (final x in c) {
      if (x.t == name) return x;
      final d = x.deep(name);
      if (d != null) return d;
    }
    return null;
  }
}

final RegExp _attrRe = RegExp(r'''([\w:.\-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');
final RegExp _entRe = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|lt|gt|amp|quot|apos);');

String _ln(String s) {
  final k = s.indexOf(':');
  return k < 0 ? s : s.substring(k + 1);
}

String _unesc(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(_entRe, (m) {
    final g = m.group(1)!;
    switch (g) {
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'amp':
        return '&';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
    }
    try {
      final code = g.startsWith('#x') ? int.parse(g.substring(2), radix: 16) : int.parse(g.substring(1));
      return String.fromCharCode(code);
    } catch (_) {
      return '';
    }
  });
}

String _esc(String s) {
  return s
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
}

bool _textTag(String t) => t == 't' || t == 'delText';

_N _parseXml(String s) {
  final root = _N('#root', <String, String>{});
  final stack = <_N>[root];
  final n = s.length;
  var i = 0;
  while (i < n) {
    final lt = s.indexOf('<', i);
    if (lt < 0) break;
    if (lt > i && _textTag(stack.last.t)) {
      stack.last.tx += _unesc(s.substring(i, lt));
    }
    if (s.startsWith('<!--', lt)) {
      final e = s.indexOf('-->', lt + 4);
      i = e < 0 ? n : e + 3;
      continue;
    }
    if (s.startsWith('<![CDATA[', lt)) {
      final e = s.indexOf(']]>', lt + 9);
      if (e < 0) break;
      if (_textTag(stack.last.t)) stack.last.tx += s.substring(lt + 9, e);
      i = e + 3;
      continue;
    }
    if (s.startsWith('<?', lt)) {
      final e = s.indexOf('?>', lt + 2);
      i = e < 0 ? n : e + 2;
      continue;
    }
    if (s.startsWith('<!', lt)) {
      final e = s.indexOf('>', lt + 2);
      i = e < 0 ? n : e + 1;
      continue;
    }
    if (s.startsWith('</', lt)) {
      final e = s.indexOf('>', lt + 2);
      final end = e < 0 ? n : e + 1;
      if (stack.length > 1) {
        stack.last.e = end;
        stack.removeLast();
      }
      i = end;
      continue;
    }
    var j = lt + 1;
    var q = 0;
    while (j < n) {
      final ch = s.codeUnitAt(j);
      if (q != 0) {
        if (ch == q) q = 0;
      } else if (ch == 34 || ch == 39) {
        q = ch;
      } else if (ch == 62) {
        break;
      }
      j++;
    }
    if (j >= n) break;
    final self = s.codeUnitAt(j - 1) == 47;
    final inner = s.substring(lt + 1, self ? j - 1 : j);
    var k = 0;
    while (k < inner.length && inner.codeUnitAt(k) > 32) {
      k++;
    }
    final name = _ln(inner.substring(0, k));
    final attrs = <String, String>{};
    if (k < inner.length) {
      for (final m in _attrRe.allMatches(inner, k)) {
        attrs[_ln(m.group(1)!)] = _unesc(m.group(2) ?? m.group(3) ?? '');
      }
    }
    final node = _N(name, attrs);
    node.s = lt;
    node.te = j + 1;
    node.e = j + 1;
    stack.last.c.add(node);
    if (!self) stack.add(node);
    i = j + 1;
  }
  return root;
}

class _Rpr {
  bool? b, i, u, strike, caps;
  double? sz;
  Color? color, hl;
  String? font;
  int? va;
  void merge(_Rpr o) {
    if (o.b != null) b = o.b;
    if (o.i != null) i = o.i;
    if (o.u != null) u = o.u;
    if (o.strike != null) strike = o.strike;
    if (o.caps != null) caps = o.caps;
    if (o.sz != null) sz = o.sz;
    if (o.color != null) color = o.color;
    if (o.hl != null) hl = o.hl;
    if (o.font != null) font = o.font;
    if (o.va != null) va = o.va;
  }

  _Rpr copy() => _Rpr()..merge(this);
}

class _Ppr {
  String? jc;
  double? before, after, line, left, right, first;
  String? numId;
  int? ilvl;
  Color? shd;
  String? bdr;
  Color? bdrColor;
  void merge(_Ppr o) {
    if (o.jc != null) jc = o.jc;
    if (o.before != null) before = o.before;
    if (o.after != null) after = o.after;
    if (o.line != null) line = o.line;
    if (o.left != null) left = o.left;
    if (o.right != null) right = o.right;
    if (o.first != null) first = o.first;
    if (o.numId != null) numId = o.numId;
    if (o.ilvl != null) ilvl = o.ilvl;
    if (o.shd != null) shd = o.shd;
    if (o.bdr != null) bdr = o.bdr;
    if (o.bdrColor != null) bdrColor = o.bdrColor;
  }
}

const Map<String, Color> _hlNames = <String, Color>{
  'yellow': Color(0xFFFFFF00),
  'green': Color(0xFF00FF00),
  'cyan': Color(0xFF00FFFF),
  'magenta': Color(0xFFFF00FF),
  'blue': Color(0xFF0000FF),
  'red': Color(0xFFFF0000),
  'darkBlue': Color(0xFF000080),
  'darkCyan': Color(0xFF008080),
  'darkGreen': Color(0xFF008000),
  'darkMagenta': Color(0xFF800080),
  'darkRed': Color(0xFF800000),
  'darkYellow': Color(0xFF808000),
  'darkGray': Color(0xFF808080),
  'lightGray': Color(0xFFC0C0C0),
  'black': Color(0xFF000000),
  'white': Color(0xFFFFFFFF),
};

Color? _hex(String? h) {
  if (h == null || h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  if (v == null) return null;
  return Color(0xFF000000 | v);
}

bool _on(_N n) {
  final v = n.at('val');
  return v == null || !(v == '0' || v == 'false' || v == 'off');
}

_Rpr _rpr(_N? n) {
  final r = _Rpr();
  if (n == null) return r;
  for (final x in n.c) {
    switch (x.t) {
      case 'b':
        r.b = _on(x);
        break;
      case 'i':
        r.i = _on(x);
        break;
      case 'u':
        r.u = (x.at('val') ?? 'single') != 'none';
        break;
      case 'strike':
      case 'dstrike':
        r.strike = _on(x);
        break;
      case 'caps':
      case 'smallCaps':
        r.caps = _on(x);
        break;
      case 'sz':
        {
          final v = double.tryParse(x.at('val') ?? '');
          if (v != null) r.sz = v / 2;
          break;
        }
      case 'color':
        r.color = _hex(x.at('val'));
        break;
      case 'highlight':
        r.hl = _hlNames[x.at('val') ?? ''];
        break;
      case 'shd':
        {
          final f = _hex(x.at('fill'));
          if (f != null) r.hl = f;
          break;
        }
      case 'rFonts':
        r.font = x.at('ascii') ?? x.at('hAnsi');
        break;
      case 'vertAlign':
        {
          final v = x.at('val');
          if (v == 'superscript') r.va = 1;
          if (v == 'subscript') r.va = -1;
          break;
        }
    }
  }
  return r;
}

bool _hasBorder(_N bd) {
  for (final s in bd.c) {
    final v = s.at('val');
    if (v != null && v.isNotEmpty && v != 'nil' && v != 'none') return true;
  }
  return false;
}

Color? _bdColor(_N bd) {
  for (final s in bd.c) {
    final c = _hex(s.at('color'));
    if (c != null) return c;
  }
  return null;
}

_Ppr _ppr(_N? n) {
  final p = _Ppr();
  if (n == null) return p;
  for (final x in n.c) {
    switch (x.t) {
      case 'jc':
        {
          final v = x.at('val');
          if (v == 'both' || v == 'distribute') {
            p.jc = 'j';
          } else if (v == 'center') {
            p.jc = 'c';
          } else if (v == 'right' || v == 'end') {
            p.jc = 'r';
          } else if (v == 'left' || v == 'start') {
            p.jc = 'l';
          }
          break;
        }
      case 'spacing':
        {
          final b = double.tryParse(x.at('before') ?? '');
          final a = double.tryParse(x.at('after') ?? '');
          if (b != null) p.before = b / 20;
          if (a != null) p.after = a / 20;
          final ln = double.tryParse(x.at('line') ?? '');
          final rule = x.at('lineRule');
          if (ln != null && (rule == null || rule == 'auto')) p.line = ln / 240;
          break;
        }
      case 'ind':
        {
          final l = double.tryParse(x.at('left') ?? x.at('start') ?? '');
          final r = double.tryParse(x.at('right') ?? x.at('end') ?? '');
          final f = double.tryParse(x.at('firstLine') ?? '');
          final h = double.tryParse(x.at('hanging') ?? '');
          if (l != null) p.left = l / 20;
          if (r != null) p.right = r / 20;
          if (f != null) p.first = f / 20;
          if (h != null) p.first = -h / 20;
          break;
        }
      case 'numPr':
        {
          final id = x.first('numId')?.at('val');
          final lv = int.tryParse(x.first('ilvl')?.at('val') ?? '');
          if (id != null) p.numId = id;
          if (lv != null) p.ilvl = lv;
          break;
        }
      case 'shd':
        p.shd = _hex(x.at('fill'));
        break;
      case 'pBdr':
        {
          final sb = StringBuffer();
          for (final s in x.c) {
            final v = s.at('val');
            if (v == null || v == 'nil' || v == 'none') continue;
            if (s.t == 'top') sb.write('t');
            if (s.t == 'bottom') sb.write('b');
            if (s.t == 'left') sb.write('l');
            if (s.t == 'right') sb.write('r');
            p.bdrColor ??= _hex(s.at('color'));
          }
          if (sb.isNotEmpty) p.bdr = sb.toString();
          break;
        }
    }
  }
  return p;
}

class _Sty {
  final String id;
  String name = '';
  String? based;
  String type = 'paragraph';
  bool def = false;
  _Rpr r = _Rpr();
  _Ppr p = _Ppr();
  bool tblBd = false;
  _Sty(this.id);
}

class _Styles {
  final Map<String, _Sty> m = <String, _Sty>{};
  _Rpr defR = _Rpr();
  _Ppr defP = _Ppr();
  String? defPara;
  final Map<String, _Rpr> _rc = <String, _Rpr>{};
  final Map<String, _Ppr> _pc = <String, _Ppr>{};

  void parse(_N root) {
    final s = root.first('styles');
    if (s == null) return;
    final dd = s.first('docDefaults');
    if (dd != null) {
      defR = _rpr(dd.first('rPrDefault')?.first('rPr'));
      defP = _ppr(dd.first('pPrDefault')?.first('pPr'));
    }
    for (final x in s.all('style')) {
      final id = x.at('styleId');
      if (id == null) continue;
      final d = _Sty(id);
      d.type = x.at('type') ?? 'paragraph';
      d.def = x.at('default') == '1' || x.at('default') == 'true';
      d.name = x.first('name')?.at('val') ?? '';
      d.based = x.first('basedOn')?.at('val');
      d.r = _rpr(x.first('rPr'));
      d.p = _ppr(x.first('pPr'));
      final tb = x.first('tblPr')?.first('tblBorders');
      if (tb != null) d.tblBd = _hasBorder(tb);
      m[id] = d;
      if (d.type == 'paragraph' && d.def) defPara = id;
    }
  }

  _Rpr chainR(String? id, [int depth = 0]) {
    if (id == null || depth > 20) return _Rpr();
    final cached = _rc[id];
    if (cached != null) return cached;
    final s = m[id];
    final out = _Rpr();
    if (s != null) {
      if (s.based != null) out.merge(chainR(s.based, depth + 1));
      out.merge(s.r);
    }
    _rc[id] = out;
    return out;
  }

  _Ppr chainP(String? id, [int depth = 0]) {
    if (id == null || depth > 20) return _Ppr();
    final cached = _pc[id];
    if (cached != null) return cached;
    final s = m[id];
    final out = _Ppr();
    if (s != null) {
      if (s.based != null) out.merge(chainP(s.based, depth + 1));
      out.merge(s.p);
    }
    _pc[id] = out;
    return out;
  }

  String? idByName(String lname) {
    for (final s in m.values) {
      if (s.name.toLowerCase() == lname) return s.id;
    }
    return null;
  }

  bool tblBordered(String? id) {
    var cur = id;
    var n = 0;
    while (cur != null && n < 20) {
      final s = m[cur];
      if (s == null) break;
      if (s.tblBd) return true;
      cur = s.based;
      n++;
    }
    return id != null && id.toLowerCase().contains('tablegrid');
  }
}

class _Lvl {
  String fmt = 'decimal';
  String text = '';
  int start = 1;
  double? left, hang;
}

class _Numbering {
  final Map<String, Map<int, _Lvl>> abs = <String, Map<int, _Lvl>>{};
  final Map<String, String> numAbs = <String, String>{};
  final Set<String> ovr = <String>{};
  final Map<String, List<int?>> cnt = <String, List<int?>>{};

  void parse(_N root) {
    final n = root.first('numbering');
    if (n == null) return;
    for (final a in n.all('abstractNum')) {
      final id = a.at('abstractNumId');
      if (id == null) continue;
      final lv = <int, _Lvl>{};
      for (final l in a.all('lvl')) {
        final i = int.tryParse(l.at('ilvl') ?? '');
        if (i == null) continue;
        final d = _Lvl();
        d.fmt = l.first('numFmt')?.at('val') ?? 'decimal';
        d.text = l.first('lvlText')?.at('val') ?? '';
        d.start = int.tryParse(l.first('start')?.at('val') ?? '') ?? 1;
        final pp = _ppr(l.first('pPr'));
        d.left = pp.left;
        final f = pp.first;
        d.hang = (f != null && f < 0) ? -f : null;
        lv[i] = d;
      }
      abs[id] = lv;
    }
    for (final x in n.all('num')) {
      final id = x.at('numId');
      final a = x.first('abstractNumId')?.at('val');
      if (id == null || a == null) continue;
      numAbs[id] = a;
      for (final o in x.all('lvlOverride')) {
        if (o.first('startOverride') != null) ovr.add(id);
      }
    }
  }

  _Lvl? lvl(String numId, int il) {
    final a = numAbs[numId];
    if (a == null) return null;
    return abs[a]?[il];
  }

  String? label(String numId, int il) {
    final a = numAbs[numId];
    if (a == null) return null;
    final lv = abs[a];
    if (lv == null) return null;
    final d = lv[il];
    if (d == null) return null;
    final key = ovr.contains(numId) ? 'n$numId' : 'a$a';
    final c = cnt.putIfAbsent(key, () => List<int?>.filled(9, null));
    final li = il.clamp(0, 8).toInt();
    final prev = c[li];
    c[li] = prev == null ? d.start : prev + 1;
    for (var k = li + 1; k < 9; k++) {
      c[k] = null;
    }
    if (d.fmt == 'none') return '';
    if (d.fmt == 'bullet') return _bullet(d.text, li);
    return d.text.replaceAllMapped(RegExp(r'%(\d)'), (m) {
      final k = int.parse(m.group(1)!) - 1;
      final dd = lv[k];
      final cv = (k >= 0 && k < 9) ? c[k] : null;
      final v = cv ?? dd?.start ?? 1;
      return _numFmt(v, dd?.fmt ?? 'decimal');
    });
  }
}

String _bullet(String t, int lv) {
  if (t.isEmpty) return '•';
  final c = t.codeUnitAt(0);
  if (t.length == 1) {
    if (t == 'o') return '◦';
    if (c > 0x7F && c < 0x2000) {
      return lv == 0 ? '•' : (lv == 1 ? '◦' : '▪');
    }
    if (c >= 0xF000) return lv == 0 ? '•' : (lv == 1 ? '◦' : '▪');
  }
  return t;
}

String _roman(int v, bool upper) {
  const vals = <int>[1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1];
  const syms = <String>['M', 'CM', 'D', 'CD', 'C', 'XC', 'L', 'XL', 'X', 'IX', 'V', 'IV', 'I'];
  var n = v;
  final b = StringBuffer();
  for (var i = 0; i < vals.length; i++) {
    while (n >= vals[i]) {
      b.write(syms[i]);
      n -= vals[i];
    }
  }
  final s = b.toString();
  return upper ? s : s.toLowerCase();
}

String _numFmt(int v, String fmt) {
  switch (fmt) {
    case 'lowerLetter':
      return String.fromCharCode(97 + (v - 1) % 26);
    case 'upperLetter':
      return String.fromCharCode(65 + (v - 1) % 26);
    case 'lowerRoman':
      return _roman(v, false);
    case 'upperRoman':
      return _roman(v, true);
    case 'decimalZero':
      return v < 10 ? '0$v' : '$v';
    default:
      return '$v';
  }
}
