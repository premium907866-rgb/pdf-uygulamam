import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

class _Raster {
  final Uint8List png;
  final int w;
  final int h;
  _Raster(this.png, this.w, this.h);
}

typedef _Prep = ({Uint8List bytes, double w, double h, int total});

// Agir PDF ayristirma isi arka planda (isolate) yapilir; arayuz donmaz.
Future<_Prep> _prepPage(Uint8List bytes, int pageIndex, String? password) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final singleDoc = sfpdf.PdfDocument();
      try {
        final total = doc.pages.count;
        final idx = pageIndex.clamp(0, total - 1).toInt();
        final sp = doc.pages[idx];
        final tpl = sp.createTemplate();
        final sec = singleDoc.sections!.add();
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        final page = sec.pages.add();
        page.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(0, 0, tpl.size.width, tpl.size.height),
        );
        page.graphics.drawPdfTemplate(tpl, Offset.zero);
        final out = Uint8List.fromList(await singleDoc.save());
        return (bytes: out, w: tpl.size.width, h: tpl.size.height, total: total);
      } finally {
        doc.dispose();
        singleDoc.dispose();
      }
    });

Future<_Raster> _rasterPageFast(
  Uint8List bytes,
  int pageIndex, {
  String? password,
  void Function(int total)? onTotal,
}) async {
  final prep = await _prepPage(bytes, pageIndex, password);
  onTotal?.call(prep.total);
  // Cok buyuk sayfalarda goruntu boyutu sinirlanir (kasma olmasin).
  final longSide = math.max(prep.w, prep.h);
  final dpi = (2000 / longSide * 72).clamp(50.0, 120.0).toDouble();
  await for (final r in Printing.raster(prep.bytes, pages: [0], dpi: dpi)) {
    final png = await r.toPng();
    return _Raster(png, r.width, r.height);
  }
  throw Exception('Sayfa görüntüsü oluşturulamadı.');
}

typedef _InkData = (int, List<double>, int, double, List<double>);

// Cizimleri PDF'e isleme: arka planda.
Future<Uint8List> _applyStrokes(
  Uint8List bytes,
  String? password,
  List<_InkData> data,
) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      try {
        for (final d in data) {
          final pIdx = d.$1;
          final flat = d.$2;
          final argb = d.$3;
          final widthFrac = d.$4;
          final pressures = d.$5;
          if (pIdx < 0 || pIdx >= doc.pages.count || flat.length < 2) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final alpha = (argb >>> 24) & 255;
          final red = (argb >> 16) & 255;
          final green = (argb >> 8) & 255;
          final blue = argb & 255;
          // PDF kalem rengi saydamlık taşımadığından, vurguyu beyazla harmanla.
          final opacity = alpha / 255.0;
          final color = sfpdf.PdfColor(
            (red * opacity + 255 * (1 - opacity)).round(),
            (green * opacity + 255 * (1 - opacity)).round(),
            (blue * opacity + 255 * (1 - opacity)).round(),
          );
          final n = flat.length ~/ 2;
          if (n == 1) {
            final pressure = pressures.isEmpty ? 1.0 : pressures.first;
            final pen = sfpdf.PdfPen(color, width: widthFrac * pw * pressure);
            pen.lineCap = sfpdf.PdfLineCap.round;
            final a = Offset(flat[0] * pw, flat[1] * ph);
            g.drawLine(pen, a, a.translate(0.1, 0));
            continue;
          }
          for (int i = 1; i < n; i++) {
            final p0 = i - 1 < pressures.length ? pressures[i - 1] : 1.0;
            final p1 = i < pressures.length ? pressures[i] : 1.0;
            final pen = sfpdf.PdfPen(color, width: widthFrac * pw * ((p0 + p1) / 2));
            pen.lineCap = sfpdf.PdfLineCap.round;
            pen.lineJoin = sfpdf.PdfLineJoin.round;
            g.drawLine(
              pen,
              Offset(flat[(i - 1) * 2] * pw, flat[(i - 1) * 2 + 1] * ph),
              Offset(flat[i * 2] * pw, flat[i * 2 + 1] * ph),
            );
          }
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

typedef _LineData = (double, double, double, double, String, double, String);

Future<({double w, double h, List<_LineData> lines})> _extractLines(
  Uint8List bytes,
  int idx,
  String? password,
) =>
    Isolate.run(() {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      try {
        final page = doc.pages[idx];
        final size = page.size;
        final raw = sfpdf.PdfTextExtractor(doc)
            .extractTextLines(startPageIndex: idx, endPageIndex: idx);
        final out = <_LineData>[];
        for (final l in raw) {
          if (l.text.trim().isEmpty) continue;
          final b = l.bounds;
          out.add((b.left, b.top, b.right, b.bottom, l.text, l.fontSize, l.fontName));
        }
        return (w: size.width, h: size.height, lines: out);
      } finally {
        doc.dispose();
      }
    });

class _Stroke {
  final List<Offset> pts;
  final Color color;
  final double widthFrac;
  final List<double> pressures;
  _Stroke(this.pts, this.color, this.widthFrac, this.pressures);
}

void _paintStroke(Canvas canvas, Size size, _Stroke s, {bool smoothLine = true}) {
  if (s.pts.isEmpty) return;
  if (s.pts.length == 1) {
    final p = Offset(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = s.color);
    return;
  }
  for (int i = 1; i < s.pts.length; i++) {
    final a = Offset(s.pts[i - 1].dx * size.width, s.pts[i - 1].dy * size.height);
    final b = Offset(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
    final pa = i - 1 < s.pressures.length ? s.pressures[i - 1] : 1.0;
    final pb = i < s.pressures.length ? s.pressures[i] : 1.0;
    final paint = Paint()
      ..color = s.color
      ..strokeWidth = s.widthFrac * size.width * ((pa + pb) / 2)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (smoothLine && i < s.pts.length - 1) {
      final c = Offset(s.pts[i + 1].dx * size.width, s.pts[i + 1].dy * size.height);
      final mid = Offset((b.dx + c.dx) / 2, (b.dy + c.dy) / 2);
      final path = Path()..moveTo(a.dx, a.dy)..quadraticBezierTo(b.dx, b.dy, mid.dx, mid.dy);
      canvas.drawPath(path, paint);
    } else {
      canvas.drawLine(a, b, paint);
    }
  }
}

// Biten cizgiler: sadece cizgi eklenince/geri alinince yeniden cizilir.
class _InkPainter extends CustomPainter {
  final List<_Stroke> strokes;
  final int version;
  final bool smoothLine;
  _InkPainter(this.strokes, this.version, this.smoothLine);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      _paintStroke(canvas, size, s, smoothLine: smoothLine);
    }
  }

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) =>
      oldDelegate.version != version || oldDelegate.smoothLine != smoothLine;
}

// Cizilmekte olan cizgi: setState olmadan, sadece bu katman yeniden cizilir.
class _LiveInkPainter extends CustomPainter {
  final _Stroke? Function() current;
  final bool smoothLine;
  _LiveInkPainter(this.current, Listenable repaint, this.smoothLine) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final s = current();
    if (s != null) _paintStroke(canvas, size, s, smoothLine: smoothLine);
  }

  @override
  bool shouldRepaint(covariant _LiveInkPainter oldDelegate) => true;
}

class PenEditorScreen extends StatefulWidget {
  final Uint8List bytes;
  final int initialPageIndex;
  final String? password;

  const PenEditorScreen({
    super.key,
    required this.bytes,
    required this.initialPageIndex,
    this.password,
  });

  @override
  State<PenEditorScreen> createState() => _PenEditorScreenState();
}

class _PenEditorScreenState extends State<PenEditorScreen> {
  late int _currentPage;
  int _totalPages = 1;
  _Raster? _raster;
  String? _error;
  final Map<int, List<_Stroke>> _pageStrokes = {};
  _Stroke? _current;
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  int _inkVersion = 0;
  Color _color = Colors.black;
  double _width = 3;
  double _opacity = 1.0;
  bool _busy = false;
  bool _draw = true;
  int _tool = 0; // 0 kalem, 1 fosforlu, 2 silgi
  bool _pressure = true;
  bool _smooth = true;
  int? _ptr;
  Offset? _lastPx;

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPageIndex;
    _loadPage(_currentPage);
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  Future<void> _loadPage(int idx) async {
    setState(() {
      _busy = true;
      _raster = null;
      _error = null;
    });
    try {
      final r = await _rasterPageFast(
        widget.bytes,
        idx,
        password: widget.password,
        onTotal: (t) {
          if (mounted && t != _totalPages) setState(() => _totalPages = t);
        },
      );
      if (mounted) {
        setState(() {
          _raster = r;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
        });
      }
    }
  }

  Offset _norm(Offset p, Size size) => Offset(
        (p.dx / size.width).clamp(0.0, 1.0),
        (p.dy / size.height).clamp(0.0, 1.0),
      );

  double _distanceToSegment(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final lengthSquared = ab.distanceSquared;
    if (lengthSquared == 0) return (p - a).distance;
    final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / lengthSquared).clamp(0.0, 1.0).toDouble();
    return (p - (a + ab * t)).distance;
  }

  void _eraseAt(Offset point, Size size) {
    final strokes = _pageStrokes[_currentPage];
    if (strokes == null || strokes.isEmpty) return;
    final hitRadius = math.max(12.0, _width * 2.8);
    final before = strokes.length;
    strokes.removeWhere((stroke) {
      if (stroke.pts.isEmpty) return false;
      final points = stroke.pts
          .map((p) => Offset(p.dx * size.width, p.dy * size.height))
          .toList(growable: false);
      if (points.length == 1) return (points.first - point).distance <= hitRadius;
      for (var i = 1; i < points.length; i++) {
        if (_distanceToSegment(point, points[i - 1], points[i]) <= hitRadius) return true;
      }
      return false;
    });
    if (strokes.length != before) setState(() => _inkVersion++);
  }

  void _down(PointerDownEvent e, Size size) {
    if (_tool == 2 && _draw) {
      _ptr = e.pointer;
      _eraseAt(e.localPosition, size);
      return;
    }
    if (!_draw || _ptr != null) {
      // Ikinci parmak: cizimi iptal et.
      _ptr = null;
      _current = null;
      _tick.value++;
      return;
    }
    _ptr = e.pointer;
    _lastPx = e.localPosition;
    final pressure = _pressure ? e.pressure.clamp(0.65, 1.35).toDouble() : 1.0;
    final markerAlpha = _tool == 1 ? 0.28 : _opacity;
    final markerWidth = _tool == 1 ? math.max(_width, 12.0) : _width;
    _current = _Stroke([_norm(e.localPosition, size)], _color.withValues(alpha: markerAlpha), markerWidth / size.width, [pressure]);
    _tick.value++;
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _ptr) return;
    if (_tool == 2 && _draw) {
      _eraseAt(e.localPosition, size);
      return;
    }
    final c = _current;
    if (c == null) return;
    final last = _lastPx;
    // Cok yakin noktalar atlanir: hafif ve akici cizim.
    if (last != null && (e.localPosition - last).distanceSquared < 4) return;
    _lastPx = e.localPosition;
    c.pts.add(_norm(e.localPosition, size));
    c.pressures.add(_pressure ? e.pressure.clamp(0.65, 1.35).toDouble() : 1.0);
    _tick.value++;
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    if (_tool == 2) return;
    final c = _current;
    _current = null;
    if (c != null) {
      _pageStrokes.putIfAbsent(_currentPage, () => []).add(c);
    }
    setState(() => _inkVersion++);
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    _current = null;
    _tick.value++;
  }

  Future<void> _saveAll() async {
    final data = <_InkData>[];
    _pageStrokes.forEach((pIdx, strokes) {
      for (final s in strokes) {
        final flat = <double>[];
        for (final o in s.pts) {
          flat
            ..add(o.dx)
            ..add(o.dy);
        }
        data.add((pIdx, flat, s.color.toARGB32(), s.widthFrac, s.pressures));
      }
    });
    if (data.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    try {
      final out = await _applyStrokes(widget.bytes, widget.password, data);
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Hata: $e')));
      }
    }
  }

  Widget _penModeButton(IconData icon, String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE6E1FF) : Colors.white,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(children: [
            Icon(icon, size: 18, color: selected ? const Color(0xFF6551D8) : Colors.black87),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? const Color(0xFF6551D8) : Colors.black87)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _raster;
    final currentStrokes = _pageStrokes[_currentPage] ?? [];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Kalem - Sayfa ${_currentPage + 1} / $_totalPages'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: _draw ? 'Yakınlaştırma moduna geç' : 'Çizim moduna geç',
            icon: Icon(_draw ? Icons.zoom_in : Icons.edit),
            onPressed: () => setState(() {
              _draw = !_draw;
              _current = null;
              _ptr = null;
            }),
          ),
          IconButton(
            icon: const Icon(Icons.undo),
            onPressed: currentStrokes.isEmpty
                ? null
                : () => setState(() {
                      currentStrokes.removeLast();
                      _inkVersion++;
                    }),
          ),
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _busy ? null : _saveAll,
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : r == null || _busy
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Container(
                      color: const Color(0xFFF7F7FC),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Önceki sayfa',
                                onPressed: _currentPage > 0 && !_busy ? () {
                                  setState(() => _currentPage--);
                                  _loadPage(_currentPage);
                                } : null,
                                icon: const Icon(Icons.chevron_left),
                              ),
                              Expanded(
                                child: Text('Sayfa ${_currentPage + 1} / $_totalPages',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                              IconButton(
                                tooltip: 'Sonraki sayfa',
                                onPressed: _currentPage < _totalPages - 1 && !_busy ? () {
                                  setState(() => _currentPage++);
                                  _loadPage(_currentPage);
                                } : null,
                                icon: const Icon(Icons.chevron_right),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              _penModeButton(Icons.edit_rounded, 'Kalem', _draw && _tool == 0, () => setState(() { _draw = true; _tool = 0; })),
                              _penModeButton(Icons.highlight_rounded, 'Fosforlu', _draw && _tool == 1, () => setState(() { _draw = true; _tool = 1; })),
                              _penModeButton(Icons.auto_fix_off_rounded, 'Silgi', _draw && _tool == 2, () => setState(() { _draw = true; _tool = 2; })),
                              _penModeButton(Icons.pan_tool_alt_rounded, 'Gezin', !_draw, () => setState(() { _draw = false; _current = null; _ptr = null; })),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Geri al',
                                onPressed: currentStrokes.isEmpty ? null : () => setState(() { currentStrokes.removeLast(); _inkVersion++; }),
                                icon: const Icon(Icons.undo_rounded),
                              ),
                              IconButton(
                                tooltip: 'Temizle',
                                onPressed: currentStrokes.isEmpty ? null : () => setState(() { currentStrokes.clear(); _inkVersion++; }),
                                icon: const Icon(Icons.delete_outline_rounded),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              for (final c in const [Colors.black, Color(0xFF2875E8), Color(0xFFE04444), Color(0xFFFF9638), Color(0xFFF2C43D), Color(0xFF38A169), Color(0xFF8A48B8), Color(0xFFE56AA7)])
                                GestureDetector(
                                  onTap: () => setState(() => _color = c),
                                  child: Container(
                                    width: 27, height: 27,
                                    margin: const EdgeInsets.only(right: 8),
                                    decoration: BoxDecoration(
                                      color: c, shape: BoxShape.circle,
                                      border: Border.all(color: _color == c ? const Color(0xFF7662E8) : Colors.white, width: _color == c ? 3 : 1),
                                    ),
                                  ),
                                ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Özel renk',
                                onPressed: () async {
                                  final picked = await showDialog<Color>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Renk seç'),
                                      content: Wrap(spacing: 10, runSpacing: 10, children: [
                                        for (final c in Colors.primaries.take(18))
                                          InkWell(onTap: () => Navigator.pop(ctx, c), child: CircleAvatar(backgroundColor: c, radius: 15)),
                                      ]),
                                    ),
                                  );
                                  if (picked != null) setState(() => _color = picked);
                                },
                                icon: const Icon(Icons.add_circle_outline_rounded),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const Icon(Icons.line_weight_rounded, size: 18),
                              Expanded(child: Slider(
                                value: _width.clamp(1.0, 18.0),
                                min: 1, max: 18, divisions: 34,
                                onChanged: (v) => setState(() => _width = v),
                              )),
                              SizedBox(width: 54, child: Text('${_width.toStringAsFixed(1)} px', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                          Row(
                            children: [
                              const Icon(Icons.opacity_rounded, size: 18),
                              Expanded(child: Slider(
                                value: _opacity, min: 0.1, max: 1, divisions: 18,
                                onChanged: (v) => setState(() => _opacity = v),
                              )),
                              SizedBox(width: 48, child: Text('${(_opacity * 100).round()}%', textAlign: TextAlign.end, style: const TextStyle(fontSize: 12))),
                            ],
                          ),
                          const Divider(height: 20),
                          Row(children: [
                            Expanded(child: Row(children: [
                              const Icon(Icons.touch_app_outlined, size: 18),
                              const SizedBox(width: 6),
                              const Expanded(child: Text('Basınç hassasiyeti', style: TextStyle(fontSize: 12))),
                              Switch.adaptive(value: _pressure, onChanged: (v) => setState(() => _pressure = v)),
                            ])),
                            const SizedBox(width: 8),
                            Expanded(child: Row(children: [
                              const Icon(Icons.waves_rounded, size: 18),
                              const SizedBox(width: 6),
                              const Expanded(child: Text('Çizgi yumuşatma', style: TextStyle(fontSize: 12))),
                              Switch.adaptive(value: _smooth, onChanged: (v) => setState(() => _smooth = v)),
                            ])),
                          ]),
                        ],
                      ),
                    ),
                    Expanded(
                      child: InteractiveViewer(
                        panEnabled: !_draw,
                        scaleEnabled: !_draw,
                        minScale: 1.0,
                        maxScale: 5.0,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: r.w / r.h,
                            child: LayoutBuilder(
                              builder: (ctx, c) {
                                final size = c.biggest;
                                return Listener(
                                  behavior: HitTestBehavior.opaque,
                                  onPointerDown: (e) => _down(e, size),
                                  onPointerMove: (e) => _move(e, size),
                                  onPointerUp: _up,
                                  onPointerCancel: _cancel,
                                  child: Container(
                                    color: Colors.white,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        RepaintBoundary(
                                          child: Image.memory(
                                            r.png,
                                            fit: BoxFit.fill,
                                            gaplessPlayback: true,
                                            filterQuality: FilterQuality.low,
                                          ),
                                        ),
                                        RepaintBoundary(
                                          child: CustomPaint(
                                            painter: _InkPainter(currentStrokes, _inkVersion, _smooth),
                                          ),
                                        ),
                                        CustomPaint(
                                          painter: _LiveInkPainter(() => _current, _tick, _smooth),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

class _Ln {
  final Rect bounds;
  final String text;
  final double fontSize;
  final String fontName;
  _Ln(this.bounds, this.text, this.fontSize, this.fontName);
}

class _LinesPainter extends CustomPainter {
  final List<_Ln> lines;
  final Size pageSize;
  _LinesPainter(this.lines, this.pageSize);

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / pageSize.width;
    final sy = size.height / pageSize.height;
    final fill = Paint()..color = const Color(0x221E88E5);
    final stroke = Paint()
      ..color = const Color(0x881E88E5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final l in lines) {
      final r = Rect.fromLTRB(l.bounds.left * sx, l.bounds.top * sy, l.bounds.right * sx, l.bounds.bottom * sy);
      canvas.drawRect(r, fill);
      canvas.drawRect(r, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _LinesPainter oldDelegate) => true;
}

class TextFixScreen extends StatefulWidget {
  final Uint8List bytes;
  final int initialPageIndex;
  final String? password;

  const TextFixScreen({
    super.key,
    required this.bytes,
    required this.initialPageIndex,
    this.password,
  });

  @override
  State<TextFixScreen> createState() => _TextFixScreenState();
}

class _TextFixScreenState extends State<TextFixScreen> {
  late Uint8List _bytes;
  late int _currentPage;
  int _totalPages = 1;
  bool _changed = false;
  bool _busy = true;
  String? _error;
  _Raster? _raster;
  Size _pageSize = const Size(1, 1);
  List<_Ln> _lines = [];
  Uint8List? _ttf;
  bool _ttfTried = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.bytes;
    _currentPage = widget.initialPageIndex;
    _loadPageData(_currentPage);
  }

  Future<void> _loadPageData(int idx) async {
    setState(() {
      _busy = true;
      _raster = null;
      _error = null;
    });
    try {
      final ex = await _extractLines(_bytes, idx, widget.password);
      final lines = <_Ln>[
        for (final l in ex.lines)
          _Ln(Rect.fromLTRB(l.$1, l.$2, l.$3, l.$4), l.$5, l.$6, l.$7),
      ];
      final r = await _rasterPageFast(
        _bytes,
        idx,
        password: widget.password,
        onTotal: (t) {
          if (mounted && t != _totalPages) setState(() => _totalPages = t);
        },
      );
      if (mounted) {
        setState(() {
          _pageSize = Size(ex.w, ex.h);
          _lines = lines;
          _raster = r;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _busy = false;
        });
      }
    }
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _onTap(Offset local, Size canvas) async {
    if (_busy) return;
    final px = local.dx / canvas.width * _pageSize.width;
    final py = local.dy / canvas.height * _pageSize.height;
    _Ln? hit;
    double best = double.infinity;
    for (final l in _lines) {
      final r = l.bounds.inflate(4);
      if (r.contains(Offset(px, py))) {
        final area = r.width * r.height;
        if (area < best) {
          best = area;
          hit = l;
        }
      }
    }
    if (hit == null) {
      _snack('Yazı bulunamadı.');
      return;
    }

    final ctrl = TextEditingController(text: hit.text);
    double chosenSize = hit.fontSize > 4 ? hit.fontSize : 12.0;
    bool isBold = hit.fontName.toLowerCase().contains('bold');
    bool isItalic = hit.fontName.toLowerCase().contains('italic');

    final result = await showDialog<({String text, double size, bool bold, bool italic})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Yazıyı Düzenle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLines: 3,
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
              Slider(
                min: 8,
                max: 32,
                value: chosenSize,
                onChanged: (v) => setDlgState(() => chosenSize = v),
              ),
              Row(
                children: [
                  Checkbox(value: isBold, onChanged: (v) => setDlgState(() => isBold = v ?? false)),
                  const Text('Kalın'),
                  Checkbox(value: isItalic, onChanged: (v) => setDlgState(() => isItalic = v ?? false)),
                  const Text('İtalik'),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                (text: ctrl.text, size: chosenSize, bold: isBold, italic: isItalic),
              ),
              child: const Text('Uygula'),
            ),
          ],
        ),
      ),
    );

    if (result == null) return;
    await _apply(hit, result.text, result.size, result.bold, result.italic);
  }

  Future<void> _ensureFont() async {
    if (_ttfTried) return;
    _ttfTried = true;
    try {
      final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _ttf = data.buffer.asUint8List();
    } catch (_) {
      _ttf = null;
    }
  }

  static String _ascii(String t) {
    const map = {'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ı': 'i', 'İ': 'I'};
    final b = StringBuffer();
    for (final rune in t.runes) {
      final ch = String.fromCharCode(rune);
      if (map.containsKey(ch)) {
        b.write(map[ch]);
      } else if (rune <= 255) {
        b.write(ch);
      } else {
        b.write('?');
      }
    }
    return b.toString();
  }

  sfpdf.PdfFontStyle _getStyle(bool bold, bool italic) {
    if (bold && italic) return sfpdf.PdfFontStyle.bold;
    if (bold) return sfpdf.PdfFontStyle.bold;
    if (italic) return sfpdf.PdfFontStyle.italic;
    return sfpdf.PdfFontStyle.regular;
  }

  Future<void> _apply(_Ln ln, String text, double size, bool bold, bool italic) async {
    setState(() => _busy = true);
    try {
      await _ensureFont();
      final doc = sfpdf.PdfDocument(inputBytes: _bytes, password: widget.password);
      final page = doc.pages[_currentPage];
      final g = page.graphics;
      g.drawRectangle(
        brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255)),
        bounds: ln.bounds.inflate(1.5),
      );

      final style = _getStyle(bold, italic);
      sfpdf.PdfFont font = (_ttf != null)
          ? sfpdf.PdfTrueTypeFont(_ttf!, size, style: style)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size, style: style);

      final shown = (font is sfpdf.PdfTrueTypeFont) ? text : _ascii(text);
      if (shown.trim().isNotEmpty) {
        g.drawString(
          shown,
          font,
          brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0)),
          bounds: Rect.fromLTWH(
            ln.bounds.left,
            ln.bounds.top,
            math.max(ln.bounds.width, page.size.width - ln.bounds.left - 8),
            ln.bounds.height * 4,
          ),
        );
      }

      final out = Uint8List.fromList(await doc.save());
      doc.dispose();
      _bytes = out;
      _changed = true;
      await _loadPageData(_currentPage);
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      _snack('Hata: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _raster;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Yazı Düzelt - Sayfa ${_currentPage + 1} / $_totalPages'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            onPressed: _busy ? null : () => Navigator.pop(context, _changed ? _bytes : null),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Container(
                      color: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _currentPage > 0 && !_busy
                                ? () {
                                    setState(() => _currentPage--);
                                    _loadPageData(_currentPage);
                                  }
                                : null,
                            icon: const Icon(Icons.chevron_left),
                            label: const Text('Önceki'),
                          ),
                          Text('Sayfa ${_currentPage + 1}',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                          TextButton.icon(
                            onPressed: _currentPage < _totalPages - 1 && !_busy
                                ? () {
                                    setState(() => _currentPage++);
                                    _loadPageData(_currentPage);
                                  }
                                : null,
                            icon: const Icon(Icons.chevron_right),
                            label: const Text('Sonraki'),
                            style: TextButton.styleFrom(iconAlignment: IconAlignment.end),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 5.0,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: r.w / r.h,
                            child: LayoutBuilder(
                              builder: (ctx, c) {
                                final size = c.biggest;
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapUp: (d) => _onTap(d.localPosition, size),
                                  child: Container(
                                    color: Colors.white,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.memory(r.png, fit: BoxFit.fill, gaplessPlayback: true),
                                        CustomPaint(painter: _LinesPainter(_lines, _pageSize)),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
