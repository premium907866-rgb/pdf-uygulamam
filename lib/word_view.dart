// Word (.docx) goruntuleyici / duzenleyici. Kendi basina bir modul:
// DOCX -> kucuk XML agaci -> bloklar (paragraf, tablo) -> Flutter widget'lari.
// Duzenleme: orijinal document.xml uzerinde paragraf bazli yama (bicim korunur).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';
import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

// ====================================================================
// XML
// ====================================================================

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

_N _parseXml(String s) {
  final root = _N('#root', <String, String>{});
  final stack = <_N>[root];
  final n = s.length;
  var i = 0;
  while (i < n) {
    final lt = s.indexOf('<', i);
    if (lt < 0) break;
    if (lt > i && stack.last.t == 't') {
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
      if (stack.last.t == 't') stack.last.tx += s.substring(lt + 9, e);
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

// ====================================================================
// Bicim modelleri
// ====================================================================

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

// ====================================================================
// Belge modeli
// ====================================================================

class _Img {
  final Uint8List bytes;
  final double w, h;
  _Img(this.bytes, this.w, this.h);
}

class _Seg {
  final String text;
  final _Rpr r;
  final _Img? img;
  _Seg(this.text, this.r, {this.img});
}

class _Raw {
  final String start, ppr, rpr;
  _Raw(this.start, this.ppr, this.rpr);
}

class _Ed {
  int s;
  int e;
  String xml;
  _Ed(this.s, this.e, this.xml);
}

abstract class _Block {}

class _Para extends _Block {
  List<_Seg> segs = <_Seg>[];
  String text = '';
  _Ppr eff = _Ppr();
  _Rpr base = _Rpr();
  _Rpr firstFmt = _Rpr();
  String? label;
  double hang = 0;
  bool hasImg = false, inCell = false, edited = false;
  final List<_Block> extra = <_Block>[];
  List<_Block> owner = <_Block>[];
  _N? node;
  _Raw? raw;
  _Ed? ed;
}

class _Cell {
  final List<_Block> blocks = <_Block>[];
  double w = 80;
  int span = 1;
  String? vm;
  Color? fill;
  bool bordered = false;
}

class _Row {
  final List<_Cell> cells = <_Cell>[];
}

class _Tbl extends _Block {
  final List<_Row> rows = <_Row>[];
  bool bordered = false;
  Color? color;
}

class _Doc {
  final List<_Block> blocks = <_Block>[];
  double pgW = 595, mL = 72, mR = 72;
}

class _DocParser {
  final Map<String, Uint8List> files;
  final String xml;
  final _Styles st = _Styles();
  final _Numbering nm = _Numbering();
  final Map<String, String> rels = <String, String>{};
  _DocParser(this.files, this.xml);

  String _txt(String path) {
    final b = files[path];
    return b == null ? '' : utf8.decode(b, allowMalformed: true);
  }

  _Doc run() {
    final root = _parseXml(xml);
    final sx = _txt('word/styles.xml');
    if (sx.isNotEmpty) st.parse(_parseXml(sx));
    final nx = _txt('word/numbering.xml');
    if (nx.isNotEmpty) nm.parse(_parseXml(nx));
    final rx = _txt('word/_rels/document.xml.rels');
    if (rx.isNotEmpty) {
      final rr = _parseXml(rx).first('Relationships');
      if (rr != null) {
        for (final x in rr.all('Relationship')) {
          final id = x.at('Id');
          final tg = x.at('Target');
          if (id != null && tg != null) rels[id] = tg;
        }
      }
    }
    final body = root.first('document')?.first('body');
    if (body == null) throw const FormatException('Word icerigi (body) bulunamadi.');
    final doc = _Doc();
    _addBlocks(body, doc.blocks, false);
    final sp = body.first('sectPr');
    if (sp != null) {
      final w = double.tryParse(sp.first('pgSz')?.at('w') ?? '');
      final ml = double.tryParse(sp.first('pgMar')?.at('left') ?? '');
      final mr = double.tryParse(sp.first('pgMar')?.at('right') ?? '');
      if (w != null && w > 2000) doc.pgW = w / 20;
      if (ml != null) doc.mL = ml / 20;
      if (mr != null) doc.mR = mr / 20;
    }
    return doc;
  }

  void _addBlocks(_N cont, List<_Block> out, bool inCell) {
    for (final x in cont.c) {
      if (x.t == 'p') {
        final p = _para(x, inCell);
        p.owner = out;
        out.add(p);
      } else if (x.t == 'tbl') {
        out.add(_tbl(x));
      } else if (x.t == 'sdt') {
        final sc = x.first('sdtContent');
        if (sc != null) _addBlocks(sc, out, inCell);
      } else if (x.t == 'customXml') {
        _addBlocks(x, out, inCell);
      }
    }
  }

  void _headingFallback(String? sid, _Rpr cr) {
    if (sid == null) return;
    final key = sid.toLowerCase();
    final nm1 = (st.m[sid]?.name ?? '').toLowerCase();
    double? sz;
    if (key == 'title' || nm1 == 'title') {
      sz = 26;
    } else {
      final m = RegExp(r'heading\s*(\d)').firstMatch(key) ?? RegExp(r'heading\s*(\d)').firstMatch(nm1);
      if (m != null) {
        final n = int.parse(m.group(1)!);
        const sizes = <double>[20, 16, 14, 12, 11, 11, 11, 11, 11, 11];
        sz = sizes[n.clamp(0, 9).toInt()];
      }
    }
    if (sz == null) return;
    cr.sz ??= sz;
    cr.b ??= true;
  }

  _Para _para(_N p, bool inCell) {
    final para = _Para();
    para.node = p;
    para.inCell = inCell;
    final ppr = p.first('pPr');
    final dp = _ppr(ppr);
    final sid = ppr?.first('pStyle')?.at('val') ?? st.defPara;
    final eff = _Ppr()
      ..merge(st.defP)
      ..merge(st.chainP(sid))
      ..merge(dp);
    final cr = st.chainR(sid).copy();
    _headingFallback(sid, cr);
    final base = st.defR.copy()..merge(cr);
    if (eff.numId != null && eff.numId != '0') {
      final lvl = (eff.ilvl ?? 0).clamp(0, 8).toInt();
      final lab = nm.label(eff.numId!, lvl);
      final d = nm.lvl(eff.numId!, lvl);
      if (lab != null && lab.isNotEmpty) {
        para.label = lab;
        eff.left = dp.left ?? d?.left ?? eff.left ?? 36.0 * (lvl + 1);
        final f = dp.first;
        para.hang = (f != null && f < 0) ? -f : (d?.hang ?? 18.0);
        eff.first = null;
      }
    }
    para.eff = eff;
    para.base = base;
    _runs(p, base, para.segs, para, null);
    final sb = StringBuffer();
    for (final s in para.segs) {
      sb.write(s.text);
    }
    para.text = sb.toString();
    para.firstFmt = base;
    for (final s in para.segs) {
      if (s.text.isNotEmpty) {
        para.firstFmt = s.r;
        break;
      }
    }
    return para;
  }

  void _runs(_N parent, _Rpr base, List<_Seg> out, _Para para, String? link) {
    for (final x in parent.c) {
      switch (x.t) {
        case 'r':
          _run(x, base, out, para, link);
          break;
        case 'hyperlink':
          {
            final id = x.at('id');
            String? l = id != null ? rels[id] : null;
            l ??= x.at('anchor');
            _runs(x, base, out, para, l ?? '');
            break;
          }
        case 'ins':
        case 'smartTag':
        case 'fldSimple':
        case 'customXml':
        case 'moveTo':
          _runs(x, base, out, para, link);
          break;
        case 'sdt':
          {
            final sc = x.first('sdtContent');
            if (sc != null) _runs(sc, base, out, para, link);
            break;
          }
        default:
          break;
      }
    }
  }

  void _run(_N r, _Rpr base, List<_Seg> out, _Para para, String? link) {
    final rp = r.first('rPr');
    final fmt = base.copy();
    final rs = rp?.first('rStyle')?.at('val');
    if (rs != null) fmt.merge(st.chainR(rs));
    fmt.merge(_rpr(rp));
    if (link != null) {
      fmt.color ??= const Color(0xFF0563C1);
      fmt.u ??= true;
    }
    final buf = StringBuffer();
    void flush() {
      if (buf.isNotEmpty) {
        out.add(_Seg(buf.toString(), fmt));
        buf.clear();
      }
    }

    void handle(_N y) {
      switch (y.t) {
        case 't':
          buf.write(y.tx);
          break;
        case 'tab':
          buf.write('  ');
          break;
        case 'br':
        case 'cr':
          buf.write('\n');
          break;
        case 'noBreakHyphen':
          buf.write('-');
          break;
        case 'drawing':
        case 'pict':
        case 'object':
          flush();
          _imgs(y, fmt, out, para);
          break;
        case 'AlternateContent':
          {
            final ch = y.first('Choice') ?? y.first('Fallback');
            if (ch != null) {
              for (final z in ch.c) {
                handle(z);
              }
            }
            break;
          }
        default:
          break;
      }
    }

    for (final y in r.c) {
      handle(y);
    }
    flush();
  }

  void _findAll(_N n, String name, List<_N> out) {
    for (final x in n.c) {
      if (x.t == name) {
        out.add(x);
      } else {
        _findAll(x, name, out);
      }
    }
  }

  void _imgs(_N y, _Rpr fmt, List<_Seg> out, _Para para) {
    var w = 0.0, h = 0.0;
    final ext = y.deep('extent');
    if (ext != null) {
      w = (double.tryParse(ext.at('cx') ?? '') ?? 0) / 12700;
      h = (double.tryParse(ext.at('cy') ?? '') ?? 0) / 12700;
    } else {
      final style = y.deep('shape')?.at('style');
      if (style != null) {
        final mw = RegExp(r'width:([\d.]+)pt').firstMatch(style);
        final mh = RegExp(r'height:([\d.]+)pt').firstMatch(style);
        if (mw != null) w = double.tryParse(mw.group(1)!) ?? 0;
        if (mh != null) h = double.tryParse(mh.group(1)!) ?? 0;
      }
    }
    void visit(_N x) {
      if (x.t == 'txbxContent') return;
      String? id;
      if (x.t == 'blip') id = x.at('embed');
      if (x.t == 'imagedata') id = x.at('id');
      if (id != null) {
        final img = _loadImg(id, w, h);
        if (img != null) {
          out.add(_Seg('', fmt, img: img));
          para.hasImg = true;
        }
      }
      for (final z in x.c) {
        visit(z);
      }
    }

    visit(y);
    final tbs = <_N>[];
    _findAll(y, 'txbxContent', tbs);
    for (final tb in tbs) {
      _addBlocks(tb, para.extra, false);
    }
  }

  _Img? _loadImg(String id, double w, double h) {
    var t = rels[id];
    if (t == null) return null;
    if (t.startsWith('/')) {
      t = t.substring(1);
    } else if (!t.startsWith('word/')) {
      t = 'word/$t';
    }
    t = t.replaceAll('word/../', '');
    final l = t.toLowerCase();
    if (!(l.endsWith('.png') || l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.gif') || l.endsWith('.bmp') || l.endsWith('.webp'))) {
      return null;
    }
    final b = files[t];
    if (b == null) return null;
    return _Img(b, w > 0 ? w : 200, h);
  }

  _Tbl _tbl(_N t) {
    final tbl = _Tbl();
    final pr = t.first('tblPr');
    final bd = pr?.first('tblBorders');
    if (bd != null) {
      tbl.bordered = _hasBorder(bd);
      tbl.color = _bdColor(bd);
    } else {
      tbl.bordered = st.tblBordered(pr?.first('tblStyle')?.at('val'));
    }
    final grid = <double>[];
    final tg = t.first('tblGrid');
    if (tg != null) {
      for (final g in tg.all('gridCol')) {
        grid.add((double.tryParse(g.at('w') ?? '') ?? 0) / 20);
      }
    }
    for (final tr in t.all('tr')) {
      final row = _Row();
      var gi = 0;
      for (final tc in tr.all('tc')) {
        final pr2 = tc.first('tcPr');
        final cell = _Cell();
        cell.span = int.tryParse(pr2?.first('gridSpan')?.at('val') ?? '') ?? 1;
        final vm = pr2?.first('vMerge');
        if (vm != null) cell.vm = vm.at('val') ?? 'continue';
        cell.fill = _hex(pr2?.first('shd')?.at('fill'));
        double? w;
        final tw = pr2?.first('tcW');
        if (tw != null && (tw.at('type') == null || tw.at('type') == 'dxa')) {
          final v = (double.tryParse(tw.at('w') ?? '') ?? 0) / 20;
          if (v > 0) w = v;
        }
        if (w == null) {
          var sum = 0.0;
          for (var k = gi; k < gi + cell.span && k < grid.length; k++) {
            sum += grid[k];
          }
          w = sum > 0 ? sum : 80.0;
        }
        cell.w = w;
        gi += cell.span;
        final tcb = pr2?.first('tcBorders');
        if (tcb != null) cell.bordered = _hasBorder(tcb);
        _addBlocks(tc, cell.blocks, true);
        row.cells.add(cell);
      }
      tbl.rows.add(row);
    }
    return tbl;
  }
}

// ====================================================================
// Ekran
// ====================================================================

class _Ctx {
  final double px, maxW;
  final int theme;
  final Color ink;
  const _Ctx(this.px, this.maxW, this.theme, this.ink);
}

class _M {
  final _Para p;
  final int start;
  final int top;
  _M(this.p, this.start, this.top);
}

class WordViewScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final File? file;
  const WordViewScreen({super.key, required this.bytes, required this.name, this.file});

  @override
  State<WordViewScreen> createState() => _WordViewScreenState();
}

class _WordViewScreenState extends State<WordViewScreen> {
  static const List<Color> _pageCols = <Color>[Color(0xFFFFFFFF), Color(0xFFF4ECD8), Color(0xFF16181F)];
  static const List<Color> _inkCols = <Color>[Color(0xFF1B1B1B), Color(0xFF3B2F1E), Color(0xFFDDE0E6)];

  _Doc? _doc;
  String? _error;
  Map<String, Uint8List>? _files;
  String _xml = '';

  double _zoom = 1.0;
  int _mode = 0; // 0 mobil, 1 sayfa
  int _theme = 0;
  bool _edit = false;
  bool _dirty = false;
  File? _savedAs;
  final List<_Ed> _eds = <_Ed>[];

  bool _finding = false;
  final TextEditingController _findC = TextEditingController();
  String _q = '';
  final List<_M> _matches = <_M>[];
  final Map<_Para, List<int>> _pm = <_Para, List<int>>{};
  int _cur = 0;
  final GlobalKey _matchKey = GlobalKey();

  final ScrollController _sc = ScrollController();
  final Map<int, Offset> _pts = <int, Offset>{};
  double _pinch0 = 0, _zoom0 = 1;
  double _lastPx = 1.2, _lastW = 360;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 30), _load);
  }

  @override
  void dispose() {
    _sc.dispose();
    _findC.dispose();
    super.dispose();
  }

  void _load() {
    try {
      final files = DocxUtils.readZip(widget.bytes);
      final dx = files['word/document.xml'];
      if (dx == null) throw const FormatException('document.xml yok');
      _files = files;
      _xml = utf8.decode(dx, allowMalformed: true);
      _doc = _DocParser(files, _xml).run();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() {});
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String get _base {
    final n = widget.name;
    final d = n.lastIndexOf('.');
    return d > 0 ? n.substring(0, d) : n;
  }

  // ---------------- yazi stili ----------------

  String? _fam(String? f) {
    if (f == null) return null;
    final l = f.toLowerCase();
    if (l.contains('times') || l.contains('georgia') || l.contains('cambria') || l.contains('garamond') || l.contains('palatino') || l.contains('book antiqua')) {
      return 'serif';
    }
    if (l.contains('courier') || l.contains('consolas') || l.contains('mono')) return 'monospace';
    return null;
  }

  TextStyle _ts(_Rpr r, _Ctx c) {
    final dark = c.theme == 2;
    var fg = c.ink;
    final col = r.color;
    if (col != null) {
      fg = (dark && col.computeLuminance() < 0.3) ? c.ink : col;
    }
    if (r.hl != null && dark) fg = const Color(0xFF111111);
    final deco = <TextDecoration>[];
    if (r.u == true) deco.add(TextDecoration.underline);
    if (r.strike == true) deco.add(TextDecoration.lineThrough);
    var fs = (r.sz ?? 11.0) * c.px;
    if (r.va != null && r.va != 0) fs *= 0.7;
    return TextStyle(
      color: fg,
      fontSize: fs,
      fontWeight: r.b == true ? FontWeight.w700 : FontWeight.w400,
      fontStyle: r.i == true ? FontStyle.italic : FontStyle.normal,
      decoration: deco.isEmpty ? TextDecoration.none : TextDecoration.combine(deco),
      backgroundColor: r.hl,
      fontFamily: _fam(r.font),
    );
  }

  Color _shade(Color c, int theme) {
    if (theme == 2 && c.computeLuminance() > 0.6) return const Color(0xFF242832);
    return c;
  }

  _Para? get _curPara => _matches.isEmpty ? null : _matches[_cur].p;
  int get _curStart => _matches.isEmpty ? -1 : _matches[_cur].start;

  void _addText(List<InlineSpan> out, String text, int base, _Para p, TextStyle st, bool caps) {
    String cp(String s) => caps ? s.toUpperCase() : s;
    final ms = _pm[p];
    if (ms == null || _q.isEmpty) {
      out.add(TextSpan(text: cp(text), style: st));
      return;
    }
    var pos = 0;
    final end = text.length;
    for (final m in ms) {
      final a = m - base;
      final b = a + _q.length;
      if (b <= 0 || a >= end) continue;
      final from = math.max(a, 0);
      final to = math.min(b, end);
      if (from > pos) out.add(TextSpan(text: cp(text.substring(pos, from)), style: st));
      final isCur = identical(p, _curPara) && m == _curStart;
      out.add(TextSpan(
        text: cp(text.substring(from, to)),
        style: st.copyWith(
          backgroundColor: isCur ? const Color(0xFFFF9800) : const Color(0xFFFFEB3B),
          color: Colors.black,
        ),
      ));
      pos = to;
    }
    if (pos < end) out.add(TextSpan(text: cp(text.substring(pos)), style: st));
  }

  // ---------------- blok widget'lari ----------------

  Widget _blockW(_Block b, _Ctx c) {
    if (b is _Para) return _paraW(b, c);
    return _tblW(b as _Tbl, c);
  }

  Widget _paraW(_Para p, _Ctx c) {
    final px = c.px;
    final eff = p.eff;
    final spans = <InlineSpan>[];
    final fi = eff.first;
    if (fi != null && fi > 0 && p.label == null) {
      spans.add(WidgetSpan(child: SizedBox(width: fi * px)));
    }
    var off = 0;
    for (final s in p.segs) {
      final im = s.img;
      if (im != null) {
        final wpx = math.min(im.w * px, c.maxW).toDouble();
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Image.memory(
            im.bytes,
            width: wpx,
            fit: BoxFit.contain,
            cacheWidth: 1400,
            gaplessPlayback: true,
            errorBuilder: (ctx, err, trace) => const SizedBox.shrink(),
          ),
        ));
        continue;
      }
      if (s.text.isEmpty) continue;
      final style = _ts(s.r, c);
      final va = s.r.va ?? 0;
      if (va != 0) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Transform.translate(
            offset: Offset(0, -va * (style.fontSize ?? 12) * 0.45),
            child: Text(s.text, style: style),
          ),
        ));
      } else {
        _addText(spans, s.text, off, p, style, s.r.caps == true);
      }
      off += s.text.length;
    }
    final lf = (eff.line ?? 1.0) * 1.15;
    final fs0 = (p.base.sz ?? 11.0) * px;
    final align = eff.jc == 'c'
        ? TextAlign.center
        : eff.jc == 'r'
            ? TextAlign.right
            : eff.jc == 'j'
                ? TextAlign.justify
                : TextAlign.left;
    Widget body;
    if (spans.isEmpty) {
      body = SizedBox(height: fs0 * lf);
    } else {
      body = Text.rich(
        TextSpan(children: spans, style: TextStyle(color: c.ink, height: lf, fontSize: fs0)),
        textAlign: align,
      );
    }
    Widget inner = body;
    final lab = p.label;
    if (lab != null) {
      inner = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: p.hang * px, child: Text(lab, style: _ts(p.firstFmt, c).copyWith(height: lf))),
          Expanded(child: body),
        ],
      );
    }
    final left = (eff.left ?? 0) - (lab != null ? p.hang : 0);
    final pad = EdgeInsets.fromLTRB(
      math.max(0.0, left) * px,
      (eff.before ?? 0) * px,
      (eff.right ?? 0) * px,
      (eff.after ?? 0) * px,
    );
    Widget w;
    if (eff.shd != null || eff.bdr != null) {
      final bs = BorderSide(color: eff.bdrColor ?? c.ink.withValues(alpha: 0.6), width: math.max(0.6, 0.75 * px));
      final bd = eff.bdr ?? '';
      w = Container(
        margin: pad,
        padding: EdgeInsets.symmetric(vertical: 2 * px, horizontal: 3 * px),
        decoration: BoxDecoration(
          color: eff.shd == null ? null : _shade(eff.shd!, c.theme),
          border: bd.isEmpty
              ? null
              : Border(
                  top: bd.contains('t') ? bs : BorderSide.none,
                  bottom: bd.contains('b') ? bs : BorderSide.none,
                  left: bd.contains('l') ? bs : BorderSide.none,
                  right: bd.contains('r') ? bs : BorderSide.none,
                ),
        ),
        child: inner,
      );
    } else {
      w = Padding(padding: pad, child: inner);
    }
    if (p.extra.isNotEmpty) {
      w = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        w,
        for (final e in p.extra) _blockW(e, c),
      ]);
    }
    if (identical(p, _curPara)) w = KeyedSubtree(key: _matchKey, child: w);
    if (_edit) {
      w = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _editPara(p),
        child: p.edited
            ? DecoratedBox(
                decoration: BoxDecoration(border: Border(left: BorderSide(color: AppTheme.accent(context), width: 3))),
                child: w,
              )
            : w,
      );
    }
    return w;
  }

  Widget _tblW(_Tbl t, _Ctx c) {
    final bc = t.color ?? (c.theme == 2 ? const Color(0x66FFFFFF) : const Color(0xFF8A8A8A));
    final bs = BorderSide(color: bc, width: math.max(0.6, 0.5 * c.px));
    final rows = <Widget>[];
    for (final r in t.rows) {
      final cells = <Widget>[];
      for (final cell in r.cells) {
        final bordered = t.bordered || cell.bordered;
        final Widget content = cell.vm == 'continue'
            ? SizedBox(height: 4 * c.px)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final b in cell.blocks) _blockW(b, c)],
              );
        cells.add(Expanded(
          flex: (cell.w * 10).round().clamp(1, 100000).toInt(),
          child: Container(
            padding: EdgeInsets.all(3 * c.px),
            decoration: BoxDecoration(
              color: cell.fill == null ? null : _shade(cell.fill!, c.theme),
              border: bordered ? Border(right: bs, bottom: bs) : null,
            ),
            child: content,
          ),
        ));
      }
      if (cells.isEmpty) continue;
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells)));
    }
    return Container(
      margin: EdgeInsets.symmetric(vertical: 4 * c.px),
      decoration: t.bordered ? BoxDecoration(border: Border(top: bs, left: bs)) : null,
      child: Column(children: rows),
    );
  }

  // ---------------- tahmini yukseklik (aramada atlamak icin) ----------------

  double _estH(_Block b, double w, double px) {
    if (b is _Para) {
      final fs = (b.base.sz ?? 11.0) * px;
      final iw = math.max(40.0, w - ((b.eff.left ?? 0) + (b.eff.right ?? 0)) * px);
      final cpl = math.max(6.0, iw / (fs * 0.5));
      final lines = math.max(1, (b.text.length / cpl).ceil());
      var h = lines * fs * 1.3 + ((b.eff.before ?? 0) + (b.eff.after ?? 0)) * px;
      for (final s in b.segs) {
        final im = s.img;
        if (im != null) h += im.h * px + 4;
      }
      for (final e in b.extra) {
        h += _estH(e, w, px);
      }
      return h;
    }
    final t = b as _Tbl;
    var total = 8 * px;
    for (final r in t.rows) {
      var tw = 0.0;
      for (final cl in r.cells) {
        tw += cl.w;
      }
      var mh = 0.0;
      for (final cl in r.cells) {
        final cw = tw > 0 ? w * cl.w / tw : w;
        var ch = 0.0;
        for (final x in cl.blocks) {
          ch += _estH(x, cw - 6 * px, px);
        }
        mh = math.max(mh, ch);
      }
      total += mh;
    }
    return total;
  }

  // ---------------- arama ----------------

  void _toggleFind() {
    setState(() {
      _finding = !_finding;
      if (!_finding) {
        _q = '';
        _matches.clear();
        _pm.clear();
      }
    });
  }

  void _collect(_Block b, int top) {
    if (b is _Para) {
      final t = b.text.toLowerCase();
      var k = t.indexOf(_q);
      while (k >= 0) {
        _matches.add(_M(b, k, top));
        (_pm[b] ??= <int>[]).add(k);
        k = t.indexOf(_q, k + _q.length);
      }
      for (final e in b.extra) {
        _collect(e, top);
      }
    } else if (b is _Tbl) {
      for (final r in b.rows) {
        for (final cl in r.cells) {
          for (final x in cl.blocks) {
            _collect(x, top);
          }
        }
      }
    }
  }

  void _doFind(String v) {
    _matches.clear();
    _pm.clear();
    _cur = 0;
    _q = v.toLowerCase();
    final doc = _doc;
    if (doc != null && _q.isNotEmpty) {
      for (var i = 0; i < doc.blocks.length; i++) {
        _collect(doc.blocks[i], i);
      }
    }
    setState(() {});
    if (_matches.isNotEmpty) _goto(0);
  }

  void _goto(int i) {
    if (_matches.isEmpty) return;
    final n = _matches.length;
    _cur = ((i % n) + n) % n;
    setState(() {});
    final m = _matches[_cur];
    final doc = _doc;
    if (doc != null && _sc.hasClients) {
      var est = 0.0;
      for (var k = 0; k < m.top && k < doc.blocks.length; k++) {
        est += _estH(doc.blocks[k], _lastW, _lastPx);
      }
      final mx = _sc.position.maxScrollExtent;
      _sc.jumpTo((est - 80).clamp(0.0, mx).toDouble());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _matchKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.3);
    });
  }

  // ---------------- duzenleme ----------------

  _N? _firstRun(_N n) {
    for (final x in n.c) {
      if (x.t == 'r') return x;
      if (x.t == 'hyperlink' || x.t == 'ins' || x.t == 'smartTag') {
        final r = _firstRun(x);
        if (r != null) return r;
      }
    }
    return null;
  }

  _Raw _rawOf(_Para p) {
    final have = p.raw;
    if (have != null) return have;
    final n = p.node!;
    var start = _xml.substring(n.s, n.te);
    if (start.endsWith('/>')) start = '${start.substring(0, start.length - 2)}>';
    final pp = n.first('pPr');
    final ppr = pp == null ? '' : _xml.substring(pp.s, pp.e);
    var rpr = '';
    final fr = _firstRun(n);
    final rp = fr?.first('rPr');
    if (rp != null) rpr = _xml.substring(rp.s, rp.e);
    final r = _Raw(start, ppr, rpr);
    p.raw = r;
    return r;
  }

  String _paraXml(_Raw r, String text) {
    final b = StringBuffer(r.start)..write(r.ppr);
    if (text.isNotEmpty) {
      b.write('<w:r>${r.rpr}');
      final lines = text.replaceAll('\r\n', '\n').split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (i > 0) b.write('<w:br/>');
        final parts = lines[i].split('\t');
        for (var k = 0; k < parts.length; k++) {
          if (k > 0) b.write('<w:tab/>');
          if (parts[k].isNotEmpty) b.write('<w:t xml:space="preserve">${_esc(parts[k])}</w:t>');
        }
      }
      b.write('</w:r>');
    }
    b.write('</w:p>');
    return b.toString();
  }

  void _setText(_Para p, String t) {
    final nt = t.replaceAll('\t', '  ');
    if (nt == p.text) return;
    final xml = _paraXml(_rawOf(p), t);
    final have = p.ed;
    if (have == null) {
      final n = p.node!;
      final ed = _Ed(n.s, n.e, xml);
      p.ed = ed;
      _eds.add(ed);
    } else {
      have.xml = xml;
    }
    p.segs = t.isEmpty ? <_Seg>[] : <_Seg>[_Seg(nt, p.firstFmt)];
    p.text = nt;
    p.edited = true;
    _dirty = true;
  }

  _Para _insertAfter(_Para p) {
    final raw = _rawOf(p);
    final nr = _Raw('<w:p>', raw.ppr, raw.rpr);
    final node = p.node;
    final int pos = node != null ? node.e : p.ed!.s;
    final ed = _Ed(pos, pos, _paraXml(nr, ''));
    var idx = _eds.length;
    if (node == null) {
      idx = _eds.indexOf(p.ed!) + 1;
    } else {
      for (var k = 0; k < _eds.length; k++) {
        if (_eds[k].s == pos && _eds[k].e == pos) {
          idx = k;
          break;
        }
      }
    }
    _eds.insert(idx, ed);
    final np = _Para();
    np.owner = p.owner;
    np.raw = nr;
    np.eff = p.eff;
    np.base = p.base;
    np.firstFmt = p.firstFmt;
    np.label = p.label;
    np.hang = p.hang;
    np.inCell = p.inCell;
    np.ed = ed;
    np.edited = true;
    final i = p.owner.indexOf(p);
    p.owner.insert(i + 1, np);
    _dirty = true;
    return np;
  }

  void _deletePara(_Para p) {
    final canRemove = p.owner.length > 1 && !(p.inCell && identical(p.owner.last, p));
    if (!canRemove) {
      _setText(p, '');
      return;
    }
    final node = p.node;
    if (node == null) {
      _eds.remove(p.ed);
    } else {
      final have = p.ed;
      if (have == null) {
        final ed = _Ed(node.s, node.e, '');
        p.ed = ed;
        _eds.add(ed);
      } else {
        have.xml = '';
      }
    }
    p.owner.remove(p);
    _dirty = true;
  }

  Future<void> _editPara(_Para p) async {
    if (p.hasImg) {
      _snack('Resim içeren paragraf düzenlenemez.');
      return;
    }
    final ctl = TextEditingController(text: p.text.replaceAll('  ', '\t'));
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paragrafı düzenle'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          minLines: 3,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'del'), child: const Text('Sil')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'add'), child: const Text('Altına ekle')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'ok'), child: const Text('Tamam')),
        ],
      ),
    );
    if (!mounted || r == null) return;
    if (r == 'ok') {
      _setText(p, ctl.text);
    } else if (r == 'del') {
      _deletePara(p);
    } else if (r == 'add') {
      _setText(p, ctl.text);
      final np = _insertAfter(p);
      setState(() {});
      if (_finding) _doFind(_findC.text);
      await _editPara(np);
      return;
    }
    if (_finding) {
      _doFind(_findC.text);
    } else {
      setState(() {});
    }
  }

  Uint8List _buildBytes() {
    if (_eds.isEmpty) return widget.bytes;
    final list = <MapEntry<int, _Ed>>[];
    for (var i = 0; i < _eds.length; i++) {
      list.add(MapEntry<int, _Ed>(i, _eds[i]));
    }
    list.sort((a, b) {
      final c = b.value.s.compareTo(a.value.s);
      return c != 0 ? c : b.key.compareTo(a.key);
    });
    var x = _xml;
    for (final en in list) {
      final d = en.value;
      x = x.substring(0, d.s) + d.xml + x.substring(d.e);
    }
    final files = Map<String, Uint8List>.from(_files!);
    files['word/document.xml'] = Uint8List.fromList(utf8.encode(x));
    return DocxUtils.writeZip(files);
  }

  Future<void> _save() async {
    try {
      final bytes = _buildBytes();
      File f;
      final have = _savedAs;
      if (have != null) {
        f = have;
      } else {
        final dir = widget.file?.parent ?? await PdfService.getSavedPdfsDir();
        f = File('${dir.path}/$_base (düzenlendi).docx');
      }
      await f.writeAsBytes(bytes);
      _savedAs = f;
      if (mounted) setState(() => _dirty = false);
      _snack('Kaydedildi: ${f.path.split('/').last}');
    } catch (e) {
      _snack('Kaydedilemedi: $e');
    }
  }

  Future<void> _share() async {
    try {
      await PdfService.sharePdf(_buildBytes(), '$_base.docx');
    } catch (e) {
      _snack('Paylaşılamadı: $e');
    }
  }

  void _plain(_Block b, StringBuffer o) {
    if (b is _Para) {
      o.writeln(b.text.replaceAll('  ', '\t'));
      for (final e in b.extra) {
        _plain(e, o);
      }
    } else if (b is _Tbl) {
      for (final r in b.rows) {
        final cells = <String>[];
        for (final cl in r.cells) {
          final sb = StringBuffer();
          for (final x in cl.blocks) {
            _plain(x, sb);
          }
          cells.add(sb.toString().trim().replaceAll('\n', ' '));
        }
        o.writeln(cells.join('\t'));
      }
    }
  }

  String _allText() {
    final o = StringBuffer();
    for (final b in _doc!.blocks) {
      _plain(b, o);
    }
    return o.toString().trim();
  }

  Future<void> _toPdf() async {
    try {
      final pdf = await PdfService.createPdfFromText(title: '', body: _allText());
      final title = '$_base.pdf';
      final saved = await PdfService.saveBytesToLibrary(pdf, title);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: pdf, title: title, sourceFile: saved)),
      );
    } catch (e) {
      _snack('PDF\'e çevrilemedi: $e');
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Değişiklikler kaydedilsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: const Text('Kaydetme')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'yes'), child: const Text('Kaydet')),
        ],
      ),
    );
    if (r == 'yes') {
      await _save();
      return !_dirty;
    }
    return r == 'no';
  }

  // ---------------- arayuz ----------------

  void _tools() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Row(
                  children: [
                    const Expanded(child: Text('Yazı boyutu', style: TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _zoom = (_zoom - 0.1).clamp(0.5, 4.0).toDouble());
                      },
                    ),
                    Text('${(_zoom * 100).round()}%'),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _zoom = (_zoom + 0.1).clamp(0.5, 4.0).toDouble());
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    const Expanded(child: Text('Okuma teması', style: TextStyle(fontWeight: FontWeight.w700))),
                    for (final e in const <MapEntry<int, String>>[MapEntry(0, 'Beyaz'), MapEntry(1, 'Kâğıt'), MapEntry(2, 'Koyu')])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _theme == e.key,
                          onSelected: (_) {
                            Navigator.pop(ctx);
                            setState(() => _theme = e.key);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Metni kopyala'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: _allText()));
                  _snack('Metin kopyalandı.');
                },
              ),
              ListTile(
                leading: const Icon(Icons.save_alt_rounded),
                title: const Text('Kopya olarak kaydet'),
                onTap: () {
                  Navigator.pop(ctx);
                  _save();
                },
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Paylaş'),
                onTap: () {
                  Navigator.pop(ctx);
                  _share();
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded),
                title: const Text('PDF\'e çevir (metin)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _toPdf();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pillItem(IconData ic, String label, VoidCallback onTap, {bool hot = false}) {
    final col = hot ? AppTheme.accent(context) : AppTheme.text(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ic, color: col, size: 24),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: col, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _findBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _findC,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Belgede ara',
                isDense: true,
                border: InputBorder.none,
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: _doFind,
              onSubmitted: (_) => _goto(_cur + 1),
            ),
          ),
          Text(_matches.isEmpty ? '0/0' : '${_cur + 1}/${_matches.length}', style: TextStyle(color: AppTheme.sub(context))),
          IconButton(icon: const Icon(Icons.keyboard_arrow_up_rounded), onPressed: () => _goto(_cur - 1)),
          IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: () => _goto(_cur + 1)),
          IconButton(icon: const Icon(Icons.close_rounded), onPressed: _toggleFind),
        ],
      ),
    );
  }

  Widget _banner() {
    return Container(
      width: double.infinity,
      color: AppTheme.accentSoft(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, color: AppTheme.accent(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Düzenleme açık: değiştirmek için bir paragrafa dokun.',
              style: TextStyle(color: AppTheme.text(context), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  double _dist() {
    if (_pts.length < 2) return 0;
    final v = _pts.values.toList();
    return (v[0] - v[1]).distance;
  }

  Widget _content(_Doc doc, BoxConstraints cons) {
    final vw = cons.maxWidth;
    double px, w, padL, padR;
    if (_mode == 0) {
      px = 1.15 * _zoom;
      w = vw;
      padL = 16;
      padR = 16;
    } else {
      px = (vw - 12) / doc.pgW * _zoom;
      w = doc.pgW * px;
      padL = doc.mL * px;
      padR = doc.mR * px;
    }
    final inner = math.max(60.0, w - padL - padR);
    _lastPx = px;
    _lastW = inner;
    final c = _Ctx(px, inner, _theme, _inkCols[_theme]);
    final blocks = doc.blocks;
    final list = ListView.builder(
      controller: _sc,
      physics: _pts.length >= 2 ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(padL, _mode == 0 ? 12 : 36 * px, padR, 130),
      itemCount: blocks.length,
      itemBuilder: (ctx, i) => _blockW(blocks[i], c),
    );
    Widget page = _edit ? list : SelectionArea(child: list);
    if (_mode == 0) {
      page = ColoredBox(color: _pageCols[_theme], child: page);
    } else {
      page = Container(width: w, color: _pageCols[_theme], child: page);
      if (w + 12 > vw) {
        page = SingleChildScrollView(scrollDirection: Axis.horizontal, child: page);
      } else {
        page = Center(child: page);
      }
    }
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: page,
    );
  }

  Widget _bodyW() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Word açılamadı: $_error', style: TextStyle(color: AppTheme.sub(context))),
        ),
      );
    }
    final doc = _doc;
    if (doc == null) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        if (_edit) _banner(),
        if (_finding) _findBar(),
        Expanded(
          child: LayoutBuilder(
            builder: (ctx, cons) => Stack(
              children: [
                Positioned.fill(
                  child: Listener(
                    onPointerDown: (e) {
                      _pts[e.pointer] = e.position;
                      if (_pts.length == 2) {
                        _pinch0 = _dist();
                        _zoom0 = _zoom;
                        setState(() {});
                      }
                    },
                    onPointerMove: (e) {
                      if (!_pts.containsKey(e.pointer)) return;
                      _pts[e.pointer] = e.position;
                      if (_pts.length == 2 && _pinch0 > 0) {
                        final z = (_zoom0 * _dist() / _pinch0).clamp(0.5, 4.0).toDouble();
                        if ((z - _zoom).abs() > 0.01) setState(() => _zoom = z);
                      }
                    },
                    onPointerUp: (e) {
                      _pts.remove(e.pointer);
                      if (_pts.length < 2) setState(() {});
                    },
                    onPointerCancel: (e) {
                      _pts.remove(e.pointer);
                      if (_pts.length < 2) setState(() {});
                    },
                    child: _content(doc, cons),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 10 + MediaQuery.of(context).padding.bottom,
                  child: Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.card(context),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: AppTheme.line(context)),
                      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, 8))],
                    ),
                    child: Row(
                      children: [
                        _pillItem(Icons.edit_outlined, 'Düzenle', () => setState(() => _edit = !_edit), hot: _edit),
                        _pillItem(Icons.search_rounded, 'Bul', _toggleFind, hot: _finding),
                        _pillItem(_mode == 0 ? Icons.smartphone_rounded : Icons.description_outlined, _mode == 0 ? 'Mobil' : 'Sayfa',
                            () => setState(() => _mode = _mode == 0 ? 1 : 0)),
                        _pillItem(Icons.apps_rounded, 'Araçlar', _tools),
                        _pillItem(Icons.save_outlined, 'Kaydet', _save, hot: _dirty),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        appBar: AppBar(
          title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
          actions: [IconButton(icon: const Icon(Icons.search_rounded), onPressed: _toggleFind)],
        ),
        body: _bodyW(),
      ),
    );
  }
}
