import 'pen_more_sheet.dart';
import 'package:flutter/gestures.dart' show kSecondaryStylusButton;
import 'pdf_info.dart';
import 'pdf_to_images.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'pdf_pen_toolbar.dart';
import 'page_add.dart';
import 'package:flutter/gestures.dart' show VelocityTracker;
import 'app_settings.dart';
import 'app_theme.dart';
import 'image_place.dart';
import 'dart:async' show Timer;
import 'color_palette.dart';
import 'dart:async' show Timer;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'clip_tool.dart';
import 'fav_pens.dart';
import 'dart:async' show Timer;
import 'shape_fix.dart';
import 'postit.dart';
import 'sticky_note.dart';
import 'notes_list.dart';
import 'resume_store.dart';
import 'pdf_tabs.dart';
import 'viewer_extras.dart';
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'crop_screen.dart' show CropScreen;
import 'main.dart' show PdfService;
import 'recent_store.dart' show RecentStore;
import 'pdf_to_word.dart' show PdfToWord;
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;

// Bu boyuttan buyuk PDF'ler hizli goruntuleyicide acilir (bayt). 0 = hepsi.
const int kBigPdfBytes = 0;
// Cizimi PDF'e isleme ve sayfa islemleri icin ust sinir (bayt).
const int kEditMaxBytes = 100 * 1024 * 1024;

enum _Tool { off, pen, hl, line, fix, text, eraser, redact }

abstract class _Item {}

class _BStroke extends _Item {
  final List<Offset> pts; // sayfaya gore 0..1
  final Color color; // opak taban renk
  final double widthFrac; // sayfa genisligine oran
  final int kind; // 0 kalem, 1 vurgu, 2 alti cizgi
  int pen = 0;
  int opt = 0; // kalem: 0 duz 1 kesikli 2 noktali; fosforlu: 0 kare 1 yuvarlak uc
  int sh = 5; // dolma kalem uc keskinligi 0..10
  bool fill = false; // kapali sekil dolgusu
  bool rev = false; // bant (kind 3): acik = alti gorunur
  _BStroke(this.pts, this.color, this.widthFrac, this.kind);
}

class _BText extends _Item {
  final Rect rect; // sayfaya gore 0..1
  final String text;
  final Color color;
  final double fs; // sayfa yuksekligine oran
  final bool cover; // altini beyazla kapat (yazi duzeltme)
  final String font; // PDF'ten algilanan font adi ('' = bilinmiyor)
  _BText(this.rect, this.text, this.color, this.fs, this.cover,
      [this.font = '']);
}

// Kalici karartma alani (sayfaya gore 0..1).
class _BRedact extends _Item {
  final Rect rect;
  _BRedact(this.rect);
}

// ---- Duzenlenebilir cizim yan katmani ----

Map<String, dynamic>? _inkJson(_Item it) {
  if (it is _BStroke) {
    final flat = <double>[];
    for (final o in it.pts) {
      flat.add(o.dx);
      flat.add(o.dy);
    }
    return {'t': 's', 'p': flat, 'c': it.color.toARGB32(), 'w': it.widthFrac, 'k': it.kind, if (it.pen != 0) 'pn': it.pen, if (it.opt != 0) 'ds': it.opt, if (it.sh != 5) 'sh': it.sh, if (it.fill) 'fl': 1, if (it.rev) 'rv': 1};
  }
  if (it is _BText) {
    return {
      't': 'x',
      'r': [it.rect.left, it.rect.top, it.rect.right, it.rect.bottom],
      'x': it.text,
      'c': it.color.toARGB32(),
      's': it.fs,
      'v': it.cover,
      'f': it.font,
    };
  }
  return null;
}

_Item? _inkFromJson(dynamic j) {
  try {
    if (j is! Map) return null;
    if (j['t'] == 's') {
      final p = (j['p'] as List).map((e) => (e as num).toDouble()).toList();
      final pts = <Offset>[];
      for (var i = 0; i + 1 < p.length; i += 2) {
        pts.add(Offset(p[i], p[i + 1]));
      }
      return _BStroke(pts, Color((j['c'] as num).toInt()), (j['w'] as num).toDouble(), (j['k'] as num).toInt())..pen = ((j['pn'] as num?)?.toInt() ?? 0)..opt = ((j['ds'] as num?)?.toInt() ?? 0)..sh = ((j['sh'] as num?)?.toInt() ?? 5)..fill = j['fl'] == 1..rev = j['rv'] == 1;
    }
    if (j['t'] == 'x') {
      final r = (j['r'] as List).map((e) => (e as num).toDouble()).toList();
      return _BText(
        Rect.fromLTRB(r[0], r[1], r[2], r[3]),
        j['x'] as String,
        Color((j['c'] as num).toInt()),
        (j['s'] as num).toDouble(),
        j['v'] == true,
        (j['f'] as String?) ?? '',
      );
    }
  } catch (_) {}
  return null;
}

Future<void> _inkSideClear(String path) async {
  try {
    final a = File('$path.base');
    final b = File('$path.ink.json');
    if (await a.exists()) await a.delete();
    if (await b.exists()) await b.delete();
  } catch (_) {}
}

Future<void> _inkSideStash(String path, Map<int, List<_Item>> items, bool overwrite) async {
  try {
    final base = File('$path.base');
    final js = File('$path.ink.json');
    if (!await base.exists()) await File(path).copy(base.path);
    final all = <String, List<dynamic>>{};
    if (!overwrite && await js.exists()) {
      final m = jsonDecode(await js.readAsString());
      if (m is Map) {
        for (final e in m.entries) {
          all[e.key as String] = List<dynamic>.of(e.value as List);
        }
      }
    }
    for (final e in items.entries) {
      final l = all.putIfAbsent('${e.key}', () => []);
      for (final it in e.value) {
        final j = _inkJson(it);
        if (j != null) l.add(j);
      }
    }
    await js.writeAsString(jsonEncode(all));
  } catch (_) {}
}

Future<Map<int, List<_Item>>?> _inkSideLoad(String path) async {
  try {
    final js = File('$path.ink.json');
    if (!await js.exists() || !await File('$path.base').exists()) return null;
    final m = jsonDecode(await js.readAsString());
    if (m is! Map) return null;
    final out = <int, List<_Item>>{};
    for (final e in m.entries) {
      final pn = int.tryParse('${e.key}');
      if (pn == null) continue;
      final l = <_Item>[];
      for (final j in (e.value as List)) {
        final it = _inkFromJson(j);
        if (it != null) l.add(it);
      }
      if (l.isNotEmpty) out[pn] = l;
    }
    return out.isEmpty ? null : out;
  } catch (_) {
    return null;
  }
}

// ---- Font yardimcilari ----

// 0 sans, 1 serif, 2 mono
int _famOf(String name) {
  final n = name.toLowerCase();
  if (n.contains('courier') ||
      n.contains('mono') ||
      n.contains('consolas') ||
      n.contains('menlo')) {
    return 2;
  }
  if (n.contains('sans') || n.contains('arial') || n.contains('helvet')) {
    return 0;
  }
  if (n.contains('times') ||
      n.contains('serif') ||
      n.contains('georgia') ||
      n.contains('garamond') ||
      n.contains('cambria') ||
      n.contains('minion') ||
      n.contains('palatino') ||
      n.contains('book')) {
    return 1;
  }
  return 0;
}

bool _isBold(String name) {
  final n = name.toLowerCase();
  return n.contains('bold') ||
      n.contains('black') ||
      n.contains('heavy') ||
      n.contains('semibold');
}

bool _isItalic(String name) {
  final n = name.toLowerCase();
  return n.contains('italic') || n.contains('oblique');
}

bool _needsUnicode(String t) => t.runes.any((r) => r > 255);

List<double> _penSegW(List<Offset> p, double w, int pen, {int sh = 5}) {
  final n = p.length - 1;
  final out = List<double>.filled(n < 0 ? 0 : n, w);
  if (n < 1 || (pen != 1 && pen != 3)) return out;
  final raw = List<double>.filled(n, 1.0);
  for (var i = 0; i < n; i++) {
    final len = (p[i + 1] - p[i]).distance;
    raw[i] = 1.0 + (sh / 5.0) * (0.35 - 0.7 * (len / (w * 4)).clamp(0.0, 1.0).toDouble());
  }
  for (var i = 0; i < n; i++) {
    var sum = 0.0;
    var c = 0;
    for (var k = i - 2; k <= i + 2; k++) {
      if (k >= 0 && k < n) {
        sum += raw[k];
        c++;
      }
    }
    var f = sum / c;
    if (pen == 3) {
      final t = n == 1 ? 0.5 : i / (n - 1);
      final e = t < 1 - t ? t : 1 - t;
      f = f * 1.1 * (0.3 + 0.7 * (e / 0.15).clamp(0.0, 1.0).toDouble());
    }
    out[i] = w * f;
  }
  return out;
}

// Kesikli / noktali cizgi icin parcalar.
List<(Offset, Offset)> _dashSegs(List<Offset> p, double w, int style) {
  final on = style == 2 ? 0.1 : w * 3 + 4;
  final off = style == 2 ? w * 2 + 2 : w * 2 + 3;
  final out = <(Offset, Offset)>[];
  var drawing = true;
  var left = on;
  for (var i = 0; i + 1 < p.length; i++) {
    var a = p[i];
    final b = p[i + 1];
    var rem = (b - a).distance;
    if (rem == 0) continue;
    final dir = (b - a) / rem;
    while (rem > 0) {
      final step = rem < left ? rem : left;
      final e = a + dir * step;
      if (drawing) out.add((a, e));
      a = e;
      rem -= step;
      left -= step;
      if (left <= 1e-6) {
        drawing = !drawing;
        left = drawing ? on : off;
      }
    }
  }
  return out;
}

void _paintBStroke(Canvas canvas, Size size, _BStroke s, {bool flat = false}) {
  if (s.pts.isEmpty) return;
  if (s.kind == 3 && s.rev) {
    final rpath = Path()..moveTo(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
    for (var i = 1; i < s.pts.length; i++) {
      rpath.lineTo(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
    }
    canvas.drawPath(
      rpath,
      Paint()
        ..color = s.color.withValues(alpha: 0.12)
        ..strokeWidth = s.widthFrac * size.width
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    return;
  }
  final color = s.kind == 1
      ? (flat ? s.color.withValues(alpha: 1.0) : s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.35))
      : (s.kind == 3 ? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 1.0) : s.color);
  var pts = s.pts;
  if (s.kind == 2 && pts.length >= 2) {
    pts = [pts.first, Offset(pts.last.dx, pts.first.dy)];
  }
  if (s.fill && s.kind == 0 && pts.length > 2) {
    final fp = Path()..moveTo(pts[0].dx * size.width, pts[0].dy * size.height);
    for (var i = 1; i < pts.length; i++) {
      fp.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
    }
    fp.close();
    canvas.drawPath(fp, Paint()..color = color.withValues(alpha: color.a * 0.25)..style = PaintingStyle.fill);
  }
  if (pts.length == 1) {
    final p = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = color);
    return;
  }
  if (s.kind == 0 && s.opt != 0 && pts.length > 1) {
    final dpx = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];
    final dw = s.widthFrac * size.width;
    final dp = Paint()
      ..color = color
      ..strokeWidth = dw
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final sg in _dashSegs(dpx, dw, s.opt)) {
      canvas.drawLine(sg.$1, sg.$2, dp);
    }
    return;
  }
  if (s.kind == 0 && s.pen != 0 && pts.length > 1) {
    final px = [for (final q in pts) Offset(q.dx * size.width, q.dy * size.height)];
    final w = s.widthFrac * size.width;
    if (s.pen == 2) {
      final path = Path()..moveTo(px[0].dx, px[0].dy);
      for (var i = 1; i < px.length; i++) {
        path.lineTo(px[i].dx, px[i].dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: color.a * 0.6)
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
      canvas.drawPath(
        path.shift(const Offset(0.5, 0.4)),
        Paint()
          ..color = color.withValues(alpha: color.a * 0.35)
          ..strokeWidth = w * 0.7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.stroke,
      );
    } else {
      final ws = _penSegW(px, w, s.pen, sh: s.sh);
      for (var i = 0; i < px.length - 1; i++) {
        canvas.drawLine(
          px[i],
          px[i + 1],
          Paint()
            ..color = color
            ..strokeWidth = ws[i]
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    return;
  }
  final paint = Paint()
    ..color = color
    ..strokeWidth = s.widthFrac * size.width
    ..strokeCap = (s.kind == 3 || (s.kind == 1 && s.opt == 0)) ? StrokeCap.butt : StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final path = Path()..moveTo(pts[0].dx * size.width, pts[0].dy * size.height);
  for (int i = 1; i < pts.length; i++) {
    path.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
  }
  canvas.drawPath(path, paint);
}

void _paintBText(Canvas canvas, Size size, _BText t) {
  final r = Rect.fromLTRB(
    t.rect.left * size.width,
    t.rect.top * size.height,
    t.rect.right * size.width,
    t.rect.bottom * size.height,
  );
  if (t.cover) canvas.drawRect(r, Paint()..color = Colors.white);
  final fam = _famOf(t.font);
  final tp = TextPainter(
    text: TextSpan(
      text: t.text,
      style: TextStyle(
        color: t.color,
        fontSize: t.fs * size.height,
        height: 1.15,
        fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
        fontWeight: _isBold(t.font) ? FontWeight.bold : FontWeight.normal,
        fontStyle: _isItalic(t.font) ? FontStyle.italic : FontStyle.normal,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(
      maxWidth: t.cover
          ? math.max(10.0, size.width - r.left)
          : math.max(10.0, r.width),
    );
  tp.paint(canvas, r.topLeft);
}

class _AuxPaint {
  final Rect? box;
  final List<Offset>? lasso;
  final bool laser;
  final double alpha;
  final List<double> guides;
  _AuxPaint(this.box, this.lasso, [this.laser = false, this.alpha = 1.0, this.guides = const []]);
}

class _RulerPainter extends CustomPainter {
  final List<double>? Function() get; // cx, cy, aci, birim(0 cm,1 inc), sayfa genisligi (pt)
  _RulerPainter(this.get, Listenable repaint) : super(repaint: repaint);

  void _txt(Canvas c, String t, Offset at, double fs, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: fs, color: col, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, 0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = get();
    if (v == null) return;
    final len = size.width * 0.78;
    final th = size.width * 0.085;
    final k = size.width / v[4];
    canvas.save();
    canvas.translate(v[0] * size.width, v[1] * size.height);
    canvas.rotate(v[2]);
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: len, height: th), const Radius.circular(8));
    canvas.drawRRect(body, Paint()..color = const Color(0xC8F5F5F5));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF9E9E9E),
    );
    final cm = v[3] < 0.5;
    final step = (cm ? 72 / 2.54 / 2 : 72 / 8) * k;
    final per = cm ? 2 : 8;
    final tick = Paint()
      ..strokeWidth = 1
      ..color = const Color(0xFF424242);
    var i = 0;
    for (var x = -len / 2 + 6; x <= len / 2 - th * 1.2; x += step, i++) {
      final major = i % per == 0;
      final mid = !cm && i % 4 == 0;
      final tl = th * (major ? 0.38 : (mid ? 0.28 : 0.17));
      canvas.drawLine(Offset(x, -th / 2), Offset(x, -th / 2 + tl), tick);
      if (major) _txt(canvas, '${i ~/ per}', Offset(x, -th / 2 + tl + 1), 9, const Color(0xFF424242));
    }
    var deg = (v[2] * 180 / math.pi) % 180;
    if (deg < 0) deg += 180;
    _txt(canvas, '${deg.round()}°', Offset(-len / 2 + 22, th / 2 - 15), 10, const Color(0xFF616161));
    final hc = Offset(len / 2 - th * 0.55, 0);
    canvas.drawCircle(hc, th * 0.3, Paint()..color = const Color(0xFF305BEA));
    canvas.drawCircle(
      hc,
      th * 0.3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _SelPainter extends CustomPainter {
  final _AuxPaint? Function() get;
  _SelPainter(this.get, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final a = get();
    if (a == null) return;
    final lp = a.lasso;
    if (lp != null && lp.length > 1) {
      final path = Path()..moveTo(lp.first.dx * size.width, lp.first.dy * size.height);
      for (final p in lp.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      if (a.laser) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 16
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7)
            ..color = const Color(0xFFFF1744).withValues(alpha: 0.30 * a.alpha),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = a.laser ? 5 : 1.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = a.laser
              ? const Color(0xFFFF5252).withValues(alpha: a.alpha)
              : const Color(0xFF00B0FF),
      );
      if (a.laser) {
        canvas.drawCircle(
          Offset(lp.last.dx * size.width, lp.last.dy * size.height),
          4 + 5 * a.alpha,
          Paint()..color = Colors.white.withValues(alpha: 0.9 * a.alpha),
        );
      }
      if (!a.laser) canvas.drawLine(
        Offset(lp.last.dx * size.width, lp.last.dy * size.height),
        Offset(lp.first.dx * size.width, lp.first.dy * size.height),
        Paint()
          ..strokeWidth = 1.2
          ..color = const Color(0x6600B0FF),
      );
    }
    final b = a.box;
    if (b != null) {
      final r = Rect.fromLTRB(
        b.left * size.width,
        b.top * size.height,
        b.right * size.width,
        b.bottom * size.height,
      ).inflate(6);
      canvas.drawRect(r, Paint()..color = const Color(0x1AB388FF));
      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFB388FF),
      );
      final hp = Paint()..color = Colors.white;
      final hs = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFB388FF);
      for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
        canvas.drawCircle(c, 7, hp);
        canvas.drawCircle(c, 7, hs);
      }
      final rh = Offset(r.center.dx, r.top - 26);
      canvas.drawLine(Offset(r.center.dx, r.top), rh, hs);
      canvas.drawCircle(rh, 8, hp);
      canvas.drawCircle(rh, 8, hs);
    }
    if (a.guides.length == 2) {
      final gp = Paint()
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFF4081);
      if (a.guides[0] >= 0) {
        for (var y = 0.0; y < size.height; y += 12) {
          canvas.drawLine(Offset(a.guides[0] * size.width, y), Offset(a.guides[0] * size.width, y + 6), gp);
        }
      }
      if (a.guides[1] >= 0) {
        for (var x = 0.0; x < size.width; x += 12) {
          canvas.drawLine(Offset(x, a.guides[1] * size.height), Offset(x + 6, a.guides[1] * size.height), gp);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _BInkPainter extends CustomPainter {
  final List<_Item> items;
  final int version;
  _BInkPainter(this.items, this.version);

  @override
  void paint(Canvas canvas, Size size) {
    final hls = items.whereType<_BStroke>().where((x) => x.kind == 1).toList();
    if (hls.isNotEmpty) {
      final ha = hls.first.color.a < 0.999 ? hls.first.color.a : 0.35;
      canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: ha));
      for (final h in hls) {
        _paintBStroke(canvas, size, h, flat: true);
      }
      canvas.restore();
    }
    for (final it in items) {
      if (it is _BStroke && it.kind == 1) continue;
      if (it is _BStroke) {
        _paintBStroke(canvas, size, it);
      } else if (it is _BText) {
        _paintBText(canvas, size, it);
      } else if (it is _BRedact) {
        canvas.drawRect(
          Rect.fromLTRB(
            it.rect.left * size.width,
            it.rect.top * size.height,
            it.rect.right * size.width,
            it.rect.bottom * size.height,
          ),
          Paint()..color = const Color(0xF2000000),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BInkPainter old) => old.version != version;
}

class _BLivePainter extends CustomPainter {
  final _BStroke? Function() stroke;
  final Rect? Function() rect;
  final (Offset, double)? Function()? ring;
  _BLivePainter(this.stroke, this.rect, Listenable repaint, [this.ring])
      : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final s = stroke();
    if (s != null) _paintBStroke(canvas, size, s);
    final rg = ring?.call();
    if (rg != null) {
      canvas.drawCircle(rg.$1, rg.$2, Paint()..color = Colors.white.withValues(alpha: 0.55));
      canvas.drawCircle(
        rg.$1,
        rg.$2,
        Paint()
          ..color = const Color(0x99606060)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
    final r = rect();
    if (r != null) {
      final cr = Rect.fromLTRB(
        r.left * size.width,
        r.top * size.height,
        r.right * size.width,
        r.bottom * size.height,
      );
      canvas.drawRect(cr, Paint()..color = const Color(0x55FFFFFF));
      canvas.drawRect(
        cr,
        Paint()
          ..color = const Color(0xFF7E57C2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BLivePainter old) => true;
}

// (sayfa no, [x0,y0,x1,y1...], renk, genislik orani, tur)
typedef _InkRec = (int, List<double>, int, double, int);

// PDF'e islenecek metin isi (isolate'a gonderilir).
class _TxtJob {
  final int page;
  final double l, t, r, b; // 0..1
  final String text;
  final int argb;
  final double fs; // sayfa yuksekligine oran
  final bool cover;
  final String font;
  final Uint8List? png; // Turkce/unicode icin gorsel (yoksa gercek metin)
  final double w, h; // png boyutu (pt)
  _TxtJob(this.page, this.l, this.t, this.r, this.b, this.text, this.argb,
      this.fs, this.cover, this.font, this.png, this.w, this.h);
}

// Karartilmis sayfa gorseli (siyah alanlar icine islenmis, metin geri okunamaz).
class _RedImg {
  final Uint8List png;
  final double w, h; // pt
  _RedImg(this.png, this.w, this.h);
}

// Sayfadaki bir kelime (PDF'ten okunan, 0..1 koordinat).
class _Wd {
  final double l, t, r, b, fs;
  final String text, font;
  final int line;
  _Wd(this.l, this.t, this.r, this.b, this.fs, this.text, this.font, this.line);
}

// Bir sayfanin kelimelerini, konumlarini ve fontlarini arka planda okur.
Future<List<_Wd>> _readWords(String path, int pIdx) =>
    Isolate.run<List<_Wd>>(() {
      final doc = sf.PdfDocument(inputBytes: File(path).readAsBytesSync());
      try {
        if (pIdx < 0 || pIdx >= doc.pages.count) return <_Wd>[];
        final pw = doc.pages[pIdx].size.width;
        final ph = doc.pages[pIdx].size.height;
        if (pw <= 0 || ph <= 0) return <_Wd>[];
        final lines = sf.PdfTextExtractor(doc)
            .extractTextLines(startPageIndex: pIdx, endPageIndex: pIdx);
        final out = <_Wd>[];
        for (int li = 0; li < lines.length; li++) {
          for (final w in lines[li].wordCollection) {
            final b = w.bounds;
            out.add(_Wd(b.left / pw, b.top / ph, b.right / pw, b.bottom / ph,
                w.fontSize / ph, w.text, w.fontName, li));
          }
        }
        return out;
      } finally {
        doc.dispose();
      }
    });

String _latin(String t) {
  final b = StringBuffer();
  for (final r in t.runes) {
    b.write(r <= 255 ? String.fromCharCode(r) : '?');
  }
  return b.toString();
}

sf.PdfFont _pickFont(String name, double size) {
  final fam = _famOf(name);
  final family = fam == 1
      ? sf.PdfFontFamily.timesRoman
      : (fam == 2 ? sf.PdfFontFamily.courier : sf.PdfFontFamily.helvetica);
  final style = _isBold(name)
      ? sf.PdfFontStyle.bold
      : (_isItalic(name) ? sf.PdfFontStyle.italic : sf.PdfFontStyle.regular);
  return sf.PdfStandardFont(family, size, style: style);
}

// Cizimleri, metinleri ve karartmalari PDF'e isleme: arka planda (arayuz donmaz).
// Dosya isolate icinde diskten okunur (buyuk veri kopyalanmaz).
Future<Uint8List> _burn(
  String path,
  List<_InkRec> inks,
  List<_TxtJob> txts,
  Map<int, _RedImg> reds,
) =>
    Isolate.run(() async {
      var doc = sf.PdfDocument(inputBytes: File(path).readAsBytesSync());
      try {
        // Karartma: o sayfalar resim olarak yeniden kurulur (alttaki yazi tamamen silinir).
        if (reds.isNotEmpty) {
          final out = sf.PdfDocument();
          for (int i = 0; i < doc.pages.count; i++) {
            final r = reds[i + 1];
            final sec = out.sections!.add();
            sec.pageSettings.margins.all = 0;
            if (r != null) {
              sec.pageSettings.size = Size(r.w, r.h);
              final pg = sec.pages.add();
              pg.graphics.drawImage(
                sf.PdfBitmap(r.png),
                Rect.fromLTWH(0, 0, r.w, r.h),
              );
            } else {
              final sp = doc.pages[i];
              final tpl = sp.createTemplate();
              sec.pageSettings.size = tpl.size;
              final pg = sec.pages.add();
              pg.graphics.drawPdfTemplate(tpl, Offset.zero);
              pg.rotation = sp.rotation;
            }
          }
          doc.dispose();
          doc = out;
        }
        for (final d in inks) {
          final pIdx = d.$1 - 1;
          final flat = d.$2;
          final argb = d.$3;
          final wf = d.$4;
          final kind = d.$5 % 10;
          final penT = (d.$5 ~/ 10) % 10;
          final opt = (d.$5 ~/ 100) % 10;
          final shB = (d.$5 ~/ 1000) % 100;
          final fillB = (d.$5 ~/ 100000) % 10 == 1;
          if (pIdx < 0 || pIdx >= doc.pages.count || flat.length < 2) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final pen = sf.PdfPen(
            sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            width: wf * pw,
          );
          pen.lineCap = (kind == 3 || (kind == 1 && opt == 0)) ? sf.PdfLineCap.flat : sf.PdfLineCap.round;
          pen.lineJoin = sf.PdfLineJoin.round;
          final st = g.save();
          if (kind == 1) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 0.35);
          if (kind == 3) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 1.0);
          if (kind == 0 && penT == 2) {
            g.setTransparency(0.7);
          } else if (kind == 0 && ((argb >> 24) & 255) < 250) {
            g.setTransparency(((argb >> 24) & 255) / 255.0);
          }
          var n = flat.length ~/ 2;
          var xs = flat;
          if (kind == 2 && n >= 2) {
            xs = [flat[0], flat[1], flat[(n - 1) * 2], flat[1]];
            n = 2;
          }
          if (kind == 0 && fillB && n > 2) {
            final fpts = <Offset>[for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)];
            final fst = g.save();
            g.setTransparency(0.25);
            g.drawPolygon(fpts, brush: sf.PdfSolidBrush(sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255)));
            g.restore(fst);
          }
          if (kind == 0 && opt != 0 && n >= 2) {
            for (final sg in _dashSegs([for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)], wf * pw, opt)) {
              g.drawLine(pen, sg.$1, sg.$2);
            }
            g.restore(st);
            continue;
          }
          if (n == 1) {
            final a = Offset(xs[0] * pw, xs[1] * ph);
            g.drawLine(pen, a, a.translate(0.1, 0));
          } else {
            List<double>? sw;
            if (kind == 0 && (penT == 1 || penT == 3)) {
              sw = _penSegW([for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)], wf * pw, penT, sh: shB);
            }
            for (int i = 1; i < n; i++) {
              if (sw != null) pen.width = sw[i - 1];
              g.drawLine(
                pen,
                Offset(xs[(i - 1) * 2] * pw, xs[(i - 1) * 2 + 1] * ph),
                Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph),
              );
            }
          }
          g.restore(st);
        }
        for (final t in txts) {
          final pIdx = t.page - 1;
          if (pIdx < 0 || pIdx >= doc.pages.count) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final rect = Rect.fromLTRB(t.l * pw, t.t * ph, t.r * pw, t.b * ph);
          if (t.cover) {
            g.drawRectangle(brush: sf.PdfBrushes.white, bounds: rect);
          }
          final size = t.fs * ph;
          final png = t.png;
          if (png != null) {
            g.drawImage(
              sf.PdfBitmap(png),
              Rect.fromLTWH(rect.left, rect.top, t.w, t.h),
            );
            continue;
          }
          final argb = t.argb;
          g.drawString(
            _latin(t.text),
            _pickFont(t.font, size),
            brush: sf.PdfSolidBrush(
              sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            ),
            bounds: Rect.fromLTWH(
              rect.left,
              rect.top,
              math.max(20.0, pw - rect.left),
              math.max(rect.height, size * 1.3),
            ),
          );
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

// Akici goruntuleyici (PDFium): sadece ekrandaki sayfalar cizilir.
// Tek dokunusla ust/alt cubuklar gizlenir. Cubuklar goruntuleyicinin ustunde
// durur ve sadece kayar + solar; PDF alani yeniden olculmez (takilma olmaz).
// Tum kalem/vurgu/silgi/yazi/karartma araclari, arama ve sayfa islemleri bu ekranda.
class BigPdfViewerScreen extends StatefulWidget {
  final File file;
  final String title;
  final VoidCallback? onEdit;

  const BigPdfViewerScreen({
    super.key,
    required this.file,
    required this.title,
    this.onEdit,
  });

  @override
  State<BigPdfViewerScreen> createState() => _BigPdfViewerScreenState();
}

class _BigPdfViewerScreenState extends State<BigPdfViewerScreen> {
  static const double _thumbExtent = 72;
  static const List<double> _penW = [0.0022, 0.0035, 0.006];
  static const List<double> _hlW = [0.02, 0.03, 0.045];
  static const List<double> _lineW = [0.0025, 0.004, 0.0065];
  static const List<double> _textFs = [0.013, 0.018, 0.026];
  static const List<double> _eraseR = [0.012, 0.025, 0.05];
  static const List<Color> _palette = [
    Color(0xFF111111),
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFFFDD835),
    Color(0xFF43A047),
    Color(0xFF00ACC1),
    Color(0xFF1E88E5),
    Color(0xFF8E24AA),
    Color(0xFFEC407A),
    Color(0xFF757575),
  ];

  late PdfViewerController _controller;
  late PdfTextSearcher _searcher;
  final TextEditingController _q = TextEditingController();
  bool _searchOpen = false;
  bool _searched = false;
  String _lastQ = '';
  final ScrollController _strip = ScrollController();
  final ValueNotifier<int> _page = ValueNotifier<int>(1);
  final ValueNotifier<int> _total = ValueNotifier<int>(0);
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  late final PostItController _postits = PostItController(widget.file.path)..load();
  final ValueNotifier<bool> _scrolling = ValueNotifier<bool>(false);
  Timer? _idleTimer;
  bool _scrollQueued = false;
  bool _showStrip = false;
  bool _fs = false;
  Offset? _down;
  int _downMs = 0;
  int _pointers = 0;

  // Gosterilen dosya (islem sonrasi gecici kopyaya gecilir: onbellek sorunu olmasin).
  late File _view;
  File? _tempView;
  int _rev = 0;
  int _fileLen = 0;

  // Sayfa boyutlari (pt) ve okunan kelimeler (yazi duzeltme icin).
  final Map<int, Size> _pageSz = {};
  final Map<int, List<_Wd>> _wordCache = {};

  // Cizim durumu
  _Tool _tool = _Tool.off;
  bool _nav = false; // arac secili ama kaydirma/yakinlastirma modu
  int _sizeIdx = 1;
  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil
  bool _eraseBack = false;
  bool _srCase = false;
  bool _srWord = false;
  bool _tbBottom = false;
  double _wMul = 1.0; // kalem/fosforlu/cizgi/yazi kalinlik carpani
  double _eraseMul = 1.0; // silgi boyut carpani
  final Map<_Tool, Color> _toolColor = {
    _Tool.pen: _palette[1],
    _Tool.hl: _palette[3],
    _Tool.line: _palette[1],
    _Tool.fix: _palette[0],
    _Tool.text: _palette[0],
  };
  Map<int, List<_Item>> _items = {};
  final List<Map<int, List<_Item>>> _hist = [];
  final List<Map<int, List<_Item>>> _redo = [];
  _BStroke? _live;
  Uint8List? _preEdit;
  Rect? _liveRect;
  Offset? _liveStart;
  int _livePage = 0;
  int? _ptr;
  Offset? _lastPx;
  bool _erased = false;
  int _ver = 0;
  bool _busy = false;

  late final Future<List<double>?> _resumeF = ResumeStore.get(widget.file.path);
  bool _resumed = false;

  bool _keepSide = false;
  bool _editingInk = false;

  Offset? _holdP;
  int _holdT = 0;

  bool _tape = false;
  bool _stylusOnly = false;
  int _smoothPasses = 2;
  _Tool? _tmpTool;
  int? _tmpPtr;
  int _tapStart = 0;
  int _tapMax = 0;
  double _tapMove = 0;
  bool _zoomOn = false;
  bool _hideInk = false;
  bool _snapHl = true;
  Offset? _eRing;
  double _eRingR = 0;
  final Set<_Item> _locked = Set<_Item>.identity();
  double _zx = 0.0;
  double _zy = 0.03;
  double _zoomZ = 3.0;

  VelocityTracker? _vt;
  int _fb = 1;
  int _fbAt = 0;

  bool get _drawing => _tool != _Tool.off && !_nav;
  bool get _dirty => _items.values.any((l) => l.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _view = widget.file;
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());
    RecentStore.add(widget.file.path, widget.title);
    _controller = PdfViewerController();
    _searcher = PdfTextSearcher(_controller)..addListener(_onSearch);
    // Kaydirma ve Sayfa Git sonrasi sayac her zaman ekrandaki sayfayla esitlenir.
    _controller.addListener(_syncPage);
    widget.file.length().then((v) {
      if (mounted) setState(() => _fileLen = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    ResumeStore.saveFrom(widget.file.path, _controller);
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    _q.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _idleTimer?.cancel();
    _scrolling.dispose();
    _strip.dispose();
    _page.dispose();
    _total.dispose();
    if (_editingInk && _preEdit != null) {
      try {
        File(widget.file.path).writeAsBytesSync(_preEdit!, flush: true);
      } catch (_) {}
    }
    _postits.dispose();
    _hideToast();
    _tick.dispose();
    try {
      _tempView?.deleteSync();
    } catch (_) {}
    super.dispose();
  }

  void _currentMatchOutline(Canvas canvas, Rect pageRect, PdfPage page) {
    try {
      final i = _searcher.currentIndex;
      if (i == null || i < 0 || i >= _searcher.matches.length) return;
      final dynamic m = _searcher.matches[i];
      if (m.pageNumber != page.pageNumber) return;
      final dynamic r = m.bounds.toRectInPageRect(page: page, pageRect: pageRect);
      final Rect rr = (r as Rect).inflate(2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rr, const Radius.circular(3)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = const Color(0xFFFF6D00),
      );
    } catch (_) {}
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  void _centerSoon() {
    Future.delayed(const Duration(milliseconds: 700), _centerOnMatch);
    Future.delayed(const Duration(milliseconds: 1500), _centerOnMatch);
  }

  // Bulunan kelimeyi ekranin tam ortasina alir (yakinlastirmayi degistirmez).
  Future<void> _centerOnMatch() async {
    try {
      final i = _searcher.currentIndex;
      if (!mounted || i == null || i >= _searcher.matches.length) return;
      final dynamic m = _searcher.matches[i];
      final dynamic c = _controller;
      final dynamic r = c.calcRectForRectInsidePage(
        pageNumber: m.pageNumber,
        rect: m.bounds,
      );
      final dynamic mat = c.calcMatrixFor(r.center);
      await c.goTo(mat);
    } catch (_) {}
  }

  void _runSearch(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _lastQ = q;
    _searched = true;
    // Ilk sayfadan baslayip son sayfaya dogru sonuclar siralanir.
    final bs = String.fromCharCode(92);
    final Pattern pat = _srWord
        ? RegExp(
            '(?<![${bs}p{L}${bs}p{N}_])${RegExp.escape(q)}(?![${bs}p{L}${bs}p{N}_])',
            caseSensitive: _srCase,
            unicode: true,
          )
        : q;
    _searcher.startTextSearch(
      pat,
      caseInsensitive: !_srCase,
      goToFirstMatch: true,
      startPageNumber: 1,
    );
    setState(() {});
    _centerSoon();
  }

  void _nextMatch() {
    if (_q.text.trim() != _lastQ || !_searched) {
      _runSearch(_q.text);
      return;
    }
    if (_searcher.matches.isNotEmpty) {
      _searcher.goToNextMatch();
      _centerSoon();
    }
  }

  void _prevMatch() {
    if (_q.text.trim() != _lastQ || !_searched) {
      _runSearch(_q.text);
      return;
    }
    if (_searcher.matches.isNotEmpty) {
      _searcher.goToPrevMatch();
      _centerSoon();
    }
  }

  void _openSearch() {
    setState(() {
      _searchOpen = true;
      _fs = false;
    });
  }

  void _closeSearch() {
    _searcher.resetTextSearch();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searchOpen = false;
      _searched = false;
      _lastQ = '';
    });
  }

  Timer? _saveT;

  void _syncPage() {
    _noteScroll();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 700), () {
      if (mounted) ResumeStore.saveFrom(widget.file.path, _controller);
    });
    try {
      final p = _controller.pageNumber;
      if (p != null && p != _page.value) _setPage(p);
      if (_total.value == 0) {
        final c = _controller.pageCount;
        if (c > 0) _total.value = c;
      }
    } catch (_) {}
  }

  // Kaydirma sirasinda alt serit onizlemeleri cizilmez (ana sayfalara oncelik).
  void _noteScroll() {
    if (!_showStrip) return;
    if (!_scrolling.value && !_scrollQueued) {
      _scrollQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollQueued = false;
        if (mounted) _scrolling.value = true;
      });
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _scrolling.value = false;
    });
  }

  void _setPage(int p) {
    _page.value = p;
    if (_showStrip && _strip.hasClients) {
      final target = ((p - 1) * _thumbExtent - 100)
          .clamp(0.0, _strip.position.maxScrollExtent);
      _strip.jumpTo(target);
    }
  }

  void _toggleFs() {
    if (_searchOpen) return;
    setState(() => _fs = !_fs);
    SystemChrome.setEnabledSystemUIMode(
      _fs ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _notesSheet() {
    final pages = _items.keys
        .where((k) => (_items[k] ?? []).any((e) => e is _BStroke))
        .toList()
      ..sort();
    final colors = <int>{};
    for (final k in pages) {
      for (final it in _items[k]!) {
        if (it is _BStroke) colors.add(it.color.toARGB32());
      }
    }
    int? sel;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final rows = <Widget>[];
          int idx = 0;
          for (final k in pages) {
            final strokes = _items[k]!
                .whereType<_BStroke>()
                .where((e) => sel == null || e.color.toARGB32() == sel)
                .toList();
            if (strokes.isEmpty) continue;
            final dots = <int>{for (final e in strokes) e.color.toARGB32()}.take(4).toList();
            final ms = 260 + (idx < 6 ? idx : 6) * 60;
            rows.add(
              TweenAnimationBuilder<double>(
                key: ValueKey('$k-$sel'),
                tween: Tween<double>(begin: 0, end: 1),
                duration: Duration(milliseconds: ms),
                curve: Curves.easeOutCubic,
                builder: (c, v, ch) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: ch),
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  leading: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.accentSoft(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text('$k',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accent(context),
                        )),
                  ),
                  title: Text('Sayfa $k'),
                  subtitle: Text('${strokes.length} çizim'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final c in dots)
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(ctx);
                    _go(k);
                  },
                ),
              ),
            );
            idx++;
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Çizim Listesi',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('Henüz kaydedilmemiş çizimler',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 10),
                  if (pages.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: Text('Henüz çizim yok.')),
                    )
                  else ...[
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          GestureDetector(
                            onTap: () => setS(() => sel = null),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: sel == null
                                    ? AppTheme.accentSoft(context)
                                    : Colors.transparent,
                              ),
                              child: Text('Tümü',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: sel == null
                                        ? AppTheme.accent(context)
                                        : AppTheme.sub(context),
                                  )),
                            ),
                          ),
                          for (final c in colors)
                            GestureDetector(
                              onTap: () => setS(() => sel = c),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                margin: const EdgeInsets.only(right: 8),
                                width: sel == c ? 38 : 30,
                                height: sel == c ? 38 : 30,
                                decoration: BoxDecoration(
                                  color: Color(c),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: sel == c
                                        ? AppTheme.text(context)
                                        : AppTheme.line(context),
                                    width: sel == c ? 3 : 1,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Flexible(
                      child: ListView(shrinkWrap: true, children: rows),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _go(int n) async {
    var page = n;
    if (_total.value > 0) page = page.clamp(1, _total.value);
    if (page < 1) page = 1;
    await _controller.goToPage(pageNumber: page);
    _page.value = page;
  }

  void _onPage(int? p) {
    if (p == null || !mounted) return;
    _setPage(p);
    _syncPage();
  }

  OverlayEntry? _toast;
  Timer? _toastT;

  void _hideToast() {
    _toastT?.cancel();
    try {
      _toast?.remove();
    } catch (_) {}
    _toast = null;
  }

  void _snack(String msg) {
    if (!mounted) return;
    _hideToast();
    final entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: MediaQuery.of(ctx).padding.top + 10,
        left: 24,
        right: 24,
        child: Center(
          child: GestureDetector(
            onTap: _hideToast,
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xEE1B1B26),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
                ),
                child: Text(
                  msg,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _toast = entry;
    Overlay.of(context).insert(entry);
    _toastT = Timer(const Duration(milliseconds: 2400), () {
      if (identical(_toast, entry)) _hideToast();
    });
  }

  // ---- Gecmis (Geri Al / Yinele) ----

  final Expando<Map<PNote, List<PStroke>>> _noteSnap = Expando<Map<PNote, List<PStroke>>>();

  Map<int, List<_Item>> _snapshot() {
    final m = <int, List<_Item>>{
      for (final e in _items.entries) e.key: List<_Item>.of(e.value),
    };
    _noteSnap[m] = {for (final n in _postits.notes) n: List<PStroke>.of(n.strokes)};
    return m;
  }

  void _restoreNotes(Map<int, List<_Item>> m) {
    final snap = _noteSnap[m];
    if (snap == null) return;
    for (final e in snap.entries) {
      e.key.strokes
        ..clear()
        ..addAll(e.value);
    }
    _postits.changed();
  }

  void _pushHist() {
    _hist.add(_snapshot());
    if (_hist.length > 60) _hist.removeAt(0);
    _redo.clear();
    _scheduleDraft();
  }

  Timer? _draftT;

  void _scheduleDraft() {
    _draftT?.cancel();
    _draftT = Timer(const Duration(seconds: 2), _writeDraft);
  }

  Future<void> _writeDraft() async {
    try {
      final f = File('${widget.file.path}.draft.json');
      if (!_dirty) {
        if (await f.exists()) await f.delete();
        return;
      }
      final all = <String, List<dynamic>>{};
      for (final e in _items.entries) {
        final l = <dynamic>[];
        for (final it in e.value) {
          final j = _inkJson(it);
          if (j != null) l.add(j);
        }
        if (l.isNotEmpty) all['${e.key}'] = l;
      }
      if (all.isEmpty) return;
      await f.writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<void> _checkDraft() async {
    try {
      final f = File('${widget.file.path}.draft.json');
      if (!await f.exists() || _items.isNotEmpty || !mounted) return;
      final m = jsonDecode(await f.readAsString());
      if (m is! Map) return;
      final out = <int, List<_Item>>{};
      for (final e in m.entries) {
        final pn = int.tryParse('${e.key}');
        if (pn == null) continue;
        final l = <_Item>[];
        for (final j in (e.value as List)) {
          final it = _inkFromJson(j);
          if (it != null) l.add(it);
        }
        if (l.isNotEmpty) out[pn] = l;
      }
      if (out.isEmpty) {
        await f.delete();
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kaydedilmemiş çizimler bulundu'),
          content: const Text('Bu belgede kaydedilmemiş çizimleriniz var. Geri yüklensin mi?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Sil')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Geri yükle')),
          ],
        ),
      );
      if (yes == true && mounted) {
        setState(() {
          _items = out;
          _ver++;
        });
        _tick.value++;
      } else {
        await f.delete();
      }
    } catch (_) {}
  }

  void _undo() {
    if (_hist.isEmpty) return;
    _redo.add(_snapshot());
    setState(() {
      _items = _hist.removeLast();
      _restoreNotes(_items);
      _ver++;
    });
    _tick.value++;
  }

  void _redoAct() {
    if (_redo.isEmpty) return;
    _hist.add(_snapshot());
    setState(() {
      _items = _redo.removeLast();
      _restoreNotes(_items);
      _ver++;
    });
    _tick.value++;
  }

  Future<void> _confirmClearPage() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bu sayfadaki \u00e7izimler silinsin mi?'),
        content: const Text('Hen\u00fcz kaydedilmemi\u015f \u00e7izimler silinir. Geri al ile d\u00f6nd\u00fcrebilirsin.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazge\u00e7')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok == true) _clearPage();
  }

  void _clearPage() {
    final p = _page.value;
    if ((_items[p] ?? const []).isEmpty) return;
    _pushHist();
    setState(() {
      _items[p] = [];
      _ver++;
    });
    _tick.value++;
  }

  // ---- Arac secimi ----

  void _setTool(_Tool t) {
    _tape = false;
    setState(() {
      _tool = t;
      _nav = false;
      _aux = 0;
      _sel.clear();
    });
    _cancelLive();
  }

  void _toggleNav() {
    setState(() => _nav = !_nav);
    _cancelLive();
  }

  void _cancelLive() {
    _ptr = null;
    _live = null;
    _liveRect = null;
    _liveStart = null;
    _tick.value++;
  }

  double _widthFor(_Tool t) => _widthBase(t) * _wMul * (t == _Tool.pen ? _penMul : 1.0);

  double _widthBase(_Tool t) {
    switch (t) {
      case _Tool.hl:
        return _hlW[_sizeIdx];
      case _Tool.line:
        return _lineW[_sizeIdx];
      default:
        return _penW[_sizeIdx];
    }
  }

  Offset _normPt(Offset p, Size size) => Offset(
        (p.dx / size.width).clamp(0.0, 1.0),
        (p.dy / size.height).clamp(0.0, 1.0),
      );

  Offset _px(Offset n, Size size) => Offset(n.dx * size.width, n.dy * size.height);

  // ---- Isaretci olaylari ----

  // ---- Lasso / cikartma / sekil duzeltme ----
  int _aux = 0; // 0 yok, 1 sec (lasso), 2 cikartma
  bool _smoothOn = true;
  bool _pressOn = true;
  double _pSum = 0;
  int _pN = 0;

  bool _shapeFix = false;
  bool _ruler = false;
  int _penSharp = 5;
  bool _holdShape = true;
  bool _shapeFill = false;
  bool _hlStraight = false;
  int _hlStab = 0;
  int _eraseKinds = 31; // 1 kalem, 2 fosforlu, 4 bant, 8 alt cizgi, 16 yazi/cikartma
  bool _lassoRect = false;
  int _selKinds = 3; // 1 cizgiler, 2 yazi/cikartma
  bool _laserDot = false;
  int _rulerAngle = -1;
  int _rulerUnit = 0;
  List<_Item> _clip = [];
  List<double> _guides = [];
  List<Rect>? _alignCache;
  double _rulerCx = 0.5;
  double _rulerCy = 0.5;
  double _rulerRot = 0.0;
  int _rulerMode = 0;
  int? _rulerPtr;
  Offset _rulerLast = Offset.zero;
  int _hMode = 0; // 1 boyutlandir, 2 dondur
  Offset _hLast = Offset.zero;
  Offset _hCenterPx = Offset.zero;
  double _laserA = 1.0;
  Timer? _laserT;
  List<Offset>? _lassoPath;
  final Set<_Item> _sel = {};
  int _selPage = 0;
  Offset? _selDrag;
  bool _selMoved = false;
  String _sticker = '⭐';
  Color _stickerColor = Colors.black;
  int _stCat = 0;
  static const List<String> _stCatNames = ['İşaret', 'Ok', 'Yüz', 'Nesne'];
  static const List<List<String>> _stEmoji = [
    ['⭐', '✅', '❌', '⚠️', '❓', '❗', '✔️', '➕', '➖', '🔴', '🟢', '🟡', '🔵', '💯'],
    ['➡️', '⬅️', '⬆️', '⬇️', '↗️', '↘️', '↩️', '🔄', '🔁', '⤴️'],
    ['😀', '😍', '🤔', '😎', '😅', '😢', '😡', '🙌', '👍', '👎', '👏', '🙏'],
    ['💡', '📌', '📎', '✏️', '📖', '📅', '⏰', '🔔', '🔒', '🔑', '🎯', '🏆', '❤️', '💬'],
  ];
  static const List<(String, int)> _stStamps = [
    ('ONAYLANDI', 0xFF2E7D32),
    ('TASLAK', 0xFF1565C0),
    ('GİZLİ', 0xFFC62828),
    ('ACİL', 0xFFC62828),
    ('İPTAL', 0xFFC62828),
    ('ÖNEMLİ', 0xFFEF6C00),
    ('İNCELENDİ', 0xFF2E7D32),
    ('KOPYA', 0xFF6A1B9A),
    ('İMZALANDI', 0xFF1565C0),
    ('REDDED\u0130LD\u0130', 0xFFC62828),
    ('\u00d6DEND\u0130', 0xFF2E7D32),
    ('\u00d6DENMED\u0130', 0xFFC62828),
    ('BEKLEMEDE', 0xFFEF6C00),
    ('KONTROL ED\u0130LD\u0130', 0xFF1565C0),
    ('ASLI G\u0130B\u0130D\u0130R', 0xFF6A1B9A),
  ];

  void _setAux(int a) {
    setState(() {
      _aux = _aux == a ? 0 : a;
      if (_tool == _Tool.off) _tool = _Tool.pen;
      _nav = false;
      _sel.clear();
      _lassoPath = null;
    });
    _cancelLive();
  }

  Rect? _selBox() {
    if (_sel.isEmpty) return null;
    var l = 2.0, t = 2.0, r = -1.0, b = -1.0;
    for (final it in _sel) {
      if (it is _BStroke) {
        for (final p in it.pts) {
          l = math.min(l, p.dx);
          t = math.min(t, p.dy);
          r = math.max(r, p.dx);
          b = math.max(b, p.dy);
        }
      } else if (it is _BText) {
        l = math.min(l, it.rect.left);
        t = math.min(t, it.rect.top);
        r = math.max(r, it.rect.right);
        b = math.max(b, it.rect.bottom);
      }
    }
    if (r < l || b < t) return null;
    return Rect.fromLTRB(l, t, r, b);
  }

  _AuxPaint? _auxPaint(int pn) {
    if (_aux == 3) {
      return (_lassoPath != null && _livePage == pn)
          ? _AuxPaint(null, _laserDot ? [_lassoPath!.last, _lassoPath!.last + const Offset(0.0001, 0)] : _lassoPath, true, _ptr == null ? _laserA : 1.0)
          : null;
    }
    if (_aux != 1) return null;
    if (_lassoPath != null && _livePage == pn) return _AuxPaint(null, _lassoRect ? _rectPoly(_lassoPath!) : _lassoPath);
    final list = _items[_selPage];
    if (list == null) return null;
    _sel.retainAll(list);
    if (_sel.isNotEmpty && _selPage == pn) return _AuxPaint(_selBox(), null, false, 1.0, _guides);
    return null;
  }

  bool _inPoly(Offset p, List<Offset> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i];
      final b = poly[j];
      if (((a.dy > p.dy) != (b.dy > p.dy)) &&
          (p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx)) {
        inside = !inside;
      }
    }
    return inside;
  }

  void _auxDown(PointerDownEvent e, int pn, Size size) {
    if (_barHit(e.localPosition, pn, size)) return;
    _ptr = e.pointer;
    _livePage = pn;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    if (_aux == 2) {
      final sz = _pageSz[pn] ?? const Size(595, 842);
      final stamp = _stCat == 4;
      final fs = stamp ? const [0.02, 0.03, 0.045][_sizeIdx] : const [0.03, 0.045, 0.075][_sizeIdx];
      final wN = fs * sz.height / sz.width * (stamp ? 0.62 * _sticker.length + 0.8 : 1.35);
      final hN = fs * 1.3;
      final r = Rect.fromLTWH(
        (n.dx - wN / 2).clamp(0.0, math.max(0.0, 1.0 - wN)).toDouble(),
        (n.dy - hN / 2).clamp(0.0, math.max(0.0, 1.0 - hN)).toDouble(),
        wN,
        hN,
      );
      _pushHist();
      _items.putIfAbsent(pn, () => []).add(_BText(r, _sticker, stamp ? _stickerColor : Colors.black, fs, false));
      setState(() => _ver++);
      _tick.value++;
      return;
    }
    final box = (_sel.isNotEmpty && _selPage == pn) ? _selBox() : null;
    if (box != null) {
      final hm = _handleAt(box, e.localPosition, size);
      if (hm != 0) {
        _hMode = hm;
        _hLast = e.localPosition;
        _hCenterPx = Offset(box.center.dx * size.width, box.center.dy * size.height);
        _selMoved = false;
        return;
      }
    }
    if (box != null && box.inflate(0.02).contains(n)) {
      _selDrag = e.localPosition;
      _selMoved = false;
      _sp[e.pointer] = e.localPosition;
      return;
    }
    _sel.clear();
    _lassoPath = [n];
    _selPage = pn;
    setState(() {});
    _tick.value++;
  }

  void _auxMove(PointerMoveEvent e, Size size) {
    if (_hMode != 0) {
      final hc = _hCenterPx;
      final ha = _hLast - hc;
      final hb = e.localPosition - hc;
      if (!_selMoved) {
        _pushHist();
        _selMoved = true;
      }
      if (_hMode == 1) {
        final fct = (hb.distance / math.max(ha.distance, 1.0)).clamp(0.5, 2.0).toDouble();
        _selOp(scale: fct, hist: false);
      } else {
        var da = hb.direction - ha.direction;
        while (da > math.pi) {
          da -= 2 * math.pi;
        }
        while (da < -math.pi) {
          da += 2 * math.pi;
        }
        _selOp(rot: da, hist: false);
      }
      _hLast = e.localPosition;
      return;
    }
    final drag = _selDrag;
    if (drag != null) {
      var d = Offset(
        (e.localPosition.dx - drag.dx) / size.width,
        (e.localPosition.dy - drag.dy) / size.height,
      );
      final gb = _selBox();
      if (gb != null) {
        _alignCache ??= _otherBoxes();
        final sb = gb.shift(d);
        final xs = <double>[0.5];
        final ys = <double>[0.5];
        for (final r in _alignCache!) {
          xs..add(r.left)..add(r.center.dx)..add(r.right);
          ys..add(r.top)..add(r.center.dy)..add(r.bottom);
        }
        var bx = 0.012;
        var by = 0.012;
        var gx = -1.0;
        var gy = -1.0;
        var ox = 0.0;
        var oy = 0.0;
        for (final t in xs) {
          for (final m in [sb.left, sb.center.dx, sb.right]) {
            final df = t - m;
            if (df.abs() < bx) {
              bx = df.abs();
              ox = df;
              gx = t;
            }
          }
        }
        for (final t in ys) {
          for (final m in [sb.top, sb.center.dy, sb.bottom]) {
            final df = t - m;
            if (df.abs() < by) {
              by = df.abs();
              oy = df;
              gy = t;
            }
          }
        }
        if (gx >= 0) d = Offset(d.dx + ox, d.dy);
        if (gy >= 0) d = Offset(d.dx, d.dy + oy);
        _guides = [gx, gy];
      }
      _selDrag = e.localPosition;
      if (!_selMoved) {
        _pushHist();
        _selMoved = true;
      }
      _applyToSel((p) => p + d);
      return;
    }
    final lp = _lassoPath;
    if (lp != null) {
      lp.add(_normPt(e.localPosition, size));
      _tick.value++;
    }
  }

  void _auxUp() {
    _sp.clear();
    _hMode = 0;
    _guides = [];
    _alignCache = null;
    if (_aux == 3) {
      _selDrag = null;
      _laserA = 1.0;
      _laserT?.cancel();
      if (_laserDot) {
        _lassoPath = null;
        _tick.value++;
        return;
      }
      final mark = _lassoPath;
      final t0 = DateTime.now();
      _laserT = Timer.periodic(const Duration(milliseconds: 30), (t) {
        if (!mounted || !identical(_lassoPath, mark) || _ptr != null) {
          t.cancel();
          return;
        }
        final ms = DateTime.now().difference(t0).inMilliseconds;
        if (ms > 1000) {
          _lassoPath = null;
          _laserA = 1.0;
          t.cancel();
        } else {
          _laserA = ms < 250 ? 1.0 : (1.0 - (ms - 250) / 750.0).clamp(0.0, 1.0).toDouble();
        }
        _tick.value++;
      });
      return;
    }
    final lp = _lassoPath;
    _selDrag = null;
    if (lp != null) {
      _lassoPath = null;
      if (lp.length > 4) {
        _sel.addAll(_selectInPoly(_selPage, _lassoRect ? _rectPoly(lp) : lp));
        if (_sel.isEmpty) {
          _snack('Seçilen çizim yok. Çizimin çevresini tamamen saracak şekilde çiz (kaydedilmemiş çizimler seçilir).');
        }
      }
    }
    if (mounted) setState(() {});
    _tick.value++;
  }

  void _applyToSel(Offset Function(Offset) f, {double fsScale = 1.0, double wScale = 1.0}) {
    final list = _items[_selPage];
    if (list == null) return;
    final next = <_Item>{};
    for (var i = 0; i < list.length; i++) {
      final it = list[i];
      if (!_sel.contains(it)) continue;
      _Item? repl;
      if (it is _BStroke) {
        repl = _BStroke(it.pts.map(f).toList(), it.color, it.widthFrac * wScale, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev;
      } else if (it is _BText) {
        final a = f(it.rect.topLeft);
        final b = f(it.rect.bottomRight);
        repl = _BText(Rect.fromPoints(a, b), it.text, it.color, it.fs * fsScale, it.cover, it.font);
      }
      if (repl != null) {
        list[i] = repl;
        next.add(repl);
      }
    }
    _sel
      ..clear()
      ..addAll(next);
    setState(() => _ver++);
    _tick.value++;
  }

  void _selOp({double scale = 1.0, double rot = 0.0, bool hist = true}) {
    final box = _selBox();
    if (box == null) return;
    if (hist) _pushHist();
    final sz = _pageSz[_selPage] ?? const Size(595, 842);
    final c = box.center;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    _applyToSel((p) {
      final dx = (p.dx - c.dx) * sz.width * scale;
      final dy = (p.dy - c.dy) * sz.height * scale;
      final rx = dx * cs - dy * sn;
      final ry = dx * sn + dy * cs;
      return Offset(c.dx + rx / sz.width, c.dy + ry / sz.height);
    }, fsScale: scale, wScale: scale);
  }

  void _copySel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final add = <_Item>[];
    const d = Offset(0.03, 0.03);
    for (final it in List<_Item>.of(list)) {
      if (!_sel.contains(it)) continue;
      if (it is _BStroke) {
        add.add(_BStroke(it.pts.map((p) => p + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev);
      } else if (it is _BText) {
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font));
      }
    }
    list.addAll(add);
    _sel
      ..clear()
      ..addAll(add);
    setState(() => _ver++);
    _tick.value++;
  }

  void _recolorSel(Color c) {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final next = <_Item>{};
    for (var i = 0; i < list.length; i++) {
      final it = list[i];
      if (!_sel.contains(it)) continue;
      _Item? r;
      if (it is _BStroke) {
        r = _BStroke(it.pts, c, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev;
      } else if (it is _BText) {
        r = _BText(it.rect, it.text, c, it.fs, it.cover, it.font);
      }
      if (r != null) {
        list[i] = r;
        next.add(r);
      }
    }
    _sel
      ..clear()
      ..addAll(next);
    setState(() => _ver++);
    _tick.value++;
  }

  void _delSel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    list.removeWhere(_sel.contains);
    _sel.clear();
    setState(() => _ver++);
    _tick.value++;
  }

  Widget _auxRow() {
    if (_aux == 1 && _sel.isNotEmpty) return const SizedBox.shrink();
    Widget chip(String label, VoidCallback onTap, IconData icon) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ActionChip(
            avatar: Icon(icon, size: 16),
            label: Text(label, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            onPressed: onTap,
          ),
        );
    final children = <Widget>[];
    if (_aux == 2) {
      if (_stCat == 4) {
        for (final st in _stStamps) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(st.$1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(st.$2))),
              visualDensity: VisualDensity.compact,
              selected: _sticker == st.$1,
              onSelected: (_) => setState(() {
                _sticker = st.$1;
                _stickerColor = Color(st.$2);
              }),
            ),
          ));
        }
      } else {
        for (final s in _stEmoji[_stCat]) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ChoiceChip(
              label: Text(s, style: const TextStyle(fontSize: 18)),
              visualDensity: VisualDensity.compact,
              selected: _sticker == s,
              onSelected: (_) => setState(() => _sticker = s),
            ),
          ));
        }
      }
    } else if (_aux == 3) {
      for (final m in const [(false, 'İz'), (true, 'Nokta')]) {
        children.add(Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(m.$2, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            selected: _laserDot == m.$1,
            onSelected: (_) => setState(() => _laserDot = m.$1),
          ),
        ));
      }
      children.add(const Padding(
        padding: EdgeInsets.only(top: 13, left: 6),
        child: Text('Parmağınla sayfada işaret et.', style: TextStyle(fontSize: 12)),
      ));
    } else if (_aux == 1) {
      if (_sel.isEmpty) {
        for (final m in const [(false, 'Serbest'), (true, 'Dikdörtgen')]) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(m.$2, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              selected: _lassoRect == m.$1,
              onSelected: (_) => setState(() => _lassoRect = m.$1),
            ),
          ));
        }
        for (final m in const [(1, 'Çizgiler'), (2, 'Yazı ve çıkartma')]) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              label: Text(m.$2, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              selected: (_selKinds & m.$1) != 0,
              onSelected: (v) => setState(() {
                final nk = v ? (_selKinds | m.$1) : (_selKinds & ~m.$1);
                _selKinds = nk == 0 ? m.$1 : nk;
              }),
            ),
          ));
        }
        children.add(chip('Öğelerim', _elemSheet, Icons.widgets_outlined));
        if (_clip.isNotEmpty) children.add(chip('Yapıştır', _pasteClip, Icons.paste));
      } else {
        children.addAll([
          chip('Büyüt', () => _selOp(scale: 1.15), Icons.zoom_in),
          chip('Küçült', () => _selOp(scale: 1 / 1.15), Icons.zoom_out),
          chip('Sola döndür', () => _selOp(rot: -math.pi / 12), Icons.rotate_left),
          chip('Sağa döndür', () => _selOp(rot: math.pi / 12), Icons.rotate_right),
          chip('Kopyala', _copySel, Icons.copy),
          chip('Sil', _delSel, Icons.delete_outline),
          _paletteBtn(onPick: _recolorSel),
          for (final c in _palette)
            GestureDetector(
              onTap: () => _recolorSel(c),
              child: Container(
                width: 26,
                height: 26,
                margin: const EdgeInsets.fromLTRB(4, 9, 4, 9),
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
              ),
            ),
          chip('Bitti', () => setState(() {
                _sel.clear();
                _tick.value++;
              }), Icons.check),
        ]);
      }
    }
    final row = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: children,
      ),
    );
    if (_aux != 2) return row;
    final cats = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          for (var i = 0; i < _stCatNames.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(_stCatNames[i], style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                selected: _stCat == i,
                onSelected: (_) => setState(() {
                  _stCat = i;
                  if (i == 4) {
                    _sticker = _stStamps.first.$1;
                    _stickerColor = Color(_stStamps.first.$2);
                  } else {
                    _sticker = _stEmoji[i].first;
                  }
                }),
              ),
            ),
          const SizedBox(width: 6),
          _sizeChip(0, 'Küçük'),
          _sizeChip(1, 'Orta'),
          _sizeChip(2, 'Büyük'),
        ],
      ),
    );
    return Column(mainAxisSize: MainAxisSize.min, children: [cats, row]);
  }

  // Post-it kagidinin ustune cizilen cizgiyi post-it'e baglar (post-it tasininca birlikte gider).
  bool _dropOnPostIt(int pn, _BStroke st) {
    if (st.pts.length < 2) return false;
    final sz = _pageSz[pn];
    if (sz == null) return false;
    final notes = _postits.forPage(pn);
    for (final n in notes.reversed) {
      final side = n.s * sz.width;
      if (side <= 0) continue;
      final cx = n.fx * sz.width + side / 2;
      final cy = n.fy * sz.height + side / 2;
      final cs = math.cos(n.rot);
      final sn = math.sin(n.rot);
      final loc = <Offset>[];
      var inside = 0;
      for (final p in st.pts) {
        final vx = p.dx * sz.width - cx;
        final vy = p.dy * sz.height - cy;
        final u = (vx * cs + vy * sn) / side + 0.5;
        final v = (-vx * sn + vy * cs) / side + 0.5;
        loc.add(Offset(u, v));
        if (u >= 0 && u <= 1 && v >= 0 && v <= 1) inside++;
      }
      if (inside * 100 >= st.pts.length * 60) {
        final hl = st.kind == 1;
        _pushHist();
        n.strokes.add(PStroke(
          st.color.toARGB32(),
          st.widthFrac * sz.width / side / (hl ? 3.0 : 1.0),
          hl ? 2 : 0,
          loc,
        ));
        _postits.changed();
        return true;
      }
    }
    return false;
  }

  bool _favsLoaded = false;
  final List<FavPen> _favs = [];

  Widget _favRow() {
    if (!_favsLoaded) {
      _favsLoaded = true;
      FavStore.load().then((l) {
        if (!mounted) return;
        setState(() {
          _favs
            ..clear()
            ..addAll(l);
        });
      });
    }
    const tools = [_Tool.pen, _Tool.hl, _Tool.line];
    final ti = tools.indexOf(_tool);
    const icons = [Icons.edit, Icons.highlight, Icons.horizontal_rule];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              avatar: const Icon(Icons.star_border, size: 16),
              label: const Text('Favori ekle', style: TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (ti < 0) return;
                if (_favs.length >= 8) {
                  _snack('En fazla 8 favori kalem.');
                  return;
                }
                setState(() => _favs.add(FavPen(
                      ti,
                      (_toolColor[_tool] ?? Colors.black).toARGB32(),
                      _sizeIdx,
                      _wMul,
                    )));
                FavStore.save(_favs);
                _snack('Favori kalem kaydedildi. Silmek için üzerine uzun bas.');
              },
            ),
          ),
          for (var i = 0; i < _favs.length; i++)
            GestureDetector(
              onTap: () {
                final f = _favs[i];
                final t = tools[f.tool.clamp(0, 2).toInt()];
                _setTool(t);
                setState(() {
                  _toolColor[t] = Color(f.color);
                  _sizeIdx = f.size.clamp(0, 2).toInt();
                  _wMul = f.mul;
                });
              },
              onLongPress: () {
                setState(() => _favs.removeAt(i));
                FavStore.save(_favs);
                _snack('Favori kalem silindi.');
              },
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.fromLTRB(0, 5, 8, 5),
                decoration: BoxDecoration(
                  color: Color(_favs[i].color),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54, width: 1.5),
                ),
                child: Icon(
                  icons[_favs[i].tool.clamp(0, 2).toInt()],
                  size: 10.0 + _favs[i].mul * 4 + _favs[i].size * 2,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _paletteBtn({void Function(Color)? onPick}) {
    return GestureDetector(
      onTap: () async {
        final cur = _toolColor[_tool] ?? Colors.black;
        final c = await showColorPalette(context, cur);
        if (c == null || !mounted) return;
        if (onPick != null) {
          onPick(c);
        } else {
          setState(() => _toolColor[_tool] = c);
        }
      },
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.fromLTRB(4, 7, 8, 7),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const SweepGradient(
            colors: [Colors.red, Colors.yellow, Colors.green, Colors.cyan, Colors.blue, Colors.purple, Colors.red],
          ),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: const Icon(Icons.palette_outlined, size: 16, color: Colors.white),
      ),
    );
  }

  Timer? _tapT;
  Offset? _lastTapPos;
  int _lastTapMs = 0;

  void _onTapUp(Offset p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastTapPos;
    if (prev != null && now - _lastTapMs < 320 && (p - prev).distance < 56) {
      _tapT?.cancel();
      _lastTapPos = null;
      _doubleTapZoom(p);
      return;
    }
    _lastTapPos = p;
    _lastTapMs = now;
    _tapT?.cancel();
    _tapT = Timer(const Duration(milliseconds: 300), () {
      _lastTapPos = null;
      if (mounted) _toggleFs();
    });
  }

  Future<void> _doubleTapZoom(Offset p) async {
    try {
      final dynamic c = _controller;
      Offset center = p;
      try {
        final inv = Matrix4.copy(_controller.value)..invert();
        center = MatrixUtils.transformPoint(inv, p);
      } catch (_) {}
      await c.zoomUp(loop: true, zoomCenter: center);
    } catch (_) {}
  }

  final Map<int, Offset> _sp = {};
  double _pinchD = 1;
  double _pinchA = 0;

  bool _selPinchDown(PointerDownEvent e, int pn, Size size) {
    if (_aux != 1 ||
        _sel.isEmpty ||
        _ptr == null ||
        _selDrag == null ||
        _selPage != pn ||
        _sp.containsKey(e.pointer)) {
      return false;
    }
    _sp[_ptr!] = _lastPx ?? _selDrag!;
    _sp[e.pointer] = e.localPosition;
    final l = _sp.values.toList();
    _pinchD = math.max((l[0] - l[1]).distance, 1.0);
    _pinchA = (l[1] - l[0]).direction;
    _pushHist();
    return true;
  }

  void _selPinchMove(PointerMoveEvent e, Size size) {
    _sp[e.pointer] = e.localPosition;
    if (_sp.length != 2) return;
    final l = _sp.values.toList();
    final d = math.max((l[0] - l[1]).distance, 1.0);
    final a = (l[1] - l[0]).direction;
    var da = a - _pinchA;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    final f = (d / _pinchD).clamp(0.5, 2.0).toDouble();
    _pinchD = d;
    _pinchA = a;
    _selOp(scale: f, rot: da, hist: false);
  }

  Rect? _barRect(int pn, Size size) {
    if (_aux != 1 || _sel.isEmpty || _selPage != pn) return null;
    final box = _selBox();
    if (box == null) return null;
    const w = 336.0;
    const h = 44.0;
    var top = box.top * size.height - h - 14;
    if (top < 0) top = box.bottom * size.height + 18;
    final left = (box.center.dx * size.width - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
    return Rect.fromLTWH(left, top, w, h);
  }

  bool _barHit(Offset p, int pn, Size size) {
    final r = _barRect(pn, size);
    return r != null && r.inflate(4).contains(p);
  }

  Widget _floatBar(int pn, Size size) {
    final r = _barRect(pn, size);
    if (r == null) return const SizedBox.shrink();
    Widget b(IconData i, String tip, VoidCallback f, {Color? c}) => IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          icon: Icon(i, size: 20, color: c ?? Colors.white),
          onPressed: f,
        );
    return Positioned(
      left: r.left,
      top: r.top,
      width: r.width,
      height: r.height,
      child: Material(
        color: const Color(0xEE1B1B26),
        elevation: 6,
        borderRadius: BorderRadius.circular(22),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            b(Icons.content_cut, 'Kes', _cutSel),
            b(Icons.copy, 'Kopyala', _copyClip),
            b(Icons.control_point_duplicate, 'Çoğalt', _copySel),
            b(Icons.palette_outlined, 'Renk', () async {
              final c = await showColorPalette(context, Colors.black);
              if (c != null && mounted) _recolorSel(c);
            }),
            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),
            b(Icons.more_horiz, 'Daha fazla', _selMore),
            b(Icons.check, 'Bitti', () {
              setState(() => _sel.clear());
              _tick.value++;
            }),
          ],
        ),
      ),
    );
  }

  void _pDown(PointerDownEvent e, int pn, Size size) {
    _holdP = null;
    if (_tmpTool == null && _drawing && _ptr == null && _tool != _Tool.eraser && _tool != _Tool.off && (e.kind == PointerDeviceKind.invertedStylus || (e.kind == PointerDeviceKind.stylus && (e.buttons & kSecondaryStylusButton) != 0))) {
      _tmpTool = _tool;
      _tmpPtr = e.pointer;
      _tool = _Tool.eraser;
    }
    if (_ruler && _aux == 0 && _drawing && _tool != _Tool.eraser && _ptr == null && size.width > 0) {
      final z = _rulerZone(pn, e.localPosition, size);
      if (z != 0) {
        _rulerMode = z;
        _rulerPtr = e.pointer;
        _rulerLast = e.localPosition;
        HapticFeedback.selectionClick();
        return;
      }
    }
    if (_aux == 1 && _selPinchDown(e, pn, size)) return;
    if (_aux != 0 && _drawing && size.width > 0 && size.height > 0 && _ptr == null) {
      _auxDown(e, pn, size);
      return;
    }
    if (_stylusOnly && e.kind == PointerDeviceKind.touch) return;
    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {
      // Ikinci parmak: islemi iptal et.
      _cancelLive();
      return;
    }
    _ptr = e.pointer;
    _pSum = 0;
    _pN = 0;
    _livePage = pn;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        final kind = _tool == _Tool.hl ? (_tape ? 3 : 1) : (_tool == _Tool.line ? 2 : 0);
        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool) * (kind == 3 ? 1.5 : 1.0), kind)..pen = (kind == 0 ? _penType : 0)..opt = (kind == 0 ? _lnStyle : (kind == 1 ? _hlTip : 0))..sh = (kind == 0 && _penType == 1 ? _penSharp : 5);
      case _Tool.fix:
      case _Tool.redact:
        _liveStart = n;
        _liveRect = Rect.fromPoints(n, n);
      case _Tool.text:
        _liveStart = n;
      case _Tool.eraser:
        _pushHist();
        _erased = false;
        _eRing = e.localPosition;
        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;
        _eraseAt(pn, e.localPosition, size);
      case _Tool.off:
        break;
    }
    _tick.value++;
  }

  void _pMove(PointerMoveEvent e, Size size) {
    if (_rulerMove(e, size)) return;
    if (_aux == 1 && _sp.length == 2 && _sp.containsKey(e.pointer)) {
      _selPinchMove(e, size);
      return;
    }
    if (e.pointer != _ptr) return;
    final hp = e.localPosition;
    if (_holdP == null || (hp - _holdP!).distance > 8) {
      _holdP = hp;
      _holdT = e.timeStamp.inMilliseconds;
    }
    if (_aux != 0) {
      _auxMove(e, size);
      return;
    }
    if (e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus) {
      _pSum += e.pressure;
      _pN++;
    }
    final last = _lastPx;
    // Yakin noktalar atlanir (sayfa koordinatinda): hafif ve akici cizim.
    if (last != null && (e.localPosition - last).distanceSquared < 2.0) return;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        _live?.pts.add(n);
      case _Tool.fix:
      case _Tool.redact:
        final st = _liveStart;
        if (st != null) _liveRect = Rect.fromPoints(st, n);
      case _Tool.eraser:
        _eRing = e.localPosition;
        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;
        _eraseAt(_livePage, e.localPosition, size);
      case _Tool.text:
      case _Tool.off:
        break;
    }
    _tick.value++;
  }

  bool _isScribble(_BStroke s) {
    final p = s.pts;
    if (p.length < 12) return false;
    double minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    double path = 0;
    int rev = 0;
    int sign = 0;
    for (int i = 0; i < p.length; i++) {
      minX = math.min(minX, p[i].dx);
      maxX = math.max(maxX, p[i].dx);
      minY = math.min(minY, p[i].dy);
      maxY = math.max(maxY, p[i].dy);
      if (i == 0) continue;
      path += (p[i] - p[i - 1]).distance;
      final dx = p[i].dx - p[i - 1].dx;
      if (dx.abs() < 0.002) continue;
      final sg = dx > 0 ? 1 : -1;
      if (sign != 0 && sg != sign) rev++;
      sign = sg;
    }
    final w = maxX - minX;
    final h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    return rev >= 4 && diag < 0.3 && diag > 0.02 && path > diag * 3.5;
  }

  bool _scribbleErase(int pn, _BStroke s) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return false;
    double minX = s.pts.first.dx, maxX = minX, minY = s.pts.first.dy, maxY = minY;
    for (final o in s.pts) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final box = Rect.fromLTRB(minX - 0.01, minY - 0.01, maxX + 0.01, maxY + 0.01);
    bool hits(_Item it) {
      if (it is! _BStroke) return false;
      if (_locked.contains(it)) return false;
      for (final o in it.pts) {
        if (box.contains(o)) return true;
      }
      return false;
    }

    if (!list.any(hits)) return false;
    _pushHist();
    list.removeWhere(hits);
    return true;
  }

  Future<void> _pUp(PointerUpEvent e) async {
    await _pUp0(e);
    final back = _tmpTool;
    if (back != null && e.pointer == _tmpPtr) {
      _tmpTool = null;
      _tmpPtr = null;
      if (mounted) setState(() => _tool = back);
    }
  }

  Future<void> _pUp0(PointerUpEvent e) async {
    if (_rulerPtr != null && e.pointer == _rulerPtr) {
      _rulerPtr = null;
      _rulerMode = 0;
      return;
    }
    if (_sp.containsKey(e.pointer)) {
      _sp.remove(e.pointer);
      if (e.pointer != _ptr) return;
    }
    if (e.pointer != _ptr) return;
    _ptr = null;
    _eRing = null;
    _tick.value++;
    if (_aux != 0) {
      _auxUp();
      return;
    }
    final pn = _livePage;
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        final s = _live;
        _live = null;
        if (s != null) {
          var fin = s;
          if (s.kind == 1 && s.pts.length > 2) {
            var y0 = s.pts.first.dy;
            var y1 = y0;
            var sy = 0.0;
            for (final o in s.pts) {
              y0 = math.min(y0, o.dy);
              y1 = math.max(y1, o.dy);
              sy += o.dy;
            }
            if (y1 - y0 < 0.008 && (s.pts.last.dx - s.pts.first.dx).abs() > 0.03) {
              final ay = sy / s.pts.length;
              fin = _BStroke([Offset(s.pts.first.dx, ay), Offset(s.pts.last.dx, ay)], s.color, s.widthFrac, 1)..opt = s.opt;
            }
          }
          if (s.kind == 3 && _tapeToggle(pn, s)) {
            _tick.value++;
            if (mounted) setState(() => _ver++);
            return;
          }
          if (s.kind == 1 && _hlStraight && s.pts.length > 1) {
            fin = _BStroke([s.pts.first, s.pts.last], s.color, s.widthFrac, 1)..opt = s.opt;
          }
          if (s.kind == 1 && identical(fin, s) && _hlStab > 0 && s.pts.length >= 5) {
            var hp = s.pts;
            for (var k = 0; k < _hlStab * 2; k++) {
              final sp = <Offset>[hp.first];
              for (var i = 1; i < hp.length - 1; i++) {
                sp.add((hp[i - 1] + hp[i] * 2.0 + hp[i + 1]) / 4.0);
              }
              sp.add(hp.last);
              hp = sp;
            }
            fin = _BStroke(hp, s.color, s.widthFrac, 1)..opt = s.opt;
          }
          if (s.kind == 0 && _holdShape && !_ruler && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550 && _isLoop(s.pts)) {
            final hit = _selectInPoly(pn, s.pts);
            if (hit.isNotEmpty) {
              setState(() {
                _aux = 1;
                _selPage = pn;
                _nav = false;
                _sel
                  ..clear()
                  ..addAll(hit);
              });
              HapticFeedback.mediumImpact();
              _tick.value++;
              return;
            }
          }
          if (s.kind == 0 && _holdShape && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0)..fill = _shapeFill && _closedPts(fx);
          }
          if (_ruler && s.kind == 0 && s.pts.length > 1) {
            final sn = _rulerSnap(pn, s.pts.first, s.pts.last);
            if (sn != null) {
              fin = _BStroke([sn.$1, sn.$2], s.color, s.widthFrac, 0)..sh = s.sh;
              _rulerMsg(pn, sn.$1, sn.$2);
            } else {
              final rEnd = _rulerEnd(pn, s.pts.first, s.pts.last);
              fin = _BStroke([s.pts.first, rEnd], s.color, s.widthFrac, 0)..sh = s.sh;
              _rulerMsg(pn, s.pts.first, rEnd);
            }
          }
          if (_shapeFix && !_ruler && s.kind == 0) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0)..fill = _shapeFill && _closedPts(fx);
          }
          if (identical(fin, s) && fin.kind == 0) {
            var pts = fin.pts;
            var wf = fin.widthFrac;
            if (_smoothOn && pts.length >= 5) {
              for (var k = 0; k < _smoothPasses; k++) {
                final sp = <Offset>[pts.first];
                for (var i = 1; i < pts.length - 1; i++) {
                  sp.add((pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) / 4.0);
                }
                sp.add(pts.last);
                pts = sp;
              }
            }
            if (_pressOn && _pN > 3) {
              final mean = _pSum / _pN;
              wf = wf * (0.5 + mean).clamp(0.6, 1.5).toDouble();
            }
            fin = _BStroke(pts, fin.color, wf, 0)..pen = s.pen..opt = s.opt..sh = s.sh;
          }
          if (s.kind == 2 && s.pts.length >= 2) {
            final a = s.pts.first;
            final b = s.pts.last;
            if ((b.dx - a.dx).abs() < 0.01) {
              _tick.value++;
              if (mounted) setState(() => _ver++);
              return;
            }
            fin = _BStroke([a, Offset(b.dx, a.dy)], s.color, s.widthFrac, 2);
          }
          if (_dropOnPostIt(pn, fin)) {
            _tick.value++;
            if (mounted) setState(() => _ver++);
            return;
          }
          if (_snapHl && fin.kind == 1 && fin.pts.length > 1) {
            final snapped = await _snapHighlight(pn, fin);
            if (snapped != null && snapped.isNotEmpty) {
              _pushHist();
              _items.putIfAbsent(pn, () => []).addAll(snapped);
              _tick.value++;
              if (mounted) setState(() => _ver++);
              return;
            }
          }
          if (s.kind != 1 && s.kind != 2 && _isScribble(s) && _scribbleErase(pn, s)) {
            HapticFeedback.heavyImpact();
          } else {
            _pushHist();
            _items.putIfAbsent(pn, () => []).add(fin);
          }
        }
      case _Tool.fix:
        final r = _liveRect;
        _liveRect = null;
        _liveStart = null;
        _tick.value++;
        if (r != null) await _placeFix(pn, r);
      case _Tool.redact:
        final rrd = _liveRect;
        _liveRect = null;
        _liveStart = null;
        _tick.value++;
        if (rrd != null && rrd.width > 0.01 && rrd.height > 0.004) {
          _pushHist();
          _items.putIfAbsent(pn, () => []).add(_BRedact(rrd));
        }
      case _Tool.text:
        final p = _liveStart;
        _liveStart = null;
        if (p != null) await _placeText(pn, p);
      case _Tool.eraser:
        if (!_erased && _hist.isNotEmpty) _hist.removeLast();
        if (_eraseBack) _setTool(_Tool.pen);
      case _Tool.off:
        break;
    }
    if (mounted) setState(() => _ver++);
    _tick.value++;
  }

  void _pCancel(PointerCancelEvent e) {
    if (_rulerPtr != null && e.pointer == _rulerPtr) {
      _rulerPtr = null;
      _rulerMode = 0;
      return;
    }
    _sp.remove(e.pointer);
    final back = _tmpTool;
    if (back != null && e.pointer == _tmpPtr) {
      _tmpTool = null;
      _tmpPtr = null;
      _tool = back;
    }
    if (e.pointer != _ptr) return;
    _cancelLive();
  }

  Future<String?> _askText(String title, String hint, {String initial = ''}) {
    final ctrl = TextEditingController(text: initial);
    ctrl.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  // Sayfadaki kelimeleri (konum + font) okur; sayfa basina bir kez.
  Future<List<_Wd>> _wordsFor(int pn) async {
    final c = _wordCache[pn];
    if (c != null) return c;
    if (_fileLen > kEditMaxBytes) return const [];
    final w = await _readWords(widget.file.path, pn - 1);
    _wordCache[pn] = w;
    return w;
  }

  // Yazi Duzelt: dokunulan/secilen mevcut kelimeler bulunur, sadece onlar
  // kapatilir, yeni yazi PDF'in kendi font ailesi/boyutuyla yazilir.
  Future<void> _placeFix(int pn, Rect r) async {
    var rr = r;
    if (rr.width < 0.02 || rr.height < 0.006) {
      rr = Rect.fromCenter(
        center: r.center,
        width: math.max(r.width, 0.03),
        height: math.max(r.height, 0.012),
      );
    }
    List<_Wd> words = const [];
    setState(() => _busy = true);
    try {
      words = await _wordsFor(pn);
    } catch (_) {
      words = const [];
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    final hits = words
        .where((w) =>
            w.r > rr.left && w.l < rr.right && w.b > rr.top && w.t < rr.bottom)
        .toList();
    Rect cover = rr;
    String initial = '';
    String font = '';
    double fs = rr.height * 0.72;
    if (hits.isNotEmpty) {
      // En yakin satiri sec (tek satir duzeltilir).
      hits.sort((a, b) => ((a.t + a.b) / 2 - rr.center.dy)
          .abs()
          .compareTo(((b.t + b.b) / 2 - rr.center.dy).abs()));
      final line = hits.first.line;
      final sel = hits.where((w) => w.line == line).toList()
        ..sort((a, b) => a.l.compareTo(b.l));
      var l = sel.first.l, t = sel.first.t, rt = sel.first.r, b = sel.first.b;
      for (final w in sel) {
        l = math.min(l, w.l);
        t = math.min(t, w.t);
        rt = math.max(rt, w.r);
        b = math.max(b, w.b);
      }
      cover = Rect.fromLTRB(l - 0.001, t - 0.001, rt + 0.001, b + 0.001);
      initial = sel.map((w) => w.text).join(' ');
      font = sel.first.font;
      if (sel.first.fs > 0) fs = sel.first.fs;
    }

    final t = await _askText(
      hits.isNotEmpty ? 'Yazıyı Düzelt' : 'Yazıyı Değiştir',
      'Yeni metni yazın',
      initial: initial,
    );
    if (t == null || t.trim().isEmpty) return;
    if (t.trim() == initial.trim()) return;
    _pushHist();
    _items.putIfAbsent(pn, () => []).add(
          _BText(cover, t.trim(), _toolColor[_Tool.fix]!, fs, true, font),
        );
  }

  Future<void> _placeText(int pn, Offset p) async {
    final t = await _askText('Metin Ekle', 'Yazılacak metin');
    if (t == null || t.trim().isEmpty) return;
    final fs = _textFs[_sizeIdx] * _wMul;
    final left = p.dx.clamp(0.0, 0.85).toDouble();
    final w = math.min(0.6, 0.98 - left);
    final top = p.dy.clamp(0.0, 0.97).toDouble();
    _pushHist();
    _items.putIfAbsent(pn, () => []).add(
          _BText(
            Rect.fromLTWH(left, top, w, fs * 1.5),
            t.trim(),
            _toolColor[_Tool.text]!,
            fs,
            false,
          ),
        );
  }

  // ---- Silgi ----

  double _segDist(Offset a, Offset b, Offset p) {
    final ab = b - a;
    final l2 = ab.distanceSquared;
    if (l2 == 0) return (p - a).distance;
    final ap = p - a;
    var t = (ap.dx * ab.dx + ap.dy * ab.dy) / l2;
    t = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return (p - (a + ab * t)).distance;
  }

  bool _hit(_BStroke s, Offset p, Size size, double rad) {
    var a = _px(s.pts.first, size);
    if (s.pts.length == 1) return (a - p).distance < rad;
    for (int i = 1; i < s.pts.length; i++) {
      final b = _px(s.pts[i], size);
      if (_segDist(a, b, p) < rad) return true;
      a = b;
    }
    return false;
  }

  void _eraseOnPostIt(int pn, Offset p, Size size) {
    for (final n in _postits.forPage(pn)) {
      final side = n.s * size.width;
      if (side <= 0) continue;
      final rad = _eraseR[_sizeIdx] * _eraseMul * size.width / side;
      final vx = p.dx - (n.fx * size.width + side / 2);
      final vy = p.dy - (n.fy * size.height + side / 2);
      final cs = math.cos(n.rot);
      final sn = math.sin(n.rot);
      final q = Offset((vx * cs + vy * sn) / side + 0.5, (-vx * sn + vy * cs) / side + 0.5);
      final before = n.strokes.length;
      n.strokes.removeWhere((st) {
        if ((_eraseKinds & (st.kind == 2 ? 2 : 1)) == 0) return false;
        final r = rad + st.w / 2;
        for (var i = 0; i < st.pts.length; i++) {
          final a = st.pts[i];
          final b = i + 1 < st.pts.length ? st.pts[i + 1] : a;
          final ab = b - a;
          final len = ab.distanceSquared;
          final t = len == 0 ? 0.0 : (((q - a).dx * ab.dx + (q - a).dy * ab.dy) / len).clamp(0.0, 1.0).toDouble();
          if ((a + ab * t - q).distance < r) return true;
        }
        return false;
      });
      if (n.strokes.length != before) {
        _erased = true;
        _ver++;
        _postits.changed();
      }
    }
  }

  void _eraseAt(int pn, Offset p, Size size) {
    _eraseOnPostIt(pn, p, size);
    final list = _items[pn];
    if (list == null || list.isEmpty) return;
    final rad = _eraseR[_sizeIdx] * _eraseMul * size.width;
    final out = <_Item>[];
    var changed = false;
    for (final it in list) {
      if (!_eraseOk(it)) {
        out.add(it);
        continue;
      }
      if (it is _BText) {
        final r = Rect.fromLTRB(
          it.rect.left * size.width,
          it.rect.top * size.height,
          it.rect.right * size.width,
          it.rect.bottom * size.height,
        );
        if (r.inflate(rad * 0.5).contains(p)) {
          changed = true;
          continue;
        }
        out.add(it);
      } else if (it is _BRedact) {
        final r = Rect.fromLTRB(
          it.rect.left * size.width,
          it.rect.top * size.height,
          it.rect.right * size.width,
          it.rect.bottom * size.height,
        );
        if (r.inflate(rad * 0.5).contains(p)) {
          changed = true;
          continue;
        }
        out.add(it);
      } else if (it is _BStroke) {
        if (!_hit(it, p, size, rad)) {
          out.add(it);
          continue;
        }
        if ((_eraseMode != 1 && _eraseMode != 3) || it.kind == 2) {
          changed = true;
          continue;
        }
        // Alan silgi: yaklasan noktalar silinir, cizgi bolunur.
        final src = _eraseMode == 3 ? _densify(it.pts, size, rad / 3) : it.pts;
        final anyPt = src.any((pt) => (_px(pt, size) - p).distance < rad);
        if (!anyPt) {
          out.add(it);
          continue;
        }
        changed = true;
        var run = <Offset>[];
        for (final pt in src) {
          if ((_px(pt, size) - p).distance < rad) {
            if (run.length >= 2) {
              out.add(_BStroke(run, it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev);
            }
            run = <Offset>[];
          } else {
            run.add(pt);
          }
        }
        if (run.length >= 2) {
          out.add(_BStroke(run, it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev);
        }
      }
    }
    if (changed) {
      _items[pn] = out;
      _erased = true;
      _ver++;
    }
  }

  bool _selHit = false;
  int _selPtrs = 0;
  Offset? _selDown;
  int _selMs = 0;

  Rect _selRect(Rect r, Size s) => Rect.fromLTRB(
        r.left * s.width,
        r.top * s.height,
        r.right * s.width,
        r.bottom * s.height,
      );

  void _selectAt(int pn, Offset p, Size size) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return;
    final rad = 0.022 * size.width;
    for (var i = list.length - 1; i >= 0; i--) {
      final it = list[i];
      var hit = false;
      if (it is _BStroke) {
        hit = _hit(it, p, size, math.max(rad, it.widthFrac * size.width / 2));
      } else if (it is _BText) {
        hit = _selRect(it.rect, size).inflate(rad * 0.5).contains(p);
      } else if (it is _BRedact) {
        hit = _selRect(it.rect, size).contains(p);
      }
      if (hit) {
        _selHit = true;
        _editItem(pn, it);
        return;
      }
    }
  }

  Future<void> _editItem(int pn, _Item it) async {
    HapticFeedback.selectionClick();
    String label = 'Çizgi';
    if (it is _BText) {
      label = 'Not';
    } else if (it is _BRedact) {
      label = 'Karartma';
    } else if (it is _BStroke) {
      if (it.kind == 1) label = 'Vurgu';
      if (it.kind == 2) label = 'Alt çizgi';
    }
    final isText = it is _BText;
    final isRedact = it is _BRedact;
    final Object? act = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              if (!isRedact)
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final c in _palette)
                      GestureDetector(
                        onTap: () => Navigator.pop(ctx, c),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black12),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (isText)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'edit'),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Düzenle'),
                      ),
                    ),
                  if (isText) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.pop(ctx, 'del'),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Sil'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (act == null || !mounted) return;
    final list = _items[pn];
    if (list == null) return;
    final idx = list.indexOf(it);
    if (idx < 0) return;
    if (act == 'del') {
      _pushHist();
      setState(() {
        list.removeAt(idx);
        _ver++;
      });
      _tick.value++;
      return;
    }
    if (act == 'edit') {
      final cur = list[idx];
      if (cur is! _BText) return;
      final t = await _askText('Notu düzenle', 'Metin', initial: cur.text);
      if (t == null || t.trim().isEmpty || !mounted) return;
      final l2 = _items[pn];
      if (l2 == null) return;
      final i2 = l2.indexOf(cur);
      if (i2 < 0) return;
      final _Item nt = _BText(cur.rect, t.trim(), cur.color, cur.fs, cur.cover, cur.font);
      _pushHist();
      setState(() {
        l2[i2] = nt;
        _ver++;
      });
      _tick.value++;
      return;
    }
    if (act is Color) {
      final cur = list[idx];
      _Item? made;
      if (cur is _BStroke) {
        made = _BStroke(cur.pts, act.withValues(alpha: cur.color.a), cur.widthFrac, cur.kind)..pen = cur.pen..opt = cur.opt..sh = cur.sh..fill = cur.fill..rev = cur.rev;
      } else if (cur is _BText) {
        made = _BText(cur.rect, cur.text, act, cur.fs, cur.cover, cur.font);
      }
      if (made == null) return;
      final _Item nw = made;
      _pushHist();
      setState(() {
        list[idx] = nw;
        _ver++;
      });
      _tick.value++;
    }
  }

  List<Widget> _pageOverlays(BuildContext context, Rect pageRect, PdfPage page) {
    final pn = page.pageNumber;
    _pageSz[pn] = Size(page.width, page.height);
    return [
      Positioned.fill(
        child: PostItLayer(
          controller: _postits,
          page: pn,
          pageSize: pageRect.size,
          zoom: () => _controller.value.getMaxScaleOnAxis(),
          total: _total.value,
          onFix: () {
            if (_nav) setState(() => _nav = false);
          },
        ),
      ),
      Positioned.fill(
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, __) {
            final items = _items[pn] ?? const <_Item>[];
            final size = pageRect.size;
            final ink = Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _BInkPainter(_hideInk ? const <_Item>[] : items, _hideInk ? -1 : _ver)),
                ),
                CustomPaint(
                  painter: _BLivePainter(
                    () => _livePage == pn ? _live : null,
                    () => _livePage == pn ? _liveRect : null,
                    _tick,
                    () => (_tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,
                  ),
                ),
                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),
                CustomPaint(
                  painter: _RulerPainter(
                    () => (_ruler && _page.value == pn) ? [_rulerCx, _rulerCy, _rulerRot, _rulerUnit.toDouble(), (_pageSz[pn] ?? const Size(595, 842)).width] : null,
                    _tick,
                  ),
                ),
                if (_aux == 1 && _sel.isNotEmpty && _selPage == pn) _floatBar(pn, size),
              ],
            );
            if (!_drawing) {
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  _selPtrs++;
                  _selDown = _selPtrs == 1 ? e.localPosition : null;
                  _selMs = e.timeStamp.inMilliseconds;
                },
                onPointerUp: (e) {
                  final d = _selDown;
                  _selPtrs = _selPtrs > 0 ? _selPtrs - 1 : 0;
                  if (d != null &&
                      (e.localPosition - d).distance < 10 &&
                      e.timeStamp.inMilliseconds - _selMs < 250) {
                    _selectAt(pn, e.localPosition, size);
                  }
                  _selDown = null;
                },
                onPointerCancel: (_) {
                  _selPtrs = 0;
                  _selDown = null;
                },
                child: IgnorePointer(child: ink),
              );
            }
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _pDown(e, pn, size),
              onPointerMove: (e) => _pMove(e, size),
              onPointerUp: (e) => _pUp(e),
              onPointerCancel: _pCancel,
              child: ink,
            );
          },
        ),
      ),
    ];
  }

  // ---- Kaydetme ve dosya degisimi ----

  Future<Uint8List?> _readEditable() async {
    final len = await widget.file.length();
    if (len > kEditMaxBytes) {
      _snack(
        'Bu dosya ${(len / 1048576).toStringAsFixed(0)} MB. '
        'Bu işlem 100 MB üstü dosyalarda kapalı.',
      );
      return null;
    }
    return widget.file.readAsBytes();
  }

  // Sonucu dosyaya yazar (yedekli) ve okuyucuyu yeni icerikle yeniler.
  Future<void> _applyBytes(Uint8List out, String done) async {
    try {
      File('${widget.file.path}.draft.json').deleteSync();
    } catch (_) {}
    if (!_keepSide) await _inkSideClear(widget.file.path);
    _keepSide = false;
    await PdfService.backupBeforeOverwrite(widget.file);
    final tmp = File('${widget.file.path}.tmp');
    await tmp.writeAsBytes(out, flush: true);
    await tmp.rename(widget.file.path);
    final dir = await getTemporaryDirectory();
    final nf = File(
      '${dir.path}/fastview_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    // Ikinci kez yazmak yerine yerel kopyalama (daha hizli).
    await widget.file.copy(nf.path);
    if (!mounted) return;
    final old = _tempView;
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    final c = PdfViewerController();
    c.addListener(_syncPage);
    final s = PdfTextSearcher(c)..addListener(_onSearch);
    setState(() {
      _items = {};
      _hist.clear();
      _redo.clear();
      _wordCache.clear();
      _tempView = nf;
      _view = nf;
      _controller = c;
      _searcher = s;
      _searched = false;
      _lastQ = '';
      _rev++;
      _total.value = 0;
      _fileLen = out.length;
      _ver++;
    });
    _tick.value++;
    Future.delayed(const Duration(seconds: 3), () {
      try {
        old?.deleteSync();
      } catch (_) {}
    });
    _snack(done);
  }

  Future<void> _busyRun(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      _snack('Hata: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Turkce/unicode metni gorsel olarak olusturur (PNG, 3x netlik).
  Future<(Uint8List, double, double)?> _renderText(
    String text,
    Color color,
    double fsPts,
    String font,
    double maxW,
  ) async {
    final fam = _famOf(font);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fsPts,
          height: 1.15,
          fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
          fontWeight: _isBold(font) ? FontWeight.bold : FontWeight.normal,
          fontStyle: _isItalic(font) ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(20.0, maxW));
    const sc = 3.0;
    final w = tp.width.ceilToDouble() + 2;
    final h = tp.height.ceilToDouble() + 2;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(sc);
    tp.paint(c, const Offset(1, 1));
    final img = await rec.endRecording().toImage((w * sc).ceil(), (h * sc).ceil());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (bd == null) return null;
    return (bd.buffer.asUint8List(), w, h);
  }

  // Karartilacak sayfalari resme cevirip siyah alanlari icine isler.
  Future<Map<int, _RedImg>> _redactImages(
    Uint8List bytes,
    Map<int, List<Rect>> rects,
  ) async {
    final out = <int, _RedImg>{};
    const dpi = 160.0;
    for (final e in rects.entries) {
      await for (final pg in Printing.raster(bytes, pages: [e.key - 1], dpi: dpi)) {
        final png = await pg.toPng();
        final codec = await ui.instantiateImageCodec(png);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final w = img.width.toDouble();
        final h = img.height.toDouble();
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.drawImage(img, Offset.zero, Paint());
        final paint = Paint()..color = Colors.black;
        for (final r in e.value) {
          c.drawRect(
            Rect.fromLTRB(
              r.left * w - 1,
              r.top * h - 1,
              r.right * w + 1,
              r.bottom * h + 1,
            ),
            paint,
          );
        }
        final res = await rec.endRecording().toImage(img.width, img.height);
        final bd = await res.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        res.dispose();
        if (bd != null) {
          out[e.key] = _RedImg(bd.buffer.asUint8List(), w * 72 / dpi, h * 72 / dpi);
        }
        break;
      }
    }
    return out;
  }

  void _addPostIt(int ci, [int? color]) {
    final k = _postits.notes.length % 5;
    _postits.add(PNote(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      page: _page.value,
      fx: 0.29 + k * 0.03,
      fy: 0.30 + k * 0.03,
      s: 0.42,
      ci: ci,
      color: color,
    ));
    setState(() => _nav = true);
    _cancelLive();
    _snack('Post-it eklendi: parmağınla sürükle, yeşil ✓ ile sabitle, sonra kalemle üstüne yaz.');
  }

  Future<void> _saveInk() async {
    if (!_dirty) {
      _snack('Kaydedilecek değişiklik yok.');
      return;
    }
    if (_fileLen > kEditMaxBytes) {
      _snack(
        'Dosya ${(_fileLen / 1048576).toStringAsFixed(0)} MB. Çizimler 100 MB '
        'üstü dosyalara işlenemiyor.',
      );
      return;
    }
    await _busyRun(() async {
      final inks = <_InkRec>[];
      final txts = <_TxtJob>[];
      final redRects = <int, List<Rect>>{};
      final entries = _items.entries.toList();
      for (final e in entries) {
        final pn = e.key;
        for (final it in e.value) {
          if (it is _BStroke) {
            final flat = <double>[];
            for (final o in it.pts) {
              flat
                ..add(o.dx)
                ..add(o.dy);
            }
            if (!(it.kind == 3 && it.rev)) inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind + (it.kind == 0 ? it.pen * 10 : 0) + it.opt * 100 + (it.kind == 0 ? it.sh * 1000 : 0) + (it.fill ? 100000 : 0)));
          } else if (it is _BRedact) {
            redRects.putIfAbsent(pn, () => []).add(it.rect);
          } else if (it is _BText) {
            Uint8List? png;
            double iw = 0, ih = 0;
            if (_needsUnicode(it.text)) {
              final sz = _pageSz[pn] ?? const Size(595, 842);
              final res = await _renderText(
                it.text,
                it.color,
                it.fs * sz.height,
                it.font,
                (1 - it.rect.left) * sz.width,
              );
              if (res != null) {
                png = res.$1;
                iw = res.$2;
                ih = res.$3;
              }
            }
            txts.add(_TxtJob(
              pn,
              it.rect.left,
              it.rect.top,
              it.rect.right,
              it.rect.bottom,
              it.text,
              it.color.toARGB32(),
              it.fs,
              it.cover,
              it.font,
              png,
              iw,
              ih,
            ));
          }
        }
      }
      if (_postits.notes.isNotEmpty) {
        final done = <PNote>[];
        final pb = await PostItUi.burn(widget.file, _postits, done: done);
        if (pb != null) {
          await PdfService.backupBeforeOverwrite(widget.file);
          await widget.file.writeAsBytes(pb, flush: true);
          _postits.notes.removeWhere(done.contains);
          _postits.changed();
        }
      }
      var reds = <int, _RedImg>{};
      if (redRects.isNotEmpty) {
        final bytes = await widget.file.readAsBytes();
        reds = await _redactImages(bytes, redRects);
        if (reds.length != redRects.length) {
          throw 'Karartma için sayfa görüntüsü alınamadı.';
        }
      }
      final inksOrd = [...inks.where((d) => d.$5 % 10 == 1), ...inks.where((d) => d.$5 % 10 != 1)];
      final out = await _burn(widget.file.path, inksOrd, txts, reds);
      if (redRects.isEmpty) {
        await _inkSideStash(widget.file.path, _items, _editingInk);
        _keepSide = true;
      }
      _editingInk = false;
      await _applyBytes(out, 'Değişiklikler PDF\'e kaydedildi.');
    });
  }

  // PDF -> Word (.docx): paragraf, font ve bicim korunur; paylasim ekrani acilir.
  Future<void> _toWord() async {
    final out = await PdfToWord.convert(widget.file.path);
    if (out == null) {
      _snack('PDF içinde metin bulunamadı (taranmış olabilir).');
      return;
    }
    final dir = await getTemporaryDirectory();
    var stem = widget.title;
    if (stem.toLowerCase().endsWith('.pdf')) {
      stem = stem.substring(0, stem.length - 4);
    }
    stem = stem.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final f = File('${dir.path}/$stem.docx');
    await f.writeAsBytes(out, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path)], subject: '$stem.docx'),
    );
  }

  // ---- Menü (eski düzenleme modundaki üç nokta menüsü) ----

  Future<void> _menu(String v) async {
    if (_dirty && (v == 'share' || v == 'print' || v == 'saveas')) {
      _snack('Çizimler henüz kaydedilmedi; çıktıya dahil olmaz. Önce ✓ Kaydet.');
      return;
    }
    if (v == 'delete') {
      final okDel = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('Sayfa ${_page.value} silinsin mi?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
          ],
        ),
      );
      if (okDel != true) return;
    }
    if (v == 'jump') {
      await _jumpDialog();
      return;
    }
    if (v == 'notes') {
      _notesSheet();
      return;
    }
    if (v == 'editink') {
      if (_dirty) {
        _snack('Önce çizimleri kaydedin (✓ Kaydet).');
        return;
      }
      final loaded = await _inkSideLoad(widget.file.path);
      if (loaded == null) {
        _snack('Düzenlenebilir çizim bulunamadı.');
        return;
      }
      await _busyRun(() async {
        final baseBytes = await File('${widget.file.path}.base').readAsBytes();
          _preEdit = await widget.file.readAsBytes();
        _keepSide = true;
        await _applyBytes(baseBytes, 'Çizimler düzenlenebilir hale getirildi.');
        if (!mounted) return;
        setState(() {
          _items = loaded;
          _editingInk = true;
          _tool = _Tool.pen;
          _nav = false;
          _ver++;
        });
        _tick.value++;
      });
      return;
    }
    if (v == 'clip') {
      if (_dirty) {
        _snack('Önce çizimleri kaydedin (✓ Kaydet).');
        return;
      }
      await ClipTool.run(context, widget.file, _page.value - 1);
      return;
    }
    if (v == 'marks') {
      await ViewerExtras.marks(
        context,
        widget.file.path,
        _page.value,
        _controller,
        (p) => _controller.goToPage(pageNumber: p),
      );
      return;
    }
    if (v == 'notes') {
      await NotesList.showFile(context, widget.file, widget.title, onGo: (p) => _controller.goToPage(pageNumber: p));
      return;
    }
    if (v == 'sticky') {
      _addPostIt(0);
      return;
    }
    if (v == 'stickyburn') {
      if (_dirty) {
        _snack('Önce çizimleri kaydedin (✓ Kaydet).');
        return;
      }
      if (_postits.notes.isEmpty) {
        _snack('Henüz post-it yok.');
        return;
      }
      await _busyRun(() async {
        final done = <PNote>[];
        final burnOut = await PostItUi.burn(widget.file, _postits, done: done);
        if (burnOut != null) {
          await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.');
          _postits.notes.removeWhere(done.contains);
          _postits.changed();
        }
      });
      return;
    }
    if (v == 'form') {
      if (_dirty) {
        _snack('Önce çizimleri kaydedin (✓ Kaydet).');
        return;
      }
      final formOut = await ViewerExtras.fillForm(context, widget.file);
      if (formOut != null) await _applyBytes(formOut, 'Form kaydedildi.');
      return;
    }
    if (v == 'share') {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(widget.file.path)], subject: widget.title),
      );
      return;
    }
    if (_dirty && v != 'print' && v != 'saveas') {
      _snack('Önce çizimleri kaydedin (✓ Kaydet).');
      return;
    }
    if (v == 'word') {
      await _busyRun(_toWord);
      return;
    }
    await _busyRun(() async {
      final base = await _readEditable();
      if (base == null) return;
      final pIdx = (_page.value - 1).clamp(0, 99999).toInt();
      switch (v) {
        case 'studio':
          if (!mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ProPageOrganizerScreen(bytes: base, name: widget.title),
            ),
          );
        case 'crop':
          if (!mounted) return;
          final out1 = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(
              builder: (_) => CropScreen(bytes: base, pageIndex: pIdx),
            ),
          );
          if (out1 != null) await _applyBytes(out1, 'Kırpma uygulandı.');
        case 'imgplace':
          if (!mounted) return;
          final outI = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(builder: (_) => ImagePlaceScreen(bytes: base, pageIndex: pIdx)),
          );
          if (outI != null) await _applyBytes(outI, 'Resim eklendi.');
        case 'rotate':
          final out2 = await ProViewerOps.rotatePage(base, pIdx, null);
          await _applyBytes(out2, 'Sayfa döndürüldü.');
        case 'addpage':
          if (!mounted) return;
          final opt = await PageAdd.ask(context);
          if (opt == null) return;
          final out5 = await PageAdd.insert(base, opt.atEnd ? -1 : pIdx, opt.kind, before: opt.before);
          if (!opt.atEnd) {
            for (final q in _postits.notes) {
              if (q.page > (opt.before ? pIdx : pIdx + 1)) q.page++;
            }
            _postits.changed();
          }
          await _applyBytes(out5, 'Sayfa eklendi.');
        case 'tpl':
          if (!mounted) return;
          final tp = await PageAdd.askApply(context);
          if (tp == null) return;
          final outT = await PageAdd.applyTemplate(base, pIdx, tp.atEnd, tp.kind);
          await _applyBytes(outT, tp.atEnd ? 'Şablon tüm sayfalara uygulandı.' : 'Şablon bu sayfaya uygulandı.');
        case 'delete':
          final out3 = await ProViewerOps.deletePage(base, pIdx, null);
          await _applyBytes(out3, 'Sayfa silindi.');
            _postits.notes.removeWhere((q) => q.page == pIdx + 1);
            for (final q in _postits.notes) {
              if (q.page > pIdx + 1) q.page--;
            }
            _postits.changed();
        case 'pdfinfo':
          if (!mounted) return;
          final outInfo = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(builder: (_) => PdfInfoScreen(bytes: base, name: widget.title)),
          );
          if (outInfo != null) await _applyBytes(outInfo, 'PDF bilgileri g\u00fcncellendi.');
        case 'toimg':
          if (!mounted) return;
          await PdfToImages.run(context, base, widget.title, pIdx, _total.value);
        case 'compress':
          final out4 = await ProViewerOps.compress(base, null);
          await _applyBytes(
            out4,
            'Sıkıştırıldı: ${(base.length / 1048576).toStringAsFixed(1)} MB → '
            '${(out4.length / 1048576).toStringAsFixed(1)} MB',
          );
        case 'flatten':
          final outF = await ProViewerOps.flatten(base, null);
          await _applyBytes(outF, 'PDF düzleştirildi.');
        case 'watermark':
          final wm = await _askLine('Filigran ekle', 'Örnek: GİZLİ');
          if (wm == null || wm.trim().isEmpty) return;
          Uint8List? fb;
          try {
            fb = (await rootBundle.load('assets/fonts/Roboto-Regular.ttf')).buffer.asUint8List();
          } catch (_) {}
          final outW = await ProViewerOps.watermark(base, wm.trim(), fb, null);
          await _applyBytes(outW, 'Filigran eklendi.');
        case 'split':
          final rg = await _askLine('Sayfa aralığı (1-${_total.value})', 'Örnek: 3-7');
          final mm = RegExp(r'^\s*(\d+)\s*-\s*(\d+)\s*$').firstMatch(rg ?? '');
          if (mm == null) {
            _snack('Geçerli bir aralık yazın. Örnek: 3-7');
            return;
          }
          final ra = int.parse(mm.group(1)!);
          final rb = int.parse(mm.group(2)!);
          if (ra < 1 || rb < ra || rb > _total.value) {
            _snack('Aralık 1 ile ${_total.value} arasında olmalı.');
            return;
          }
          final outS = await ProViewerOps.split(base, ra, rb, null);
          final nmS = '${widget.title.replaceAll('.pdf', '')}_s$ra-$rb.pdf';
          await PdfService.saveBytesToLibrary(outS, nmS);
          _snack('Kaydedildi: $nmS');
        case 'exttext':
          final tx = await ProViewerOps.extractText(base, null);
          if (!mounted) return;
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Çıkarılan metin'),
              content: SizedBox(
                width: double.maxFinite,
                height: 320,
                child: SingleChildScrollView(
                  child: SelectableText(tx.trim().isEmpty ? 'Metin bulunamadı.' : tx),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: tx));
                    Navigator.pop(ctx);
                    _snack('Kopyalandı.');
                  },
                  child: const Text('Kopyala'),
                ),
                FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
              ],
            ),
          );
        case 'print':
          await PdfService.printPdf(base, widget.title);
        case 'saveas':
          await PdfService.saveAsToDevice(base, widget.title);
      }
    });
  }

  Future<String?> _askLine(String title, String hint) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Tamam')),
        ],
      ),
    );
    return r;
  }

  Future<void> _jumpDialog() async {
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sayfaya Git (1 - ${_total.value})'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Sayfa numarası',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Git'),
          ),
        ],
      ),
    );
    final n = int.tryParse((value ?? '').trim());
    if (n != null) {
      final prev = _page.value;
      await _go(n);
      if (!mounted || prev == _page.value) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 2200), 
          content: Text('Sayfa $prev konumundan geldin'),
          action: SnackBarAction(label: 'Geri dön', onPressed: () => _go(prev)),
        ),
      );
    }
  }

  Widget _readBar(BuildContext context) {
    final accent = AppTheme.accent(context);
    final mut = AppTheme.sub(context);
    Widget item(IconData ic, String label, VoidCallback tap, {bool on = false}) => Expanded(
          child: InkWell(
            onTap: tap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(ic, size: 22, color: on ? accent : mut),
                const SizedBox(height: 5),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: on ? accent : mut)),
              ],
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(top: BorderSide(color: AppTheme.line(context))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: [
              item(Icons.bookmark_border_rounded, 'İçindekiler', () => _menu('marks')),
              item(Icons.chat_bubble_outline_rounded, 'Notlar', () => _menu('notes')),
              item(Icons.edit_outlined, 'Kalem', () => _setTool(_Tool.pen), on: true),
              item(Icons.search, 'Ara', _openSearch),
              item(Icons.grid_view_rounded, 'Sayfalar', () => setState(() => _showStrip = !_showStrip), on: _showStrip),
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbStrip() {
    return PdfDocumentViewBuilder.file(
      _view.path,
      builder: (context, document) {
        final n = document?.pages.length ?? 0;
        return SizedBox(
          height: 96,
          child: ListView.builder(
            controller: _strip,
            scrollDirection: Axis.horizontal,
            itemExtent: _thumbExtent,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            itemCount: n,
            itemBuilder: (context, i) {
              return ValueListenableBuilder<int>(
                valueListenable: _page,
                builder: (context, cp, _) => GestureDetector(
                onTap: () => _go(i + 1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  margin: EdgeInsets.symmetric(horizontal: 3, vertical: cp == i + 1 ? 0 : 3),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: cp == i + 1 ? AppTheme.accent(context) : Colors.white24,
                      width: cp == i + 1 ? 2.5 : 1,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Expanded(
                        child: ValueListenableBuilder<bool>(
                          valueListenable: _scrolling,
                          builder: (context, sc, _) => sc
                              ? const SizedBox.expand()
                              : PdfPageView(
                                  document: document,
                                  pageNumber: i + 1,
                                  alignment: Alignment.center,
                                ),
                        ),
                      ),
                      Text('${i + 1}', style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ));
            },
          ),
        );
      },
    );
  }

  Widget _hb(IconData icon, String tip, VoidCallback? onPressed,
      {bool active = false}) {
    return IconButton(
      tooltip: tip,
      iconSize: 22,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 48),
      color: active ? Theme.of(context).colorScheme.primary : null,
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }

  PopupMenuItem<String> _mi(String v, IconData ic, String t, {Color? color}) {
    return PopupMenuItem<String>(
      value: v,
      child: Row(
        children: [
          Icon(ic, size: 20, color: color),
          const SizedBox(width: 12),
          Flexible(child: Text(t)),
        ],
      ),
    );
  }

  // Arama cubugu: yazip klavyedeki ara tusuna bas; asagi ok = sonraki,
  // yukari ok = onceki sonuc (ilk sayfadan son sayfaya dogru).
  Widget _searchBar(BuildContext context) {
    final m = _searcher.matches.length;
    final cur = _searcher.currentIndex;
    String info = '';
    if (_searched) {
      if (_searcher.isSearching) {
        info = m > 0 ? '${(cur ?? 0) + 1} / $m…' : 'Aranıyor…';
      } else {
        info = m == 0 ? 'Bulunamadı' : '${(cur ?? 0) + 1} / $m';
      }
    }
    final canNav = _q.text.trim().isNotEmpty;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.98),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Aramayı kapat',
                icon: const Icon(Icons.close),
                onPressed: _closeSearch,
              ),
              Expanded(
                child: TextField(
                  controller: _q,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _runSearch,
                  decoration: const InputDecoration(
                    hintText: 'PDF içinde ara',
                    border: InputBorder.none,
                  ),
                ),
              ),
              Text(
                info,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              PopupMenuButton<int>(
                tooltip: 'Arama seçenekleri',
                icon: Icon(Icons.tune_rounded, size: 21, color: (_srCase || _srWord) ? AppTheme.accent(context) : null),
                onSelected: (v) {
                  setState(() {
                    if (v == 1) {
                      _srWord = !_srWord;
                    } else {
                      _srCase = !_srCase;
                    }
                  });
                  if (_q.text.trim().isNotEmpty) _runSearch(_q.text);
                },
                itemBuilder: (_) => [
                  CheckedPopupMenuItem<int>(value: 0, checked: _srCase, child: const Text('Büyük/küçük harf duyarlı')),
                  CheckedPopupMenuItem<int>(value: 1, checked: _srWord, child: const Text('Tam kelime')),
                ],
              ),
              _hb(Icons.keyboard_arrow_up, 'Önceki sonuç',
                  canNav ? _prevMatch : null),
              _hb(Icons.keyboard_arrow_down, 'Sonraki sonuç',
                  canNav ? _nextMatch : null),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }

  void _docMenu() {
    final all = <String, (String, IconData, String, VoidCallback)>{
      for (final a in _penActs()) a.$1: a,
    };
    const blue = Color(0xFF3F6BFF);
    const inline = <(String, String, IconData)>[
      ('jump', 'Belgede gezin', Icons.menu_book_outlined),
      ('search', 'PDF içinde ara', Icons.search),
      ('marks', 'İçindekiler / Yer İmleri', Icons.bookmark_border_rounded),
      ('notes', 'Vurgu ve Notlar', Icons.chat_bubble_outline_rounded),
    ];
    const groups = <(String, IconData, Color, List<String>)>[
      ('Sayfaları düzenle', Icons.dashboard_outlined, Color(0xFF8952D8), ['studio', 'addpage', 'tpl', 'split', 'clearpage', 'delete']),
      ('Döndür ve kırp', Icons.crop_rotate_rounded, Color(0xFFE44A59), ['rotate', 'crop']),
      ('Dışa aktar ve paylaş', Icons.ios_share_rounded, Color(0xFF1FB58F), ['share', 'saveas', 'print', 'exporthl', 'word', 'toimg', 'exttext']),
      ('Gelişmiş', Icons.tune_rounded, Color(0xFFF2B31B), ['form', 'pdfinfo', 'compress', 'flatten', 'watermark']),
      ('Görünüm ve tercihler', Icons.visibility_outlined, blue, ['zoomwin', 'stylusonly', 'snaphl', 'hideink', 'inklock', 'thumbs']),
    ];
    int? open;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Kapat',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 240),
      transitionBuilder: (c, a, _, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.86, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          alignment: Alignment.topRight,
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) {
        final mq = MediaQuery.of(ctx);
        final sw = mq.size.width;
        final sh = mq.size.height;
        final w = (sw * 0.47).clamp(200.0, 300.0).toDouble();
        final topPad = mq.padding.top + 56;
        const rowH = 48.0;
        const divH = 13.0;
        return StatefulBuilder(
          builder: (ctx, set) {
            Widget row(IconData ic, Color c, String t, {VoidCallback? onTap, bool chev = false, bool sel = false, Color? tc, bool fixed = true}) {
              final inner = Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: Row(
                  children: [
                    Icon(ic, color: c, size: 21),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: tc ?? AppTheme.text(ctx)))),
                    if (chev) Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.sub(ctx)),
                  ],
                ),
              );
              return InkWell(
                onTap: onTap,
                child: Container(
                  color: sel ? c.withValues(alpha: 0.10) : null,
                  constraints: const BoxConstraints(minHeight: rowH),
                  height: fixed ? rowH : null,
                  alignment: Alignment.centerLeft,
                  child: inner,
                ),
              );
            }

            Widget div() => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Divider(height: 1, color: AppTheme.line(ctx)),
                );
            void run(String k) {
              final a = all[k];
              if (a == null) return;
              Navigator.pop(ctx);
              a.$4();
            }

            final kids = <Widget>[];
            var y = 6.0;
            for (final e in inline) {
              if (all[e.$1] == null) continue;
              kids.add(row(e.$3, blue, e.$2, onTap: () => run(e.$1)));
              y += rowH;
            }
            kids.add(div());
            y += divH;
            double? openY;
            for (var gi = 0; gi < groups.length; gi++) {
              final g = groups[gi];
              if (gi == groups.length - 1) {
                kids.add(div());
                y += divH;
              }
              if (g.$4.where((k) => all[k] != null).isEmpty) continue;
              if (open == gi) openY = y;
              kids.add(row(g.$2, g.$3, g.$1, chev: true, sel: open == gi, onTap: () => set(() => open = open == gi ? null : gi)));
              y += rowH;
            }
            final mainLeft = sw - 8 - w;
            final subW = math.min(w, mainLeft - 14).toDouble();
            Widget? sub;
            if (open != null && openY != null) {
              final g = groups[open!];
              final ks = g.$4.where((k) => all[k] != null).toList();
              final subKids = <Widget>[];
              for (final k in ks) {
                final a = all[k]!;
                final del = k == 'delete';
                subKids.add(row(a.$2, del ? const Color(0xFFE44A59) : g.$3, a.$3, onTap: () => run(k), tc: del ? const Color(0xFFE44A59) : null, fixed: false));
              }
              final estH = ks.length * rowH + 8;
              final top = (topPad + openY - 8).clamp(topPad, math.max(topPad, sh - mq.padding.bottom - estH - 12)).toDouble();
              sub = Positioned(
                left: 8,
                top: top,
                width: subW,
                child: Material(
                  color: AppTheme.card(ctx),
                  elevation: 12,
                  borderRadius: BorderRadius.circular(22),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: sh - topPad - mq.padding.bottom - 12),
                    child: SingleChildScrollView(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(mainAxisSize: MainAxisSize.min, children: subKids))),
                  ),
                ),
              );
            }
            return Stack(
              children: [
                Positioned(
                  right: 8,
                  top: topPad,
                  width: w,
                  child: Material(
                    color: AppTheme.card(ctx),
                    elevation: 12,
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(mainAxisSize: MainAxisSize.min, children: kids)),
                  ),
                ),
                if (sub != null) sub,
              ],
            );
          },
        );
      },
    );
  }

  Widget _pageSub(BuildContext context) {
    final st = TextStyle(fontSize: 11, color: AppTheme.sub(context), fontFeatures: const [FontFeature.tabularFigures()]);
    return ValueListenableBuilder<int>(
      valueListenable: _page,
      builder: (context, page, _) => ValueListenableBuilder<int>(
        valueListenable: _total,
        builder: (context, total, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _menu('jump'),
          child: Text(total > 0 ? 'Sayfa $page / $total' : 'Sayfa $page', style: st),
        ),
      ),
    );
  }

  Widget _pill(String t, bool solid, VoidCallback tap) {
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: tap,
      child: Container(
        height: 33,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: solid ? accent : AppTheme.fill(context), borderRadius: BorderRadius.circular(11)),
        child: Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: solid ? AppTheme.onAccent(context) : accent)),
      ),
    );
  }

  Widget _editBar(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(2, top + 5, 8, 5),
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Row(
        children: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded, size: 30), onPressed: () => Navigator.maybePop(context)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context))),
                _pageSub(context),
              ],
            ),
          ),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.undo_rounded, size: 21), onPressed: _hist.isEmpty ? null : _undo),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.redo_rounded, size: 21), onPressed: _redo.isEmpty ? null : _redoAct),
          const SizedBox(width: 2),
          _pill(_dirty ? 'Kaydet' : 'Bitti', false, () {
            if (_dirty) {
              _saveInk();
            } else {
              _setTool(_Tool.off);
            }
          }),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.more_vert_rounded, size: 22), onPressed: _docMenu),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(2, top + 5, 8, 5),
      decoration: BoxDecoration(
        color: AppTheme.bg(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Row(
        children: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.chevron_left_rounded, size: 30), onPressed: () => Navigator.maybePop(context)),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context))),
                _pageSub(context),
              ],
            ),
          ),
          ValueListenableBuilder<List<OpenDoc>>(
            valueListenable: OpenDocs.list,
            builder: (_, docs, __) => IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Açık belgeler',
              icon: Badge(
                isLabelVisible: docs.length > 1,
                label: Text('${docs.length}'),
                child: const Icon(Icons.layers_outlined, size: 22),
              ),
              onPressed: _openDocs,
            ),
          ),
          _pill('Düzenle', true, () => _setTool(_Tool.pen)),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.more_vert_rounded, size: 22), onPressed: _docMenu),
        ],
      ),
    );
  }

  Widget _toolBtn(
    IconData icon,
    String label,
    bool on,
    VoidCallback? tap, {
    Widget? iconWidget,
  }) {
    final accent = AppTheme.accent(context);
    final col = tap == null
        ? AppTheme.sub(context).withValues(alpha: 0.4)
        : (on ? accent : AppTheme.text2(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              tap();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: on ? 1.12 : 1.0,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: iconWidget ?? Icon(icon, size: 22, color: col),
            ),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 10.5,
                color: col,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sizeChip(int i, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        visualDensity: VisualDensity.compact,
        selected: _sizeIdx == i,
        onSelected: (_) => setState(() => _sizeIdx = i),
      ),
    );
  }

  double _penOp = 1.0;

  Future<void> _penCustomColor() async {
    final cur = _toolColor[_tool] ?? Colors.black;
    var r = (cur.r * 255).roundToDouble();
    var g = (cur.g * 255).roundToDouble();
    var b = (cur.b * 255).roundToDouble();
    final pick = await showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Özel Renk'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 36,
                decoration: BoxDecoration(
                  color: Color.fromARGB(255, r.round(), g.round(), b.round()),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextFormField(
                  key: ValueKey('${r.round()}-${g.round()}-${b.round()}'),
                  initialValue: '#${r.round().toRadixString(16).padLeft(2, '0')}${g.round().toRadixString(16).padLeft(2, '0')}${b.round().toRadixString(16).padLeft(2, '0')}'.toUpperCase(),
                  decoration: const InputDecoration(labelText: 'HEX kodu', isDense: true, border: OutlineInputBorder()),
                  onFieldSubmitted: (s) {
                    final h = s.replaceAll('#', '').trim();
                    final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
                    if (v != null) {
                      set(() {
                        r = ((v >> 16) & 255).toDouble();
                        g = ((v >> 8) & 255).toDouble();
                        b = (v & 255).toDouble();
                      });
                    }
                  },
                ),
              ),
              Slider(value: r, min: 0, max: 255, activeColor: Colors.red, onChanged: (v) => set(() => r = v)),
              Slider(value: g, min: 0, max: 255, activeColor: Colors.green, onChanged: (v) => set(() => g = v)),
              Slider(value: b, min: 0, max: 255, activeColor: Colors.blue, onChanged: (v) => set(() => b = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, Color.fromARGB(255, r.round(), g.round(), b.round())),
              child: const Text('Tamam'),
            ),
          ],
        ),
      ),
    );
    if (pick != null) _penColor(pick);
  }

  void _penColor(Color c) {
    setState(() {
      final old = _toolColor[_tool];
      _toolColor[_tool] = c.withValues(alpha: _tool == _Tool.hl ? (old?.a ?? 0.35) : _penOp);
    });
  }

  List<String> _pins = [];
  bool _pinsLoaded = false;

  Future<File> _pinFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/pen_pins.json');
  }

  Future<void> _loadPins() async {
    _pinsLoaded = true;
    try {
      final f = await _pinFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List && mounted) {
          setState(() => _pins = data.whereType<String>().toList());
        }
      }
    } catch (_) {}
  }

  Future<void> _savePins() async {
    try {
      await (await _pinFile()).writeAsString(jsonEncode(_pins));
    } catch (_) {}
  }

  void _penPostIt() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c2) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < kPaper.length; i++)
              ListTile(
                leading: CircleAvatar(radius: 10, backgroundColor: kPaper[i]),
                title: Text(kPaperNames[i]),
                onTap: () {
                  Navigator.pop(c2);
                  _addPostIt(i);
                },
              ),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Diğer renkler'),
              onTap: () async {
                Navigator.pop(c2);
                final col = await showColorPalette(context, kPaper[0]);
                if (col != null && mounted) _addPostIt(0, col.toARGB32());
              },
            ),
          ],
        ),
      ),
    );
  }

  List<(String, IconData, String, VoidCallback)> _penActs() => [
        ('kaydir', _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, _nav ? 'Çizime dön' : 'Kaydır', _toggleNav),
        ('postit', Icons.sticky_note_2_outlined, 'Post-it Ekle', _penPostIt),
        ('postitburn', Icons.layers_outlined, 'Post-itleri sayfaya işle', () => _menu('stickyburn')),
        ('sticker', Icons.emoji_emotions_outlined, '\u00c7\u0131kartma', () => _setAux(2)),
        ('laser', Icons.touch_app_outlined, 'Lazer İşaretçi', () => _setAux(3)),
        ('underline', Icons.format_underlined, 'Alt Çizgi', () => _setTool(_Tool.line)),
        ('tape', Icons.border_color_outlined, 'Bant Fosforlu', () {
          _setTool(_Tool.hl);
          setState(() => _tape = true);
        }),
        ('fixtext', Icons.spellcheck, 'Metni Düzelt', () => _setTool(_Tool.fix)),
        ('redact', Icons.visibility_off_outlined, 'Karartma', () => _setTool(_Tool.redact)),
        ('search', Icons.search, 'PDF içinde ara', _openSearch),
        ('jump', Icons.looks_one_outlined, 'Sayfaya Git', () => _menu('jump')),
        ('clip', Icons.content_cut, 'Parça Kes (deftere ekle)', () => _menu('clip')),
        ('marks', Icons.bookmark_border_rounded, 'İçindekiler / Yer İmleri', () => _menu('marks')),
        ('notes', Icons.comment_outlined, 'Vurgu ve Notlar', () => _menu('notes')),
        ('editink', Icons.edit_note_rounded, 'Çizimleri Düzenle', () => _menu('editink')),
        ('form', Icons.assignment_outlined, 'Formu Doldur', () => _menu('form')),
        ('studio', Icons.dashboard_outlined, 'Sayfa Stüdyosu', () => _menu('studio')),
        ('crop', Icons.crop_rounded, 'Sayfaları Kırp', () => _menu('crop')),
        ('imgplace', Icons.add_photo_alternate_outlined, 'Resim Ekle / Değiştir', () => _menu('imgplace')),
        ('rotate', Icons.rotate_right_rounded, 'Bu Sayfayı Döndür', () => _menu('rotate')),
        ('zoomwin', Icons.zoom_in_rounded, _zoomOn ? 'Yakınlaştırma Penceresini Kapat' : 'Yakınlaştırma Penceresi', () {
          if (_tool == _Tool.off) _setTool(_Tool.pen);
          setState(() => _zoomOn = !_zoomOn);
        }),
        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),
        ('tpl', Icons.grid_on_rounded, 'Şablonu Uygula', () => _menu('tpl')),
        ('stylusonly', Icons.draw_outlined, _stylusOnly ? 'Parmakla da çiz' : 'Sadece kalemle çiz', () {
          setState(() => _stylusOnly = !_stylusOnly);
          _snack(_stylusOnly ? 'Sadece kalem çizer; parmak sayfayı kaydırır.' : 'Parmak da çizer.');
        }),
        ('thumbs', Icons.grid_view_rounded, _showStrip ? 'Küçük resimleri gizle' : 'Küçük resimleri göster', () => setState(() => _showStrip = !_showStrip)),
        ('exporthl', Icons.format_quote_rounded, 'Vurguları dışa aktar (.md)', _exportHighlights),
        ('snaphl', Icons.text_fields_rounded, _snapHl ? 'Fosforlu kelimeye yapışmasın' : 'Fosforlu kelimeye yapışsın', () {
          setState(() => _snapHl = !_snapHl);
          _snack(_snapHl ? 'Fosforlu kelimelere yapışır.' : 'Fosforlu serbest çizer.');
        }),
        ('hideink', _hideInk ? Icons.visibility_outlined : Icons.visibility_off_outlined, _hideInk ? 'Çizimleri göster' : 'Çizimleri gizle', () {
          setState(() {
            _hideInk = !_hideInk;
            _nav = _hideInk && _tool != _Tool.off;
            _ver++;
          });
          _tick.value++;
          _snack(_hideInk ? 'Çizimler gizlendi (dosyaya dokunulmaz).' : 'Çizimler gösteriliyor.');
        }),
        ('inklock', _locked.isEmpty ? Icons.lock_outline_rounded : Icons.lock_open_rounded, _locked.isEmpty ? 'Mevcut çizimleri kilitle' : 'Çizim kilidini aç', () {
          if (_locked.isEmpty) {
            for (final l in _items.values) {
              _locked.addAll(l);
            }
            _snack(_locked.isEmpty ? 'Kilitlenecek çizim yok.' : 'Mevcut çizimler kilitlendi: silinmez, seçilip taşınmaz.');
          } else {
            _locked.clear();
            _snack('Kilit açıldı.');
          }
          setState(() {});
        }),
        ('delete', Icons.delete_outline_rounded, 'Bu Sayfayı Sil', () => _menu('delete')),
        ('clearpage', Icons.layers_clear_outlined, 'Bu sayfadaki \u00e7izimleri sil', _confirmClearPage),
        ('pdfinfo', Icons.info_outline_rounded, 'PDF Bilgisi ve Temizleme', () => _menu('pdfinfo')),
        ('flatten', Icons.layers_clear_outlined, 'PDF\u2019i d\u00fczle\u015ftir', () => _menu('flatten')),
        ('watermark', Icons.branding_watermark_outlined, 'Filigran ekle', () => _menu('watermark')),
        ('split', Icons.content_cut, 'Sayfa aral\u0131\u011f\u0131n\u0131 ay\u0131r', () => _menu('split')),
        ('exttext', Icons.text_snippet_outlined, 'Metni \u00e7\u0131kar', () => _menu('exttext')),
        ('toimg', Icons.image_outlined, 'Sayfalar\u0131 Resim Yap', () => _menu('toimg')),
        ('compress', Icons.compress_rounded, 'Sıkıştır', () => _menu('compress')),
        ('word', Icons.description_outlined, 'Word\'e Dönüştür (.docx)', () => _menu('word')),
        ('print', Icons.print_outlined, 'Yazdır', () => _menu('print')),
        ('saveas', Icons.save_alt_rounded, 'Cihaza Farklı Kaydet', () => _menu('saveas')),
        ('share', Icons.share_outlined, 'Paylaş', () => _menu('share')),
      ];

  List<PenExtra> _pinExtras() {
    if (!_pinsLoaded) _loadPins();
    final acts = _penActs();
    final out = <PenExtra>[];
    for (final k in _pins) {
      for (final a in acts) {
        if (a.$1 == k) out.add(PenExtra(a.$2, a.$3, a.$4));
      }
    }
    return out;
  }

  void _penMore() {
    if (!_pinsLoaded) _loadPins();
    showPenMoreSheet(
      context,
      acts: _penActs(),
      pins: _pins,
      onPinsChanged: () {
        setState(() {});
        _savePins();
      },
      onReset: () {
        setState(() => _pins.clear());
        _savePins();
      },
      onCloseDrawing: () => _setTool(_Tool.off),
    );
  }

  double _penMul = 1.0;
  int _penType = 0;
  int _lnStyle = 0;
  int _hlTip = 0;

  void _penStyle(String n) {
    var mul = 1.0;
    var a = 1.0;
    if (n == 'Kurşun Kalem') {
      mul = 0.8;
      a = 0.75;
    } else if (n == 'Tükenmez Kalem') {
      mul = 0.55;
    } else if (n == 'Fırça') {
      mul = 1.8;
      a = 0.92;
    }
    _setTool(_Tool.pen);
    setState(() {
      _penMul = mul;
      _penType = n == 'Dolma Kalem' ? 1 : (n == 'Kurşun Kalem' ? 2 : (n == 'Fırça' ? 3 : 0));
      _penOp = a;
      final c = _toolColor[_Tool.pen] ?? Colors.black;
      _toolColor[_Tool.pen] = c.withValues(alpha: a);
    });
  }

  // Fosforlu: sürükleme kelimelere yapışır (satır başına bir şerit). Metin yoksa serbest kalır.
  Future<List<_BStroke>?> _snapHighlight(int pn, _BStroke s) async {
    final words = await _wordsFor(pn);
    if (words.isEmpty) return null;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final dense = <Offset>[];
    for (var i = 0; i < s.pts.length - 1; i++) {
      final a = s.pts[i];
      final b = s.pts[i + 1];
      final n = math.max(1, ((b - a).distance / 0.004).ceil());
      for (var j = 0; j < n; j++) {
        dense.add(Offset.lerp(a, b, j / n)!);
      }
    }
    dense.add(s.pts.last);
    final hit = <_Wd>[];
    for (final w in words) {
      final my = math.min(0.006, (w.b - w.t) * 0.25);
      final r = Rect.fromLTRB(w.l - 0.004, w.t - my, w.r + 0.004, w.b + my);
      for (final p in dense) {
        if (r.contains(p)) {
          hit.add(w);
          break;
        }
      }
    }
    if (hit.isEmpty) return null;
    final byLine = <int, List<_Wd>>{};
    for (final w in hit) {
      byLine.putIfAbsent(w.line, () => []).add(w);
    }
    final out = <_BStroke>[];
    for (final ws in byLine.values) {
      var l = ws.first.l;
      var r = ws.first.r;
      var t = ws.first.t;
      var b = ws.first.b;
      for (final w in ws) {
        l = math.min(l, w.l);
        r = math.max(r, w.r);
        t = math.min(t, w.t);
        b = math.max(b, w.b);
      }
      final my = (t + b) / 2;
      final wf = ((b - t) * sz.height / sz.width) * 1.05;
      out.add(_BStroke([Offset(l, my), Offset(r, my)], s.color, wf, 1)..opt = 0);
    }
    return out;
  }

  // Vurgulanan metinleri Markdown olarak paylaşır (kaydedilmiş ve kaydedilmemiş vurgular).
  Future<void> _exportHighlights() async {
    try {
      Map<int, List<_Item>>? src;
      if (_items.values.any((l) => l.any((e) => e is _BStroke && e.kind == 1))) {
        src = _items;
      } else {
        src = await _inkSideLoad(widget.file.path);
      }
      if (src == null) {
        _snack('Dışa aktarılacak vurgu yok.');
        return;
      }
      final pages = src.keys.toList()..sort();
      final sb = StringBuffer('# ${widget.title}\n\n');
      var total = 0;
      for (final pn in pages) {
        final hls = (src[pn] ?? const <_Item>[]).whereType<_BStroke>().where((e) => e.kind == 1).toList();
        if (hls.isEmpty) continue;
        final words = await _wordsFor(pn);
        final sz = _pageSz[pn] ?? const Size(595, 842);
        final lines = <String>[];
        for (final h in hls) {
          var x0 = h.pts.first.dx;
          var x1 = x0;
          var y0 = h.pts.first.dy;
          var y1 = y0;
          for (final o in h.pts) {
            x0 = math.min(x0, o.dx);
            x1 = math.max(x1, o.dx);
            y0 = math.min(y0, o.dy);
            y1 = math.max(y1, o.dy);
          }
          final hy = h.widthFrac * sz.width / sz.height / 2;
          final box = Rect.fromLTRB(x0 - 0.002, y0 - hy, x1 + 0.002, y1 + hy);
          final ws = words.where((w) => box.contains(Offset((w.l + w.r) / 2, (w.t + w.b) / 2))).toList()
            ..sort((a, b) => a.line != b.line ? a.line.compareTo(b.line) : a.l.compareTo(b.l));
          final text = ws.map((w) => w.text).join(' ').trim();
          if (text.isNotEmpty && !lines.contains(text)) lines.add(text);
        }
        if (lines.isEmpty) continue;
        sb.write('## Sayfa $pn\n\n');
        for (final t in lines) {
          sb.write('- $t\n');
          total++;
        }
        sb.write('\n');
      }
      if (total == 0) {
        _snack('Vurgulanan metin bulunamadı (taramalı sayfalarda metin okunamaz).');
        return;
      }
      final stem = widget.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final f = File('${Directory.systemTemp.path}/Vurgular_$stem.md');
      await f.writeAsString(sb.toString());
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Vurgular'));
    } catch (e) {
      _snack('Dışa aktarılamadı: $e');
    }
  }

  bool _eraseOk(_Item it) {
    if (_locked.contains(it)) return false;
    if (it is _BStroke) {
      final bit = it.kind == 0 ? 1 : (it.kind == 1 ? 2 : (it.kind == 3 ? 4 : 8));
      return (_eraseKinds & bit) != 0;
    }
    return (_eraseKinds & 16) != 0;
  }

  List<Offset> _densify(List<Offset> pts, Size size, double step) {
    if (pts.length < 2 || step <= 0) return pts;
    final out = <Offset>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final d = (_px(b, size) - _px(a, size)).distance;
      final k = (d / step).floor();
      for (var j = 1; j <= k; j++) {
        out.add(Offset.lerp(a, b, j / (k + 1))!);
      }
      out.add(b);
    }
    return out;
  }

  List<Offset> _rectPoly(List<Offset> lp) {
    var l = lp.first.dx, r = l, t = lp.first.dy, b = t;
    for (final p in lp) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      t = math.min(t, p.dy);
      b = math.max(b, p.dy);
    }
    return [Offset(l, t), Offset(r, t), Offset(r, b), Offset(l, b), Offset(l, t)];
  }

  Set<_Item> _selectInPoly(int pn, List<Offset> lp) {
    final out = <_Item>{};
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final poly = lp.map((p) => Offset(p.dx * sz.width, p.dy * sz.height)).toList();
    final list = _items[pn] ?? const <_Item>[];
    for (final it in list) {
      if (_locked.contains(it)) continue;
      if (it is _BStroke) {
        if ((_selKinds & 1) == 0) continue;
        var inside = 0;
        for (final p in it.pts) {
          if (_inPoly(Offset(p.dx * sz.width, p.dy * sz.height), poly)) inside++;
        }
        if (inside > 0 && inside * 2 >= it.pts.length) out.add(it);
      } else if (it is _BText) {
        if ((_selKinds & 2) == 0) continue;
        final r = it.rect;
        for (final c in [r.center, r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
          if (_inPoly(Offset(c.dx * sz.width, c.dy * sz.height), poly)) {
            out.add(it);
            break;
          }
        }
      }
    }
    return out;
  }

  bool _isLoop(List<Offset> p) {
    if (p.length < 12) return false;
    var minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    var path = 0.0;
    for (var i = 0; i < p.length; i++) {
      minX = math.min(minX, p[i].dx);
      maxX = math.max(maxX, p[i].dx);
      minY = math.min(minY, p[i].dy);
      maxY = math.max(maxY, p[i].dy);
      if (i > 0) path += (p[i] - p[i - 1]).distance;
    }
    final w = maxX - minX;
    final h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    return diag > 0.05 && (p.first - p.last).distance < diag * 0.25 && path > diag * 2.0;
  }

  bool _closedPts(List<Offset> p) => p.length > 3 && (p.first - p.last).distance < 0.02;

  _BStroke _cp(_BStroke it) => _BStroke(it.pts, it.color, it.widthFrac, it.kind)
    ..pen = it.pen
    ..opt = it.opt
    ..sh = it.sh
    ..fill = it.fill
    ..rev = it.rev;

  // Bant: kisa dokunusla bandin alti acilir / kapanir.
  bool _tapeToggle(int pn, _BStroke s) {
    var l = s.pts.first.dx, r = l, t = s.pts.first.dy, b = t;
    for (final p in s.pts) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      t = math.min(t, p.dy);
      b = math.max(b, p.dy);
    }
    if (r - l > 0.015 || b - t > 0.015) return false;
    final list = _items[pn];
    if (list == null) return false;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final pp = Offset(s.pts.first.dx * sz.width, s.pts.first.dy * sz.height);
    for (var i = list.length - 1; i >= 0; i--) {
      final it = list[i];
      if (it is _BStroke && it.kind == 3 && _hit(it, pp, sz, math.max(it.widthFrac * sz.width / 2, 0.02 * sz.width))) {
        _pushHist();
        list[i] = _cp(it)..rev = !it.rev;
        return true;
      }
    }
    return false;
  }

  void _clearTape() {
    final pn = _page.value;
    final list = _items[pn];
    if (list == null || !list.any((it) => it is _BStroke && it.kind == 3)) {
      _snack('Bu sayfada bant yok.');
      return;
    }
    _pushHist();
    list.removeWhere((it) => it is _BStroke && it.kind == 3);
    setState(() => _ver++);
    _tick.value++;
  }

  Offset _rulerEnd(int pn, Offset a, Offset b) {
    if (_rulerAngle < 0) return b;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final v = Offset((b.dx - a.dx) * sz.width, (b.dy - a.dy) * sz.height);
    final ang = _rulerAngle * math.pi / 180.0;
    final dir = Offset(math.cos(ang), -math.sin(ang));
    final len = v.dx * dir.dx + v.dy * dir.dy;
    return Offset(a.dx + dir.dx * len / sz.width, a.dy + dir.dy * len / sz.height);
  }

  void _rulerMsg(int pn, Offset a, Offset b) {
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final pt = Offset((b.dx - a.dx) * sz.width, (b.dy - a.dy) * sz.height).distance;
    final txt = _rulerUnit == 0 ? '${(pt / 72 * 2.54).toStringAsFixed(1)} cm' : '${(pt / 72).toStringAsFixed(2)} inç';
    _snack('Uzunluk: $txt');
  }

  int _handleAt(Rect box, Offset p, Size size) {
    final r = Rect.fromLTRB(box.left * size.width, box.top * size.height, box.right * size.width, box.bottom * size.height).inflate(6);
    for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      if ((c - p).distance < 24) return 1;
    }
    if ((Offset(r.center.dx, r.top - 26) - p).distance < 26) return 2;
    return 0;
  }

  // ---- Ogeler / ekran goruntusu / hizalama / cetvel ----

  List<Rect> _otherBoxes() {
    final out = <Rect>[];
    for (final it in _items[_selPage] ?? const <_Item>[]) {
      if (_sel.contains(it)) continue;
      if (it is _BStroke && it.pts.isNotEmpty) {
        var l = it.pts.first.dx, t = it.pts.first.dy, r = l, b = t;
        for (final p in it.pts) {
          l = math.min(l, p.dx);
          t = math.min(t, p.dy);
          r = math.max(r, p.dx);
          b = math.max(b, p.dy);
        }
        out.add(Rect.fromLTRB(l, t, r, b));
      } else if (it is _BText) {
        out.add(it.rect);
      }
    }
    return out;
  }

  _Item _shiftItem(_Item it, Offset d) {
    if (it is _BStroke) {
      return _BStroke(it.pts.map((q) => q + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev;
    }
    if (it is _BText) return _BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font);
    return it;
  }

  void _selMore() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flip_to_front),
              title: const Text('Öne getir'),
              onTap: () {
                Navigator.pop(ctx);
                _zSel(true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.flip_to_back),
              title: const Text('Arkaya gönder'),
              onTap: () {
                Navigator.pop(ctx);
                _zSel(false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.crop_free),
              title: const Text('Ekran görüntüsü'),
              onTap: () {
                Navigator.pop(ctx);
                _shotSel();
              },
            ),
            ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('Öğe olarak kaydet'),
              onTap: () {
                Navigator.pop(ctx);
                _saveElem();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shotSel() async {
    final box = _selBox();
    if (box == null) return;
    final pn = _selPage;
    try {
      final bytes = await widget.file.readAsBytes();
      ui.Image? img;
      await for (final pg in Printing.raster(bytes, pages: [pn - 1], dpi: 170.0)) {
        final codec = await ui.instantiateImageCodec(await pg.toPng());
        img = (await codec.getNextFrame()).image;
        break;
      }
      if (img == null) {
        _snack('Sayfa görüntüsü alınamadı.');
        return;
      }
      final w = img.width.toDouble();
      final h = img.height.toDouble();
      final l = (box.left - 0.012).clamp(0.0, 1.0).toDouble();
      final t = (box.top - 0.012).clamp(0.0, 1.0).toDouble();
      final r = (box.right + 0.012).clamp(0.0, 1.0).toDouble();
      final b = (box.bottom + 0.012).clamp(0.0, 1.0).toDouble();
      final cw = math.max(8, ((r - l) * w).ceil());
      final ch = math.max(8, ((b - t) * h).ceil());
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.translate(-l * w, -t * h);
      c.drawImage(img, Offset.zero, Paint());
      _BInkPainter(List<_Item>.from(_items[pn] ?? const <_Item>[]), _ver).paint(c, Size(w, h));
      final out = await rec.endRecording().toImage(cw, ch);
      final bd = await out.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      out.dispose();
      if (bd == null) {
        _snack('Görüntü oluşturulamadı.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/ekran_goruntusu_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(bd.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Ekran görüntüsü'));
    } catch (e) {
      _snack('Ekran görüntüsü alınamadı: $e');
    }
  }

  Future<File> _elemFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/elements.json');
  }

  Future<List<Map<String, dynamic>>> _elemLoad() async {
    try {
      final f = await _elemFile();
      if (!await f.exists()) return [];
      final m = jsonDecode(await f.readAsString());
      if (m is List) return [for (final e in m) if (e is Map) Map<String, dynamic>.from(e)];
    } catch (_) {}
    return [];
  }

  Future<void> _elemSave(List<Map<String, dynamic>> all) async {
    try {
      await (await _elemFile()).writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<void> _saveElem() async {
    final box = _selBox();
    final list = _items[_selPage];
    if (box == null || list == null || _sel.isEmpty) return;
    final d = Offset(-box.left, -box.top);
    final js = <Map<String, dynamic>>[];
    for (final it in list) {
      if (!_sel.contains(it)) continue;
      final j = _inkJson(_shiftItem(it, d));
      if (j != null) js.add(j);
    }
    if (js.isEmpty) return;
    final all = await _elemLoad();
    all.add({'n': 'Öğe ${all.length + 1}', 'w': box.width, 'h': box.height, 'i': js});
    await _elemSave(all);
    _snack('Öğelerim\'e kaydedildi.');
  }

  void _insertElem(Map<String, dynamic> e) {
    final w = (e['w'] as num).toDouble();
    final h = (e['h'] as num).toDouble();
    final d = Offset(math.max(0.0, 0.5 - w / 2), math.max(0.0, 0.5 - h / 2));
    final add = <_Item>[];
    for (final j in (e['i'] as List)) {
      final it = _inkFromJson(j);
      if (it != null) add.add(_shiftItem(it, d));
    }
    if (add.isEmpty) return;
    final pn = _page.value;
    _pushHist();
    _items.putIfAbsent(pn, () => []).addAll(add);
    setState(() {
      _aux = 1;
      _selPage = pn;
      _nav = false;
      _sel
        ..clear()
        ..addAll(add);
      _ver++;
    });
    _tick.value++;
  }

  Future<void> _elemSheet() async {
    final all = await _elemLoad();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.55,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Align(alignment: Alignment.centerLeft, child: Text('Öğelerim', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                ),
                Expanded(
                  child: all.isEmpty
                      ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Henüz öğe yok. Bir şeyi seçip ⋯ menüsünden "Öğe olarak kaydet" de.', textAlign: TextAlign.center)))
                      : ListView(
                          children: [
                            for (var i = 0; i < all.length; i++)
                              ListTile(
                                leading: SizedBox(width: 56, height: 56, child: _elemPreview(all[i])),
                                title: Text('${all[i]['n']}'),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _insertElem(all[i]);
                                },
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    all.removeAt(i);
                                    await _elemSave(all);
                                    setS(() {});
                                  },
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _elemPreview(Map<String, dynamic> e) {
    final its = <_Item>[];
    for (final j in (e['i'] as List)) {
      final it = _inkFromJson(j);
      if (it != null) its.add(it);
    }
    final w = ((e['w'] as num).toDouble() * 595).clamp(8.0, 595.0).toDouble();
    final h = ((e['h'] as num).toDouble() * 842).clamp(8.0, 842.0).toDouble();
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: w,
          height: h,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 595,
            maxWidth: 595,
            minHeight: 842,
            maxHeight: 842,
            child: CustomPaint(size: const Size(595, 842), painter: _BInkPainter(its, 0)),
          ),
        ),
      ),
    );
  }

  int _rulerZone(int pn, Offset local, Size size) {
    if (!_ruler || _page.value != pn) return 0;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final k = sz.width / size.width;
    final c = Offset(_rulerCx * sz.width, _rulerCy * sz.height);
    final d = Offset(local.dx * k, local.dy * k) - c;
    final a = d.dx * math.cos(_rulerRot) + d.dy * math.sin(_rulerRot);
    final b = -d.dx * math.sin(_rulerRot) + d.dy * math.cos(_rulerRot);
    final len = sz.width * 0.78;
    final th = sz.width * 0.085;
    if (a.abs() > len / 2 || b.abs() > th / 2) return 0;
    return a > len / 2 - th * 1.1 ? 2 : 1;
  }

  bool _rulerMove(PointerMoveEvent e, Size size) {
    if (_rulerMode == 0 || e.pointer != _rulerPtr || size.width <= 0) return false;
    if (_rulerMode == 1) {
      final dl = e.localPosition - _rulerLast;
      _rulerCx = (_rulerCx + dl.dx / size.width).clamp(0.0, 1.0).toDouble();
      _rulerCy = (_rulerCy + dl.dy / size.height).clamp(0.0, 1.0).toDouble();
    } else {
      final c = Offset(_rulerCx * size.width, _rulerCy * size.height);
      final v = e.localPosition - c;
      var ang = math.atan2(v.dy, v.dx);
      for (final dg in const [0, 45, 90, 135, 180, -45, -90, -135, -180]) {
        final r = dg * math.pi / 180.0;
        if ((ang - r).abs() < 0.05) ang = r;
      }
      _rulerRot = ang;
    }
    _rulerLast = e.localPosition;
    _tick.value++;
    return true;
  }

  (Offset, Offset)? _rulerSnap(int pn, Offset a, Offset b) {
    if (!_ruler || _page.value != pn) return null;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final c = Offset(_rulerCx * sz.width, _rulerCy * sz.height);
    final ca = math.cos(_rulerRot);
    final sa = math.sin(_rulerRot);
    Offset loc(Offset n) {
      final d = Offset(n.dx * sz.width, n.dy * sz.height) - c;
      return Offset(d.dx * ca + d.dy * sa, -d.dx * sa + d.dy * ca);
    }

    final len = sz.width * 0.78;
    final th = sz.width * 0.085;
    final la = loc(a);
    final lb = loc(b);
    if (la.dx.abs() > len / 2 + 24 || la.dy.abs() > th / 2 + 40) return null;
    final edge = la.dy >= 0 ? th / 2 : -th / 2;
    Offset back(double x) {
      final lx = x.clamp(-len / 2, len / 2).toDouble();
      final px = c.dx + lx * ca - edge * sa;
      final py = c.dy + lx * sa + edge * ca;
      return Offset(px / sz.width, py / sz.height);
    }

    final p1 = back(la.dx);
    final p2 = back(lb.dx);
    if ((p1 - p2).distance < 0.0005) return null;
    return (p1, p2);
  }

  void _copyClip() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _clip = [for (final it in list) if (_sel.contains(it)) it];
    HapticFeedback.selectionClick();
    _snack('Kopyalandı. Seçim aracında "Yapıştır" ile ekleyebilirsin.');
  }

  void _cutSel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _clip = [for (final it in list) if (_sel.contains(it)) it];
    _delSel();
    _snack('Kesildi. Seçim aracında "Yapıştır" ile ekleyebilirsin.');
  }

  void _pasteClip() {
    if (_clip.isEmpty) return;
    final pn = _page.value;
    _pushHist();
    final list = _items.putIfAbsent(pn, () => []);
    const d = Offset(0.03, 0.03);
    final add = <_Item>[];
    for (final it in _clip) {
      if (it is _BStroke) {
        add.add(_BStroke(it.pts.map((q) => q + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev);
      } else if (it is _BText) {
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font));
      }
    }
    list.addAll(add);
    setState(() {
      _selPage = pn;
      _sel
        ..clear()
        ..addAll(add);
      _ver++;
    });
    _tick.value++;
  }

  void _zSel(bool front) {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final picked = [for (final it in list) if (_sel.contains(it)) it];
    final rest = [for (final it in list) if (!_sel.contains(it)) it];
    list
      ..clear()
      ..addAll(front ? [...rest, ...picked] : [...picked, ...rest]);
    setState(() => _ver++);
    _tick.value++;
  }

  void _penEvent(String n) {
    switch (n) {
      case 'Geri Al':
        if (_hist.isNotEmpty) _undo();
        break;
      case 'Yinele':
        if (_redo.isNotEmpty) _redoAct();
        break;
      case 'Dolma Kalem':
      case 'Kurşun Kalem':
      case 'Tükenmez Kalem':
      case 'Fırça':
        _penStyle(n);
        break;
      case 'Resim':
        _menu('imgplace');
        break;
      case 'Yapışkan':
        _penPostIt();
        break;
      case 'Cetvel':
        setState(() => _ruler = !_ruler);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(_ruler ? 'Cetvel açık: çizgiler düz çekilir.' : 'Cetvel kapalı.')),
        );
        break;
      case 'Fosforlu Kalem':
      case 'Fosforlu':
        _setTool(_Tool.hl);
        break;
      case 'Silgi':
        _setTool(_Tool.eraser);
        break;
      case 'Metin':
        _setTool(_Tool.text);
        break;
      case 'Şekiller':
        _setTool(_Tool.pen);
        setState(() => _shapeFix = !_shapeFix);
        _snack(_shapeFix ? 'Şekil düzeltme açık: çizdiğin daire, kare ve çizgi düzgünleşir.' : 'Şekil düzeltme kapalı.');
        break;
      case 'Seçim':
        _setAux(1);
        break;
      case 'Özel Renk':
        _penCustomColor();
        break;
      case 'Kaydır':
        _toggleNav();
        break;
      case 'Bant':
        _setTool(_Tool.hl);
        setState(() => _tape = true);
        break;
      case 'Lazer':
        _setAux(3);
        break;
      case 'BantTemizle':
        _clearTape();
        break;
      case 'Diğer':
        _penMore();
        break;
      case 'Çizimi kapat':
        _setTool(_Tool.off);
        break;
      default:
        if (n.startsWith('SilgiBoyut:')) {
          setState(() => _eraseMul = double.tryParse(n.substring(11)) ?? 1.0);
        } else if (n.startsWith('SilgiMod:')) {
          setState(() => _eraseMode = (int.tryParse(n.substring(9)) ?? 0).clamp(0, 3).toInt());
        } else if (n.startsWith('SilgiFiltre:')) {
          setState(() => _eraseKinds = (int.tryParse(n.substring(12)) ?? 31).clamp(1, 31).toInt());
        } else if (n.startsWith('Keskinlik:')) {
          setState(() => _penSharp = (int.tryParse(n.substring(10)) ?? 5).clamp(0, 10).toInt());
        } else if (n.startsWith('TutSekil:')) {
          setState(() => _holdShape = n.endsWith('1'));
        } else if (n.startsWith('SekilDolgu:')) {
          setState(() => _shapeFill = n.endsWith('1'));
        } else if (n.startsWith('DuzCizgiFos:')) {
          setState(() => _hlStraight = n.endsWith('1'));
        } else if (n.startsWith('FosSabit:')) {
          setState(() => _hlStab = (int.tryParse(n.substring(9)) ?? 0).clamp(0, 4).toInt());
        } else if (n.startsWith('CetvelAc:')) {
          setState(() => _ruler = n.endsWith('1'));
        } else if (n.startsWith('CetvelAci:')) {
          _rulerAngle = (int.tryParse(n.substring(10)) ?? -1).clamp(-1, 179).toInt();
        } else if (n.startsWith('CetvelBirim:')) {
          _rulerUnit = (int.tryParse(n.substring(12)) ?? 0).clamp(0, 1).toInt();
          _tick.value++;
        } else if (n.startsWith('SilgiGeri:')) {
          setState(() => _eraseBack = n.endsWith('1'));
        } else if (n == 'SayfaTemizle') {
          _confirmClearPage();
        } else if (n.startsWith('SadeceKalem:')) {
          setState(() => _stylusOnly = n.endsWith('1'));
        } else if (n.startsWith('CubukKonum:')) {
          setState(() => _tbBottom = n.endsWith('1'));
        } else if (n.startsWith('CizgiStil:')) {
          setState(() => _lnStyle = int.tryParse(n.substring(10)) ?? 0);
        } else if (n.startsWith('UcSekli:')) {
          setState(() => _hlTip = int.tryParse(n.substring(8)) ?? 0);
        } else if (n.startsWith('Yumusatma:')) {
          setState(() => _smoothPasses = int.tryParse(n.substring(10)) ?? 2);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('$n yakında.')));
        }
    }
  }

  Widget _zoomWindow(BuildContext context) {
    return Positioned(
      left: 12,
      right: 12,
      bottom: 12 + MediaQuery.of(context).padding.bottom,
      child: ValueListenableBuilder<int>(
        valueListenable: _page,
        builder: (context, pn, _) {
          final sz = _pageSz[pn] ?? const Size(595, 842);
          final winW = MediaQuery.of(context).size.width - 24;
          const winH = 150.0;
          final wz = winW * _zoomZ;
          final hz = wz * sz.height / sz.width;
          final maxX = math.max(0.0, wz - winW);
          final maxY = math.max(0.0, hz - winH);
          final dx = (_zx * wz).clamp(0.0, maxX).toDouble();
          final dy = (_zy * hz).clamp(0.0, maxY).toDouble();
          final pageSize = Size(wz, hz);
          void move(double ax, double ay) {
            setState(() {
              _zx = (_zx + ax / wz).clamp(0.0, 1.0).toDouble();
              _zy = (_zy + ay / hz).clamp(0.0, 1.0).toDouble();
            });
          }
          Widget btn(IconData ic, VoidCallback f) => InkResponse(
                onTap: f,
                radius: 20,
                child: SizedBox(width: 36, height: 36, child: Icon(ic, size: 20, color: Colors.white)),
              );
          return Material(
            color: Colors.white,
            elevation: 10,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 36,
                  color: const Color(0xFF1A2347),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    children: [
                      btn(Icons.chevron_left_rounded, () => move(-winW * 0.4, 0)),
                      btn(Icons.chevron_right_rounded, () => move(winW * 0.4, 0)),
                      btn(Icons.keyboard_return_rounded, () {
                        setState(() {
                          _zx = 0;
                          _zy = (_zy + (winH * 0.7) / hz).clamp(0.0, 1.0).toDouble();
                        });
                      }),
                      btn(Icons.keyboard_arrow_up_rounded, () => move(0, -winH * 0.7)),
                      btn(Icons.keyboard_arrow_down_rounded, () => move(0, winH * 0.7)),
                      const Spacer(),
                      btn(Icons.remove_rounded, () => setState(() => _zoomZ = (_zoomZ - 0.5).clamp(1.5, 6.0).toDouble())),
                      Text('${_zoomZ.toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      btn(Icons.add_rounded, () => setState(() => _zoomZ = (_zoomZ + 0.5).clamp(1.5, 6.0).toDouble())),
                      btn(Icons.close_rounded, () => setState(() => _zoomOn = false)),
                    ],
                  ),
                ),
                SizedBox(
                  width: winW,
                  height: winH,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: -dx,
                        top: -dy,
                        width: wz,
                        height: hz,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Colors.white),
                            IgnorePointer(
                              child: PdfDocumentViewBuilder.file(
                                _view.path,
                                builder: (c2, document) {
                                  if (document == null) return const SizedBox.shrink();
                                  return PdfPageView(document: document, pageNumber: pn, alignment: Alignment.center);
                                },
                              ),
                            ),
                            ValueListenableBuilder<int>(
                              valueListenable: _tick,
                              builder: (c3, _, __) {
                                final items = _items[pn] ?? const <_Item>[];
                                return Listener(
                                  behavior: HitTestBehavior.opaque,
                                  onPointerDown: (e) => _pDown(e, pn, pageSize),
                                  onPointerMove: (e) => _pMove(e, pageSize),
                                  onPointerUp: (e) => _pUp(e),
                                  onPointerCancel: _pCancel,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      RepaintBoundary(child: CustomPaint(painter: _BInkPainter(_hideInk ? const <_Item>[] : items, _hideInk ? -1 : _ver))),
                                      CustomPaint(
                                        painter: _BLivePainter(
                                          () => _livePage == pn ? _live : null,
                                          () => _livePage == pn ? _liveRect : null,
                                          _tick,
                                          () => (_tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _penTop(BuildContext context) {
    final active = _aux == 3 ? 'Lazer' : (_tool == _Tool.hl && _tape) ? 'Bant' : _aux == 1
        ? 'Seçim'
        : (_tool == _Tool.hl
            ? 'Fosforlu'
            : (_tool == _Tool.eraser
                ? 'Silgi'
                : (_tool == _Tool.text ? 'Metin' : (_shapeFix ? 'Şekiller' : 'Kalem'))));
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.zero,
        child: Padding(
          padding: EdgeInsets.zero,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          _editBar(context),
          PdfPenToolbar(
            activeName: active,
            extras: _pinExtras(),
            dirty: _dirty,
            canUndo: _hist.isNotEmpty,
            canRedo: _redo.isNotEmpty,
            onSave: _saveInk,
            onToolChanged: _penEvent,
            onPressureChanged: (v) => _pressOn = v,
            onSmoothingChanged: (v) => _smoothOn = v,
            stylusOnly: _stylusOnly,
            navOn: _nav,
            eraseMode: _eraseMode,
            onColorChanged: _penColor,
            onWidthChanged: (v) => setState(() => _wMul = (v / 3.0).clamp(0.2, 4.0).toDouble()),
            onOpacityChanged: (v) => setState(() {
              _penOp = v;
              final cur = _toolColor[_tool] ?? Colors.black;
              _toolColor[_tool] = cur.withValues(alpha: v);
            }),
          ),
          if (_aux != 0 && !(_aux == 1 && _sel.isNotEmpty))
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(18),
              ),
              child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _auxRow()),
            ),
        ],
          ),
        ),
      ),
    );
  }

  Widget _drawTop(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainer.withValues(alpha: 0.96),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Kapat',
                icon: const Icon(Icons.close),
                onPressed: () => _setTool(_Tool.off),
              ),
              IconButton(
                tooltip: 'Geri al',
                icon: const Icon(Icons.undo),
                onPressed: _hist.isEmpty ? null : _undo,
              ),
              IconButton(
                tooltip: 'Yinele',
                icon: const Icon(Icons.redo),
                onPressed: _redo.isEmpty ? null : _redoAct,
              ),
              const Spacer(),
              PopupMenuButton<int>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
                tooltip: 'Post-it ekle',
                icon: const Icon(Icons.sticky_note_2_outlined),
                onSelected: _addPostIt,
                itemBuilder: (_) => [
                  for (var i = 0; i < kPaper.length; i++)
                    PopupMenuItem<int>(
                      value: i,
                      child: Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: kPaper[i],
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.black26),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(kPaperNames[i]),
                        ],
                      ),
                    ),
                ],
              ),
              TextButton.icon(
                onPressed: _toggleNav,
                icon: Icon(
                  _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined,
                  size: 18,
                ),
                label: Text(_nav ? 'Çiz' : 'Kaydır'),
              ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: _saveInk,
                icon: Badge(
                  smallSize: 8,
                  isLabelVisible: _dirty,
                  child: const Icon(Icons.check, size: 18),
                ),
                label: const Text('Kaydet'),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openDocs() async {
    final r = await OpenDocs.sheet(context, widget.file.path, widget.title);
    if (r == null || !mounted) return;
    if (r.$1 == 'go' && r.$2 != null) {
      OpenDocs.register(widget.file.path, widget.title);
      OpenDocs.register(r.$2!.path, r.$2!.title);
      await _goDoc(r.$2!);
    } else if (r.$1 == 'close') {
      if (_dirty) {
        await _saveInk();
        if (!mounted || _dirty) return;
      }
      final cur = widget.file.path;
      final rest = OpenDocs.list.value.where((e) => e.path != cur).toList();
      OpenDocs.remove(cur);
      if (rest.isEmpty) {
        Navigator.pop(context);
      } else {
        await _goDoc(rest.first);
      }
    }
  }

  Future<void> _goDoc(OpenDoc d) async {
    if (!await File(d.path).exists()) {
      OpenDocs.remove(d.path);
      _snack('Dosya bulunamad\u0131.');
      return;
    }
    if (_dirty) {
      await _saveInk();
      if (!mounted || _dirty) return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: File(d.path), title: d.title)),
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaydedilmemiş değişiklikler var'),
        content: const Text('Çıkarsanız çizimler ve yazılar silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Çık'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _items = {});
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 260);
    const curve = Curves.easeInOutCubic;
    final showBar = _tool != _Tool.off;
    return PopScope(
      canPop: !_dirty && !_searchOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searchOpen) {
          _closeSearch();
        } else {
          _confirmLeave();
        }
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerMove: (e) {
                  _tapMove += e.delta.distance;
                  final vt = _vt;
                  if (vt == null || _drawing) return;
                  vt.addPosition(e.timeStamp, e.position);
                  final now = e.timeStamp.inMilliseconds;
                  if (now - _fbAt < 150) return;
                  final v = vt.getVelocity().pixelsPerSecond.distance;
                  int b = _fb;
                  if (v > 2000) {
                    b = 2;
                  } else if (v < 450) {
                    b = 0;
                  } else if (_fb == 2 && v < 1600) {
                    b = 1;
                  } else if (_fb == 0 && v > 700) {
                    b = 1;
                  }
                  if (b != _fb) {
                    _fbAt = now;
                    setState(() => _fb = b);
                  }
                },
                onPointerDown: (e) {
                  _vt = VelocityTracker.withKind(e.kind);
                  _vt!.addPosition(e.timeStamp, e.position);
                  _pointers++;
                  if (_pointers == 1) {
                    _tapStart = e.timeStamp.inMilliseconds;
                    _tapMax = 1;
                    _tapMove = 0;
                  } else if (_pointers > _tapMax) {
                    _tapMax = _pointers;
                  }
                  _down = _pointers == 1 ? e.position : null;
                  _downMs = e.timeStamp.inMilliseconds;
                },
                onPointerUp: (e) {
                  final d = _down;
                  _pointers = _pointers > 0 ? _pointers - 1 : 0;
                  if (_pointers == 0) {
                    if (_tapMax >= 2 && _tapMax <= 3 && _tool != _Tool.off && e.kind == PointerDeviceKind.touch && e.timeStamp.inMilliseconds - _tapStart < 300 && _tapMove < 16) {
                      HapticFeedback.selectionClick();
                      if (_tapMax == 2) {
                        _undo();
                      } else {
                        _redoAct();
                      }
                    }
                    _tapMax = 0;
                  }
                  final selHit = _selHit;
                  _selHit = false;
                  if (!_drawing &&
                      !selHit &&
                      !PostItHub.busy &&
                      d != null &&
                      (e.position - d).distance < 12 &&
                      e.timeStamp.inMilliseconds - _downMs < 250) {
                    _onTapUp(e.localPosition);
                  }
                  _down = null;
                },
                onPointerCancel: (_) {
                  _pointers = 0;
                  _down = null;
                },
                child: PdfViewer.file(
                  _view.path,
                  key: ValueKey(_rev),
                  controller: _controller,
                  params: PdfViewerParams(
                    onViewerReady: (doc, c) async {
                      if (_resumed) return;
                      _resumed = true;
                      final m = await _resumeF;
                      if (m == null || m.length != 16) return;
                      await Future.delayed(const Duration(milliseconds: 300));
                      try {
                        await c.goTo(Matrix4.fromList(m), duration: Duration.zero);
                      } catch (_) {}
                    },
                    onPageChanged: _onPage,
                    calculateInitialPageNumber: (doc, c) =>
                        math.min(_page.value, doc.pages.length),
                    // Yuksek deger = parmak birakildiktan sonra daha uzun suzulme.
                    interactionEndFrictionCoefficient: ((_fb == 2 ? 0.3 : (_fb == 1 ? 0.15 : 0.06)) * AppSettings.scrollMul).clamp(0.01, 0.9).toDouble(),
                    verticalCacheExtent: 2.0,
                    horizontalCacheExtent: 1.0,
                    maxImageBytesCachedOnMemory: 160 * 1024 * 1024,
                    panEnabled: !_drawing,
                    scaleEnabled: !_drawing,
                    pageOverlaysBuilder: _pageOverlays,
                    pagePaintCallbacks: [
                      _currentMatchOutline,
                      (canvas, pageRect, page) =>
                          _searcher.pageTextMatchPaintCallback(
                              canvas, pageRect, page),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: (_tool != _Tool.off && !_searchOpen && _tbBottom) ? null : 0,
              bottom: (_tool != _Tool.off && !_searchOpen && _tbBottom) ? MediaQuery.of(context).padding.bottom : null,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: _fs,
                child: AnimatedSlide(
                  offset: _fs ? Offset(0, (_tool != _Tool.off && !_searchOpen && _tbBottom) ? 1.3 : -1.3) : Offset.zero,
                  duration: dur,
                  curve: curve,
                  child: AnimatedOpacity(
                    opacity: _fs ? 0.0 : 1.0,
                    duration: dur,
                    child: _searchOpen
                        ? _searchBar(context)
                        : (_tool != _Tool.off
                            ? _penTop(context)
                            : _header(context)),
                  ),
                ),
              ),
            ),
            if (showBar || _showStrip)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: _fs,
                  child: AnimatedSlide(
                    offset: _fs ? const Offset(0, 1.3) : Offset.zero,
                    duration: dur,
                    curve: curve,
                    child: AnimatedOpacity(
                      opacity: _fs ? 0.0 : 1.0,
                      duration: dur,
                      child: showBar
                          ? const SizedBox.shrink()
                          : Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainer
                                  .withValues(alpha: 0.96),
                              child: SafeArea(top: false, child: _thumbStrip()),
                            ),
                    ),
                  ),
                ),
              ),
            if (false)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: _fs,
                  child: AnimatedSlide(
                    offset: _fs ? const Offset(0, 1.3) : Offset.zero,
                    duration: dur,
                    curve: curve,
                    child: AnimatedOpacity(
                      opacity: _fs ? 0.0 : 1.0,
                      duration: dur,
                      child: _readBar(context),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 18 + MediaQuery.of(context).padding.bottom,
              child: IgnorePointer(
                child: Center(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _scrolling,
                    builder: (c, sc, _) => AnimatedOpacity(
                      opacity: (sc && _fs) ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _page,
                        builder: (c2, p, _) => ValueListenableBuilder<int>(
                          valueListenable: _total,
                          builder: (c3, t, _) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              t > 0 ? '$p / $t' : '$p',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_zoomOn && _tool != _Tool.off) _zoomWindow(context),
            if (_busy)
              Positioned.fill(
                child: Container(
                  color: Colors.black45,
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
