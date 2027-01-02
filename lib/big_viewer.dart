import 'page_copy.dart';
import 'reader_tools.dart';
import 'package:flutter/gestures.dart' show kSecondaryStylusButton;
import 'pdf_info.dart';
import 'pdf_to_images.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'pdf_pen_toolbar.dart';
import 'page_add.dart';
import 'editable_export.dart';
import 'paper_tool.dart' show paperInsert, paperInfo, askCover, redrawCover;
import 'package:flutter/gestures.dart' show VelocityTracker;
import 'app_settings.dart';
import 'app_theme.dart';
import 'image_place.dart';
import 'image_objects.dart';
import 'image_crop.dart';
import 'package:file_picker/file_picker.dart' show FilePicker, FileType;
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;
import 'inline_text.dart';
import 'dart:async' show Timer;
import 'color_palette.dart';
import 'dart:async' show Timer;
import 'dart:convert' show jsonDecode, jsonEncode;
import 'clip_tool.dart';
import 'dart:async' show Timer;
import 'shape_fix.dart';
import 'postit.dart';
import 'note_tools.dart';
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
import 'zoom_write.dart';
import 'main.dart' show PdfService;
import 'recent_store.dart' show RecentStore;
import 'pdf_to_word.dart' show PdfToWord;
import 'pro_tools.dart' show ProPageOrganizerScreen, StudioResult;
import 'pro_viewer_ops.dart' show ProViewerOps, ProViewerDialogs;

// Cizimi PDF'e isleme ve sayfa islemleri icin ust sinir (bayt).
const int kEditMaxBytes = 100 * 1024 * 1024;

enum _Tool { off, pen, hl, line, fix, text, eraser, redact }

abstract class _Item {}

class _BStroke extends _Item {
  final List<Offset> pts; // sayfaya gore 0..1
  final Color color; // opak taban renk
  final double widthFrac; // sayfa genisligine oran
  final int kind; // 0 kalem, 1 vurgu, 2 alti cizgi, 3 bant, 4 ustu cizgi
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
  Color bg = const Color(0xFFFFFFFF); // kapatma zemini
  double lh = 1.15; // satir araligi
  int al = 0; // hizalama: 0 sol 1 orta 2 sag
  String raw = ''; // paragrafin sarilmamis hali
  double wrapW = 0;
  Offset shift = Offset.zero; // yazinin kapatilan yere gore kaymasi
  int fill = 0; // kutu arka plani (0 = yok)
  double bw = 0; // cerceve kalinligi (sayfa yuksekligine oran)

  void like(_BText o) {
    fill = o.fill;
    bw = o.bw;
    bg = o.bg;
    lh = o.lh;
    al = o.al;
    raw = o.raw;
    wrapW = o.wrapW;
    shift = o.shift;
  }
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
      if (it.bg.toARGB32() != 0xFFFFFFFF) 'bg': it.bg.toARGB32(),
      if (it.lh != 1.15) 'lh': it.lh,
      if (it.al != 0) 'al': it.al,
      if (it.wrapW > 0) 'ww': it.wrapW,
      if (it.wrapW > 0) 'raw': it.raw,
      if (it.shift != Offset.zero) 'mv': [it.shift.dx, it.shift.dy],
      if (it.fill != 0) 'bf': it.fill,
      if (it.bw > 0) 'bw': it.bw,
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
      )
        ..bg = Color((j['bg'] as num?)?.toInt() ?? 0xFFFFFFFF)
        ..lh = (j['lh'] as num?)?.toDouble() ?? 1.15
        ..al = (j['al'] as num?)?.toInt() ?? 0
        ..wrapW = (j['ww'] as num?)?.toDouble() ?? 0
        ..raw = (j['raw'] as String?) ?? ''
        ..fill = (j['bf'] as num?)?.toInt() ?? 0
        ..bw = (j['bw'] as num?)?.toDouble() ?? 0
        ..shift = (j['mv'] is List) ? Offset((j['mv'][0] as num).toDouble(), (j['mv'][1] as num).toDouble()) : Offset.zero;
    }
  } catch (_) {}
  return null;
}

// Kaydedilen her PDF icin cizimsiz taban + cizim listesi, dosyanin icerigine
// gore saklanir: ad degisse, tasinsa ya da kopyalansa da duzenlenebilir kalir.
Future<String> _inkKeyOf(File f) async {
  final raf = await f.open();
  try {
    final len = await raf.length();
    var h = 0x811c9dc5;
    void mix(List<int> bytes) {
      for (final x in bytes) {
        h = ((h ^ x) * 0x01000193) & 0xffffffff;
      }
    }

    mix(await raf.read(math.min(len, 65536)));
    if (len > 65536) {
      await raf.setPosition(len - 65536);
      mix(await raf.read(65536));
    }
    return '${len}_${h.toRadixString(16)}';
  } finally {
    await raf.close();
  }
}

Future<String> _inkDir() async {
  final root = await getApplicationSupportDirectory();
  final d = Directory('${root.path}/ink');
  if (!await d.exists()) await d.create(recursive: true);
  return d.path;
}

Map<int, List<_Item>> _inkDecode(dynamic m) {
  final out = <int, List<_Item>>{};
  if (m is! Map) return out;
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
  return out;
}

Map<String, List<dynamic>> _inkEncode(Map<int, List<_Item>> items) {
  final all = <String, List<dynamic>>{};
  for (final e in items.entries) {
    final l = <dynamic>[];
    for (final it in e.value) {
      final j = _inkJson(it);
      if (j != null) l.add(j);
    }
    if (l.isNotEmpty) all['${e.key}'] = l;
  }
  return all;
}

Future<String?> _inkStore(File saved, File base, Map<int, List<_Item>> items) async {
  try {
    final data = _inkEncode(items);
    if (data.isEmpty) return null;
    final key = await _inkKeyOf(saved);
    final dir = await _inkDir();
    await base.copy('$dir/$key.base.pdf');
    await File('$dir/$key.json').writeAsString(jsonEncode(data), flush: true);
    return key;
  } catch (_) {
    return null;
  }
}

Future<void> _inkDrop(String key) async {
  try {
    final dir = await _inkDir();
    for (final f in [File('$dir/$key.base.pdf'), File('$dir/$key.json')]) {
      if (await f.exists()) await f.delete();
    }
  } catch (_) {}
}

// Kopyaya kendi cizim kaydini verir. Icerik ayni kalsaydi iki dosya tek kaydi
// paylasir, birinde silmek digerinin duzenlenebilir cizimlerini bozardi.
Future<void> inkFork(File original, File copy) async {
  try {
    await _inkMigrate(original);
    final dir = await _inkDir();
    final key = await _inkKeyOf(original);
    final base = File('$dir/$key.base.pdf');
    final data = File('$dir/$key.json');
    if (!await base.exists() || !await data.exists()) return;
    await copy.writeAsString('\n%pm-kopya ${DateTime.now().microsecondsSinceEpoch}\n', mode: FileMode.append, flush: true);
    final own = await _inkKeyOf(copy);
    await base.copy('$dir/$own.base.pdf');
    await data.copy('$dir/$own.json');
  } catch (_) {}
}

// Eski surumun dosya yaninda tuttugu cizimler: yalniz dosya o kayittan
// hemen sonra bir daha degismediyse yeni depoya alinir.
Future<void> _inkMigrate(File f) async {
  try {
    final base = File('${f.path}.base');
    final js = File('${f.path}.ink.json');
    if (!await base.exists() || !await js.exists()) return;
    final gap = (await f.lastModified()).difference(await js.lastModified()).inSeconds;
    if (gap >= 0 && gap <= 30) {
      final items = _inkDecode(jsonDecode(await js.readAsString()));
      if (await _inkStore(f, base, items) == null) return;
    }
    await base.delete();
    await js.delete();
  } catch (_) {}
}

// Dosyanin duzenlenebilir cizimi varsa: anahtar, gosterilecek taban kopyasi, cizimler.
Future<(String, File, Map<int, List<_Item>>)?> _inkOpen(File f) async {
  try {
    final key = await _inkKeyOf(f);
    final dir = await _inkDir();
    final base = File('$dir/$key.base.pdf');
    final js = File('$dir/$key.json');
    if (!await base.exists() || !await js.exists()) return null;
    final items = _inkDecode(jsonDecode(await js.readAsString()));
    if (items.isEmpty) return null;
    final tmp = await getTemporaryDirectory();
    final view = await base.copy('${tmp.path}/inkview_${DateTime.now().microsecondsSinceEpoch}.pdf');
    return (key, view, items);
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

// Gomulu yazi tipinin (Liberation) kapsadigi harfler; disindakiler gorsel kalir.
bool _ttfCovers(String t) => t.runes.every((r) =>
    r <= 0x24F || (r >= 0x2010 && r <= 0x2027) || r == 0x2030 || r == 0x20AC);

Future<Uint8List?> _ttfBytes(String text, String font) async {
  if (!_ttfCovers(text)) return null;
  final fam = const ['Sans', 'Serif', 'Mono'][_famOf(font)];
  final b = _isBold(font);
  final i = _isItalic(font);
  final style = b && i ? 'BoldItalic' : (b ? 'Bold' : (i ? 'Italic' : 'Regular'));
  try {
    final d = await rootBundle.load('assets/fonts/Liberation$fam-$style.ttf');
    return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
  } catch (_) {
    return null;
  }
}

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
  if ((s.kind == 2 || s.kind == 4) && pts.length >= 2) {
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
  if (t.cover) canvas.drawRect(r, Paint()..color = t.bg);
  final fam = _famOf(t.font);
  final tp = TextPainter(
    text: TextSpan(
      text: t.text,
      style: TextStyle(
        color: t.color,
        fontSize: t.fs * size.height,
        height: t.lh,
        fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
        fontWeight: _isBold(t.font) ? FontWeight.bold : FontWeight.normal,
        fontStyle: _isItalic(t.font) ? FontStyle.italic : FontStyle.normal,
        decoration: txtDeco(t.font),
        decorationColor: t.color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(
      maxWidth: t.cover
          ? math.max(10.0, size.width - r.left - t.shift.dx * size.width)
          : math.max(10.0, r.width),
    );
  var x = r.left;
  if (!t.cover && t.al != 0) {
    final w = math.max(10.0, r.width);
    tp.textAlign = t.al == 1 ? TextAlign.center : (t.al == 2 ? TextAlign.right : TextAlign.justify);
    tp.layout(minWidth: w, maxWidth: w);
  } else if (t.al == 1 || t.al == 2) {
    final w = math.min(size.width, math.max(r.width, tp.maxIntrinsicWidth.ceilToDouble() + 1));
    tp.textAlign = t.al == 1 ? TextAlign.center : TextAlign.right;
    tp.layout(minWidth: w, maxWidth: w);
    x = t.al == 1 ? r.center.dx - w / 2 : r.right - w;
  }
  final at = Offset(x + t.shift.dx * size.width, r.top + t.shift.dy * size.height);
  if (t.fill != 0 || t.bw > 0) {
    final pad = t.fs * size.height * 0.25;
    final box = Rect.fromLTWH(at.dx, at.dy, r.width, tp.height).inflate(pad);
    if (t.fill != 0) canvas.drawRect(box, Paint()..color = Color(t.fill));
    if (t.bw > 0) {
      canvas.drawRect(
        box,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = t.bw * size.height
          ..color = t.color,
      );
    }
  }
  tp.paint(canvas, at);
}

class _AuxPaint {
  final Rect? box;
  final List<Offset>? lasso;
  final bool laser;
  final double alpha;
  _AuxPaint(this.box, this.lasso, [this.laser = false, this.alpha = 1.0]);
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
  final Offset? Function()? pred; // tahmin edilen uc, kaydedilmez
  _BLivePainter(this.stroke, this.rect, Listenable repaint, [this.ring, this.pred])
      : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final s = stroke();
    if (s != null) {
      // Tahmin noktasi yalniz cizim aninda eklenir.
      final p = s.kind == 0 ? pred?.call() : null;
      if (p != null) s.pts.add(p);
      _paintBStroke(canvas, size, s);
      if (p != null) s.pts.removeLast();
    }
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
  int bg = 0xFFFFFFFF;
  double lh = 1.15, ox = 0, oy = 0;
  int al = 0;
  Uint8List? ttf; // Turkce harfli metin gercek yazi olarak bu tiple islenir
  int fill = 0;
  double bw = 0;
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

List<sf.PdfFontStyle> _lineStyles(String name) {
  final n = name.toLowerCase();
  return [
    if (n.contains('-underline')) sf.PdfFontStyle.underline,
    if (n.contains('-strike')) sf.PdfFontStyle.strikethrough,
  ];
}

sf.PdfFont _pickFont(String name, double size) {
  final fam = _famOf(name);
  final family = fam == 1
      ? sf.PdfFontFamily.timesRoman
      : (fam == 2 ? sf.PdfFontFamily.courier : sf.PdfFontFamily.helvetica);
  final styles = <sf.PdfFontStyle>[
    if (_isBold(name)) sf.PdfFontStyle.bold,
    if (_isItalic(name)) sf.PdfFontStyle.italic,
    ..._lineStyles(name),
  ];
  return sf.PdfStandardFont(family, size, multiStyle: styles.isEmpty ? null : styles);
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
        // Sayfa dondurmeleri (karartilan sayfalar resim oldugu icin 0 sayilir).
        final rots = <int>[
          for (int i = 0; i < doc.pages.count; i++)
            reds.containsKey(i + 1) ? 0 : doc.pages[i].rotation.index,
        ];
        // Karartma: o sayfalar resim olarak yeniden kurulur (alttaki yazi tamamen silinir).
        if (reds.isNotEmpty) {
          final out = sf.PdfDocument();
          for (int i = 0; i < doc.pages.count; i++) {
            final r = reds[i + 1];
            final sec = out.sections!.add();
            sec.pageSettings.margins.all = 0;
            if (r != null) {
              sec.pageSettings.orientation = pageOrientation(Size(r.w, r.h));
              sec.pageSettings.size = Size(r.w, r.h);
              final pg = sec.pages.add();
              pg.graphics.drawImage(
                sf.PdfBitmap(r.png),
                Rect.fromLTWH(0, 0, r.w, r.h),
              );
            } else {
              final sp = doc.pages[i];
              final tpl = sp.createTemplate();
              sec.pageSettings.orientation = pageOrientation(tpl.size);
              sec.pageSettings.size = tpl.size;
              sec.pageSettings.rotate = sp.rotation;
              sec.pages.add().graphics.drawPdfTemplate(tpl, Offset.zero);
            }
          }
          // Defter bilgisi karartmadan sonra da kalsin.
          out.documentInformation.subject = doc.documentInformation.subject;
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
          final st = g.save();
          final view = uprightGraphics(g, page.size, rots[pIdx]);
          final pw = view.width;
          final ph = view.height;
          final pen = sf.PdfPen(
            sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            width: wf * pw,
          );
          pen.lineCap = (kind == 3 || (kind == 1 && opt == 0)) ? sf.PdfLineCap.flat : sf.PdfLineCap.round;
          pen.lineJoin = sf.PdfLineJoin.round;
          if (kind == 1) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 0.35);
          if (kind == 3) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 1.0);
          if (kind == 0 && penT == 2) {
            g.setTransparency(0.7);
          } else if (kind == 0 && ((argb >> 24) & 255) < 250) {
            g.setTransparency(((argb >> 24) & 255) / 255.0);
          }
          var n = flat.length ~/ 2;
          var xs = flat;
          if ((kind == 2 || kind == 4) && n >= 2) {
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
          final st = g.save();
          final view = uprightGraphics(g, page.size, rots[pIdx]);
          final pw = view.width;
          final ph = view.height;
          final rect = Rect.fromLTRB(t.l * pw, t.t * ph, t.r * pw, t.b * ph);
          if (t.cover) {
            g.drawRectangle(
              brush: sf.PdfSolidBrush(sf.PdfColor((t.bg >> 16) & 255, (t.bg >> 8) & 255, t.bg & 255)),
              bounds: rect,
            );
          }
          if (t.text.isEmpty) {
            g.restore(st);
            continue;
          }
          final size = t.fs * ph;
          final png = t.png;
          final at = Offset(rect.left + t.ox * pw, rect.top + t.oy * ph);
          if (t.fill != 0 || t.bw > 0) {
            final box = Rect.fromLTWH(at.dx, at.dy, rect.width, rect.height).inflate(size * 0.25);
            if (t.fill != 0) {
              g.drawRectangle(
                brush: sf.PdfSolidBrush(sf.PdfColor((t.fill >> 16) & 255, (t.fill >> 8) & 255, t.fill & 255)),
                bounds: box,
              );
            }
            if (t.bw > 0) {
              g.drawRectangle(
                pen: sf.PdfPen(sf.PdfColor((t.argb >> 16) & 255, (t.argb >> 8) & 255, t.argb & 255), width: t.bw * ph),
                bounds: box,
              );
            }
          }
          if (png != null) {
            g.drawImage(
              sf.PdfBitmap(png),
              Rect.fromLTWH(
                t.al == 0 ? at.dx : (t.al == 1 ? rect.center.dx - t.w / 2 : rect.right - t.w) + t.ox * pw,
                at.dy,
                t.w,
                t.h,
              ),
            );
            g.restore(st);
            continue;
          }
          final argb = t.argb;
          final ttf = t.ttf;
          final lines = _lineStyles(t.font);
          final font = ttf != null ? sf.PdfTrueTypeFont(ttf, size, multiStyle: lines.isEmpty ? null : lines) : _pickFont(t.font, size);
          final alpha = (argb >> 24) & 255;
          if (alpha < 255) g.setTransparency(alpha / 255.0);
          final text = ttf != null ? t.text : _latin(t.text);
          final brush = sf.PdfSolidBrush(sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255));
          // Ekrandaki gibi: kapatmayan yazi kendi kutu genisliginde sarilir.
          final wide = t.cover ? math.max(20.0, pw - at.dx) : math.max(20.0, rect.width + size * 0.5);
          if (t.cover && (t.al != 0 || t.text.contains('\n'))) {
            // Paragraf: her satir asil satir araligiyla yazilir.
            var y = at.dy;
            for (final line in text.split('\n')) {
              final lw = font.measureString(line).width;
              var x = at.dx;
              var room = wide;
              if (t.al != 0) {
                room = lw + size;
                x = (t.al == 1 ? rect.center.dx - lw / 2 : rect.right - lw) + t.ox * pw;
              }
              final n = math.max(1, (lw / room).ceil());
              g.drawString(line, font, brush: brush, bounds: Rect.fromLTWH(x, y, room, size * t.lh * n + size * 0.3));
              y += size * t.lh * n;
            }
          } else {
            sf.PdfStringFormat? format;
            var x = at.dx;
            var room = wide;
            if (!t.cover) {
              format = sf.PdfStringFormat(
                alignment: const [
                  sf.PdfTextAlignment.left,
                  sf.PdfTextAlignment.center,
                  sf.PdfTextAlignment.right,
                  sf.PdfTextAlignment.justify,
                ][t.al.clamp(0, 3)],
              )..lineSpacing = math.max(0.0, t.lh * size - font.height);
              if (t.al == 1) {
                room = rect.width + size * 0.5;
                x -= size * 0.25;
              } else if (t.al == 2) {
                room = rect.width + size * 0.5;
                x -= size * 0.5;
              } else if (t.al == 3) {
                room = rect.width;
              }
            }
            g.drawString(
              text,
              font,
              brush: brush,
              format: format,
              bounds: Rect.fromLTWH(
                x,
                at.dy,
                room,
                t.cover ? math.max(rect.height, size * 1.3) : math.max(size * 1.3, ph - rect.top),
              ),
            );
          }
          g.restore(st);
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
  // Araclar sekmesinden acilinca hazir gelen arac: sign, text, fix, postit.
  final String? startAction;

  const BigPdfViewerScreen({
    super.key,
    required this.file,
    required this.title,
    this.startAction,
  });

  @override
  State<BigPdfViewerScreen> createState() => _BigPdfViewerScreenState();
}

class _BigPdfViewerScreenState extends State<BigPdfViewerScreen> {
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
  final ValueNotifier<int> _page = ValueNotifier<int>(1);
  final ValueNotifier<int> _total = ValueNotifier<int>(0);
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  late final PostItController _postits = PostItController(widget.file.path)..load();
  bool _fs = false;
  Offset? _down;
  int _downMs = 0;
  int _pointers = 0;
  bool _twoNav = false; // cizim acikken parmakla kaydirma/yakinlastirma
  bool _navUsed = false;
  bool _penDown = false; // ekran kalemi dokunurken avuc sayfayi oynatmasin
  bool _marked = false; // bu dokunusta ilk parmaktan onceki gecmis isaretlendi
  Object? _mark;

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
  bool _ro = false; // okuma modu
  // Sagdaki hizli kaydirma tutamaci (0..1 = belgedeki konum).
  final ValueNotifier<double> _fsPos = ValueNotifier<double>(0);
  final ValueNotifier<bool> _fsShow = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _fsDrag = ValueNotifier<bool>(false);
  Timer? _fsT;
  bool _fsQueued = false;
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
  late final Future<List<int>?> _resumePageF = ResumeStore.page(widget.file.path);
  bool _paged = false; // yatay, sayfa sayfa gorunum
  bool _twoUp = false; // yatay tutusta iki sayfa
  bool _autoOn = false; // otomatik kaydirma
  bool _prefsReady = false;
  int _swipeFrom = 1;
  Timer? _snapT;

  Future<void> _loadPrefs() async {
    await _resumePageF; // kayitli sayfa, goruntuleyici ustune yazmadan okunur
    final paged = await ResumeStore.flag('paged', false);
    final twoUp = await ResumeStore.flag('twoUp', false);
    final snap = await ResumeStore.flag('snapHl', true);
    final scribble = await ResumeStore.flag('scribble', true);
    final rectSel = await ResumeStore.flag('rectSel', false);
    await TxtStyle.load();
    if (!mounted) return;
    final lastText = TxtStyle.last;
    if (lastText != null) _toolColor[_Tool.text] = Color(lastText.color);
    setState(() {
      _paged = paged;
      _twoUp = twoUp;
      _snapHl = snap;
      _scribbleOn = scribble;
      _rectSel = rectSel;
      _prefsReady = true;
    });
  }

  PdfPageLayout _pagedLayout(List<PdfPage> pages, PdfViewerParams params) {
    final m = params.margin;
    final h = pages.fold<double>(0.0, (v, p) => math.max(v, p.height)) + m * 2;
    final rects = <Rect>[];
    var x = m;
    for (final p in pages) {
      rects.add(Rect.fromLTWH(x, (h - p.height) / 2, p.width, p.height));
      x += p.width + m * 3;
    }
    return PdfPageLayout(pageLayouts: rects, documentSize: Size(x - m * 2, h));
  }

  // Parmak birakilinca sayfaya oturtur; yakinlastirilmissa serbest birakir.
  void _snapPage(ScaleEndDetails d) {
    if (!_paged || (_drawing && !_navUsed) || !_controller.isReady) return;
    final vx = d.velocity.pixelsPerSecond.dx;
    _snapT?.cancel();
    _snapT = Timer(const Duration(milliseconds: 220), () {
      if (!mounted || !_paged || _pointers > 0 || !_controller.isReady) return;
      final cur = _controller.pageNumber;
      final sz = _pageSz[_swipeFrom];
      if (cur == null) return;
      if (sz != null) {
        final view = _controller.viewSize;
        final fit = math.min(view.width / (sz.width + 16), view.height / (sz.height + 16));
        if (_controller.value.getMaxScaleOnAxis() > fit * 1.15) return;
      }
      var target = cur;
      if (vx < -250) target = _swipeFrom + 1;
      if (vx > 250) target = _swipeFrom - 1;
      target = target.clamp(1, math.max(1, _controller.pageCount)).toInt();
      _controller.goToPage(pageNumber: target, duration: const Duration(milliseconds: 180));
    });
  }

  void _togglePaged() {
    _commitEdit();
    _cancelLive();
    _snapT?.cancel();
    setState(() {
      _paged = !_paged;
      _autoOn = false;
    });
    ResumeStore.setFlag('paged', _paged);
  }

  void _toggleTwoUp() {
    _commitEdit();
    _cancelLive();
    setState(() {
      _twoUp = !_twoUp;
      _autoOn = false;
      if (_twoUp) _paged = false;
    });
    ResumeStore.setFlag('twoUp', _twoUp);
    ResumeStore.setFlag('paged', _paged);
    if (_twoUp && MediaQuery.of(context).orientation != Orientation.landscape) {
      _snack('Telefonu yan çevirince iki sayfa yan yana görünür.');
    }
  }

  Future<void> _fitText() async {
    final ok = await fitContent(_controller, _page.value, paged: _paged);
    if (!ok && mounted) _snack('Bu sayfada yazı bulunamadı.');
  }

  void _startAuto() {
    _commitEdit();
    if (_paged) {
      _snack('Otomatik kaydırma için "Yatay sayfa sayfa"yı kapat.');
      return;
    }
    setState(() => _autoOn = true);
  }

  // Yan yana taranmis sayfalari ayirip ayri bir kopya olarak kaydeder.
  Future<void> _halvePages() async {
    _commitEdit();
    if (_locked) {
      _snack(_lockedMsg);
      return;
    }
    if (_pending) {
      await _saveInk();
      if (!mounted || _pending) return;
    }
    await _busyRun(() async {
      final out = await halveSpreads(await widget.file.readAsBytes());
      if (out == null) {
        _snack('İkiye bölünecek yatay sayfa yok.');
        return;
      }
      final name = '${widget.title.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')} (bölünmüş).pdf';
      final saved = await PdfService.saveBytesToLibrary(out, name);
      _snack('Kaydedildi: ${saved.path.split('/').last}');
    });
  }

  // Kalici cizim: yuklu kaydin anahtari ve kayitli hali.
  String? _inkKey;
  Map<int, List<_Item>> _savedInk = {};
  bool _inkReady = false;

  Offset? _holdP;
  int _holdT = 0;

  bool _tape = false;
  bool _strike = false;
  bool _lift = false; // cerceveyle resim alma
  bool _space = false; // bosluk ekleme
  bool _stylusOnly = false;
  static const int _smoothPasses = 2; // yumusatma her zaman acik
  _Tool? _tmpTool;
  int? _tmpPtr;
  int _tapStart = 0;
  final Map<int, Offset> _navPts = {}; // ekrandaki parmaklar (gorunum koordinati)
  Offset _navF0 = Offset.zero;
  double _navD0 = 0;
  Matrix4? _navM0;

  void _navStart() {
    if (_navPts.isEmpty || !_controller.isReady) {
      _navM0 = null;
      return;
    }
    final l = _navPts.values.take(2).toList();
    _navF0 = l.length > 1 ? (l[0] + l[1]) / 2 : l[0];
    _navD0 = l.length > 1 ? (l[0] - l[1]).distance : 0;
    _navM0 = _controller.value.clone();
  }

  void _navApply() {
    final m0 = _navM0;
    if (m0 == null || _navPts.isEmpty || !_controller.isReady) return;
    final l = _navPts.values.take(2).toList();
    final f = l.length > 1 ? (l[0] + l[1]) / 2 : l[0];
    final z0 = m0.getMaxScaleOnAxis();
    if (z0 <= 0) return;
    var z = z0;
    if (l.length > 1 && _navD0 > 24) {
      z = (z0 * (l[0] - l[1]).distance / _navD0)
          .clamp(_controller.minScale, math.max(_controller.minScale, _controller.maxScale))
          .toDouble();
    }
    final t = m0.getTranslation();
    final sx = (_navF0.dx - t.x) / z0, sy = (_navF0.dy - t.y) / z0;
    final m = Matrix4.identity()
      ..translateByDouble(f.dx - sx * z, f.dy - sy * z, 0, 1)
      ..scaleByDouble(z, z, z, 1);
    _controller.value = _controller.makeMatrixInSafeRange(m, forceClamp: true);
  }
  bool _snapHl = true;
  Offset? _eRing;
  double _eRingR = 0;


  bool get _drawing => _tool != _Tool.off && !_nav;
  // Kaydedilmemis cizim ya da sabitlenmemis gorsel var.
  bool get _pending => _dirty || _imgs.items.isNotEmpty;
  bool get _dirty => _inkKey == null
      ? _items.values.any((l) => l.isNotEmpty)
      : !_sameInk(_items, _savedInk);

  bool _sameInk(Map<int, List<_Item>> a, Map<int, List<_Item>> b) {
    for (final k in <int>{...a.keys, ...b.keys}) {
      final x = a[k] ?? const <_Item>[];
      final y = b[k] ?? const <_Item>[];
      if (x.length != y.length) return false;
      for (var i = 0; i < x.length; i++) {
        if (!identical(x[i], y[i])) return false;
      }
    }
    return true;
  }

  Map<int, List<_Item>> _copyInk(Map<int, List<_Item>> m) =>
      {for (final e in m.entries) e.key: List<_Item>.of(e.value)};

  // Sayfa eklenince/silinince cizimleri yeni sayfa numaralarina tasir.
  Map<int, List<_Item>> _shiftInk(int from, int delta, {int? drop}) => {
        for (final e in _items.entries)
          if (e.key != drop) (e.key >= from ? e.key + delta : e.key): List<_Item>.of(e.value),
      };

  String get _inkBaseName => '$_inkKey.base.pdf';

  Future<void> _loadInk() async {
    await _inkMigrate(widget.file);
    final r = await _inkOpen(widget.file);
    if (!mounted) return;
    setState(() {
      if (r != null) {
        _inkKey = r.$1;
        _tempView = r.$2;
        _view = r.$2;
        _items = r.$3;
        _savedInk = _copyInk(r.$3);
        _ver++;
      }
      _inkReady = true;
    });
    _tick.value++;
    await _checkDraft();
    _draftChecked = true;
    _maybeStart();
  }

  bool _draftChecked = false;
  bool _viewerReady = false;
  bool _started = false;

  // Baslangic araci, sifre girilip belge acildiktan sonra calisir.
  void _maybeStart() {
    if (!mounted || _started || !_draftChecked || !_viewerReady) return;
    _started = true;
    _runStartAction();
  }

  void _runStartAction() {
    switch (widget.startAction) {
      case 'sign':
        _menu('sign');
      case 'text':
        _setTool(_Tool.text);
        _snack('Yazı eklemek istediğin yere dokun.');
      case 'fix':
        _setTool(_Tool.fix);
        _snack('Düzeltmek istediğin yazıyı seç.');
      case 'postit':
        _penPostIt();
    }
  }

  @override
  void initState() {
    super.initState();
    _view = widget.file;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadInk());
    _loadPrefs();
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
    _zoomT?.cancel();
    _predT?.cancel();
    ResumeStore.saveFrom(widget.file.path, _controller);
    ResumeStore.savePage(widget.file.path, _page.value, _total.value);
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _snapT?.cancel();
    _fsT?.cancel();
    _fsPos.dispose();
    _imgs.dispose();
    _fsShow.dispose();
    _fsDrag.dispose();
    _searcher.dispose();
    _q.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _page.dispose();
    _total.dispose();
    _postits.dispose();
    _hideToast();
    _ed?.dispose();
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

  bool _downAtEnd = false;
  bool _pulling = false;
  int _nbRev = -1;
  bool _nbFlag = false;

  // Gorunum belgenin sonunda mi (yatayda son sayfanin sag kenarinda mi)?
  bool _atEnd() {
    if (!_controller.isReady) return false;
    final z = _controller.value.getMaxScaleOnAxis();
    if (z <= 0) return false;
    if (_paged) {
      final maxX = _controller.documentSize.width - _controller.viewSize.width / z;
      return _page.value == _total.value && -_controller.value.storage[12] / z >= maxX - 4;
    }
    return -_controller.value.storage[13] / z >= _fsMax() - 4;
  }

  Future<void> _pullAdd() async {
    if (_pulling || _busy || _locked) return;
    _pulling = true;
    try {
      if (_nbRev != _rev) {
        var nb = false;
        try {
          if (await widget.file.length() <= kEditMaxBytes) {
            nb = await paperInfo(await widget.file.readAsBytes()) != null;
          }
        } catch (_) {}
        _nbFlag = nb;
        _nbRev = _rev;
      }
      if (_nbFlag && mounted) {
        HapticFeedback.mediumImpact();
        _page.value = _total.value;
        await _quickAddPage();
      }
    } finally {
      _pulling = false;
    }
  }

  // Gorunumun ustten kayabilecegi en buyuk mesafe (belge koordinatinda).
  double _fsMax() {
    if (!_controller.isReady) return 0;
    final z = _controller.value.getMaxScaleOnAxis();
    if (z <= 0) return 0;
    return _controller.documentSize.height - _controller.viewSize.height / z;
  }

  void _fsScrolled() {
    if (_fsQueued) return;
    _fsQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fsQueued = false;
      if (!mounted) return;
      final max = _fsMax();
      if (max <= 1) return;
      final z = _controller.value.getMaxScaleOnAxis();
      final f = (-_controller.value.storage[13] / z / max).clamp(0.0, 1.0).toDouble();
      final moved = (f - _fsPos.value).abs() > 0.00005;
      _fsPos.value = f;
      if (moved) _fsWake();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _fsWake() {
    _fsShow.value = true;
    _fsT?.cancel();
    _fsT = Timer(const Duration(milliseconds: 1600), () {
      if (mounted && !_fsDrag.value) _fsShow.value = false;
    });
  }

  void _fsDragBy(double df) {
    final max = _fsMax();
    if (max <= 1) return;
    final f = (_fsPos.value + df).clamp(0.0, 1.0).toDouble();
    _fsPos.value = f;
    final z = _controller.value.getMaxScaleOnAxis();
    final m = Matrix4.copy(_controller.value);
    m.storage[13] = -f * max * z;
    _controller.goTo(m, duration: Duration.zero);
  }

  Widget _fastScroller(BuildContext context) {
    const thumbH = 56.0;
    return LayoutBuilder(
      builder: (context, box) {
        final track = math.max(1.0, box.maxHeight - thumbH);
        return AnimatedBuilder(
          animation: Listenable.merge([_fsPos, _fsShow, _fsDrag, _page, _total]),
          builder: (context, _) {
            final show = _fsShow.value || _fsDrag.value;
            return Stack(
              children: [
                Positioned(
                  right: 0,
                  top: track * _fsPos.value,
                  height: thumbH,
                  child: IgnorePointer(
                    ignoring: !show,
                    child: AnimatedOpacity(
                      opacity: show ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_fsDrag.value)
                            Container(
                              margin: const EdgeInsets.only(right: 12),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(18)),
                              child: Text(
                                '${_page.value} / ${_total.value}',
                                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                            ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onVerticalDragStart: (_) {
                              _fsT?.cancel();
                              _fsDrag.value = true;
                            },
                            onVerticalDragUpdate: (d) => _fsDragBy(d.delta.dy / track),
                            onVerticalDragEnd: (_) {
                              _fsDrag.value = false;
                              _fsWake();
                            },
                            onVerticalDragCancel: () {
                              _fsDrag.value = false;
                              _fsWake();
                            },
                            child: Container(
                              width: 36,
                              height: thumbH,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.horizontal(left: Radius.circular(28)),
                                boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 2))],
                              ),
                              child: const Icon(Icons.unfold_more_rounded, color: Color(0xFF444746), size: 24),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _syncPage() {
    _fsScrolled();
    _saveT?.cancel();
    _saveT = Timer(const Duration(milliseconds: 700), () {
      if (mounted) {
        ResumeStore.saveFrom(widget.file.path, _controller);
        ResumeStore.savePage(widget.file.path, _page.value, _total.value);
      }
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

  void _setPage(int p) {
    _page.value = p;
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
            const ms = 150;
            rows.add(
              TweenAnimationBuilder<double>(
                key: ValueKey('$k-$sel'),
                tween: Tween<double>(begin: 0, end: 1),
                duration: Duration(milliseconds: ms),
                curve: Curves.easeOutCubic,
                builder: (c, v, ch) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset.zero, child: ch),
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
                                curve: Curves.easeOutCubic,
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
        bottom: MediaQuery.of(ctx).padding.bottom + 16,
        left: 16,
        right: 16,
        child: Center(
          child: GestureDetector(
            onTap: _hideToast,
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF2F2F33),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10)],
                ),
                child: Text(
                  msg,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _toast = entry;
    Overlay.of(context).insert(entry);
    _toastT = Timer(const Duration(milliseconds: 4000), () {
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

  // Cizginin altinda kalan cizim ve yazilari asagi (ya da yukari) kaydirir.
  void _insertSpace(int pn, double from, double amount) {
    if (amount.abs() < 0.01) return;
    double? top(_Item it) {
      if (it is _BStroke && it.pts.isNotEmpty) return it.pts.map((p) => p.dy).reduce(math.min);
      if (it is _BText && !it.cover) return it.rect.top;
      return null;
    }

    double bottom(_Item it) => it is _BStroke ? it.pts.map((p) => p.dy).reduce(math.max) : (it as _BText).rect.bottom;
    final list = _items[pn] ?? <_Item>[];
    final move = <_Item>{
      for (final it in list)
        if ((top(it) ?? -1) >= from) it,
    };
    if (move.isEmpty) {
      _snack('Bu çizginin altında taşınacak çizim ya da yazı yok.');
      return;
    }
    var dy = amount;
    if (dy > 0) {
      dy = math.min(dy, math.max(0.0, 1 - move.map(bottom).reduce(math.max)));
    } else {
      dy = math.max(dy, -move.map((it) => top(it)!).reduce(math.min));
    }
    if (dy.abs() < 0.002) {
      _snack('Sayfada yer kalmadı.');
      return;
    }
    final d = Offset(0, dy);
    _pushHist();
    setState(() {
      _items[pn] = [
        for (final it in list)
          if (!move.contains(it))
            it
          else if (it is _BStroke)
            (_BStroke([for (final p in it.pts) p + d], it.color, it.widthFrac, it.kind)
              ..pen = it.pen
              ..opt = it.opt
              ..sh = it.sh
              ..fill = it.fill
              ..rev = it.rev)
          else if (it is _BText)
            (_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font)..like(it)),
      ];
      _ver++;
    });
    _tick.value++;
  }

  Future<void> _changeCover() async {
    final bytes = await _readEditable();
    if (bytes == null) return;
    final info = await paperInfo(bytes);
    if (!mounted) return;
    if (info == null || !info.$3) {
      _snack('Bu belgede defter kapağı yok.');
      return;
    }
    final c = await askCover(context);
    if (c == null || !mounted) return;
    await _saveInk(baseOp: (b) => redrawCover(b, c.$1, c.$2, c.$3), done: 'Kapak değiştirildi.');
  }

  Map<int, List<_Item>>? _ePre;

  void _eraseCommit() {
    final pre = _ePre;
    if (pre == null || !_erased) return;
    _ePre = null;
    _hist.add(pre);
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
      final all = Map<String, dynamic>.of(_inkEncode(_items));
      if (_inkKey != null) {
        all['key'] = _inkKey;
      } else if (all.isEmpty) {
        return;
      }
      await f.writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<void> _checkDraft() async {
    try {
      final f = File('${widget.file.path}.draft.json');
      if (!await f.exists() || _hist.isNotEmpty || !mounted) return;
      final m = jsonDecode(await f.readAsString());
      if (m is! Map) return;
      final out = _inkDecode(m);
      final full = m['key'];
      // Tam liste taslagi yalniz ayni kayit uzerine geri yuklenir.
      if ((full != null && full != _inkKey) || (full == null && out.isEmpty)) {
        await f.delete();
        return;
      }
      if (!mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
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
          if (full != null) {
            _items = out;
          } else {
            for (final e in out.entries) {
              _items[e.key] = [...?_items[e.key], ...e.value];
            }
          }
          _ver++;
        });
        _tick.value++;
      } else if (yes == false) {
        await f.delete();
      }
    } catch (_) {}
  }

  void _undo() {
    _commitEdit();
    if (_hist.isEmpty) return;
    _redo.add(_snapshot());
    setState(() {
      _items = _hist.removeLast();
      _restoreNotes(_items);
      _ver++;
    });
    _tick.value++;
    _scheduleDraft();
  }

  void _redoAct() {
    _commitEdit();
    if (_redo.isEmpty) return;
    _hist.add(_snapshot());
    setState(() {
      _items = _redo.removeLast();
      _restoreNotes(_items);
      _ver++;
    });
    _tick.value++;
    _scheduleDraft();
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

  static const String _lockedMsg = 'Şifreli PDF salt okunur; üzerinde düzenleme yapılamaz.';
  bool _locked = false;
  int _passTries = 0;

  Future<String?> _askPassword() async {
    if (!mounted) return null;
    _locked = true;
    final wrong = _passTries++ > 0;
    var text = '';
    final r = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: Text(wrong ? 'Şifre yanlış, tekrar dene' : 'PDF şifreli'),
        content: TextField(
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Şifre'),
          onChanged: (v) => text = v,
          onSubmitted: (v) => Navigator.pop(d, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, text), child: const Text('Aç')),
        ],
      ),
    );
    if (r == null && mounted) Navigator.pop(context);
    return r;
  }

  void _setTool(_Tool t) {
    if (_locked && t != _Tool.off) {
      _snack(_lockedMsg);
      return;
    }
    _commitEdit();
    _tape = false;
    _strike = false;
    _lift = false;
    _space = false;
    _shape = 0;
    setState(() {
      _tool = t;
      if (t == _Tool.off) _zoom = null;
      _nav = false;
      _aux = 0;
      _sel.clear();
    });
    _cancelLive();
  }

  void _setReadMode(bool on) {
    _commitEdit();
    setState(() {
      _ro = on;
      if (on) {
        _tool = _Tool.off;
        _zoom = null;
        _nav = false;
        _aux = 0;
        _sel.clear();
      }
    });
    _cancelLive();
  }

  // Okuma modunda ust panel yerine yalniz saydam uc nokta balonu kalir.
  Widget _readBubble(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 4, right: 6),
        child: Semantics(
          button: true,
          label: 'Menü',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _docMenu,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x26000000), blurRadius: 10, offset: Offset(0, 2))],
                ),
                child: ClipOval(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.55),
                        border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                      ),
                      child: Icon(Icons.more_horiz_rounded, size: 20, color: Colors.black.withValues(alpha: 0.72)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _toggleNav() {
    _commitEdit();
    setState(() => _nav = !_nav);
    _cancelLive();
  }

  Offset? _pred;
  Offset? _predFrom;
  Duration _predTime = Duration.zero;
  Timer? _predT;

  // Son iki noktanin hizindan ~16 ms ilerisi kestirilir: cizgi kalemin gerisinde kalmaz.
  void _predict(PointerMoveEvent e, Size size) {
    final prev = _predFrom;
    final dt = (e.timeStamp - _predTime).inMicroseconds / 1000.0;
    _predFrom = e.localPosition;
    _predTime = e.timeStamp;
    final had = _pred != null;
    _pred = null;
    _predT?.cancel();
    if (had) _tick.value++;
    if (_tool != _Tool.pen || _aux != 0 || _shape > 0 || _ruler || prev == null || dt <= 0 || dt > 48) return;
    var d = (e.localPosition - prev) * (16 / dt);
    final len = d.distance;
    if (len < 1.5) return;
    if (len > 18) d = d * (18 / len);
    _pred = _normPt(e.localPosition + d, size);
    // Kalem durunca tahmin silinir.
    _predT = Timer(const Duration(milliseconds: 40), () {
      if (!mounted) return;
      _pred = null;
      _tick.value++;
    });
  }

  void _clearPred() {
    _predT?.cancel();
    _pred = null;
    _predFrom = null;
  }

  void _cancelLive() {
    _clearPred();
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
  double _pSum = 0;
  int _pN = 0;

  bool _shapeFix = false;
  int _shape = 0; // hazir sekil: 1 cizgi, 2 ok, 3 dikdortgen, 4 elips
  Offset _shapeFrom = Offset.zero;
  _BStroke? _shapeLive;
  bool _ruler = false;
  int _penSharp = 5;
  bool _hlStraight = false;
  bool _laserDot = false;
  int _rulerAngle = -1;
  int _rulerUnit = 0;
  List<_Item> _clip = [];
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
  bool _rectSel = false; // secim: serbest kement yerine dikdortgen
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
    _commitEdit();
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
    if (_lassoPath != null && _livePage == pn) return _AuxPaint(null, _lassoPath);
    final list = _items[_selPage];
    if (list == null) return null;
    _sel.retainAll(list);
    if (_sel.isNotEmpty && _selPage == pn) return _AuxPaint(_selBox(), null);
    return null;
  }

  /// Sarma sayisi kurali: kement ayni cizimin cevresinde birden fazla tur
  /// atsa da icerisi "icerde" sayilir.
  bool _inPoly(Offset p, List<Offset> poly) {
    var w = 0;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[j];
      final b = poly[i];
      final side = (b.dx - a.dx) * (p.dy - a.dy) - (p.dx - a.dx) * (b.dy - a.dy);
      if (a.dy <= p.dy) {
        if (b.dy > p.dy && side > 0) w++;
      } else if (b.dy <= p.dy && side < 0) {
        w--;
      }
    }
    return w != 0;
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
      _selDrag = e.localPosition;
      if (!_selMoved) {
        _pushHist();
        _selMoved = true;
      }
      if (gb != null) {
        d = Offset(
          math.max(math.min(0.0, -gb.left), math.min(d.dx, math.max(0.0, 1 - gb.right))),
          math.max(math.min(0.0, -gb.top), math.min(d.dy, math.max(0.0, 1 - gb.bottom))),
        );
      }
      _applyToSel((p) => p + d);
      return;
    }
    final lp = _lassoPath;
    if (lp != null) {
      final n = _normPt(e.localPosition, size);
      if (_aux == 1 && _rectSel) {
        final a = lp.first;
        lp
          ..clear()
          ..addAll([a, Offset(n.dx, a.dy), n, Offset(a.dx, n.dy), a]);
      } else {
        lp.add(n);
      }
      _tick.value++;
    }
  }

  void _auxUp() {
    _sp.clear();
    _hMode = 0;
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
        _sel.addAll(_selectInPoly(_selPage, lp));
        if (_sel.isEmpty) _excerpt(_selPage, lp);
      }
    }
    if (mounted) setState(() {});
    _tick.value++;
  }

  // Secim aracinin icinde cizim yoksa sayfadaki yaziyi alintilar.
  Future<void> _excerpt(int pn, List<Offset> lp) async {
    var text = '';
    try {
      final poly = Path()..addPolygon(lp, true);
      final words = (await _wordsFor(pn))
          .where((w) => poly.contains(Offset((w.l + w.r) / 2, (w.t + w.b) / 2)))
          .toList()
        ..sort((a, b) => a.line != b.line ? a.line.compareTo(b.line) : a.l.compareTo(b.l));
      text = words.map((w) => w.text).join(' ').trim();
    } catch (_) {}
    if (!mounted) return;
    if (text.isEmpty) {
      _snack('Seçilen çizim yok. Çizimin çevresini tamamen saracak şekilde çiz.');
      return;
    }
    final act = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis),
            ),
            ListTile(leading: const Icon(Icons.sticky_note_2_outlined), title: const Text('Alıntıyı post-it yap'), onTap: () => Navigator.pop(ctx, 'note')),
            ListTile(leading: const Icon(Icons.copy), title: const Text('Kopyala'), onTap: () => Navigator.pop(ctx, 'copy')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (act == 'copy') {
      await Clipboard.setData(ClipboardData(text: text));
      _snack('Kopyalandı.');
    } else if (act == 'note') {
      final bottom = lp.map((p) => p.dy).reduce(math.max);
      _postits.add(PNote(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        page: pn,
        fx: 0.2,
        fy: (bottom + 0.02).clamp(0.0, 0.55).toDouble(),
        s: 0.6,
        text: text.length > 420 ? '${text.substring(0, 420)}…' : text,
        src: pn,
      ));
      setState(() => _nav = true);
      _cancelLive();
      _snack('Alıntı eklendi. Post-it\'i taşısan da "s. $pn" düğmesi buraya getirir.');
    }
  }

  // Secili el yazisini yataya cevirir.
  void _straightenSel() {
    final sz = _pageSz[_selPage] ?? const Size(595, 842);
    final pts = [
      for (final it in _sel)
        if (it is _BStroke)
          for (final p in it.pts) Offset(p.dx * sz.width, p.dy * sz.height),
    ];
    final a = straightenAngle(pts);
    if (a == 0) {
      _snack('Yazı zaten düz.');
      return;
    }
    _selOp(rot: a);
  }

  Future<void> _addTable() async {
    if (_locked) {
      _snack(_lockedMsg);
      return;
    }
    if (_fileLen > kEditMaxBytes) {
      _snack('100 MB üstü dosyalara tablo eklenemiyor.');
      return;
    }
    final size = await askTableSize(context);
    if (size == null || !mounted) return;
    final t = await tablePng(size.rows, size.cols);
    if (t == null || !mounted) return;
    if (_drawing) _setTool(_Tool.off);
    final at = _visiblePage();
    final sz = _pageSz[at.$1] ?? const Size(595, 842);
    final w = math.min(0.85, 0.8 * sz.height * t.ar / sz.width);
    final m = PImg(bytes: t.png, page: at.$1, cx: 0.5, cy: at.$3, w: w, ar: t.ar);
    _imgs.items.add(m);
    _imgs.sel = m;
    _imgs.changed();
    setState(() {});
    _snack('Tabloyu yerine sürükle, sonra Sabitle. Sabitleyince kalemle içini doldur.');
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
        final r = Rect.fromCenter(center: f(it.rect.center), width: it.rect.width * wScale, height: it.rect.height * wScale);
        repl = _BText(r, it.text, it.color, it.fs * fsScale, it.cover, it.font)
          ..like(it)
          ..shift = it.shift * wScale;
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
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font)..like(it));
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
        r = _BText(it.rect, it.text, c, it.fs, it.cover, it.font)..like(it);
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
              selected: _rectSel == m.$1,
              onSelected: (_) {
                setState(() => _rectSel = m.$1);
                ResumeStore.setFlag('rectSel', _rectSel);
              },
            ),
          ));
        }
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

  Offset? _lastTapPos;
  int _lastTapMs = 0;

  void _onTapUp(Offset p) {
    if (_imgs.sel != null) {
      _selectImg(null);
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastTapPos;
    if (prev != null && now - _lastTapMs < 320 && (p - prev).distance < 56) {
      _lastTapPos = null;
      _doubleTapZoom(p);
      return;
    }
    _lastTapPos = p;
    _lastTapMs = now;
  }

  // PDF icindeki baglanti: belge ici sayfaya gider, web adresi onayla acilir.
  Future<void> _onLink(PdfLink link) async {
    _lastTapPos = null;
    final dest = link.dest;
    if (dest != null) {
      await _controller.goToDest(dest);
      return;
    }
    final url = link.url;
    if (url == null || !mounted) return;
    final text = url.toString();
    if (!const ['http', 'https', 'mailto', 'tel'].contains(url.scheme.toLowerCase())) {
      _snack('Bu bağlantı türü açılamıyor.');
      return;
    }
    final act = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bağlantı açılsın mı?'),
        content: Text(text, maxLines: 6, overflow: TextOverflow.ellipsis),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'copy'), child: const Text('Kopyala')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'open'), child: const Text('Aç')),
        ],
      ),
    );
    if (act == 'copy') {
      await Clipboard.setData(ClipboardData(text: text));
      _snack('Bağlantı kopyalandı.');
    } else if (act == 'open') {
      var ok = false;
      try {
        ok = await const MethodChannel('pdfmaster/open').invokeMethod<bool>('openUrl', text) ?? false;
      } catch (_) {}
      if (!ok) _snack('Bağlantıyı açacak uygulama bulunamadı.');
    }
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

  bool _multi = false;

  void _pDown(PointerDownEvent e, int pn, Size size) {
    if (_ed != null) {
      // Yazi kutusunun disina dokunmak yazmayi bitirir.
      _commitEdit();
      return;
    }
    _notePage(e, pn, size);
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
      _marked = true;
      _mark = _hist.isEmpty ? null : _hist.last;
      _auxDown(e, pn, size);
      return;
    }
    if (_stylusOnly && e.kind == PointerDeviceKind.touch) return;
    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {
      // Ikinci parmak: islemi iptal et.
      if (_ptr != null) _multi = true;
      _cancelLive();
      return;
    }
    if (_multi && e.kind == PointerDeviceKind.touch) return;
    _marked = true;
    _mark = _hist.isEmpty ? null : _hist.last;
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
        final kind = _tool == _Tool.hl ? (_tape ? 3 : 1) : (_tool == _Tool.line ? (_strike ? 4 : 2) : 0);
        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool) * (kind == 3 ? 1.5 : 1.0), kind)..pen = (kind == 0 ? _penType : 0)..opt = (kind == 0 ? _lnStyle : (kind == 1 ? _hlTip : 0))..sh = (kind == 0 && _penType == 1 ? _penSharp : 5);
      case _Tool.fix:
      case _Tool.redact:
        _liveStart = n;
        _liveRect = Rect.fromPoints(n, n);
      case _Tool.text:
        _liveStart = n;
      case _Tool.eraser:
        _ePre = _snapshot();
        _erased = false;
        _eRing = e.localPosition;
        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;
        _eraseAt(pn, e.localPosition, size);
        _eraseCommit();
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
    _predict(e, size);
    final hp = e.localPosition;
    if (_holdP == null || (hp - _holdP!).distance > 14) {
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
        final l = _live;
        if (l != null && _shape > 0 && l.kind == 0) {
          if (!identical(_shapeLive, l)) {
            _shapeLive = l;
            _shapeFrom = l.pts.first;
          }
          l.pen = 0;
          final sp = _shapePts(_shapeFrom, n, size, l.widthFrac);
          l.pts
            ..clear()
            ..addAll(sp);
        } else {
          l?.pts.add(n);
        }
      case _Tool.fix:
      case _Tool.redact:
        final st = _liveStart;
        if (st != null) {
          _liveRect = _space && _tool == _Tool.fix
              ? Rect.fromLTRB(0, math.min(st.dy, n.dy), 1, math.max(st.dy, n.dy))
              : Rect.fromPoints(st, n);
        }
      case _Tool.eraser:
        _eRing = e.localPosition;
        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;
        _eraseAt(_livePage, e.localPosition, size);
        _eraseCommit();
      case _Tool.text:
      case _Tool.off:
        break;
    }
    _tick.value++;
  }

  // Surukleme baslangic ve bitisine gore hazir seklin noktalari (0..1).
  List<Offset> _shapePts(Offset a, Offset b, Size size, double widthFrac) {
    final out = <Offset>[a];
    void seg(Offset p, Offset q) {
      for (var i = 1; i <= 24; i++) {
        out.add(Offset.lerp(p, q, i / 24)!);
      }
    }

    if (_shape == 3) {
      final r = Offset(b.dx, a.dy);
      final l = Offset(a.dx, b.dy);
      seg(a, r);
      seg(r, b);
      seg(b, l);
      seg(l, a);
    } else if (_shape == 4) {
      final c = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      final rx = (b.dx - a.dx).abs() / 2;
      final ry = (b.dy - a.dy).abs() / 2;
      out.clear();
      for (var i = 0; i <= 96; i++) {
        final t = i * 2 * math.pi / 96;
        out.add(Offset(c.dx + rx * math.cos(t), c.dy + ry * math.sin(t)));
      }
    } else {
      seg(a, b);
      if (_shape == 2) {
        final d = Offset((b.dx - a.dx) * size.width, (b.dy - a.dy) * size.height);
        final len = d.distance;
        if (len > 1) {
          final head = math.min(len * 0.4, math.max(10.0, widthFrac * size.width * 5));
          final ang = math.atan2(d.dy, d.dx);
          Offset wing(double off) => Offset(b.dx - head * math.cos(ang + off) / size.width, b.dy - head * math.sin(ang + off) / size.height);
          final h1 = wing(0.5);
          final h2 = wing(-0.5);
          seg(b, h1);
          seg(h1, b);
          seg(b, h2);
        }
      }
    }
    return out;
  }

  void _shapeSheet() {
    Widget item(BuildContext ctx, IconData icon, String label, bool on, VoidCallback tap) => ListTile(
          leading: Icon(icon),
          title: Text(label),
          trailing: on ? const Icon(Icons.check_rounded) : null,
          onTap: () {
            Navigator.pop(ctx);
            tap();
          },
        );
    void pick(int k) {
      _setTool(_Tool.pen);
      setState(() {
        _shape = k;
        _shapeFix = false;
      });
      _snack('Sürükleyerek çiz.');
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              item(ctx, Icons.horizontal_rule_rounded, 'Çizgi', _shape == 1, () => pick(1)),
              item(ctx, Icons.north_east_rounded, 'Ok', _shape == 2, () => pick(2)),
              item(ctx, Icons.crop_square_rounded, 'Dikdörtgen', _shape == 3, () => pick(3)),
              item(ctx, Icons.circle_outlined, 'Elips', _shape == 4, () => pick(4)),
              item(ctx, Icons.gesture_rounded, 'Elle çizileni düzelt', _shapeFix, () {
                final on = !_shapeFix;
                _setTool(_Tool.pen);
                setState(() => _shapeFix = on);
                _snack(on ? 'Şekil düzeltme açık: çizdiğin daire, kare ve çizgi düzgünleşir.' : 'Şekil düzeltme kapalı.');
              }),
            ],
          ),
        ),
      ),
    );
  }

  bool _scribbleOn = true; // karalayarak silme

  // Sayfa genisligi birimine cevirir (yatay ve dikey ayni olcekte olsun).
  List<Offset> _inWidthUnits(List<Offset> p, int pn) {
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final k = sz.height / sz.width;
    return [for (final o in p) Offset(o.dx, o.dy * k)];
  }

  // Ileri geri karalama: yatay, dikey ya da capraz.
  bool _isScribble(_BStroke s, int pn) {
    if (s.pts.length < 12) return false;
    final p = _inWidthUnits(s.pts, pn);
    var minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    var path = 0.0;
    for (var i = 1; i < p.length; i++) {
      minX = math.min(minX, p[i].dx);
      maxX = math.max(maxX, p[i].dx);
      minY = math.min(minY, p[i].dy);
      maxY = math.max(maxY, p[i].dy);
      path += (p[i] - p[i - 1]).distance;
    }
    final w = maxX - minX, h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    if (diag < 0.02 || diag > 0.9 || path < diag * 2.5) return false;
    const c = 0.70710678;
    const axes = <Offset>[Offset(1, 0), Offset(0, 1), Offset(c, c), Offset(c, -c)];
    for (var a = 0; a < axes.length; a++) {
      final u = axes[a], v = Offset(-u.dy, u.dx);
      var lo = double.infinity, hi = -double.infinity, vlo = double.infinity, vhi = -double.infinity;
      final t = <double>[];
      for (final o in p) {
        final x = o.dx * u.dx + o.dy * u.dy;
        final y = o.dx * v.dx + o.dy * v.dy;
        t.add(x);
        lo = math.min(lo, x);
        hi = math.max(hi, x);
        vlo = math.min(vlo, y);
        vhi = math.max(vhi, y);
      }
      final ext = hi - lo;
      // Yazi (m, n gibi) silme sayilmasin: yatay disindaki eksenlerde salinim uzun yonde olmali.
      if (ext <= 0 || (a != 0 && ext < (vhi - vlo) * 0.25)) continue;
      final swing = ext * 0.35;
      var rev = 0, dir = 0;
      var ext0 = t.first;
      for (final x in t) {
        if (dir == 0) {
          if ((x - ext0).abs() >= swing) {
            dir = x > ext0 ? 1 : -1;
            ext0 = x;
          }
        } else if ((x - ext0) * dir > 0) {
          ext0 = x;
        } else if ((ext0 - x) * dir >= swing) {
          rev++;
          dir = -dir;
          ext0 = x;
        }
      }
      if (rev >= 3) return true;
    }
    return false;
  }

  bool _segCross(Offset a, Offset b, Offset c, Offset d) {
    double side(Offset p, Offset q, Offset r) => (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
    final d1 = side(c, d, a), d2 = side(c, d, b), d3 = side(a, b, c), d4 = side(a, b, d);
    return ((d1 > 0) != (d2 > 0)) && ((d3 > 0) != (d4 > 0));
  }

  // Yalnizca karalamanin uzerinden gectigi (ya da icinde kalan) cizgiler silinir.
  bool _scribbleErase(int pn, _BStroke s) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return false;
    final sp = _inWidthUnits(s.pts, pn);
    var minX = sp.first.dx, maxX = minX, minY = sp.first.dy, maxY = minY;
    for (final o in sp) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final box = Rect.fromLTRB(minX - 0.005, minY - 0.005, maxX + 0.005, maxY + 0.005);
    bool hits(_Item it) {
      if (it is! _BStroke) return false;
      final q = _inWidthUnits(it.pts, pn);
      if (q.every(box.contains)) return true;
      var n = 0;
      for (var i = 1; i < q.length; i++) {
        if (!Rect.fromPoints(q[i - 1], q[i]).inflate(0.001).overlaps(box)) continue;
        for (var j = 1; j < sp.length; j++) {
          if (_segCross(sp[j - 1], sp[j], q[i - 1], q[i]) && ++n >= 2) return true;
        }
      }
      // Cizginin yarisindan cogu karalanan alanin icindeyse de silinir.
      return n >= 1 && q.where(box.contains).length * 2 >= q.length;
    }

    final gone = list.where(hits).toSet();
    if (gone.isEmpty) return false;
    _pushHist();
    list.removeWhere(gone.contains);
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
    _clearPred();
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
        _shapeLive = null;
        if (s != null && _shape > 0 && s.kind == 0) {
          // Hazir sekil: karalama silme ve yumusatma uygulanmaz.
          if (s.pts.length > 2) {
            var far = 0.0;
            for (final o in s.pts) {
              far = math.max(far, (o - s.pts.first).distance);
            }
            if (far > 0.01) {
              s.pen = 0;
              _pushHist();
              (_items[pn] ??= []).add(s);
            }
          }
        } else if (s != null) {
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
          if (s.kind == 0 && !_zoomStroke && !_ruler && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 450 && _isLoop(s.pts)) {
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
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);
          }
          if (identical(fin, s) && fin.kind == 0) {
            var pts = fin.pts;
            var wf = fin.widthFrac;
            if (pts.length >= 5) {
              for (var k = 0; k < _smoothPasses; k++) {
                final sp = <Offset>[pts.first];
                for (var i = 1; i < pts.length - 1; i++) {
                  sp.add((pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) / 4.0);
                }
                sp.add(pts.last);
                pts = sp;
              }
            }
            if (_pN > 3) {
              final mean = _pSum / _pN;
              wf = wf * (0.5 + mean).clamp(0.6, 1.5).toDouble();
            }
            fin = _BStroke(pts, fin.color, wf, 0)..pen = s.pen..opt = s.opt..sh = s.sh;
          }
          if ((s.kind == 2 || s.kind == 4) && s.pts.length >= 2) {
            final a = s.pts.first;
            final b = s.pts.last;
            if ((b.dx - a.dx).abs() < 0.01) {
              _tick.value++;
              if (mounted) setState(() => _ver++);
              return;
            }
            fin = _BStroke([a, Offset(b.dx, a.dy)], s.color, s.widthFrac, s.kind);
          }
          if (_dropOnPostIt(pn, fin)) {
            _tick.value++;
            if (mounted) setState(() => _ver++);
            return;
          }
          if (fin.kind == 4 || fin.kind == 2) {
            // Metin varsa cizgi kelime boyunca oturur: ustu cizili ortaya, alt cizgi satirin altina.
            _pushHist();
            _items.putIfAbsent(pn, () => []).add(fin);
            _tick.value++;
            if (mounted) setState(() => _ver++);
            try {
              final found = await _snapHighlight(pn, fin);
              final cur = _items[pn];
              final at = cur == null ? -1 : cur.indexOf(fin);
              if (found != null && found.isNotEmpty && cur != null && at >= 0) {
                final sz = _pageSz[pn] ?? const Size(595, 842);
                cur.replaceRange(at, at + 1, [
                  for (final h in found)
                    _BStroke(
                        fin.kind == 4 ? h.pts : [for (final q in h.pts) q + Offset(0, h.widthFrac / 1.05 * sz.width / sz.height / 2)],
                        fin.color,
                        fin.widthFrac,
                        fin.kind)
                ]);
                _tick.value++;
                if (mounted) setState(() => _ver++);
              }
            } catch (_) {}
            _scheduleDraft();
            return;
          }
          if (_snapHl && fin.kind == 1 && fin.pts.length > 1) {
            // Once ham cizgi eklenir; metne oturtma bitince yerine konur.
            _pushHist();
            _items.putIfAbsent(pn, () => []).add(fin);
            _tick.value++;
            if (mounted) setState(() => _ver++);
            try {
              final snapped = await _snapHighlight(pn, fin);
              final cur = _items[pn];
              final at = cur == null ? -1 : cur.indexOf(fin);
              if (snapped != null && snapped.isNotEmpty && cur != null && at >= 0) {
                cur.replaceRange(at, at + 1, snapped);
                _tick.value++;
                if (mounted) setState(() => _ver++);
                _scheduleDraft();
              }
            } catch (_) {}
            return;
          }
          if (s.kind != 1 && s.kind != 2 && s.kind != 4 && _scribbleOn && _isScribble(s, pn) && _scribbleErase(pn, s)) {
            HapticFeedback.heavyImpact();
          } else {
            _pushHist();
            _items.putIfAbsent(pn, () => []).add(fin);
          }
        }
      case _Tool.fix:
        final r = _liveRect;
        final sy = _liveStart?.dy;
        _liveRect = null;
        _liveStart = null;
        _tick.value++;
        if (r != null && _space) {
          if (sy != null) _insertSpace(pn, sy, sy <= r.center.dy ? r.height : -r.height);
        } else if (r != null) {
          await (_lift ? _liftImage(pn, r) : _placeFix(pn, r));
        }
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
        _ePre = null;
        if (_erased) _scheduleDraft();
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

  // ---- Yakinlastirilmis yazma penceresi ----

  ZoomBox? _zoom;
  Timer? _zoomT;
  bool _zoomStroke = false; // suren cizgi pencereden mi geliyor
  int _zoomFingers = 0;

  bool get _zoomShown => _zoom != null && _drawing && !_ro && !_searchOpen && _ed == null && _pdfPages[_zoom!.page] != null;

  bool _zoomDrag = false; // tutamac suruklenirken sayfa kaymasin

  // Sayfanin ekrandaki kutusu; sayfa gorunmuyorsa null.
  RenderBox? _pageBox(int pn) {
    final c = _pageCtx[pn];
    if (c == null || !c.mounted) return null;
    final box = c.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }

  void _openZoom() {
    _commitEdit();
    final pn = _page.value;
    if (_pdfPages[pn] == null) return;
    if (_tool != _Tool.pen && _tool != _Tool.hl && _tool != _Tool.eraser) _tool = _Tool.pen;
    var y = 0.08;
    // Pencere ekranda gorunen yerden baslar.
    final box = _pageBox(pn);
    final area = _areaKey.currentContext?.findRenderObject();
    if (box != null && area is RenderBox) {
      final top = box.localToGlobal(Offset.zero).dy - area.localToGlobal(Offset.zero).dy;
      final h = box.localToGlobal(Offset(0, box.size.height)).dy - box.localToGlobal(Offset.zero).dy;
      if (h > 0) y = ((140 - top) / h).clamp(0.04, 0.85);
    }
    setState(() {
      _zoom = ZoomBox(pn, 0.06, y, 0.45);
      _ruler = false;
      _nav = false;
      _aux = 0;
      _sel.clear();
    });
    _tick.value++;
  }

  void _closeZoom() {
    _zoomT?.cancel();
    _cancelLive();
    _zoomStroke = false;
    setState(() => _zoom = null);
    _tick.value++;
  }

  Rect? _zoomRect() {
    final z = _zoom;
    final page = z == null ? null : _pdfPages[z.page];
    if (z == null || page == null) return null;
    final area = _areaKey.currentContext?.findRenderObject();
    final padW = area is RenderBox && area.hasSize ? area.size.width : MediaQuery.of(context).size.width;
    return z.rect(Size(page.width, page.height), padW);
  }

  void _zoomMove(double x, double y, {bool line = false}) {
    final z = _zoom;
    final r = _zoomRect();
    if (z == null || r == null) return;
    _zoomT?.cancel();
    setState(() {
      z.x = x.clamp(0.0, math.max(0.0, 1 - r.width));
      z.y = y.clamp(0.0, math.max(0.0, 1 - r.height));
      if (line) z.lineX = z.x;
    });
    _tick.value++;
    // Elle suruklerken gorunum kaydirilmaz.
    if (!line) WidgetsBinding.instance.addPostFrameCallback((_) => _zoomFollow());
  }

  void _zoomNewLine() {
    final z = _zoom;
    final r = _zoomRect();
    if (z == null || r == null) return;
    final y = z.y + r.height * 0.85;
    if (y + r.height <= 1.001) {
      _zoomMove(z.lineX, y);
    } else if (_pdfPages[z.page + 1] != null) {
      z.page += 1;
      _zoomMove(z.lineX, 0.06);
    } else {
      _snack('Sayfa sonuna gelindi.');
    }
  }

  void _zoomStep(int dir) {
    final z = _zoom;
    if (z == null) return;
    _zoomMove(z.x + dir * z.w * 0.6, z.y);
  }

  // Saga gelince pencere ilerler; satir bitince alta gecer.
  void _zoomAdvance() {
    final z = _zoom;
    if (z == null || !mounted) return;
    if (z.x + z.w >= 0.95) {
      _zoomNewLine();
    } else {
      _zoomMove(math.min(z.x + z.w * 0.6, 0.97 - z.w), z.y);
    }
  }

  void _zoomSize(double k) {
    final z = _zoom;
    if (z == null) return;
    z.w = (z.w * k).clamp(0.2, 0.9);
    _zoomMove(z.x, z.y);
  }

  // Pencere alt panelin arkasinda kalmasin diye sayfa kaydirilir.
  void _zoomFollow() {
    final z = _zoom;
    final r = _zoomRect();
    if (z == null || r == null || !_controller.isReady) return;
    final box = _pageBox(z.page);
    final area = _areaKey.currentContext?.findRenderObject();
    if (box == null || area is! RenderBox) return;
    final origin = area.localToGlobal(Offset.zero).dy;
    final top = box.localToGlobal(Offset(0, r.top * box.size.height)).dy - origin;
    final bottom = box.localToGlobal(Offset(0, r.bottom * box.size.height)).dy - origin;
    final limit = area.size.height - MediaQuery.of(context).padding.bottom - kZoomPadH - kZoomBarH - 16;
    var dy = 0.0;
    if (bottom > limit) {
      dy = bottom - limit;
    } else if (top < 130) {
      dy = top - 130;
    }
    if (dy.abs() < 1) return;
    final m = _controller.value.clone();
    m.storage[13] -= dy;
    _controller.goTo(m);
  }

  Widget _zoomMark(int pn, Size size) {
    final z = _zoom;
    final r = _zoomRect();
    if (!_zoomShown || z == null || r == null || z.page != pn) return const SizedBox.shrink();
    final box = Rect.fromLTWH(r.left * size.width, r.top * size.height, r.width * size.width, r.height * size.height);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: box,
          child: IgnorePointer(
            child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: const Color(0xFF3F6BFF), width: 1.6))),
          ),
        ),
        // Tutamac: pencereyi sayfada surukler.
        Positioned(
          left: box.left,
          top: math.max(0.0, box.top - 22),
          child: Listener(
            onPointerDown: (_) => _zoomDrag = true,
            onPointerUp: (_) => _zoomDrag = false,
            onPointerCancel: (_) => _zoomDrag = false,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) => _zoomMove(z.x + d.delta.dx / size.width, z.y + d.delta.dy / size.height, line: true),
              child: Container(
                width: 44,
                height: 22,
                decoration: const BoxDecoration(color: Color(0xFF3F6BFF), borderRadius: BorderRadius.vertical(top: Radius.circular(8))),
                child: const Icon(Icons.open_with_rounded, size: 15, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _zoomPad() {
    final z = _zoom!;
    final pn = z.page;
    return ZoomPad(
      key: ValueKey('zoom-$pn'),
      page: _pdfPages[pn]!,
      box: z,
      tick: _tick,
      version: () => _ver,
      ink: () => _BInkPainter(_items[pn] ?? const <_Item>[], _ver),
      live: () => _BLivePainter(
        () => _livePage == pn ? _live : null,
        () => _livePage == pn ? _liveRect : null,
        _tick,
        () => (_zoomStroke && _tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,
        () => _livePage == pn ? _pred : null,
      ),
      onDown: (e, full) {
        _zoomFingers++;
        _zoomT?.cancel();
        if (_tool != _Tool.pen && _tool != _Tool.hl && _tool != _Tool.line && _tool != _Tool.eraser) return;
        if (_aux != 0) return;
        _zoomStroke = true;
        _pDown(e, pn, full);
      },
      onMove: (e, full) {
        if (_zoomStroke) _pMove(e, full);
      },
      onUp: (e, full) async {
        _zoomFingers = math.max(0, _zoomFingers - 1);
        if (!_zoomStroke) return;
        final wrote = e.pointer == _ptr && _tool != _Tool.eraser;
        final r = _zoomRect();
        final right = wrote && r != null && (e.localPosition.dx / full.width) > r.left + r.width * 0.75;
        await _pUp(e);
        if (_zoomFingers == 0) {
          _zoomStroke = false;
          _multi = false;
          _marked = false;
        }
        // Harf bitsin diye kisa bekleme; yeni dokunus beklemeyi iptal eder.
        if (right && z.auto && mounted) _zoomT = Timer(const Duration(milliseconds: 700), _zoomAdvance);
      },
      onCancel: (e) {
        _zoomFingers = 0;
        _zoomStroke = false;
        _multi = false;
        _pCancel(e);
      },
      onLeft: () => _zoomStep(-1),
      onRight: () => _zoomStep(1),
      onLine: _zoomNewLine,
      onBigger: () => _zoomSize(1.25),
      onSmaller: () => _zoomSize(0.8),
      onAuto: () => setState(() => z.auto = !z.auto),
      onUndo: () {
        _zoomT?.cancel();
        if (_hist.isNotEmpty) _undo();
      },
      onClose: _closeZoom,
    );
  }

  // ---- Sayfa ustunde yazi ----

  InlineText? _ed;
  final GlobalKey _areaKey = GlobalKey();
  final Map<int, Rect> _pageScreen = {}; // son dokunulan sayfanin ekrandaki yeri

  void _notePage(PointerDownEvent e, int pn, Size size) {
    final box = _areaKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return;
    final inv = Matrix4.tryInvert(e.transform ?? Matrix4.identity()) ?? Matrix4.identity();
    final a = box.globalToLocal(MatrixUtils.transformPoint(inv, Offset.zero));
    final b = box.globalToLocal(MatrixUtils.transformPoint(inv, Offset(size.width, size.height)));
    _pageScreen[pn] = Rect.fromPoints(a, b);
  }

  void _openEditor(InlineText ed) {
    ed.ctrl.selection = TextSelection.collapsed(offset: ed.ctrl.text.length);
    setState(() => _ed = ed);
  }

  void _editExisting(int pn, _BText t, {bool typing = true}) {
    final page = _pageScreen[pn];
    final list = _items[pn];
    if (page == null || list == null || !list.contains(t)) return;
    final ed = InlineText(
      pn: pn,
      page: page,
      rect: t.rect,
      color: t.color,
      fs: t.fs,
      cover: t.cover,
      font: t.font,
      initial: t.wrapW > 0 && t.raw.isNotEmpty ? t.raw : t.text,
      wrapW: t.wrapW,
      original: t,
      bg: t.bg,
      lh: t.lh,
      al: t.al,
      shift: t.shift,
      typing: typing,
      ptH: (_pageSz[pn] ?? const Size(595, 842)).height,
      fill: t.fill,
      bw: t.bw,
    );
    // Duzenlerken eski yazi gizlenir; bitince yerine yenisi konur.
    _hidden = (list.indexOf(t), t);
    list.remove(t);
    _sel.clear();
    _ver++;
    _openEditor(ed);
    _tick.value++;
  }

  (int, _BText)? _hidden;
  _BText? _lastText; // son onaylanan yazi (cogaltma icin)
  double? _lastMenuFs; // son yazida kalem menusundeki boyut

  // Secili yazinin bir kopyasini biraz yanina koyar ve onu secer.
  void _dupEditor() {
    final e = _ed;
    if (e == null) return;
    _commitEdit();
    final o = _lastText;
    final list = _items[e.pn];
    if (o == null || list == null) return;
    var r = o.rect.shift(o.shift + const Offset(0.03, 0.03));
    if (r.bottom > 0.98 || r.right > 1) r = r.shift(const Offset(-0.06, -0.06));
    final copy = _BText(r, o.text, o.color, o.fs, false, o.font)
      ..like(o)
      ..shift = Offset.zero
      ..wrapW = 0
      ..raw = '';
    _pushHist();
    list.add(copy);
    _ver++;
    _editExisting(e.pn, copy, typing: false);
    _tick.value++;
  }

  void _commitEdit({bool delete = false}) {
    final e = _ed;
    if (e == null) return;
    _ed = null;
    final list = _items.putIfAbsent(e.pn, () => []);
    final old = _hidden;
    _hidden = null;
    var at = -1;
    if (old != null) {
      at = math.min(old.$1, list.length);
      list.insert(at, old.$2);
    }
    final text = e.ctrl.text.trim();
    final h = e.cover ? e.rect.height : math.max(e.textHeight(text), e.fs * 1.15);
    final rect = Rect.fromLTWH(e.rect.left, e.rect.top, e.rect.width, h);
    final stored = e.wrapped(text);
    final next = _BText(rect, stored, e.color, e.fs, e.cover, e.font)
      ..raw = e.wrapW > 0 ? text : ''
      ..wrapW = e.wrapW
      ..bg = e.bg
      ..lh = e.lh
      ..al = e.al
      ..shift = e.shift
      ..fill = e.fill
      ..bw = e.bw;
    _lastText = null;
    if (!delete && text.isNotEmpty && !e.cover) {
      TxtStyle.saveLast(TxtStyle.of(e));
      _toolColor[_Tool.text] = e.color;
      _lastMenuFs = _textFs[_sizeIdx] * _wMul;
    }
    if (old != null) {
      final o = old.$2;
      final same = o.text == stored && o.color == e.color && o.fs == e.fs && o.font == e.font && o.rect.topLeft == e.rect.topLeft && o.rect.width == e.rect.width && o.shift == e.shift && o.al == e.al && o.lh == e.lh && o.fill == e.fill && o.bw == e.bw;
      if (delete || text.isEmpty) {
        _pushHist();
        list.removeAt(at);
      } else if (!same) {
        _pushHist();
        list[at] = next;
        _lastText = next;
      } else {
        _lastText = o;
      }
    } else if (!delete && text.isNotEmpty) {
      // Duzeltme aracinda hicbir sey degismediyse bir sey eklenmez.
      final untouched = e.cover && text == e.initial.trim() && e.color == e.initialColor && e.fs == e.initialFs && e.font == e.initialFont && e.shift == Offset.zero && e.al == 0;
      if (!untouched) {
        _pushHist();
        list.add(next);
        _lastText = next;
      }
    }
    _ver++;
    WidgetsBinding.instance.addPostFrameCallback((_) => e.dispose());
    if (mounted) setState(() {});
    _tick.value++;
  }

  final Map<int, PdfPage> _pdfPages = {};

  // Duzeltilecek satirin zemin ve yazi rengini sayfanin goruntusunden okur.
  Future<(Color, Color?)?> _sampleColors(int pn, Rect r) async {
    final page = _pdfPages[pn];
    if (page == null || page.width <= 0 || page.height <= 0) return null;
    try {
      final scale = math.min(2.5, 1600 / page.width);
      final fw = page.width * scale;
      final fh = page.height * scale;
      const pad = 4;
      final x0 = math.max(0, (r.left * fw).floor() - pad);
      final y0 = math.max(0, (r.top * fh).floor() - pad);
      final x1 = math.min(fw.floor(), (r.right * fw).ceil() + pad);
      final y1 = math.min(fh.floor(), (r.bottom * fh).ceil() + pad);
      final w = x1 - x0;
      final h = y1 - y0;
      if (w < pad * 3 || h < pad * 3) return null;
      final img = await page.render(x: x0, y: y0, width: w, height: h, fullWidth: fw, fullHeight: fh);
      if (img == null) return null;
      try {
        final px = img.pixels; // BGRA
        final iw = img.width;
        final ih = img.height;
        // Zemin: kenar seridinde en cok gorulen renk.
        final count = <int, int>{};
        final sum = <int, List<int>>{};
        for (var y = 0; y < ih; y++) {
          for (var x = 0; x < iw; x++) {
            if (x >= pad && x < iw - pad && y >= pad && y < ih - pad) continue;
            final o = (y * iw + x) * 4;
            final key = ((px[o + 2] >> 4) << 8) | ((px[o + 1] >> 4) << 4) | (px[o] >> 4);
            count[key] = (count[key] ?? 0) + 1;
            final a = sum.putIfAbsent(key, () => [0, 0, 0]);
            a[0] += px[o + 2];
            a[1] += px[o + 1];
            a[2] += px[o];
          }
        }
        if (count.isEmpty) return null;
        final top = count.entries.reduce((a, b) => b.value > a.value ? b : a);
        final s = sum[top.key]!;
        var br = s[0] ~/ top.value;
        var bg = s[1] ~/ top.value;
        var bb = s[2] ~/ top.value;
        if (br > 249 && bg > 249 && bb > 249) br = bg = bb = 255;
        // Yazi: zeminden en uzak pikseller.
        int dist(int o) => (px[o + 2] - br).abs() + (px[o + 1] - bg).abs() + (px[o] - bb).abs();
        var far = 0;
        for (var o = 0; o + 3 < iw * ih * 4; o += 4) {
          far = math.max(far, dist(o));
        }
        Color? ink;
        if (far > 90) {
          var n = 0, tr = 0, tg = 0, tb = 0;
          for (var o = 0; o + 3 < iw * ih * 4; o += 4) {
            if (dist(o) >= far * 0.8) {
              n++;
              tr += px[o + 2];
              tg += px[o + 1];
              tb += px[o];
            }
          }
          if (n >= 8) ink = Color.fromARGB(255, tr ~/ n, tg ~/ n, tb ~/ n);
        }
        return (Color.fromARGB(255, br, bg, bb), ink);
      } finally {
        img.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  Widget _editorLayer(BuildContext context, Size area, double keyboard, double lift) {
    final e = _ed!;
    return InlineTextLayer(
      ed: e,
      area: area,
      keyboard: keyboard,
      lift: lift,
      onChanged: () => setState(() {}),
      onDone: _commitEdit,
      onDelete: () => _commitEdit(delete: true),
      onDuplicate: _dupEditor,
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
  // Cerceve icindeki resim kopyalanir, yeri zemin rengiyle kapatilir;
  // kopya tasinabilir, boyutlandirilabilir, dondurulebilir ya da silinebilir.
  Future<void> _liftImage(int pn, Rect r) async {
    if (_locked) {
      _snack(_lockedMsg);
      return;
    }
    if (_fileLen > kEditMaxBytes) {
      _snack('100 MB üstü dosyalarda resim düzenlenemiyor.');
      return;
    }
    final box = Rect.fromLTRB(r.left.clamp(0.0, 1.0).toDouble(), r.top.clamp(0.0, 1.0).toDouble(),
        r.right.clamp(0.0, 1.0).toDouble(), r.bottom.clamp(0.0, 1.0).toDouble());
    final page = _pdfPages[pn];
    if (page == null || box.width < 0.03 || box.height < 0.02) {
      _snack('Resmin etrafına bir çerçeve çiz.');
      return;
    }
    Uint8List? png;
    var ar = 1.0;
    setState(() => _busy = true);
    try {
      final scale = math.min(4.0, 2400 / page.width);
      final fw = page.width * scale;
      final fh = page.height * scale;
      final x = (box.left * fw).floor();
      final y = (box.top * fh).floor();
      final w = math.min(fw.floor() - x, (box.width * fw).ceil());
      final h = math.min(fh.floor() - y, (box.height * fh).ceil());
      final img = await page.render(x: x, y: y, width: w, height: h, fullWidth: fw, fullHeight: fh);
      if (img != null) {
        try {
          final done = Completer<ui.Image>();
          ui.decodeImageFromPixels(img.pixels, img.width, img.height, ui.PixelFormat.bgra8888, done.complete);
          final pic = await done.future;
          final bd = await pic.toByteData(format: ui.ImageByteFormat.png);
          ar = pic.width / pic.height;
          pic.dispose();
          png = bd?.buffer.asUint8List();
        } finally {
          img.dispose();
        }
      }
    } catch (_) {
      png = null;
    }
    final colors = await _sampleColors(pn, box);
    if (mounted) setState(() => _busy = false);
    if (!mounted) return;
    if (png == null) {
      _snack('Resim alınamadı.');
      return;
    }
    _setTool(_Tool.off);
    _pushHist();
    _items.putIfAbsent(pn, () => []).add(_BText(box, '', Colors.black, 0.01, true, '')..bg = colors?.$1 ?? const Color(0xFFFFFFFF));
    final m = PImg(bytes: png, page: pn, cx: box.center.dx, cy: box.center.dy, w: box.width, ar: ar);
    _imgs.items.add(m);
    _imgs.sel = m;
    _imgs.changed();
    _ver++;
    _tick.value++;
    setState(() {});
  }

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
    double lh = 1.15;
    double wrapW = 0;
    if (hits.isNotEmpty) {
      // Ayni yukseklikteki kelimeler bir satirdir; yukaridan asagi siralanir.
      double mid(_Wd w) => (w.t + w.b) / 2;
      hits.sort((a, b) => mid(a).compareTo(mid(b)));
      final rows = <List<_Wd>>[];
      for (final w in hits) {
        if (rows.isNotEmpty && (mid(w) - mid(rows.last.first)).abs() < (w.b - w.t) * 0.5) {
          rows.last.add(w);
        } else {
          rows.add([w]);
        }
      }
      // Cerceve birden cok satirin ortasini iceriyorsa hepsi (paragraf), yoksa en yakin satir.
      var picked = rows.where((row) => mid(row.first) > rr.top && mid(row.first) < rr.bottom).toList();
      if (picked.length < 2) {
        var best = rows.first;
        for (final row in rows) {
          if ((mid(row.first) - rr.center.dy).abs() < (mid(best.first) - rr.center.dy).abs()) best = row;
        }
        picked = [best];
      }
      for (final row in picked) {
        row.sort((a, b) => a.l.compareTo(b.l));
      }
      final sel = [for (final row in picked) ...row];
      var l = sel.first.l, t = sel.first.t, rt = sel.first.r, b = sel.first.b;
      for (final w in sel) {
        l = math.min(l, w.l);
        t = math.min(t, w.t);
        rt = math.max(rt, w.r);
        b = math.max(b, w.b);
      }
      cover = Rect.fromLTRB(l - 0.001, t - 0.001, rt + 0.001, b + 0.001);
      final lines = [for (final row in picked) row.map((w) => w.text).join(' ')];
      // Kisa biten satir paragraf sonudur; digerleri birlesip yeniden akar.
      final joined = StringBuffer(lines.first);
      for (var i = 1; i < lines.length; i++) {
        final short = picked[i - 1].last.r < rt - (rt - l) * 0.15;
        joined.write(short ? '\n' : ' ');
        joined.write(lines[i]);
      }
      initial = joined.toString();
      font = sel.first.font;
      if (sel.first.fs > 0) fs = sel.first.fs;
      // En genis satir asil genislige oturacak sekilde boyut ayarlanir.
      var wide = 0;
      for (var i = 1; i < picked.length; i++) {
        if (picked[i].last.r - picked[i].first.l > picked[wide].last.r - picked[wide].first.l) wide = i;
      }
      final sz = _pageSz[pn] ?? const Size(595, 842);
      final fam = _famOf(font);
      final probe = TextPainter(
        text: TextSpan(
          text: lines[wide],
          style: TextStyle(
            fontSize: fs * sz.height,
            fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
            fontWeight: _isBold(font) ? FontWeight.bold : FontWeight.normal,
            fontStyle: _isItalic(font) ? FontStyle.italic : FontStyle.normal,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final want = (picked[wide].last.r - picked[wide].first.l) * sz.width;
      if (probe.width > 0 && want > 0) fs *= (want / probe.width).clamp(0.85, 1.15).toDouble();
      if (picked.length > 1) wrapW = cover.width;
      if (picked.length > 1 && fs > 0) {
        final gaps = [for (var i = 1; i < picked.length; i++) mid(picked[i].first) - mid(picked[i - 1].first)]..sort();
        lh = (gaps[gaps.length ~/ 2] / fs).clamp(0.9, 2.5).toDouble();
      }
    }

    final colors = await _sampleColors(pn, cover);
    if (!mounted) return;
    final page = _pageScreen[pn];
    if (page == null) return;
    _commitEdit();
    _openEditor(InlineText(
      pn: pn,
      page: page,
      rect: cover,
      color: colors?.$2 ?? _toolColor[_Tool.fix]!,
      bg: colors?.$1 ?? const Color(0xFFFFFFFF),
      lh: lh,
      wrapW: wrapW,
      fs: fs,
      cover: true,
      font: font,
      initial: initial,
      ptH: (_pageSz[pn] ?? const Size(595, 842)).height,
    ));
  }

  Future<void> _placeText(int pn, Offset p) async {
    final page = _pageScreen[pn];
    if (page == null) return;
    // Var olan yaziya dokunulduysa o duzenlenir.
    for (final it in (_items[pn] ?? const <_Item>[]).reversed) {
      if (it is _BText && it.text.isNotEmpty && (it.rect.inflate(0.008).contains(p) || it.rect.shift(it.shift).inflate(0.008).contains(p))) {
        _editExisting(pn, it, typing: false);
        return;
      }
    }
    final ptH = (_pageSz[pn] ?? const Size(595, 842)).height;
    final menuFs = _textFs[_sizeIdx] * _wMul;
    final last = TxtStyle.last;
    final fs = last != null && (_lastMenuFs == null || _lastMenuFs == menuFs) ? last.pt / ptH : menuFs;
    final left = p.dx.clamp(0.0, 0.85).toDouble();
    final w = math.min(0.6, 0.98 - left);
    final top = (p.dy - fs * 0.6).clamp(0.0, 0.97).toDouble();
    _openEditor(InlineText(
      pn: pn,
      page: page,
      rect: Rect.fromLTWH(left, top, w, fs * 1.15),
      color: _toolColor[_Tool.text]!,
      fs: fs,
      cover: false,
      font: last?.font ?? '',
      al: last?.al ?? 0,
      lh: last?.lh ?? 1.15,
      fill: last?.fill ?? 0,
      bw: (last?.bwPt ?? 0) / ptH,
      ptH: ptH,
    ));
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

  List<Widget> _pageOverlays(BuildContext context, Rect pageRect, PdfPage page) {
    _pdfPages[page.pageNumber] = page;
    final pn = page.pageNumber;
    _pageSz[pn] = Size(page.width, page.height);
    return [
      Positioned.fill(
        child: IgnorePointer(
          ignoring: _ro,
          child: PostItLayer(
            controller: _postits,
            page: pn,
            pageSize: pageRect.size,
            zoom: () => _controller.value.getMaxScaleOnAxis(),
            total: _total.value,
            onFix: () {
              if (_nav) setState(() => _nav = false);
            },
            onGo: (p) => _controller.goToPage(pageNumber: p),
          ),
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
                  child: CustomPaint(painter: _BInkPainter(items, _ver)),
                ),
                CustomPaint(
                  painter: _BLivePainter(
                    () => _livePage == pn ? _live : null,
                    () => _livePage == pn ? _liveRect : null,
                    _tick,
                    () => (!_zoomStroke && _tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,
                    () => _livePage == pn ? _pred : null,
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
            if (!_drawing) return IgnorePointer(child: ink);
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
      // Yakin yazma penceresinin sayfadaki yeri.
      Positioned.fill(
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, __) => _zoomMark(pn, pageRect.size),
        ),
      ),
      // Gorunen sayfayi bulmak icin.
      Positioned.fill(
        child: IgnorePointer(
          child: Builder(builder: (c) {
            _pageCtx[pn] = c;
            return const SizedBox.expand();
          }),
        ),
      ),
      Positioned.fill(
        child: ImageLayer(
          controller: _imgs,
          page: pn,
          pages: _controller.isReady ? _controller.pageCount : pn,
          pageSize: pageRect.size,
          onSelect: () => setState(() {}),
        ),
      ),
    ];
  }

  // ---- Kaydetme ve dosya degisimi ----

  // Sayfa islemini cizimsiz tabana da uygular.
  Future<File?> _inkBaseEdit(Future<Uint8List> Function(Uint8List) op) async {
    if (_inkKey == null) return null;
    final bytes = await op(await File('${await _inkDir()}/$_inkBaseName').readAsBytes());
    final tmpDir = await getTemporaryDirectory();
    return File('${tmpDir.path}/inkwork_${DateTime.now().microsecondsSinceEpoch}.pdf').writeAsBytes(bytes, flush: true);
  }

  Future<Uint8List?> _readEditable() async {
    if (_locked) {
      _snack(_lockedMsg);
      return null;
    }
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
  // base + ink verilirse cizimler duzenlenebilir kalir; verilmezse sayfaya sabitlenir.
  Future<void> _applyBytes(Uint8List out, String done, {File? base, Map<int, List<_Item>>? ink}) async {
    try {
      File('${widget.file.path}.draft.json').deleteSync();
    } catch (_) {}
    final prevKey = _inkKey;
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
    final newKey = (base != null && ink != null) ? await _inkStore(widget.file, base, ink) : null;
    final loaded = newKey == null ? null : await _inkOpen(widget.file);
    if (prevKey != null && prevKey != newKey) await _inkDrop(prevKey);
    if (!mounted) return;
    final old = _tempView;
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    final c = PdfViewerController();
    c.addListener(_syncPage);
    final s = PdfTextSearcher(c)..addListener(_onSearch);
    setState(() {
      _inkKey = loaded?.$1;
      _items = loaded?.$3 ?? {};
      _savedInk = _copyInk(_items);
      _sel.clear();
      _hist.clear();
      _redo.clear();
      _wordCache.clear();
      _tempView = loaded?.$2 ?? nf;
      _view = loaded?.$2 ?? nf;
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
    double maxW, [
    double lh = 1.15,
    int al = 0,
    double blockW = 0,
  ]) async {
    final fam = _famOf(font);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fsPts,
          height: lh,
          fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
          fontWeight: _isBold(font) ? FontWeight.bold : FontWeight.normal,
          fontStyle: _isItalic(font) ? FontStyle.italic : FontStyle.normal,
          decoration: txtDeco(font),
          decorationColor: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(20.0, maxW));
    if (al == 3) {
      tp.textAlign = TextAlign.justify;
      tp.layout(minWidth: math.max(20.0, maxW), maxWidth: math.max(20.0, maxW));
    } else if (al != 0) {
      final bw = math.max(blockW, tp.maxIntrinsicWidth.ceilToDouble() + 1);
      tp.textAlign = al == 1 ? TextAlign.center : TextAlign.right;
      tp.layout(minWidth: bw, maxWidth: bw);
    }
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

  // Sablonu cizimsiz tabana uygular; cizimler ustune yeniden islenir ve duzenlenebilir kalir.
  Future<void> _applyTpl() async {
    final bytes = await _readEditable();
    if (bytes == null) return;
    final info = await paperInfo(bytes);
    if (!mounted) return;
    final tp = await PageAdd.askApply(context, notebook: info != null, tone: info?.$2 ?? 0);
    if (tp == null || !mounted) return;
    final idx = _page.value - 1;
    final all = tp.atEnd;
    if (info != null) {
      if (!all && idx == 0 && info.$3) {
        _snack('Kapağa şablon uygulanmaz.');
        return;
      }
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Şablon değiştirilsin mi?'),
          content: const Text('Eski çizgiler kapatılır. Sayfaya sabitlenmiş resim ve yazılar da kapanır. Düzenlenebilir çizimlerin kalır.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Uygula')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final kind = tp.kind;
    await _saveInk(
      baseOp: (b) => PageAdd.applyTemplate(b, idx, all, kind, tp.tone),
      done: all ? 'Şablon tüm sayfalara uygulandı.' : 'Şablon bu sayfaya uygulandı.',
    );
  }

  Future<void> _saveInk({Future<Uint8List> Function(Uint8List)? baseOp, String? done}) async {
    _commitEdit();
    if (_locked) {
      _snack(_lockedMsg);
      return;
    }
    if (_imgs.items.isNotEmpty && !_fixing) {
      await _fixImgs();
      return;
    }
    if (!_dirty && baseOp == null) {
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
            final ttf = _needsUnicode(it.text) ? await _ttfBytes(it.text, it.font) : null;
            if (ttf == null && _needsUnicode(it.text)) {
              final sz = _pageSz[pn] ?? const Size(595, 842);
              final res = await _renderText(
                it.text,
                it.color,
                it.fs * sz.height,
                it.font,
                (it.cover ? 1 - it.rect.left - it.shift.dx : it.rect.width) * sz.width,
                it.lh,
                it.al,
                (it.rect.right - it.rect.left) * sz.width,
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
            )
              ..ttf = ttf
              ..fill = it.fill
              ..bw = it.bw
              ..bg = it.bg.toARGB32()
              ..lh = it.lh
              ..al = it.al
              ..ox = it.shift.dx
              ..oy = it.shift.dy);
          }
        }
      }
      // Cizimsiz taban: yuklu kayit varsa onun tabani, yoksa dosyanin kendisi.
      final tmpDir = await getTemporaryDirectory();
      final work = File('${tmpDir.path}/inkwork_${DateTime.now().microsecondsSinceEpoch}.pdf');
      await File(_inkKey == null ? widget.file.path : '${await _inkDir()}/$_inkBaseName').copy(work.path);
      if (baseOp != null) {
        await work.writeAsBytes(await baseOp(await work.readAsBytes()), flush: true);
      }
      final burned = <PNote>[];
      if (_postits.notes.isNotEmpty) {
        final pb = await PostItUi.burn(work, _postits, done: burned);
        if (pb != null) await work.writeAsBytes(pb, flush: true);
      }
      var reds = <int, _RedImg>{};
      if (redRects.isNotEmpty) {
        final bytes = await work.readAsBytes();
        reds = await _redactImages(bytes, redRects);
        if (reds.length != redRects.length) {
          throw 'Karartma için sayfa görüntüsü alınamadı.';
        }
      }
      final inksOrd = [...inks.where((d) => d.$5 % 10 == 1), ...inks.where((d) => d.$5 % 10 != 1)];
      final out = await _burn(work.path, inksOrd, txts, reds);
      // Karartmada taban saklanmaz: gizlenen icerik geri gelemesin.
      await _applyBytes(out, done ?? 'Değişiklikler PDF\'e kaydedildi.',
          base: redRects.isEmpty ? work : null, ink: _copyInk(_items));
      if (burned.isNotEmpty) {
        _postits.notes.removeWhere(burned.contains);
        _postits.changed();
      }
      try {
        await work.delete();
      } catch (_) {}
    });
  }

  // Cizimleri baska uygulamalarda da duzenlenebilen isaretler olarak paylasir.
  Future<void> _shareEditable() async {
    final key = _inkKey;
    if (key == null) {
      _snack('Düzenlenebilir çizim yok. Önce kalemle bir şey çizip kaydet.');
      return;
    }
    final tmpDir = await getTemporaryDirectory();
    final strokes = <EditStroke>[];
    final rest = <_InkRec>[]; // dolgulu sekiller sayfaya islenir
    final txts = <_TxtJob>[];
    for (final e in _items.entries) {
      final sz = _pageSz[e.key] ?? const Size(595, 842);
      for (final it in e.value) {
        if (it is _BStroke) {
          if (it.kind == 3 && it.rev) continue;
          var pts = it.pts;
          if (pts.isEmpty) continue;
          if ((it.kind == 2 || it.kind == 4) && pts.length >= 2) {
            pts = [pts.first, Offset(pts.last.dx, pts.first.dy)];
          }
          if (it.kind == 0 && it.fill) {
            rest.add((e.key, [for (final o in pts) ...[o.dx, o.dy]], it.color.toARGB32(), it.widthFrac, it.pen * 10 + it.opt * 100 + it.sh * 1000 + 100000));
            continue;
          }
          var lines = <List<Offset>>[pts];
          if (it.kind == 0 && it.opt != 0 && pts.length >= 2) {
            final px = [for (final o in pts) Offset(o.dx * sz.width, o.dy * sz.height)];
            lines = [
              for (final sg in _dashSegs(px, it.widthFrac * sz.width, it.opt))
                [Offset(sg.$1.dx / sz.width, sg.$1.dy / sz.height), Offset(sg.$2.dx / sz.width, sg.$2.dy / sz.height)],
            ];
          }
          final a = (it.color.toARGB32() >> 24) & 255;
          final alpha = it.kind == 1 ? (a < 250 ? a : 89) : (it.kind == 0 && it.pen == 2 ? 178 : a);
          strokes.add(EditStroke(e.key, lines, it.color.toARGB32(), it.widthFrac, alpha));
        } else if (it is _BText) {
          Uint8List? png;
          double iw = 0, ih = 0;
          final ttf = _needsUnicode(it.text) ? await _ttfBytes(it.text, it.font) : null;
          if (ttf == null && _needsUnicode(it.text)) {
            final res = await _renderText(it.text, it.color, it.fs * sz.height, it.font,
                (it.cover ? 1 - it.rect.left - it.shift.dx : it.rect.width) * sz.width, it.lh, it.al, it.rect.width * sz.width);
            if (res != null) {
              png = res.$1;
              iw = res.$2;
              ih = res.$3;
            }
          }
          txts.add(_TxtJob(e.key, it.rect.left, it.rect.top, it.rect.right, it.rect.bottom, it.text,
              it.color.toARGB32(), it.fs, it.cover, it.font, png, iw, ih)
            ..ttf = ttf
            ..fill = it.fill
            ..bw = it.bw
            ..bg = it.bg.toARGB32()
            ..lh = it.lh
            ..al = it.al
            ..ox = it.shift.dx
            ..oy = it.shift.dy);
        }
      }
    }
    if (strokes.isEmpty) {
      _snack('Düzenlenebilir çizim yok.');
      return;
    }
    final basePath = '${await _inkDir()}/$_inkBaseName';
    var bytes = (rest.isEmpty && txts.isEmpty) ? await File(basePath).readAsBytes() : await _burn(basePath, rest, txts, {});
    bytes = await writeInkAnnots(bytes, strokes);
    var stem = widget.title;
    if (stem.toLowerCase().endsWith('.pdf')) stem = stem.substring(0, stem.length - 4);
    stem = stem.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final out = File('${tmpDir.path}/$stem (duzenlenebilir).pdf');
    await out.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(out.path)], subject: stem));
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

  // ---- Sayfa ustune gorsel ----

  final ImgController _imgs = ImgController();
  final Map<int, BuildContext> _pageCtx = {};
  bool _fixing = false;

  // Ekranda en cok gorunen sayfa ve o gorunen parcanin ortasi.
  (int, double, double) _visiblePage() {
    var best = (_page.value, 0.5, 0.5);
    var bestArea = 0.0;
    final ab = _areaKey.currentContext?.findRenderObject();
    if (ab is! RenderBox || !ab.hasSize) return best;
    final area = ab.localToGlobal(Offset.zero) & ab.size;
    for (final e in _pageCtx.entries) {
      if (!e.value.mounted) continue;
      final rb = e.value.findRenderObject();
      if (rb is! RenderBox || !rb.attached || !rb.hasSize) continue;
      final r = Rect.fromPoints(rb.localToGlobal(Offset.zero), rb.localToGlobal(rb.size.bottomRight(Offset.zero)));
      final v = r.intersect(area);
      if (v.width <= 0 || v.height <= 0) continue;
      final a = v.width * v.height;
      if (a > bestArea) {
        bestArea = a;
        final c = rb.globalToLocal(v.center);
        best = (e.key, (c.dx / rb.size.width).clamp(0.0, 1.0).toDouble(), (c.dy / rb.size.height).clamp(0.0, 1.0).toDouble());
      }
    }
    return best;
  }

  Future<void> _addImage() async {
    if (_locked) {
      _snack(_lockedMsg);
      return;
    }
    if (_fileLen > kEditMaxBytes) {
      _snack('100 MB üstü dosyalara görsel eklenemiyor.');
      return;
    }
    final src = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Galeriden'), onTap: () => Navigator.pop(ctx, 'g')),
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Kameradan'), onTap: () => Navigator.pop(ctx, 'c')),
            ListTile(leading: const Icon(Icons.folder_open), title: const Text('Dosyalardan'), onTap: () => Navigator.pop(ctx, 'f')),
          ],
        ),
      ),
    );
    if (src == null || !mounted) return;
    try {
      Uint8List? b;
      if (src == 'f') {
        final f = await FilePicker.pickFile(type: FileType.image);
        b = await f?.readAsBytes();
      } else {
        final x = await ImagePicker().pickImage(source: src == 'g' ? ImageSource.gallery : ImageSource.camera, imageQuality: 92);
        b = await x?.readAsBytes();
      }
      if (b == null || !mounted) return;
      final r = await prepareImage(b);
      if (!mounted) return;
      if (_drawing) _setTool(_Tool.off);
      final at = _visiblePage();
      final sz = _pageSz[at.$1] ?? const Size(595, 842);
      // Sayfanin genisliginin %45'i; boyu sayfanin %60'ini gecmez.
      final w = math.min(0.45, 0.6 * sz.height * r.$2 / sz.width);
      final m = PImg(bytes: r.$1, page: at.$1, cx: at.$2, cy: at.$3, w: w, ar: r.$2);
      _imgs.items.add(m);
      _imgs.sel = m;
      _imgs.changed();
      setState(() {});
    } catch (e) {
      _snack('Görsel açılamadı: $e');
    }
  }

  void _selectImg(PImg? m) {
    _imgs.sel = m;
    _imgs.changed();
    setState(() {});
  }

  Future<void> _cropImg(PImg m) async {
    final r = await Navigator.push<CroppedImage>(context, MaterialPageRoute(builder: (_) => ImageCropScreen(bytes: m.bytes)));
    if (r == null || !mounted) return;
    m.bytes = r.bytes;
    m.w = m.w * r.widthPart;
    m.ar = r.aspect;
    _selectImg(m);
  }

  // Bekleyen gorselleri sayfalara isler. Hepsi islendiyse true doner.
  Future<bool> _fixImgs() async {
    if (_imgs.items.isEmpty) return true;
    if (_fixing) return false;
    _fixing = true;
    try {
      if (_dirty) {
        await _saveInk();
        if (!mounted || _dirty) return false;
      }
      await _busyRun(() async {
        final bytes = await _readEditable();
        if (bytes == null) return;
        final jobs = [for (final m in _imgs.items) imgJob(m)];
        final out = await burnImages(bytes, jobs);
        final nb = await _inkBaseEdit((b) => burnImages(b, jobs));
        await _applyBytes(out, 'Görseller sayfaya sabitlendi.', base: nb, ink: _copyInk(_items));
        _imgs.items.clear();
        _imgs.sel = null;
        _imgs.changed();
      });
      return _imgs.items.isEmpty;
    } finally {
      _fixing = false;
      if (mounted) setState(() {});
    }
  }

  Widget _imgBar() {
    final m = _imgs.sel;
    Widget b(IconData i, String t, VoidCallback? f, {Color? color}) => TextButton(
          onPressed: f,
          style: TextButton.styleFrom(foregroundColor: color ?? Colors.white, padding: const EdgeInsets.symmetric(horizontal: 6)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(i, size: 22), Text(t, style: const TextStyle(fontSize: 11))]),
        );
    return Material(
      color: const Color(0xFF121417),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            b(Icons.add_photo_alternate_outlined, 'Görsel ekle', _addImage),
            if (m != null)
              b(Icons.copy_rounded, 'Kopyala', () {
                final c = m.copy();
                _imgs.items.add(c);
                _selectImg(c);
              }),
            if (m != null)
              b(m.cover ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, 'Altını kapat', () {
                m.cover = !m.cover;
                _selectImg(m);
              }),
            if (m != null) b(Icons.crop_rounded, 'Kırp', () => _cropImg(m)),
            if (m != null)
              b(Icons.delete_outline_rounded, 'Sil', () {
                _imgs.items.remove(m);
                _selectImg(null);
              }),
            b(Icons.check_rounded, 'Sabitle', () => _fixImgs(), color: const Color(0xFF4AA3FF)),
          ],
        ),
      ),
    );
  }

  // ---- Menü (eski düzenleme modundaki üç nokta menüsü) ----

  Future<void> _menu(String v) async {
    _commitEdit();
    if (_locked && !const {'jump', 'search', 'notes', 'marks', 'share'}.contains(v)) {
      _snack(_lockedMsg);
      return;
    }
    if (v == 'imgplace') {
      await _addImage();
      return;
    }
    // Diger islemlerden once bekleyen gorseller sayfaya islenir.
    if (_imgs.items.isNotEmpty && !const {'jump', 'search', 'notes', 'marks'}.contains(v)) {
      if (!await _fixImgs() || !mounted) return;
    }
    if (_dirty && (v == 'share' || v == 'print' || v == 'saveas')) {
      await _saveInk();
      if (!mounted || _dirty) return;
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
    if (v == 'clip') {
      if (_pending) {
        await _saveInk();
        if (!mounted || _pending) return;
      }
      final len0 = await widget.file.length();
      final mod0 = await widget.file.lastModified();
      if (!mounted) return;
      await ClipTool.run(context, widget.file, _page.value - 1);
      if (mounted && (await widget.file.length() != len0 || await widget.file.lastModified() != mod0)) {
        await _busyRun(() async => _applyBytes(await widget.file.readAsBytes(), 'Kesit bu deftere eklendi.'));
      }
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
      if (_pending) {
        await _saveInk();
        if (!mounted || _pending) return;
      }
      if (_postits.notes.isEmpty) {
        _snack('Henüz post-it yok.');
        return;
      }
      await _busyRun(() async {
        final done = <PNote>[];
        final burnOut = await PostItUi.burn(widget.file, _postits, done: done);
        if (burnOut != null) {
          File? nb;
          if (_inkKey != null) {
            final src = File('${await _inkDir()}/$_inkBaseName');
            final bb = await PostItUi.burn(src, _postits);
            if (bb != null) {
              final tmpDir = await getTemporaryDirectory();
              nb = await File('${tmpDir.path}/inkwork_${DateTime.now().microsecondsSinceEpoch}.pdf').writeAsBytes(bb, flush: true);
            }
          }
          await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.', base: nb, ink: _copyInk(_items));
          _postits.notes.removeWhere(done.contains);
          _postits.changed();
        }
      });
      return;
    }
    if (v == 'form') {
      if (_pending) {
        await _saveInk();
        if (!mounted || _pending) return;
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
      await _saveInk();
      if (!mounted || _dirty) return;
    }
    if (v == 'editpdf') {
      await _busyRun(_shareEditable);
      return;
    }
    if (v == 'cover') {
      await _changeCover();
      return;
    }
    if (v == 'tpl') {
      await _applyTpl();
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
          final isNotebook = await paperInfo(base) != null;
          final marked = (await ResumeStore.marks(widget.file.path)).toSet();
          if (!mounted) return;
          final res = await Navigator.push<Object?>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ProPageOrganizerScreen(bytes: base, name: widget.title, inPlace: isNotebook, marks: marked),
            ),
          );
          if (res is StudioResult) await _applyStudio(res);
        case 'crop':
          if (!mounted) return;
          final out1 = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(
              builder: (_) => CropScreen(bytes: base, pageIndex: pIdx),
            ),
          );
          if (out1 != null) await _applyBytes(out1, 'Kırpma uygulandı.');
        case 'sign':
          if (!mounted) return;
          final sig = await ProViewerDialogs.openSignatureVault(context, _snack);
          if (sig == null || !mounted) return;
          final outS = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(builder: (_) => ImagePlaceScreen(bytes: base, pageIndex: pIdx, signature: sig)),
          );
          if (outS != null) await _applyBytes(outS, 'İmza eklendi.');
        case 'dup':
          final outD = await PageAdd.duplicate(base, pIdx);
          final nbD = await _inkBaseEdit((b) => PageAdd.duplicate(b, pIdx));
          for (final q in _postits.notes) {
            if (q.page > pIdx + 1) q.page++;
            if (q.src != null && q.src! > pIdx + 1) q.src = q.src! + 1;
          }
          _postits.changed();
          final inkD = _shiftInk(pIdx + 2, 1);
          final srcInk = _items[pIdx + 1];
          if (srcInk != null) inkD[pIdx + 2] = List.of(srcInk);
          _page.value = pIdx + 2;
          await _applyBytes(outD, 'Sayfa çoğaltıldı.', base: nbD, ink: inkD);
          await ResumeStore.remapMarks(widget.file.path, (p) => p > pIdx + 1 ? p + 1 : p);
        case 'rotate':
          final out2 = await ProViewerOps.rotatePage(base, pIdx, null);
          await _applyBytes(out2, 'Sayfa döndürüldü.');
        case 'addpage':
          if (!mounted) return;
          final nbInfo = await paperInfo(base);
          if (!mounted) return;
          final opt = await PageAdd.ask(context, paper: nbInfo?.$1, tone: nbInfo?.$2 ?? 0);
          if (opt == null) return;
          final added = opt.count;
          final out5 = await PageAdd.insert(base, opt.atEnd ? -1 : pIdx, opt.kind, before: opt.before, tone: opt.tone, land: opt.land, count: added);
          if (!opt.atEnd) {
            for (final q in _postits.notes) {
              if (q.page > (opt.before ? pIdx : pIdx + 1)) q.page += added;
              if (q.src != null && q.src! > (opt.before ? pIdx : pIdx + 1)) q.src = q.src! + added;
            }
            _postits.changed();
          }
          final nb5 = await _inkBaseEdit((b) => PageAdd.insert(b, opt.atEnd ? -1 : pIdx, opt.kind, before: opt.before, tone: opt.tone, land: opt.land, count: added));
          final from = opt.atEnd ? 1 << 30 : (opt.before ? pIdx + 1 : pIdx + 2);
          await _applyBytes(out5, added == 1 ? 'Sayfa eklendi.' : '$added sayfa eklendi.', base: nb5, ink: _shiftInk(from, added));
          await ResumeStore.remapMarks(widget.file.path, (p) => p >= from ? p + added : p);
        case 'delete':
          final out3 = await ProViewerOps.deletePage(base, pIdx, null);
          final nb3 = await _inkBaseEdit((b) => ProViewerOps.deletePage(b, pIdx, null));
          await _applyBytes(out3, 'Sayfa silindi.', base: nb3, ink: _shiftInk(pIdx + 2, -1, drop: pIdx + 1));
          await ResumeStore.remapMarks(widget.file.path, (p) => p == pIdx + 1 ? null : (p > pIdx + 1 ? p - 1 : p));
            _postits.notes.removeWhere((q) => q.page == pIdx + 1);
            for (final q in _postits.notes) {
              if (q.page > pIdx + 1) q.page--;
              if (q.src == pIdx + 1) {
                q.src = null; // kaynak sayfa silindi
              } else if (q.src != null && q.src! > pIdx + 1) {
                q.src = q.src! - 1;
              }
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
        SnackBar(persist: false, duration: const Duration(milliseconds: 6000),
          content: Text('Sayfa $prev konumundan geldin'),
          action: SnackBarAction(label: 'Geri dön', onPressed: () => _go(prev)),
        ),
      );
    }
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
    all['fit'] = ('fit', Icons.fit_screen_outlined, 'Kenar boşluğunu atla', _fitText);
    all['two'] = ('two', Icons.auto_stories_outlined, _twoUp ? 'İki sayfayı kapat' : 'Yatayda iki sayfa', _toggleTwoUp);
    all['auto'] = ('auto', Icons.keyboard_double_arrow_down_rounded, 'Otomatik kaydır', _startAuto);
    all['zoomwrite'] = ('zoomwrite', Icons.manage_search_rounded, 'Yakın yazma penceresi', _openZoom);
    all['halve'] = ('halve', Icons.vertical_split_outlined, 'Çift sayfayı ikiye böl', _halvePages);
    const blue = Color(0xFF3F6BFF);
    const inline = <(String, String, IconData)>[
      ('jump', 'Sayfaya git', Icons.menu_book_outlined),
      ('search', 'PDF içinde ara', Icons.search),
      ('marks', 'İçindekiler / Yer İmleri', Icons.bookmark_border_rounded),
      ('notes', 'Vurgu ve Notlar', Icons.chat_bubble_outline_rounded),
    ];
    const groups = <(String, IconData, Color, List<String>)>[
      ('Görünüm', Icons.visibility_outlined, Color(0xFF3F6BFF), ['fit', 'two', 'auto', 'zoomwrite']),
      ('Sayfaları düzenle', Icons.dashboard_outlined, Color(0xFF8952D8), ['studio', 'addpage', 'table', 'dup', 'tpl', 'cover', 'split', 'halve', 'clearpage', 'delete']),
      ('Döndür ve kırp', Icons.crop_rotate_rounded, Color(0xFFE44A59), ['rotate', 'crop']),
      ('Dışa aktar ve paylaş', Icons.ios_share_rounded, Color(0xFF1FB58F), ['share', 'editpdf', 'saveas', 'print', 'exporthl', 'word', 'toimg', 'exttext']),
      ('Gelişmiş', Icons.tune_rounded, Color(0xFFF2B31B), ['sign', 'form', 'pdfinfo', 'compress', 'flatten', 'watermark']),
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
            Widget row(IconData ic, Color c, String t, {VoidCallback? onTap, bool chev = false, bool sel = false, Color? tc, bool fixed = true, Widget? trail}) {
              final inner = Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: Row(
                  children: [
                    Icon(ic, color: c, size: 21),
                    const SizedBox(width: 12),
                    Expanded(child: Text(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: tc ?? AppTheme.text(ctx)))),
                    if (chev) Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.sub(ctx)),
                    if (trail != null) trail,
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
              if (e.$1 == 'search') {
                Future<void> flip() async {
                  Navigator.pop(ctx);
                  // Okuma moduna gecmeden bekleyen degisiklikler kaydedilir.
                  if (!_ro) {
                    _commitEdit();
                    if (_pending) {
                      await _saveInk();
                      if (!mounted || _pending) return;
                    }
                  }
                  _setReadMode(!_ro);
                }
                kids.add(row(
                  Icons.chrome_reader_mode_outlined,
                  blue,
                  'Okuma modu',
                  onTap: flip,
                  trail: SizedBox(
                    width: 40,
                    height: 28,
                    child: FittedBox(child: Switch(value: _ro, onChanged: (_) => flip())),
                  ),
                ));
                y += rowH;
                void pageView() {
                  Navigator.pop(ctx);
                  _togglePaged();
                }
                kids.add(row(
                  Icons.swipe_outlined,
                  blue,
                  'Yatay sayfa sayfa',
                  onTap: pageView,
                  trail: SizedBox(
                    width: 40,
                    height: 28,
                    child: FittedBox(child: Switch(value: _paged, onChanged: (_) => pageView())),
                  ),
                ));
                y += rowH;
              }
              if (all[e.$1] == null) continue;
              kids.add(row(e.$3, blue, e.$2, onTap: () => run(e.$1)));
              y += rowH;
            }
            kids.add(div());
            y += divH;
            double? openY;
            for (var gi = 0; gi < groups.length; gi++) {
              final g = groups[gi];
              if (g.$4.where((k) => all[k] != null).isEmpty) continue;
              // okuma modunda belgeyi degistiren gruplar gizlenir
              if (_ro && (g.$1 == 'Sayfaları düzenle' || g.$1 == 'Döndür ve kırp' || g.$1 == 'Gelişmiş')) continue;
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
                    // Kisa ekranda (yatay tutus) menu kaydirilabilir.
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxHeight: math.max(100.0, sh - topPad - mq.padding.bottom - 12)),
                      child: SingleChildScrollView(child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Column(mainAxisSize: MainAxisSize.min, children: kids))),
                    ),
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
          _addPageBtn(),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.undo_rounded, size: 21), onPressed: _hist.isEmpty ? null : _undo),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.redo_rounded, size: 21), onPressed: _redo.isEmpty ? null : _redoAct),
          const SizedBox(width: 2),
          _pill(_pending ? 'Kaydet' : 'Bitti', false, () async {
            // Acik yazi kutusu once islenir; yoksa Bitti kaydetmeden cikiyordu.
            final typing = _ed != null;
            _commitEdit();
            if (!_pending) {
              _setTool(_Tool.off);
              return;
            }
            await _saveInk();
            if (typing && mounted && !_pending) _setTool(_Tool.off);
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
          _addPageBtn(),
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

  Widget _addPageBtn() => IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Sayfa ekle',
        icon: const Icon(Icons.note_add_outlined, size: 22),
        onPressed: _busy ? null : _quickAddPage,
      );

  // Defterde siralama: cizimler, post-itler ve yer imleri sayfasiyla birlikte tasinir.
  Future<void> _applyStudio(StudioResult res) async {
    // Eski sayfa numarasi (1'den) -> yeni numara; silinen sayfa null.
    final to = <int, int>{
      for (var i = 0; i < res.order.length; i++)
        if (res.order[i] != null) res.order[i]! + 1: i + 1,
    };
    final ink = <int, List<_Item>>{
      for (final e in _items.entries)
        if (to[e.key] != null && !res.turned.contains(e.key - 1)) to[e.key]!: List<_Item>.of(e.value),
    };
    final base = await _inkBaseEdit(res.rebuild);
    _postits.notes.removeWhere((q) => to[q.page] == null);
    for (final q in _postits.notes) {
      q.page = to[q.page]!;
      if (q.src != null) q.src = to[q.src!];
    }
    _postits.changed();
    _page.value = to[_page.value] ?? math.min(_page.value, res.order.length);
    await _applyBytes(res.bytes, 'Sayfalar düzenlendi.', base: base, ink: ink);
    await ResumeStore.remapMarks(widget.file.path, (p) => to[p]);
  }

  // Bu sayfadan sonra ayni kagitla sayfa ekler; kagit bilgisi yoksa sablon sorulur.
  Future<void> _quickAddPage() async {
    if (_pending) {
      await _saveInk();
      if (!mounted || _pending) return;
    }
    var ask = false;
    await _busyRun(() async {
      final bytes = await _readEditable();
      if (bytes == null) return;
      final idx = _page.value - 1;
      final out = await paperInsert(bytes, idx);
      if (out == null) {
        ask = true;
        return;
      }
      final nb = await _inkBaseEdit((b) async => (await paperInsert(b, idx))!);
      for (final q in _postits.notes) {
        if (q.page > idx + 1) q.page++;
        if (q.src != null && q.src! > idx + 1) q.src = q.src! + 1;
      }
      _postits.changed();
      _page.value = idx + 2;
      await _applyBytes(out, 'Sayfa eklendi.', base: nb, ink: _shiftInk(idx + 2, 1));
      await ResumeStore.remapMarks(widget.file.path, (p) => p >= idx + 2 ? p + 1 : p);
    });
    if (ask && mounted) await _menu('addpage');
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
    _ed?.color = c;
    setState(() {
      final old = _toolColor[_tool];
      _toolColor[_tool] = c.withValues(alpha: _tool == _Tool.hl ? (old?.a ?? 0.35) : _penOp);
    });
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
        ('table', Icons.table_chart_outlined, 'Tablo Ekle', _addTable),
        ('postitburn', Icons.layers_outlined, 'Post-itleri sayfaya işle', () => _menu('stickyburn')),
        ('sticker', Icons.emoji_emotions_outlined, '\u00c7\u0131kartma', () => _setAux(2)),
        ('laser', Icons.touch_app_outlined, 'Lazer İşaretçi', () => _setAux(3)),
        ('underline', Icons.format_underlined, 'Alt Çizgi', () => _setTool(_Tool.line)),
        ('strike', Icons.strikethrough_s_rounded, 'Üstü Çizili', () {
          _setTool(_Tool.line);
          setState(() => _strike = true);
        }),
        ('tape', Icons.border_color_outlined, 'Bant Fosforlu', () {
          _setTool(_Tool.hl);
          setState(() => _tape = true);
        }),
        ('fixtext', Icons.spellcheck, 'Metni Düzelt', () => _setTool(_Tool.fix)),
        ('liftimg', Icons.crop_original_rounded, 'Resmi Düzenle', () {
          _setTool(_Tool.fix);
          setState(() => _lift = true);
          _snack('Resmin etrafına çerçeve çiz.');
        }),
        ('redact', Icons.visibility_off_outlined, 'Karartma', () => _setTool(_Tool.redact)),
        ('space', Icons.expand_rounded, 'Boşluk Ekle', () {
          _setTool(_Tool.fix);
          setState(() => _space = true);
          _snack('Yer açmak istediğin yerden aşağı sürükle.');
        }),
        ('cover', Icons.book_outlined, 'Kapağı Değiştir', () => _menu('cover')),
        ('search', Icons.search, 'PDF içinde ara', _openSearch),
        ('jump', Icons.looks_one_outlined, 'Sayfaya Git', () => _menu('jump')),
        ('clip', Icons.content_cut, 'Parça Kes (deftere ekle)', () => _menu('clip')),
        ('marks', Icons.bookmark_border_rounded, 'İçindekiler / Yer İmleri', () => _menu('marks')),
        ('notes', Icons.comment_outlined, 'Vurgu ve Notlar', () => _menu('notes')),
        ('form', Icons.assignment_outlined, 'Formu Doldur', () => _menu('form')),
        ('studio', Icons.dashboard_outlined, 'Sayfa Stüdyosu', () => _menu('studio')),
        ('crop', Icons.crop_rounded, 'Sayfaları Kırp', () => _menu('crop')),
        ('sign', Icons.draw_outlined, 'İmza', () => _menu('sign')),
        ('imgplace', Icons.add_photo_alternate_outlined, 'Resim Ekle / Değiştir', () => _menu('imgplace')),
        ('rotate', Icons.rotate_right_rounded, 'Bu Sayfayı Döndür', () => _menu('rotate')),
        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),
        ('dup', Icons.copy_all_rounded, 'Bu Sayfayı Çoğalt', () => _menu('dup')),
        ('tpl', Icons.grid_on_rounded, 'Şablonu Uygula', () => _menu('tpl')),
        ('exporthl', Icons.format_quote_rounded, 'Vurguları dışa aktar (.md)', _exportHighlights),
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
        ('editpdf', Icons.edit_note_rounded, 'Düzenlenebilir PDF paylaş', () => _menu('editpdf')),
      ];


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


  Set<_Item> _selectInPoly(int pn, List<Offset> lp) {
    final out = <_Item>{};
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final poly = lp.map((p) => Offset(p.dx * sz.width, p.dy * sz.height)).toList();
    final list = _items[pn] ?? const <_Item>[];
    for (final it in list) {
      if (it is _BStroke) {
        var inside = 0;
        for (final p in it.pts) {
          if (_inPoly(Offset(p.dx * sz.width, p.dy * sz.height), poly)) inside++;
        }
        if (inside > 0 && inside * 2 >= it.pts.length) out.add(it);
      } else if (it is _BText) {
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
    return diag > 0.05 && (p.first - p.last).distance < diag * 0.35 && path > diag * 2.0;
  }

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


  _Item _shiftItem(_Item it, Offset d) {
    if (it is _BStroke) {
      return _BStroke(it.pts.map((q) => q + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev;
    }
    if (it is _BText) return _BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font)..like(it);
    return it;
  }

  void _editSelText() {
    if (_sel.length != 1) return;
    final cur = _sel.first;
    if (cur is! _BText) return;
    _editExisting(_selPage, cur);
  }

  void _selMore() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_sel.length == 1 && _sel.first is _BText)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Düzenle'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editSelText();
                },
              ),
            if (_sel.whereType<_BStroke>().where((s) => s.kind == 0).length > 1)
              ListTile(
                leading: const Icon(Icons.straighten),
                title: const Text('Yazıyı düzleştir'),
                onTap: () {
                  Navigator.pop(ctx);
                  _straightenSel();
                },
              ),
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
              leading: const Icon(Icons.collections_bookmark_outlined),
              title: const Text('Öğelerim'),
              onTap: () {
                Navigator.pop(ctx);
                _elemSheet();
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
      final bytes = await _view.readAsBytes();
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
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font)..like(it));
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
      case 'İmza':
        _menu('sign');
        break;
      case 'Yapışkan':
        _penPostIt();
        break;
      case 'Cetvel':
        setState(() => _ruler = !_ruler);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(_ruler ? 'Cetvel açık: çizgiler düz çekilir.' : 'Cetvel kapalı.')),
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
        _shapeSheet();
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
      case 'Çizimi kapat':
        _setTool(_Tool.off);
        break;
      default:
        if (n.startsWith('Act:')) {
          for (final a in _penActs()) {
            if (a.$1 == n.substring(4)) a.$4();
          }
        } else if (n.startsWith('SilgiBoyut:')) {
          setState(() => _eraseMul = double.tryParse(n.substring(11)) ?? 1.0);
        } else if (n.startsWith('SilgiMod:')) {
          setState(() => _eraseMode = (int.tryParse(n.substring(9)) ?? 0).clamp(0, 3).toInt());
        } else if (n.startsWith('Keskinlik:')) {
          setState(() => _penSharp = (int.tryParse(n.substring(10)) ?? 5).clamp(0, 10).toInt());
        } else if (n.startsWith('DuzCizgiFos:')) {
          setState(() => _hlStraight = n.endsWith('1'));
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
        } else if (n.startsWith('Yapisma:')) {
          setState(() => _snapHl = n.endsWith('1'));
          ResumeStore.setFlag('snapHl', _snapHl);
        } else if (n.startsWith('Karalama:')) {
          setState(() => _scribbleOn = n.endsWith('1'));
          ResumeStore.setFlag('scribble', _scribbleOn);
        } else if (n.startsWith('SadeceKalem:')) {
          setState(() => _stylusOnly = n.endsWith('1'));
        } else if (n.startsWith('CubukKonum:')) {
          setState(() => _tbBottom = n.endsWith('1'));
        } else if (n.startsWith('CizgiStil:')) {
          setState(() => _lnStyle = int.tryParse(n.substring(10)) ?? 0);
        } else if (n.startsWith('UcSekli:')) {
          setState(() => _hlTip = int.tryParse(n.substring(8)) ?? 0);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('$n yakında.')));
        }
    }
  }

  Widget _penTop(BuildContext context) {
    final active = _aux == 3 ? 'Lazer' : (_tool == _Tool.hl && _tape) ? 'Bant' : _aux == 1
        ? 'Seçim'
        : (_tool == _Tool.hl
            ? 'Fosforlu'
            : (_tool == _Tool.eraser
                ? 'Silgi'
                : (_tool == _Tool.text ? 'Metin' : (_shapeFix || _shape > 0 ? 'Şekiller' : 'Kalem'))));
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
            dirty: _dirty,
            canUndo: _hist.isNotEmpty,
            canRedo: _redo.isNotEmpty,
            onToolChanged: _penEvent,
            stylusOnly: _stylusOnly,
            snapHl: _snapHl,
            scribbleOn: _scribbleOn,
            rulerOn: _ruler,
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
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.line(context)),
              ),
              child: _auxRow(),
            ),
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
      if (_pending) {
        await _saveInk();
        if (!mounted || _pending) return;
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
    if (_pending) {
      await _saveInk();
      if (!mounted || _pending) return;
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: File(d.path), title: d.title)),
    );
  }

  Future<void> _confirmLeave() async {
    _commitEdit();
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaydedilmemiş değişiklikler var'),
        content: const Text('Çıkarsanız kaydedilmemiş değişiklikler silinir.'),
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
      // Vazgecilen cizimler taslak olarak geri gelmesin.
      _draftT?.cancel();
      try {
        await File('${widget.file.path}.draft.json').delete();
      } catch (_) {}
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 260);
    const curve = Curves.easeInOutCubic;
    return PopScope(
      canPop: !_dirty && !_searchOpen && _ed == null && _imgs.items.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_ed != null) {
          // Geri tusu once Aa panelini kapatir.
          if (_ed!.panel) {
            setState(() => _ed!.panel = false);
            if (_ed!.typing) _ed!.focus.requestFocus();
          } else {
            _commitEdit();
          }
          return;
        }
        if (_searchOpen) {
          _closeSearch();
        } else {
          _confirmLeave();
        }
      },
      child: Scaffold(
        // Klavye acilinca sayfa yeniden boyutlanmaz; gerekirse yukari kaydirilir.
        resizeToAvoidBottomInset: false,
        body: LayoutBuilder(builder: (context, box) {
        final area = box.biggest;
        final mq = MediaQuery.of(this.context);
        var keyboard = 0.0;
        var lift = 0.0;
        if (_ed != null) {
          final rb = _areaKey.currentContext?.findRenderObject();
          final areaTop = rb is RenderBox && rb.hasSize ? rb.localToGlobal(Offset.zero).dy : 0.0;
          keyboard = math.max(0.0, areaTop + area.height - (mq.size.height - mq.viewInsets.bottom));
          lift = InlineTextLayer.liftFor(_ed!, area, keyboard);
        }
        return Stack(
          key: _areaKey,
          children: [
            Positioned.fill(
              top: (_ro ? MediaQuery.of(context).padding.top : 0) - lift,
              bottom: lift,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerMove: (e) {
                  if (!_navPts.containsKey(e.pointer)) return;
                  _navPts[e.pointer] = e.localPosition;
                  if (_twoNav && _drawing && !_penDown) _navApply();
                },
                onPointerDown: (e) {
                  _pointers++;
                  if (_pointers == 1) {
                    _tapStart = e.timeStamp.inMilliseconds;
                    _navPts.clear();
                  }
                  if (e.kind == PointerDeviceKind.touch) {
                    _navPts[e.pointer] = e.localPosition;
                    if (_twoNav) _navStart();
                  }
                  _down = _pointers == 1 ? e.position : null;
                  _downAtEnd = _pointers == 1 && _atEnd();
                  _downMs = e.timeStamp.inMilliseconds;
                  if (_pointers == 1) _navUsed = false;
                  if (e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus) _penDown = true;
                  // Kalem degince parmak/avuc kaydirmasi kapanir.
                  if (_penDown && _twoNav) setState(() => _twoNav = false);
                  // Bir parmak cizer; iki parmak (ya da "sadece kalem" acikken tek parmak) sayfayi oynatir.
                  if (_drawing &&
                      !_zoomDrag &&
                      e.kind == PointerDeviceKind.touch &&
                      !_penDown &&
                      !_twoNav &&
                      _rulerPtr == null &&
                      _imgs.items.isEmpty &&
                      !(_aux == 1 && _sel.isNotEmpty) &&
                      (_pointers >= 2 || (_stylusOnly && _aux == 0))) {
                    if (_pointers >= 2) {
                      _multi = true;
                      _cancelLive();
                      _lassoPath = null;
                      _eRing = null;
                      // Ilk parmagin az once sildigi/koydugu sey geri alinir.
                      if (_marked && e.timeStamp.inMilliseconds - _tapStart < 500 && _hist.isNotEmpty && !identical(_hist.last, _mark)) {
                        _items = _hist.removeLast();
                        _restoreNotes(_items);
                        _ver++;
                        _scheduleDraft();
                      }
                      _marked = false;
                    }
                    _navStart();
                    setState(() {
                      _twoNav = true;
                      _navUsed = true;
                    });
                  }
                },
                onPointerUp: (e) {
                  final d = _down;
                  _pointers = _pointers > 0 ? _pointers - 1 : 0;
                  _navPts.remove(e.pointer);
                  if (_twoNav) _navStart();
                  if (_pointers == 0) {
                    _navPts.clear();
                    if (_twoNav && _paged) _snapPage(ScaleEndDetails());
                    _multi = false;
                    _penDown = false;
                    _marked = false;
                    if (_twoNav) setState(() => _twoNav = false);
                  }
                  if (!_drawing &&
                      !PostItHub.busy &&
                      d != null &&
                      (e.position - d).distance < 12 &&
                      e.timeStamp.inMilliseconds - _downMs < 250) {
                    _onTapUp(e.localPosition);
                  }
                  if (d != null &&
                      _downAtEnd &&
                      _pointers == 0 &&
                      !_ro &&
                      !_searchOpen &&
                      !PostItHub.busy &&
                      _imgs.items.isEmpty &&
                      (!_drawing || (_stylusOnly && e.kind == PointerDeviceKind.touch))) {
                    final dx = e.position.dx - d.dx;
                    final dy = e.position.dy - d.dy;
                    final pulled = _paged ? (dx < -120 && -dx > dy.abs() * 2) : (dy < -140 && -dy > dx.abs() * 2);
                    if (pulled) _pullAdd();
                  }
                  _down = null;
                },
                onPointerCancel: (_) {
                  _navPts.clear();
                  _multi = false;
                  _pointers = 0;
                  _down = null;
                  _penDown = false;
                  _marked = false;
                  if (_twoNav) setState(() => _twoNav = false);
                },
                child: !_inkReady || !_prefsReady ? const Center(child: CircularProgressIndicator()) : PdfViewer.file(
                  _view.path,
                  key: ValueKey('$_rev-$_paged-${_twoUp && MediaQuery.of(context).orientation == Orientation.landscape}'),
                  controller: _controller,
                  passwordProvider: _askPassword,
                  // Sayfa boyutlari bastan okunur; yatay ilk sayfada gecici esneme olmaz.
                  useProgressiveLoading: false,
                  params: PdfViewerParams(
                    // Sayfa disindaki alan: varsayilan koyu gri yerine temaya uygun ton.
                    backgroundColor: AppTheme.isDark(context) ? const Color(0xFF121316) : const Color(0xFFE8EAED),
                    layoutPages: _paged ? _pagedLayout : (_twoUp && MediaQuery.of(context).orientation == Orientation.landscape ? twoUpLayout : null),
                    pageAnchor: _paged ? PdfPageAnchor.all : PdfPageAnchor.top,
                    onInteractionStart: (_) {
                      _snapT?.cancel();
                      if (_controller.isReady) _swipeFrom = _controller.pageNumber ?? _page.value;
                    },
                    onInteractionEnd: _snapPage,
                    onViewerReady: (doc, c) async {
                    _viewerReady = true;
                    _maybeStart();
                      final first = !_resumed;
                      _resumed = true;
                      // Yatayda ve gorunum degisince sayfa numarasina gidilir.
                      final saved = first ? await _resumePageF : null;
                      final m = first ? await _resumeF : null;
                      final target = first ? saved?.first : _page.value;
                      if (!_paged && first) {
                        if (m == null || m.length != 16) return;
                      }
                      await Future.delayed(const Duration(milliseconds: 300));
                      try {
                        if (!_paged && m != null && m.length == 16) {
                          await c.goTo(Matrix4.fromList(m), duration: Duration.zero);
                        }
                        if (target != null && target >= 1 && target <= doc.pages.length && (_paged || c.pageNumber != target)) {
                          await c.goToPage(pageNumber: target, duration: Duration.zero);
                        } else if (_paged) {
                          await c.goToPage(pageNumber: c.pageNumber ?? 1, duration: Duration.zero);
                        }
                      } catch (_) {}
                    },
                    onPageChanged: _onPage,
                    // Cizim aciksa linkler kapali: kalem dokunusu calinmaz.
                    linkHandlerParams: _drawing ? null : PdfLinkHandlerParams(onLinkTap: _onLink, linkColor: Colors.blue.withValues(alpha: 0.10)),
                    // Onizleme kucuk cizilir, sayfa hemen gorunur; netlik ardindan gelir.
                    getPageRenderingScale: (context, page, controller, estimatedScale) =>
                        math.min(math.min(estimatedScale, 1.4), 2000 / math.max(page.width, page.height)),
                    calculateInitialPageNumber: (doc, c) =>
                        math.min(_page.value, doc.pages.length),
                    // Android listeleriyle ayni kaydirma hissi; esneme/ziplama yok.
                    scrollPhysics: _paged ? null : const ClampingScrollPhysics(),
                    interactionEndFrictionCoefficient: _paged ? 1e-9 : 0.0000135,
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
            if (_ed == null && !_paged) Positioned(
              top: MediaQuery.of(context).padding.top + 70,
              bottom: MediaQuery.of(context).padding.bottom + 24,
              right: 0,
              width: 160,
              child: _fastScroller(context),
            ),
            Positioned(
              top: (_tool != _Tool.off && !_searchOpen && _tbBottom && !_zoomShown) ? null : 0,
              bottom: (_tool != _Tool.off && !_searchOpen && _tbBottom && !_zoomShown) ? MediaQuery.of(context).padding.bottom : null,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: _fs,
                child: AnimatedSlide(
                  offset: _fs ? Offset(0, (_tool != _Tool.off && !_searchOpen && _tbBottom && !_zoomShown) ? 1.3 : -1.3) : Offset.zero,
                  duration: dur,
                  curve: curve,
                  child: AnimatedOpacity(
                    opacity: _fs ? 0.0 : 1.0,
                    duration: dur,
                    child: _searchOpen
                        ? _searchBar(context)
                        : (_tool != _Tool.off
                            ? _penTop(context)
                            : (_ro ? _readBubble(context) : _header(context))),
                  ),
                ),
              ),
            ),
            if (_imgs.items.isNotEmpty) Positioned(left: 0, right: 0, bottom: 0, child: _imgBar()),
            if (_zoomShown) Positioned(left: 0, right: 0, bottom: MediaQuery.of(context).padding.bottom, child: _zoomPad()),
            if (_autoOn && !_paged && _tool == _Tool.off && !_searchOpen && _ed == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.of(context).padding.bottom + 16,
                child: AutoScrollBar(controller: _controller, touching: () => _pointers > 0, onClose: () => setState(() => _autoOn = false)),
              ),
            if (_ed != null) Positioned.fill(child: _editorLayer(context, area, keyboard, lift)),
            if (_busy)
              Positioned.fill(
                child: Container(
                  color: Colors.black45,
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        );
        }),
      ),
    );
  }
}
