// Tarayici araclari: koseden egrilik duzeltme, leke silme, kitap sayfasi bolme, kimlik sayfasi.
import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

typedef _Raw = ({Uint8List px, int w, int h});

Future<_Raw> _raw(Uint8List bytes) async {
  var codec = await ui.instantiateImageCodec(bytes);
  var img = (await codec.getNextFrame()).image;
  if (img.width > 2400) {
    img.dispose();
    codec = await ui.instantiateImageCodec(bytes, targetWidth: 2400);
    img = (await codec.getNextFrame()).image;
  }
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final r = (px: bd!.buffer.asUint8List(), w: img.width, h: img.height);
  img.dispose();
  return r;
}

Future<Uint8List> _png(Uint8List rgba, int w, int h) async {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, done.complete);
  final img = await done.future;
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return bd!.buffer.asUint8List();
}

// q: sol ust, sag ust, sag alt, sol alt (piksel). Birim kare -> dortgen izdusumu, ters ornekleme.
Uint8List _warpSync(Uint8List src, int sw, int sh, List<double> q, int dw, int dh) {
  final x0 = q[0], y0 = q[1], x1 = q[2], y1 = q[3], x2 = q[4], y2 = q[5], x3 = q[6], y3 = q[7];
  final dx1 = x1 - x2, dx2 = x3 - x2, sx = x0 - x1 + x2 - x3;
  final dy1 = y1 - y2, dy2 = y3 - y2, sy = y0 - y1 + y2 - y3;
  var g = 0.0, h = 0.0;
  final den = dx1 * dy2 - dx2 * dy1;
  if ((sx.abs() > 1e-6 || sy.abs() > 1e-6) && den.abs() > 1e-6) {
    g = (sx * dy2 - dx2 * sy) / den;
    h = (dx1 * sy - sx * dy1) / den;
  }
  final a = x1 - x0 + g * x1, b = x3 - x0 + h * x3, c = x0;
  final d = y1 - y0 + g * y1, e = y3 - y0 + h * y3, f = y0;
  final out = Uint8List(dw * dh * 4);
  for (var j = 0; j < dh; j++) {
    final v = (j + 0.5) / dh;
    for (var i = 0; i < dw; i++) {
      final u = (i + 0.5) / dw;
      final w = g * u + h * v + 1;
      final x = ((a * u + b * v + c) / w - 0.5).clamp(0.0, sw - 1.001).toDouble();
      final y = ((d * u + e * v + f) / w - 0.5).clamp(0.0, sh - 1.001).toDouble();
      final ix = x.toInt(), iy = y.toInt();
      final fx = x - ix, fy = y - iy;
      final p = (iy * sw + ix) * 4;
      final o = (j * dw + i) * 4;
      for (var k = 0; k < 3; k++) {
        final top = src[p + k] * (1 - fx) + src[p + 4 + k] * fx;
        final bot = src[p + sw * 4 + k] * (1 - fx) + src[p + sw * 4 + 4 + k] * fx;
        out[o + k] = (top * (1 - fy) + bot * fy).round();
      }
      out[o + 3] = 255;
    }
  }
  return out;
}

// Isolate'e yalnizca veri gitsin diye ust duzey islevler.
Future<Uint8List> _warpRun(Uint8List px, int sw, int sh, List<double> q, int dw, int dh) =>
    Isolate.run(() => _warpSync(px, sw, sh, q, dw, dh));

// corners: 0..1 arasi, sol ust, sag ust, sag alt, sol alt.
Future<Uint8List> warpQuad(Uint8List src, List<Offset> corners) async {
  final r = await _raw(src);
  final p = [for (final c in corners) Offset(c.dx * r.w, c.dy * r.h)];
  var w = math.max((p[1] - p[0]).distance, (p[2] - p[3]).distance);
  var h = math.max((p[3] - p[0]).distance, (p[2] - p[1]).distance);
  final k = math.min(1.0, 2400 / math.max(1.0, math.max(w, h)));
  w *= k;
  h *= k;
  final dw = math.max(40, w.round()), dh = math.max(40, h.round());
  final q = <double>[for (final c in p) ...[c.dx, c.dy]];
  final out = await _warpRun(r.px, r.w, r.h, q, dw, dh);
  return _png(out, dw, dh);
}

// dots: (x, y, yaricap) 0..1; yaricap genislige oran. Boyanan yer cevresindeki renkle doldurulur.
Uint8List _healSync(Uint8List px, int w, int h, List<List<double>> dots) {
  final mask = Uint8List(w * h);
  var minX = w, minY = h, maxX = -1, maxY = -1;
  for (final d in dots) {
    final cx = d[0] * w, cy = d[1] * h, r = d[2] * w;
    final xa = math.max(0, (cx - r).floor()), xb = math.min(w - 1, (cx + r).ceil());
    final ya = math.max(0, (cy - r).floor()), yb = math.min(h - 1, (cy + r).ceil());
    for (var y = ya; y <= yb; y++) {
      for (var x = xa; x <= xb; x++) {
        if ((x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r) {
          mask[y * w + x] = 1;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
  }
  if (maxX < minX) return px;
  minX = math.max(0, minX - 1);
  minY = math.max(0, minY - 1);
  maxX = math.min(w - 1, maxX + 1);
  maxY = math.min(h - 1, maxY + 1);
  final bw = maxX - minX + 1, bh = maxY - minY + 1;
  final acc = Float32List(bw * bh * 4); // r, g, b, agirlik
  void sweep(bool horizontal, bool forward) {
    final lines = horizontal ? bh : bw;
    final len = horizontal ? bw : bh;
    for (var l = 0; l < lines; l++) {
      var has = false;
      var r = 0, g = 0, b = 0, dist = 0;
      for (var s = 0; s < len; s++) {
        final t = forward ? s : len - 1 - s;
        final x = minX + (horizontal ? t : l);
        final y = minY + (horizontal ? l : t);
        final i = y * w + x;
        if (mask[i] == 0) {
          has = true;
          r = px[i * 4];
          g = px[i * 4 + 1];
          b = px[i * 4 + 2];
          dist = 0;
        } else if (has) {
          dist++;
          final k = 1 / (dist * dist);
          final o = ((y - minY) * bw + (x - minX)) * 4;
          acc[o] += r * k;
          acc[o + 1] += g * k;
          acc[o + 2] += b * k;
          acc[o + 3] += k;
        }
      }
    }
  }

  sweep(true, true);
  sweep(true, false);
  sweep(false, true);
  sweep(false, false);
  final out = Uint8List.fromList(px);
  for (var y = minY; y <= maxY; y++) {
    for (var x = minX; x <= maxX; x++) {
      final i = y * w + x;
      if (mask[i] == 0) continue;
      final o = ((y - minY) * bw + (x - minX)) * 4;
      final k = acc[o + 3];
      for (var c = 0; c < 3; c++) {
        out[i * 4 + c] = k > 0 ? (acc[o + c] / k).round().clamp(0, 255).toInt() : 255;
      }
    }
  }
  return out;
}

Future<Uint8List> _healRun(Uint8List px, int w, int h, List<List<double>> dots) =>
    Isolate.run(() => _healSync(px, w, h, dots));

Future<Uint8List> _heal(Uint8List src, List<List<double>> dots) async {
  final r = await _raw(src);
  final out = await _healRun(r.px, r.w, r.h, dots);
  return _png(out, r.w, r.h);
}

Future<ui.Image> _img(Uint8List b) async => (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;

Future<Uint8List> _record(int w, int h, void Function(Canvas c) draw) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec));
  final out = await rec.endRecording().toImage(w, h);
  final bd = await out.toByteData(format: ui.ImageByteFormat.png);
  out.dispose();
  return bd!.buffer.asUint8List();
}

// Acik kitap fotografini ortadan sol ve sag sayfaya ayirir.
Future<List<Uint8List>> splitBook(Uint8List src) async {
  final img = await _img(src);
  final half = img.width ~/ 2;
  final res = <Uint8List>[];
  for (var i = 0; i < 2; i++) {
    res.add(await _record(half, img.height, (c) {
      c.drawImageRect(img, Rect.fromLTWH(i * half.toDouble(), 0, half.toDouble(), img.height.toDouble()),
          Rect.fromLTWH(0, 0, half.toDouble(), img.height.toDouble()), Paint());
    }));
  }
  img.dispose();
  return res;
}

// Kimligin on ve arka yuzu tek A4 sayfaya gercek boyutta (200 dpi) yerlesir.
Future<Uint8List> idSheet(Uint8List front, Uint8List back) async {
  const w = 1654, h = 2339;
  const cardW = 674.0, cardH = 425.0;
  final a = await _img(front), b = await _img(back);
  final res = await _record(w, h, (c) {
    c.drawRect(const Rect.fromLTWH(0, 0, 1654, 2339), Paint()..color = Colors.white);
    var top = h * 0.22;
    for (final img in [a, b]) {
      final tall = img.height > img.width;
      final box = Size(tall ? cardH : cardW, tall ? cardW : cardH);
      final k = math.min(box.width / img.width, box.height / img.height);
      final dw = img.width * k, dh = img.height * k;
      c.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromLTWH((w - dw) / 2, top, dw, dh), Paint()..filterQuality = FilterQuality.high);
      top += dh + 120;
    }
  });
  a.dispose();
  b.dispose();
  return res;
}

const _accent = Color(0xFF305BEA);

// Kose secme ekrani. Sonuc: duzeltilmis gorsel (Uint8List), 'undo' ya da null.
class CornerScreen extends StatefulWidget {
  final Uint8List image;
  final Rect? initial; // 0..1
  final bool canUndo;
  const CornerScreen({super.key, required this.image, this.initial, this.canUndo = false});

  @override
  State<CornerScreen> createState() => _CornerScreenState();
}

class _CornerScreenState extends State<CornerScreen> {
  late List<Offset> _c;
  double _ratio = 0;
  int _drag = -1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final r = widget.initial ?? const Rect.fromLTRB(0.06, 0.06, 0.94, 0.94);
    _c = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
    _img(widget.image).then((i) {
      final v = i.width / i.height;
      i.dispose();
      if (mounted) setState(() => _ratio = v);
    });
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    try {
      final out = await warpQuad(widget.image, _c);
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, content: Text('Düzeltilemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Köşeleri ayarla', style: TextStyle(fontSize: 17)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Center(
                  child: _ratio == 0
                      ? const CircularProgressIndicator()
                      : AspectRatio(
                          aspectRatio: _ratio,
                          child: LayoutBuilder(builder: (context, box) {
                            final s = Size(box.maxWidth, box.maxHeight);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (d) {
                                var best = double.infinity;
                                for (var i = 0; i < 4; i++) {
                                  final dist = (Offset(_c[i].dx * s.width, _c[i].dy * s.height) - d.localPosition).distance;
                                  if (dist < best) {
                                    best = dist;
                                    _drag = i;
                                  }
                                }
                              },
                              onPanUpdate: (d) {
                                if (_drag < 0) return;
                                final n = _c[_drag] + Offset(d.delta.dx / s.width, d.delta.dy / s.height);
                                setState(() => _c[_drag] = Offset(n.dx.clamp(0.0, 1.0).toDouble(), n.dy.clamp(0.0, 1.0).toDouble()));
                              },
                              onPanEnd: (_) => _drag = -1,
                              child: CustomPaint(
                                foregroundPainter: _QuadPainter(List<Offset>.of(_c)),
                                child: Image.memory(widget.image, fit: BoxFit.fill, width: s.width, height: s.height),
                              ),
                            );
                          }),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => setState(() => _c = [Offset.zero, const Offset(1, 0), const Offset(1, 1), const Offset(0, 1)]),
                    child: const Text('Tamamı'),
                  ),
                  if (widget.canUndo)
                    TextButton(onPressed: () => Navigator.pop(context, 'undo'), child: const Text('Geri al')),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
                    onPressed: _busy || _ratio == 0 ? null : _apply,
                    child: Text(_busy ? 'Düzeltiliyor' : 'Uygula'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  final List<Offset> c;
  _QuadPainter(this.c);

  @override
  void paint(Canvas canvas, Size size) {
    final p = [for (final o in c) Offset(o.dx * size.width, o.dy * size.height)];
    final path = Path()..addPolygon(p, true);
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = _accent);
    for (final o in p) {
      canvas.drawCircle(o, 13, Paint()..color = _accent.withValues(alpha: 0.35));
      canvas.drawCircle(o, 6, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_QuadPainter old) => true;
}

// Leke silme ekrani. Sonuc: temizlenmis gorsel ya da null.
class HealScreen extends StatefulWidget {
  final Uint8List image;
  const HealScreen({super.key, required this.image});

  @override
  State<HealScreen> createState() => _HealScreenState();
}

class _HealScreenState extends State<HealScreen> {
  final List<List<List<double>>> _strokes = [];
  double _ratio = 0;
  double _size = 0.025;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _img(widget.image).then((i) {
      final v = i.width / i.height;
      i.dispose();
      if (mounted) setState(() => _ratio = v);
    });
  }

  Future<void> _apply() async {
    if (_strokes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final out = await _heal(widget.image, <List<double>>[for (final s in _strokes) ...s]);
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, content: Text('Silinemedi: $e')));
    }
  }

  void _add(Offset at, Size s) {
    setState(() => _strokes.last.add([at.dx / s.width, at.dy / s.height, _size]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Leke sil', style: TextStyle(fontSize: 17)),
        actions: [
          IconButton(
            tooltip: 'Geri al',
            icon: const Icon(Icons.undo_rounded),
            onPressed: _strokes.isEmpty || _busy ? null : () => setState(() => _strokes.removeLast()),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: _ratio == 0
                      ? const CircularProgressIndicator()
                      : AspectRatio(
                          aspectRatio: _ratio,
                          child: LayoutBuilder(builder: (context, box) {
                            final s = Size(box.maxWidth, box.maxHeight);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) {
                                _strokes.add([]);
                                _add(d.localPosition, s);
                              },
                              onPanStart: (d) {
                                _strokes.add([]);
                                _add(d.localPosition, s);
                              },
                              onPanUpdate: (d) {
                                if (_strokes.isEmpty || _strokes.last.isEmpty) return;
                                final l = _strokes.last.last;
                                final from = Offset(l[0] * s.width, l[1] * s.height);
                                final dist = (d.localPosition - from).distance;
                                final n = math.max(1, (dist / math.max(2.0, _size * s.width / 2)).ceil());
                                for (var i = 1; i <= n; i++) {
                                  _add(Offset.lerp(from, d.localPosition, i / n)!, s);
                                }
                              },
                              child: CustomPaint(
                                foregroundPainter: _DotPainter(<List<double>>[for (final k in _strokes) ...k]),
                                child: Image.memory(widget.image, fit: BoxFit.fill, width: s.width, height: s.height),
                              ),
                            );
                          }),
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Slider(value: _size, min: 0.008, max: 0.07, onChanged: (v) => setState(() => _size = v)),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
                    onPressed: _busy || _ratio == 0 ? null : _apply,
                    child: Text(_busy ? 'Siliniyor' : 'Uygula'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DotPainter extends CustomPainter {
  final List<List<double>> dots;
  _DotPainter(this.dots);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x66E84F55);
    for (final d in dots) {
      canvas.drawCircle(Offset(d[0] * size.width, d[1] * size.height), d[2] * size.width, p);
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) => true;
}
