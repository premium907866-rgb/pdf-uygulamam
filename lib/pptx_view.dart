import 'widget_pdf.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'docx_utils.dart';

// ===================== model =====================

class _PRun {
  final String t;
  final double? sz;
  final bool b, i, u;
  final Color? c;
  _PRun(this.t, {this.sz, this.b = false, this.i = false, this.u = false, this.c});
}

class _PPara {
  final List<_PRun> runs;
  final TextAlign align;
  final bool bullet;
  final double marL; // EMU
  _PPara(this.runs, this.align, this.bullet, this.marL);
  String get text => runs.map((r) => r.t).join();
}

class _PCell {
  final String text;
  final Color? fill;
  final double sz;
  final bool bold;
  final Color? color;
  _PCell(this.text, this.fill, this.sz, this.bold, this.color);
}

class _PShape {
  double x = 0, y = 0, w = 0, h = 0, rot = 0;
  String geom = 'rect';
  Color? fill, line;
  double lineW = 0;
  List<_PPara> paras = <_PPara>[];
  String anchor = 't';
  double fscale = 1;
  double defSz = 18;
  bool bulletDefault = false;
  Uint8List? img;
  List<List<_PCell>>? table;
  List<double> cols = <double>[];
  List<double> rows = <double>[];
  bool isLine = false;
  bool flipH = false, flipV = false;
}

// Sunudaki sekil grubu: metindeki araligi ve alt sekilleri slayta tasiyan donusum.
class _PGroup {
  final int start;
  int end = 0;
  double ox = 0, oy = 0, cx = 0, cy = 0, sx = 1, sy = 1;
  _PGroup(this.start);
}

// Baslangic sirasina gore doner (icteki grup listede daha sonradir).
List<_PGroup> _groups(String xml) {
  final out = <_PGroup>[];
  final open = <_PGroup>[];
  for (final m in RegExp(r'<p:grpSp>|</p:grpSp>').allMatches(xml)) {
    if (m.group(0) == '<p:grpSp>') {
      final g = _PGroup(m.start);
      final pr = RegExp(r'<p:grpSpPr\b[^>]*?(?:/>|>(.*?)</p:grpSpPr>)', dotAll: true).matchAsPrefix(xml, xml.indexOf('<p:grpSpPr', m.end).clamp(0, xml.length).toInt())?.group(1) ?? '';
      List<double>? pair(String tag, String a, String b) {
        final t = RegExp('<a:$tag $a="(-?\\d+)" $b="(-?\\d+)"').firstMatch(pr);
        return t == null ? null : [double.parse(t.group(1)!), double.parse(t.group(2)!)];
      }

      final off = pair('off', 'x', 'y');
      final ext = pair('ext', 'cx', 'cy');
      final cOff = pair('chOff', 'x', 'y');
      final cExt = pair('chExt', 'cx', 'cy');
      if (off != null && ext != null && cOff != null && cExt != null) {
        g.ox = off[0];
        g.oy = off[1];
        g.cx = cOff[0];
        g.cy = cOff[1];
        if (cExt[0] != 0) g.sx = ext[0] / cExt[0];
        if (cExt[1] != 0) g.sy = ext[1] / cExt[1];
      }
      out.add(g);
      open.add(g);
    } else if (open.isNotEmpty) {
      open.removeLast().end = m.start;
    }
  }
  return out;
}

class _PSlide {
  Color bg = Colors.white;
  final List<_PShape> shapes = <_PShape>[];
  String notes = '';
  String get text {
    final b = StringBuffer();
    for (final s in shapes) {
      for (final p in s.paras) {
        final t = p.text.trim();
        if (t.isNotEmpty) b.writeln(t);
      }
      final tb = s.table;
      if (tb != null) {
        for (final r in tb) {
          b.writeln(r.map((c) => c.text).join('  |  '));
        }
      }
    }
    return b.toString().trim();
  }
}

class _PDeck {
  final double w, h;
  final List<_PSlide> slides;
  _PDeck(this.w, this.h, this.slides);
}

// ===================== parser =====================

String _un(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

String? _at(String tag, String name) {
  final m = RegExp('(?:^|\\s)$name="([^"]*)"').firstMatch(tag);
  return m?.group(1);
}

Color? _hex(String? v) {
  if (v == null || v.length != 6) return null;
  final n = int.tryParse(v, radix: 16);
  return n == null ? null : Color(0xFF000000 | n);
}

Color? _clrIn(String frag, Map<String, Color> th) {
  final m = RegExp(r'<a:(srgbClr|schemeClr|sysClr|prstClr)\b([^>]*?)(?:/>|>(.*?)</a:\1>)', dotAll: true).firstMatch(frag);
  if (m == null) return null;
  final kind = m.group(1)!;
  final attrs = m.group(2) ?? '';
  final inner = m.group(3) ?? '';
  Color? c;
  if (kind == 'srgbClr') {
    c = _hex(_at(attrs, 'val'));
  } else if (kind == 'sysClr') {
    c = _hex(_at(attrs, 'lastClr'));
  } else if (kind == 'schemeClr') {
    var v = _at(attrs, 'val') ?? '';
    v = const <String, String>{'tx1': 'dk1', 'bg1': 'lt1', 'tx2': 'dk2', 'bg2': 'lt2'}[v] ?? v;
    c = th[v];
  } else {
    final v = _at(attrs, 'val');
    c = v == 'white' ? Colors.white : (v == 'black' ? Colors.black : null);
  }
  if (c == null) return null;
  final lm = RegExp(r'<a:lumMod val="(\d+)"').firstMatch(inner);
  final lo = RegExp(r'<a:lumOff val="(\d+)"').firstMatch(inner);
  if (lm != null || lo != null) {
    final hsl = HSLColor.fromColor(c);
    final l = hsl.lightness * (lm != null ? int.parse(lm.group(1)!) / 100000 : 1.0) + (lo != null ? int.parse(lo.group(1)!) / 100000 : 0.0);
    c = hsl.withLightness(l.clamp(0.0, 1.0)).toColor();
  }
  final al = RegExp(r'<a:alpha val="(\d+)"').firstMatch(inner);
  if (al != null) c = c.withValues(alpha: int.parse(al.group(1)!) / 100000);
  return c;
}

String _resolve(String base, String t) {
  if (t.startsWith('/')) return t.substring(1);
  final parts = base.split('/')..removeLast();
  for (final p in t.split('/')) {
    if (p == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (p != '.' && p.isNotEmpty) {
      parts.add(p);
    }
  }
  return parts.join('/');
}

class _PptxParser {
  final Map<String, Uint8List> files;
  _PptxParser(this.files);
  Map<String, Color> th = <String, Color>{};

  String? _s(String? p) => (p == null || files[p] == null) ? null : utf8.decode(files[p]!, allowMalformed: true);

  // id -> [type, hedef]
  Map<String, List<String>> _rels(String part) {
    final i = part.lastIndexOf('/');
    final rp = '${part.substring(0, i + 1)}_rels/${part.substring(i + 1)}.rels';
    final x = _s(rp);
    final out = <String, List<String>>{};
    if (x == null) return out;
    for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(x)) {
      final t = m.group(0)!;
      final id = _at(t, 'Id');
      final ty = _at(t, 'Type') ?? '';
      final tg = _at(t, 'Target');
      if (id == null || tg == null) continue;
      out[id] = <String>[ty, _resolve(part, tg)];
    }
    return out;
  }

  String? _relOfType(Map<String, List<String>> r, String type) {
    for (final v in r.values) {
      if (v[0].endsWith('/$type')) return v[1];
    }
    return null;
  }

  void _theme() {
    String? tp;
    for (final k in files.keys) {
      if (k.startsWith('ppt/theme/theme') && k.endsWith('.xml')) {
        tp = k;
        break;
      }
    }
    final x = _s(tp);
    th = <String, Color>{};
    if (x == null) return;
    for (final n in <String>['dk1', 'lt1', 'dk2', 'lt2', 'accent1', 'accent2', 'accent3', 'accent4', 'accent5', 'accent6', 'hlink']) {
      final m = RegExp('<a:$n>(.*?)</a:$n>', dotAll: true).firstMatch(x);
      if (m == null) continue;
      final c = _clrIn(m.group(1)!, th);
      if (c != null) th[n] = c;
    }
  }

  List<double>? _xfrm(String xml) {
    final m = RegExp(r'<a:off x="(-?\d+)" y="(-?\d+)"\s*/>\s*<a:ext cx="(\d+)" cy="(\d+)"').firstMatch(xml);
    if (m == null) return null;
    return <double>[for (var i = 1; i <= 4; i++) double.parse(m.group(i)!)];
  }

  List<double>? _phPos(String? xml, String? type, String? idx) {
    if (xml == null) return null;
    String norm(String? t) => (t == 'ctrTitle') ? 'title' : (t ?? 'body');
    for (final m in RegExp(r'<p:sp>.*?</p:sp>', dotAll: true).allMatches(xml)) {
      final b = m.group(0)!;
      final ph = RegExp(r'<p:ph\b([^>]*?)/?>').firstMatch(b);
      if (ph == null) continue;
      final t = _at(ph.group(1)!, 'type');
      final i = _at(ph.group(1)!, 'idx');
      final ok = idx != null ? (i == idx) : (i == null && norm(t) == norm(type));
      if (!ok) continue;
      final p = _xfrm(b);
      if (p != null) return p;
    }
    return null;
  }

  Color? _bg(String? xml) {
    if (xml == null) return null;
    final m = RegExp(r'<p:bg>(.*?)</p:bg>', dotAll: true).firstMatch(xml);
    if (m == null) return null;
    return _clrIn(m.group(1)!, th);
  }

  _PDeck parse() {
    final pres = _s('ppt/presentation.xml');
    if (pres == null) throw const FormatException('Ge\u00e7erli bir PowerPoint (.pptx) dosyas\u0131 de\u011fil.');
    final sz = RegExp(r'<p:sldSz cx="(\d+)" cy="(\d+)"').firstMatch(pres);
    final w = sz != null ? double.parse(sz.group(1)!) : 9144000.0;
    final h = sz != null ? double.parse(sz.group(2)!) : 5143500.0;
    _theme();
    final prels = _rels('ppt/presentation.xml');
    final slides = <_PSlide>[];
    for (final m in RegExp(r'<p:sldId\b[^>]*>').allMatches(pres)) {
      final rid = _at(m.group(0)!.replaceAll('r:id', 'rid'), 'rid');
      final sp = rid == null ? null : prels[rid]?[1];
      final sx = _s(sp);
      if (sp == null || sx == null) continue;
      try {
        slides.add(_slide(sp, sx));
      } catch (_) {
        slides.add(_PSlide());
      }
    }
    return _PDeck(w, h, slides);
  }

  _PSlide _slide(String path, String xml) {
    final rels = _rels(path);
    final lp = _relOfType(rels, 'slideLayout');
    final lx = _s(lp);
    final lrels = lp == null ? <String, List<String>>{} : _rels(lp);
    final mp = _relOfType(lrels, 'slideMaster');
    final mx = _s(mp);
    final s = _PSlide();
    s.bg = _bg(xml) ?? _bg(lx) ?? _bg(mx) ?? Colors.white;
    final dark = s.bg.computeLuminance() < 0.35;
    final defText = dark ? Colors.white : (th['dk1'] ?? Colors.black);
    final re = RegExp(r'<p:(sp|pic|graphicFrame|cxnSp)>(.*?)</p:\1>', dotAll: true);
    final groups = _groups(xml);
    for (final m in re.allMatches(xml)) {
      final kind = m.group(1)!;
      final body = m.group(2)!;
      try {
        final sh = _shape(kind, body, rels, lx, mx, defText);
        if (sh != null) {
          // Gruptaki sekillerin konumu grubun kendi eksenindedir; icten disa cevrilir.
          for (final g in groups.reversed) {
            if (m.start <= g.start || m.start >= g.end) continue;
            sh.x = g.ox + (sh.x - g.cx) * g.sx;
            sh.y = g.oy + (sh.y - g.cy) * g.sy;
            sh.w *= g.sx;
            sh.h *= g.sy;
          }
          s.shapes.add(sh);
        }
      } catch (_) {}
    }
    // konusmaci notlari
    final np = _relOfType(rels, 'notesSlide');
    final nx = _s(np);
    if (nx != null) {
      final nb = StringBuffer();
      for (final m in RegExp(r'<p:sp>.*?</p:sp>', dotAll: true).allMatches(nx)) {
        final b = m.group(0)!;
        final ph = RegExp(r'<p:ph\b([^>]*?)/?>').firstMatch(b);
        if (ph == null || _at(ph.group(1)!, 'type') != 'body') continue;
        for (final p in _paras(b, defText, false)) {
          if (p.text.trim().isNotEmpty) nb.writeln(p.text);
        }
      }
      s.notes = nb.toString().trim();
    }
    return s;
  }

  _PShape? _shape(String kind, String b, Map<String, List<String>> rels, String? lx, String? mx, Color defText) {
    final sh = _PShape();
    final ph = RegExp(r'<p:ph\b([^>]*?)/?>').firstMatch(b);
    String? phType, phIdx;
    if (ph != null) {
      phType = _at(ph.group(1)!, 'type');
      phIdx = _at(ph.group(1)!, 'idx');
    }
    var pos = _xfrm(b);
    if (pos == null && ph != null) {
      pos = _phPos(lx, phType, phIdx) ?? _phPos(mx, phType, phIdx);
    }
    if (pos == null) return null;
    sh.x = pos[0];
    sh.y = pos[1];
    sh.w = pos[2];
    sh.h = pos[3];
    final xf = RegExp(r'<a:xfrm\b([^>]*)>').firstMatch(b);
    if (xf != null) {
      sh.flipH = _at(xf.group(1)!, 'flipH') == '1';
      sh.flipV = _at(xf.group(1)!, 'flipV') == '1';
      final r = _at(xf.group(1)!, 'rot');
      if (r != null) sh.rot = (int.tryParse(r) ?? 0) / 60000.0;
    }
    if (kind == 'pic') {
      final id = RegExp(r'<a:blip\b[^>]*r:embed="([^"]+)"').firstMatch(b)?.group(1);
      final path = id == null ? null : rels[id]?[1];
      if (path != null) sh.img = files[path];
      return sh.img == null ? null : sh;
    }
    if (kind == 'graphicFrame') {
      _table(sh, b);
      return sh.table == null ? null : sh;
    }
    final geom = RegExp(r'<a:prstGeom prst="(\w+)"').firstMatch(b)?.group(1);
    sh.geom = geom ?? 'rect';
    final spPr = RegExp(r'<p:spPr>(.*?)</p:spPr>', dotAll: true).firstMatch(b)?.group(1) ?? '';
    final lnM = RegExp(r'<a:ln\b([^>]*)>(.*?)</a:ln>', dotAll: true).firstMatch(spPr);
    final noLn = lnM != null && lnM.group(2)!.contains('<a:noFill');
    if (lnM != null && !noLn) {
      sh.line = _clrIn(lnM.group(2)!, th);
      sh.lineW = (int.tryParse(_at(lnM.group(1)!, 'w') ?? '') ?? 12700).toDouble();
    }
    final fillPart = lnM == null ? spPr : spPr.replaceFirst(lnM.group(0)!, '');
    if (!fillPart.contains('<a:noFill')) {
      sh.fill = _clrIn(fillPart, th);
    }
    if (kind == 'cxnSp' || sh.geom == 'line' || sh.geom == 'straightConnector1') {
      sh.isLine = true;
      sh.line ??= defText;
      if (sh.lineW == 0) sh.lineW = 12700;
      return sh;
    }
    final isTitle = phType == 'title' || phType == 'ctrTitle';
    sh.defSz = phType == 'ctrTitle' ? 40 : (isTitle ? 32 : (phType == 'subTitle' ? 20 : 18));
    sh.bulletDefault = ph != null && !isTitle && phType != 'subTitle' && phType != 'sldNum' && phType != 'dt' && phType != 'ftr';
    final tb = RegExp(r'<p:txBody>(.*?)</p:txBody>', dotAll: true).firstMatch(b)?.group(1);
    if (tb != null) {
      final bp = RegExp(r'<a:bodyPr\b([^>]*)').firstMatch(tb)?.group(1) ?? '';
      sh.anchor = _at(bp, 'anchor') ?? (isTitle ? 'ctr' : 't');
      final fs = RegExp(r'<a:normAutofit\b[^>]*fontScale="(\d+)"').firstMatch(tb)?.group(1);
      if (fs != null) sh.fscale = int.parse(fs) / 100000;
      sh.paras = _paras(tb, defText, sh.bulletDefault);
    }
    if (sh.paras.every((p) => p.text.trim().isEmpty) && sh.fill == null && sh.line == null) return null;
    return sh;
  }

  List<_PPara> _paras(String tb, Color defText, bool bulletDef) {
    final out = <_PPara>[];
    for (final pm in RegExp(r'<a:p>(.*?)</a:p>', dotAll: true).allMatches(tb)) {
      final pb = pm.group(1)!;
      final pp = RegExp(r'<a:pPr\b([^>]*?)(?:/>|>(.*?)</a:pPr>)', dotAll: true).firstMatch(pb);
      var align = TextAlign.left;
      var bullet = bulletDef;
      var marL = 0.0;
      if (pp != null) {
        final a = _at(pp.group(1)!, 'algn');
        if (a == 'ctr') align = TextAlign.center;
        if (a == 'r') align = TextAlign.right;
        if (a == 'just') align = TextAlign.justify;
        marL = (int.tryParse(_at(pp.group(1)!, 'marL') ?? '') ?? 0).toDouble();
        final lvl = int.tryParse(_at(pp.group(1)!, 'lvl') ?? '') ?? 0;
        if (marL == 0 && lvl > 0) marL = lvl * 342900.0;
        final inner = pp.group(2) ?? '';
        if (inner.contains('<a:buNone')) bullet = false;
        if (inner.contains('<a:buChar') || inner.contains('<a:buAutoNum')) bullet = true;
      }
      final runs = <_PRun>[];
      final rr = RegExp(r'<a:r>(.*?)</a:r>|<a:fld\b[^>]*>(.*?)</a:fld>|<a:br\b[^>]*>', dotAll: true);
      for (final r in rr.allMatches(pb)) {
        final g = r.group(0)!;
        if (g.startsWith('<a:br')) {
          runs.add(_PRun('\n'));
          continue;
        }
        final rb = r.group(1) ?? r.group(2) ?? '';
        final t = RegExp(r'<a:t>(.*?)</a:t>', dotAll: true).firstMatch(rb)?.group(1);
        if (t == null || t.isEmpty) continue;
        final rp = RegExp(r'<a:rPr\b([^>]*?)(?:/>|>(.*?)</a:rPr>)', dotAll: true).firstMatch(rb);
        double? sz;
        var bo = false, it = false, un = false;
        Color? c;
        if (rp != null) {
          final s = int.tryParse(_at(rp.group(1)!, 'sz') ?? '');
          if (s != null) sz = s / 100.0;
          bo = _at(rp.group(1)!, 'b') == '1';
          it = _at(rp.group(1)!, 'i') == '1';
          final u = _at(rp.group(1)!, 'u');
          un = u != null && u != 'none';
          final inner = rp.group(2);
          if (inner != null) {
            final sf = RegExp(r'<a:solidFill>(.*?)</a:solidFill>', dotAll: true).firstMatch(inner);
            if (sf != null) c = _clrIn(sf.group(1)!, th);
          }
        }
        runs.add(_PRun(_un(t), sz: sz, b: bo, i: it, u: un, c: c ?? defText));
      }
      out.add(_PPara(runs, align, bullet && runs.isNotEmpty, marL));
    }
    return out;
  }

  void _table(_PShape sh, String b) {
    final tbl = RegExp(r'<a:tbl>(.*?)</a:tbl>', dotAll: true).firstMatch(b)?.group(1);
    if (tbl == null) return;
    final headFirst = RegExp(r'<a:tblPr\b[^>]*firstRow="1"').hasMatch(tbl);
    sh.cols = <double>[for (final m in RegExp(r'<a:gridCol w="(\d+)"').allMatches(tbl)) double.parse(m.group(1)!)];
    final rows = <List<_PCell>>[];
    var ri = 0;
    for (final rm in RegExp(r'<a:tr\b([^>]*)>(.*?)</a:tr>', dotAll: true).allMatches(tbl)) {
      sh.rows.add((int.tryParse(_at(rm.group(1)!, 'h') ?? '') ?? 370840).toDouble());
      final cells = <_PCell>[];
      for (final cm in RegExp(r'<a:tc\b[^>]*>(.*?)</a:tc>', dotAll: true).allMatches(rm.group(2)!)) {
        final cb = cm.group(1)!;
        final ps = _paras(cb, Colors.black, false);
        final text = ps.map((p) => p.text).where((t) => t.isNotEmpty).join('\n');
        double sz = 14;
        var bold = headFirst && ri == 0;
        Color? col;
        for (final p in ps) {
          for (final r in p.runs) {
            if (r.sz != null) {
              sz = r.sz!;
            }
            if (r.b) bold = true;
            col = r.c;
          }
        }
        Color? fill;
        final tcPr = RegExp(r'<a:tcPr\b[^>]*?(?:/>|>(.*?)</a:tcPr>)', dotAll: true).firstMatch(cb)?.group(1);
        if (tcPr != null && !tcPr.contains('<a:noFill')) {
          final sf = RegExp(r'<a:solidFill>(.*?)</a:solidFill>', dotAll: true).firstMatch(tcPr);
          if (sf != null) fill = _clrIn(sf.group(1)!, th);
        }
        if (fill == null && headFirst && ri == 0) {
          fill = th['accent1'];
          col = Colors.white;
        }
        cells.add(_PCell(text, fill, sz, bold, col));
      }
      rows.add(cells);
      ri++;
    }
    if (rows.isNotEmpty) sh.table = rows;
  }
}

// ===================== arayuz =====================

class _DiagPainter extends CustomPainter {
  final Color color;
  final double width;
  final bool rising; // sol alttan sag uste
  _DiagPainter(this.color, this.width, this.rising);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = width;
    canvas.drawLine(Offset(0, rising ? size.height : 0), Offset(size.width, rising ? 0 : size.height), p);
  }

  @override
  bool shouldRepaint(covariant _DiagPainter old) => old.color != color || old.width != width || old.rising != rising;
}

class _SlideView extends StatelessWidget {
  final _PSlide slide;
  final _PDeck deck;
  final double width;
  const _SlideView({required this.slide, required this.deck, required this.width});

  @override
  Widget build(BuildContext context) {
    final k = width / deck.w; // px / EMU
    final height = width * deck.h / deck.w;
    return SizedBox(
      width: width,
      height: height,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: <Widget>[
            Positioned.fill(child: ColoredBox(color: slide.bg)),
            for (final s in slide.shapes) _shape(s, k),
          ],
        ),
      ),
    );
  }

  Widget _shape(_PShape s, double k) {
    final px = 12700 * k; // 1pt
    Widget inner;
    if (s.isLine) {
      final th = (s.lineW * k).clamp(1.0, 20.0);
      // Capraz cizgi: dolu kutu yerine kosegen cizilir.
      if (s.w * k > th * 2 && s.h * k > th * 2) {
        Widget line = CustomPaint(painter: _DiagPainter(s.line ?? Colors.black, th.toDouble(), s.flipH != s.flipV));
        if (s.rot != 0) line = Transform.rotate(angle: s.rot * 3.14159265 / 180, child: line);
        return Positioned(left: s.x * k, top: s.y * k, width: s.w * k, height: s.h * k, child: line);
      }
      return Positioned(
        left: s.x * k,
        top: s.y * k,
        width: s.w * k < th ? th : s.w * k,
        height: s.h * k < th ? th : s.h * k,
        child: ColoredBox(color: s.line ?? Colors.black),
      );
    }
    if (s.img != null) {
      inner = Image.memory(s.img!, fit: BoxFit.fill, gaplessPlayback: true, errorBuilder: (_, __, ___) => const SizedBox.shrink());
    } else if (s.table != null) {
      inner = _tableW(s, k);
    } else {
      inner = _textBox(s, px);
    }
    final ell = s.geom == 'ellipse';
    final rr = s.geom == 'roundRect';
    final dec = (s.img == null && s.table == null)
        ? BoxDecoration(
            color: s.fill,
            shape: ell ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: (rr && !ell) ? BorderRadius.circular((s.w < s.h ? s.w : s.h) * k * 0.16) : null,
            border: s.line != null ? Border.all(color: s.line!, width: (s.lineW * k).clamp(0.5, 12.0)) : null,
          )
        : null;
    Widget w = Container(decoration: dec, child: inner);
    if (s.rot != 0) w = Transform.rotate(angle: s.rot * 3.14159265 / 180, child: w);
    return Positioned(left: s.x * k, top: s.y * k, width: s.w * k, height: s.h * k, child: w);
  }

  Widget _textBox(_PShape s, double px) {
    if (s.paras.isEmpty) return const SizedBox.shrink();
    Alignment al = Alignment.topCenter;
    if (s.anchor == 'ctr') al = Alignment.center;
    if (s.anchor == 'b') al = Alignment.bottomCenter;
    final kids = <Widget>[];
    for (final p in s.paras) {
      final spans = <InlineSpan>[];
      if (p.bullet) {
        final c = p.runs.isNotEmpty ? p.runs.first.c : null;
        spans.add(TextSpan(text: '\u2022  ', style: TextStyle(color: c)));
      }
      for (final r in p.runs) {
        final sz = (r.sz ?? s.defSz) * s.fscale;
        spans.add(TextSpan(
          text: r.t,
          style: TextStyle(
            fontSize: (sz * px).clamp(2.0, 400.0),
            fontWeight: r.b ? FontWeight.bold : FontWeight.normal,
            fontStyle: r.i ? FontStyle.italic : FontStyle.normal,
            decoration: r.u ? TextDecoration.underline : TextDecoration.none,
            color: r.c,
            height: 1.15,
          ),
        ));
      }
      if (spans.isEmpty) {
        kids.add(SizedBox(height: s.defSz * s.fscale * px * 1.15));
        continue;
      }
      final ind = p.marL > 0 ? p.marL * (px / 12700) : (p.bullet ? 0.0 : 0.0);
      kids.add(Padding(
        padding: EdgeInsets.only(left: ind),
        child: SizedBox(
          width: double.infinity,
          child: Text.rich(TextSpan(children: spans), textAlign: p.align),
        ),
      ));
    }
    final pad = EdgeInsets.symmetric(horizontal: 91440 * (px / 12700), vertical: 45720 * (px / 12700));
    return ClipRect(
      child: Padding(
        padding: pad,
        child: OverflowBox(
          alignment: al,
          minHeight: 0,
          maxHeight: double.infinity,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: kids),
        ),
      ),
    );
  }

  Widget _tableW(_PShape s, double k) {
    final tb = s.table!;
    final px = 12700 * k;
    final totalW = s.cols.isEmpty ? s.w : s.cols.fold<double>(0, (a, b) => a + b);
    return Column(
      children: <Widget>[
        for (var r = 0; r < tb.length; r++)
          SizedBox(
            height: (r < s.rows.length ? s.rows[r] : 370840) * k,
            child: Row(
              children: <Widget>[
                for (var c = 0; c < tb[r].length; c++)
                  SizedBox(
                    width: (c < s.cols.length ? s.cols[c] : totalW / tb[r].length) * k * (s.w / totalW),
                    height: double.infinity,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: tb[r][c].fill, border: Border.all(color: const Color(0x33808080), width: 0.5)),
                      child: ClipRect(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4 * px, vertical: 2 * px),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              tb[r][c].text,
                              maxLines: 6,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: (tb[r][c].sz * px).clamp(2.0, 200.0),
                                fontWeight: tb[r][c].bold ? FontWeight.bold : FontWeight.normal,
                                color: tb[r][c].color ?? Colors.black,
                                height: 1.1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class PptxViewScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final File? file;
  const PptxViewScreen({super.key, required this.bytes, required this.name, this.file});

  @override
  State<PptxViewScreen> createState() => _PptxViewScreenState();
}

class _PptxViewScreenState extends State<PptxViewScreen> {
  _PDeck? _deck;
  String? _err;
  bool _textMode = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 60), _load);
  }

  void _load() {
    try {
      final files = DocxUtils.readZip(widget.bytes);
      final d = _PptxParser(files).parse();
      if (!mounted) return;
      setState(() => _deck = d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _err = '$e');
    }
  }

  String _allText() {
    final b = StringBuffer();
    final d = _deck;
    if (d == null) return '';
    for (var i = 0; i < d.slides.length; i++) {
      b.writeln('--- Slayt ${i + 1} ---');
      b.writeln(d.slides[i].text);
      if (d.slides[i].notes.isNotEmpty) b.writeln('Not: ${d.slides[i].notes}');
      b.writeln();
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final d = _deck;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.name, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          if (d != null && d.slides.isNotEmpty)
            IconButton(
              tooltip: 'Slayt gösterisi',
              icon: const Icon(Icons.play_circle_outline_rounded),
              onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => _FullSlides(deck: d, start: 0, autoPlay: false))),
            ),
          if (d != null)
            IconButton(
              tooltip: _textMode ? 'Slaytlar' : 'Metin ve notlar',
              icon: Icon(_textMode ? Icons.slideshow : Icons.notes),
              onPressed: () => setState(() => _textMode = !_textMode),
            ),
          if (d != null)
            IconButton(
              tooltip: 'Metni kopyala',
              icon: const Icon(Icons.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: _allText()));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('T\u00fcm metin kopyaland\u0131.')));
              },
            ),
        ],
      ),
      body: _err != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('A\u00e7\u0131lamad\u0131: $_err', textAlign: TextAlign.center)))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : d.slides.isEmpty
                  ? const Center(child: Text('Bu sunuda slayt yok.'))
                  : (_textMode ? _textList(d) : _slideList(d)),
    );
  }

  Widget _slideList(_PDeck d) {
    return LayoutBuilder(builder: (ctx, c) {
      final w = c.maxWidth - 24;
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: d.slides.length,
        itemBuilder: (ctx, i) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(padding: const EdgeInsets.only(bottom: 4, left: 2), child: Text('Slayt ${i + 1} / ${d.slides.length}', style: const TextStyle(fontSize: 12))),
              GestureDetector(
                onTap: () => Navigator.push(ctx, MaterialPageRoute<void>(builder: (_) => _FullSlides(deck: d, start: i))),
                child: DecoratedBox(
                  decoration: BoxDecoration(boxShadow: const <BoxShadow>[BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))]),
                  child: _SlideView(slide: d.slides[i], deck: d, width: w),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _textList(_PDeck d) {
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: d.slides.length,
      itemBuilder: (ctx, i) {
        final s = d.slides[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Slayt ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                SelectableText(s.text.isEmpty ? '(metin yok)' : s.text),
                if (s.notes.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text('Konu\u015fmac\u0131 notu', style: TextStyle(fontSize: 12, color: Theme.of(ctx).colorScheme.primary)),
                  SelectableText(s.notes),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FullSlides extends StatefulWidget {
  final _PDeck deck;
  final int start;
  final bool autoPlay;
  const _FullSlides({required this.deck, required this.start, this.autoPlay = false});

  @override
  State<_FullSlides> createState() => _FullSlidesState();
}

class _FullSlidesState extends State<_FullSlides> {
  late final PageController _pc = PageController(initialPage: widget.start);
  late int _cur = widget.start;
  bool _ui = true;
  bool _play = false;
  bool _notes = false;
  int _secs = 5;
  Timer? _timer;

  int get _n => widget.deck.slides.length;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.deck.w > widget.deck.h) {
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    if (widget.autoPlay) {
      _play = true;
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pc.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(Duration(seconds: _secs), (_) {
      if (!mounted) return;
      if (_cur >= _n - 1) {
        _timer?.cancel();
        setState(() => _play = false);
      } else {
        _go(_cur + 1);
      }
    });
  }

  void _togglePlay() {
    setState(() => _play = !_play);
    if (_play) {
      _startTimer();
    } else {
      _timer?.cancel();
    }
  }

  void _cycleSecs() {
    const opts = <int>[3, 5, 10, 15];
    final i = opts.indexOf(_secs);
    setState(() => _secs = opts[(i + 1) % opts.length]);
    if (_play) _startTimer();
  }

  void _go(int i) {
    if (i < 0 || i >= _n) return;
    _pc.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
  }

  Widget _btn(IconData ic, VoidCallback f, {String? tip}) => IconButton(
        tooltip: tip,
        color: Colors.white,
        iconSize: 30,
        icon: Icon(ic),
        onPressed: f,
      );

  @override
  Widget build(BuildContext context) {
    final d = widget.deck;
    final aspect = d.w / d.h;
    final note = d.slides[_cur].notes;
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (ctx, box) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (e) {
            final x = e.localPosition.dx / box.maxWidth;
            if (x < 0.25) {
              _go(_cur - 1);
            } else if (x > 0.75) {
              _go(_cur + 1);
            } else {
              setState(() => _ui = !_ui);
            }
          },
          child: Stack(
            children: <Widget>[
              PageView.builder(
                controller: _pc,
                itemCount: d.slides.length,
                onPageChanged: (i) => setState(() => _cur = i),
                itemBuilder: (ctx, i) => LayoutBuilder(builder: (ctx, c) {
                  var w = c.maxWidth;
                  if (w / aspect > c.maxHeight) w = c.maxHeight * aspect;
                  return Center(
                    child: InteractiveViewer(
                      minScale: 1,
                      maxScale: 5,
                      child: _SlideView(slide: d.slides[i], deck: d, width: w),
                    ),
                  );
                }),
              ),
              if (_notes && note.isNotEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: _ui ? 78 : 16,
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 130),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(14)),
                    child: SingleChildScrollView(child: Text(note, style: const TextStyle(color: Colors.white, fontSize: 14))),
                  ),
                ),
              if (_ui) ...<Widget>[
                Positioned(
                  top: 8,
                  left: 8,
                  child: _btn(Icons.close_rounded, () => Navigator.pop(context), tip: 'Kapat'),
                ),
                Positioned(
                  top: 20,
                  right: 20,
                  child: Text('${_cur + 1} / $_n', style: const TextStyle(color: Colors.white70, fontSize: 15)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 10,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(30)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _btn(Icons.skip_previous_rounded, () => _go(_cur - 1), tip: 'Önceki'),
                          _btn(_play ? Icons.pause_circle_filled_rounded : Icons.play_circle_fill_rounded, _togglePlay, tip: _play ? 'Durdur' : 'Otomatik oynat'),
                          _btn(Icons.skip_next_rounded, () => _go(_cur + 1), tip: 'Sonraki'),
                          TextButton(
                            onPressed: _cycleSecs,
                            child: Text('${_secs} sn', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                          _btn(_notes ? Icons.sticky_note_2_rounded : Icons.sticky_note_2_outlined, () => setState(() => _notes = !_notes), tip: 'Konuşmacı notu'),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Her slayt, goruntuleyicideki cizimiyle bir PDF sayfasi olur.
Future<Uint8List> pptxToPdfBytes(BuildContext context, Uint8List bytes) async {
  final deck = _PptxParser(DocxUtils.readZip(bytes)).parse();
  if (deck.slides.isEmpty) throw 'Slayt bulunamadı.';
  final page = Size(deck.w / 12700, deck.h / 12700);
  final out = PdfPageBuilder();
  for (final slide in deck.slides) {
    if (!context.mounted) throw 'Dönüştürme iptal edildi.';
    final png = await withOffscreen(
      context,
      page.width,
      _SlideView(slide: slide, deck: deck, width: page.width),
      (b) => boundaryPng(b, 2),
      images: [for (final s in slide.shapes) if (s.img != null) MemoryImage(s.img!)],
    );
    await out.addPage(page, png, [(Rect.fromLTWH(12, 12, page.width - 24, page.height - 24), slide.text)]);
  }
  return out.finish();
}
