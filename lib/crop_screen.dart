import 'page_copy.dart';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

typedef _Pg = ({Uint8List bytes, double w, double h, int total});

// Tek sayfayi onizleme icin hazirla (arka planda, arayuz donmaz).
Future<_Pg> _prepOne(Uint8List bytes, int pageIndex, String? password) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final one = sfpdf.PdfDocument();
      try {
        final total = doc.pages.count;
        final idx = pageIndex.clamp(0, total - 1).toInt();
        final tpl = doc.pages[idx].createTemplate();
        final rot = doc.pages[idx].rotation;
        final side = rot.index.isOdd;
        final sec = one.sections!.add();
        sec.pageSettings.orientation = pageOrientation(tpl.size);
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        sec.pageSettings.rotate = rot;
        final page = sec.pages.add();
        page.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(0, 0, tpl.size.width, tpl.size.height),
        );
        page.graphics.drawPdfTemplate(tpl, Offset.zero);
        final out = Uint8List.fromList(await one.save());
        // Dondurulmus sayfada ekranda gorunen en/boy yer degistirir.
        return (bytes: out, w: side ? tpl.size.height : tpl.size.width, h: side ? tpl.size.width : tpl.size.height, total: total);
      } finally {
        doc.dispose();
        one.dispose();
      }
    });

// Kirpma: her sayfa yeni boyutta yeni bir sayfaya yerlestirilir.
// only == null ise tum sayfalar, degilse sadece o sayfa kirpilir.
Future<Uint8List> _cropDoc(
  Uint8List bytes,
  String? password,
  int? only,
  double l,
  double t,
  double r,
  double b,
) =>
    Isolate.run(() async {
      final src = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final out = sfpdf.PdfDocument();
      try {
        for (int i = 0; i < src.pages.count; i++) {
          final tpl = src.pages[i].createTemplate();
          final w = tpl.size.width;
          final h = tpl.size.height;
          final crop = only == null || only == i;
          final rot = src.pages[i].rotation;
          // Secim ekrandaki (dondurulmus) gorunume gore; sayfanin kendi eksenine cevrilir.
          var (cl, ct, cr, cb) = (l, t, r, b);
          switch (rot.index) {
            case 1:
              (cl, ct, cr, cb) = (t, 1 - r, b, 1 - l);
            case 2:
              (cl, ct, cr, cb) = (1 - r, 1 - b, 1 - l, 1 - t);
            case 3:
              (cl, ct, cr, cb) = (1 - b, l, 1 - t, r);
          }
          final x = crop ? cl * w : 0.0;
          final y = crop ? ct * h : 0.0;
          final cw = crop ? (cr - cl) * w : w;
          final ch = crop ? (cb - ct) * h : h;
          final sec = out.sections!.add();
          sec.pageSettings.orientation = pageOrientation(Size(cw, ch));
          sec.pageSettings.size = Size(cw, ch);
          sec.pageSettings.margins.all = 0;
          sec.pageSettings.rotate = rot;
          final page = sec.pages.add();
          page.graphics.drawRectangle(
            brush: sfpdf.PdfBrushes.white,
            bounds: Rect.fromLTWH(0, 0, cw, ch),
          );
          page.graphics.drawPdfTemplate(tpl, Offset(-x, -y));
        }
        return Uint8List.fromList(await out.save());
      } finally {
        src.dispose();
        out.dispose();
      }
    });

enum _Drag { tl, tr, bl, br, move }

double _c(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

class _CropPainter extends CustomPainter {
  final Rect r; // 0..1
  _CropPainter(this.r);

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final cr = Rect.fromLTRB(
      r.left * size.width,
      r.top * size.height,
      r.right * size.width,
      r.bottom * size.height,
    );
    final dim = Path.combine(
      PathOperation.difference,
      Path()..addRect(full),
      Path()..addRect(cr),
    );
    canvas.drawPath(dim, Paint()..color = Colors.black54);
    canvas.drawRect(
      cr,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final dot = Paint()..color = const Color(0xFF7E57C2);
    final ring = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final p in [cr.topLeft, cr.topRight, cr.bottomLeft, cr.bottomRight]) {
      canvas.drawCircle(p, 11, dot);
      canvas.drawCircle(p, 11, ring);
    }
  }

  @override
  bool shouldRepaint(covariant _CropPainter old) => old.r != r;
}

class CropScreen extends StatefulWidget {
  final Uint8List bytes;
  final int pageIndex;
  final String? password;

  const CropScreen({
    super.key,
    required this.bytes,
    required this.pageIndex,
    this.password,
  });

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  static const Rect _initial = Rect.fromLTRB(0.06, 0.06, 0.94, 0.94);
  Uint8List? _png;
  double _aspect = 0.7;
  int _total = 1;
  Rect _r = _initial;
  bool _all = true;
  bool _busy = true;
  String? _error;
  _Drag? _drag;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prep = await _prepOne(widget.bytes, widget.pageIndex, widget.password);
      final longSide = math.max(prep.w, prep.h);
      final dpi = (2000 / longSide * 72).clamp(50.0, 110.0).toDouble();
      Uint8List? png;
      await for (final r in Printing.raster(prep.bytes, pages: [0], dpi: dpi)) {
        png = await r.toPng();
        break;
      }
      if (png == null) throw Exception('Sayfa görüntüsü oluşturulamadı.');
      if (!mounted) return;
      setState(() {
        _png = png;
        _aspect = prep.w / prep.h;
        _total = prep.total;
        _busy = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
        });
      }
    }
  }

  void _start(Offset p, Size s) {
    final cr = Rect.fromLTRB(
      _r.left * s.width,
      _r.top * s.height,
      _r.right * s.width,
      _r.bottom * s.height,
    );
    const hit = 40.0;
    if ((p - cr.topLeft).distance < hit) {
      _drag = _Drag.tl;
    } else if ((p - cr.topRight).distance < hit) {
      _drag = _Drag.tr;
    } else if ((p - cr.bottomLeft).distance < hit) {
      _drag = _Drag.bl;
    } else if ((p - cr.bottomRight).distance < hit) {
      _drag = _Drag.br;
    } else if (cr.contains(p)) {
      _drag = _Drag.move;
    } else {
      _drag = null;
    }
  }

  void _update(Offset d, Size s) {
    final mode = _drag;
    if (mode == null) return;
    final dx = d.dx / s.width;
    final dy = d.dy / s.height;
    var l = _r.left;
    var t = _r.top;
    var rr = _r.right;
    var b = _r.bottom;
    const m = 0.08;
    switch (mode) {
      case _Drag.tl:
        l = _c(l + dx, 0, rr - m);
        t = _c(t + dy, 0, b - m);
      case _Drag.tr:
        rr = _c(rr + dx, l + m, 1);
        t = _c(t + dy, 0, b - m);
      case _Drag.bl:
        l = _c(l + dx, 0, rr - m);
        b = _c(b + dy, t + m, 1);
      case _Drag.br:
        rr = _c(rr + dx, l + m, 1);
        b = _c(b + dy, t + m, 1);
      case _Drag.move:
        final w = rr - l;
        final h = b - t;
        l = _c(l + dx, 0, 1 - w);
        t = _c(t + dy, 0, 1 - h);
        rr = l + w;
        b = t + h;
    }
    setState(() => _r = Rect.fromLTRB(l, t, rr, b));
  }

  Future<void> _apply() async {
    setState(() => _busy = true);
    try {
      final out = await _cropDoc(
        widget.bytes,
        widget.password,
        _all ? null : widget.pageIndex,
        _r.left,
        _r.top,
        _r.right,
        _r.bottom,
      );
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Hata: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sayfayı Kırp - Sayfa ${widget.pageIndex + 1} / $_total'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Sıfırla',
            icon: const Icon(Icons.restart_alt),
            onPressed: _busy ? null : () => setState(() => _r = _initial),
          ),
          IconButton(
            tooltip: 'Uygula',
            icon: const Icon(Icons.check),
            onPressed: _busy || _png == null ? null : _apply,
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : _png == null || _busy
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: _aspect,
                            child: LayoutBuilder(
                              builder: (ctx, c) {
                                final size = c.biggest;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: (d) => _start(d.localPosition, size),
                                  onPanUpdate: (d) => _update(d.delta, size),
                                  onPanEnd: (_) => _drag = null,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.memory(_png!, fit: BoxFit.fill, gaplessPlayback: true),
                                      CustomPaint(painter: _CropPainter(_r)),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Tüm sayfalara uygula'),
                      subtitle: const Text('Kapalı ise sadece bu sayfa kırpılır.'),
                      value: _all,
                      onChanged: (v) => setState(() => _all = v),
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
    );
  }
}
