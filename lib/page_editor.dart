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

Future<_Raster> _rasterPageFast(Uint8List bytes, int pageIndex, {String? password}) async {
  final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
  final singleDoc = sfpdf.PdfDocument();
  try {
    final sp = doc.pages[pageIndex];
    if (sp.rotation != sfpdf.PdfPageRotateAngle.rotateAngle0) {
      // Dönen sayfaları da desteklemesi için şimdilik esnetiyoruz
    }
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

    final singleBytes = Uint8List.fromList(await singleDoc.save());
    await for (final r in Printing.raster(singleBytes, pages: [0], dpi: 96)) {
      final png = await r.toPng();
      return _Raster(png, r.width, r.height);
    }
  } finally {
    doc.dispose();
    singleDoc.dispose();
  }
  throw Exception('Sayfa görüntüsü oluşturulamadı.');
}

sfpdf.PdfColor _toPdf(Color c) => sfpdf.PdfColor(
      (c.r * 255).round(),
      (c.g * 255).round(),
      (c.b * 255).round(),
    );

// ===================== KALEM (SERBEST ÇİZİM + ZOOM) =====================

class _Stroke {
  final List<Offset> pts;
  final Color color;
  final double widthFrac;
  _Stroke(this.pts, this.color, this.widthFrac);
}

class _InkPainter extends CustomPainter {
  final List<_Stroke> strokes;
  final _Stroke? current;
  _InkPainter(this.strokes, this.current);

  @override
  void paint(Canvas canvas, Size size) {
    final all = [...strokes, if (current != null) current!];
    for (final s in all) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.widthFrac * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.pts.length == 1) {
        final p = Offset(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
        canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = s.color);
        continue;
      }
      final path = Path()..moveTo(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
      for (int i = 1; i < s.pts.length; i++) {
        path.lineTo(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _InkPainter oldDelegate) => true;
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
  
  // Her sayfanın kendi çizimleri tutulur: { pageIndex: [strokes] }
  final Map<int, List<_Stroke>> _pageStrokes = {};
  _Stroke? _current;
  Color _color = Colors.black;
  double _width = 3;
  bool _busy = false;

  static const List<Color> _palette = [
    Colors.black,
    Color(0xFF1565C0),
    Color(0xFFC62828),
    Color(0xFF2E7D32),
    Color(0xFFEF6C00),
  ];

  @override
  void initState() {
    super.initState();
    _currentPage = widget.initialPageIndex;
    _loadDocInfo();
    _loadPage(_currentPage);
  }

  Future<void> _loadDocInfo() async {
    try {
      final doc = sfpdf.PdfDocument(inputBytes: widget.bytes, password: widget.password);
      _totalPages = doc.pages.count;
      doc.dispose();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _loadPage(int idx) async {
    setState(() { _busy = true; _raster = null; _error = null; });
    try {
      final r = await _rasterPageFast(widget.bytes, idx, password: widget.password);
      if (mounted) setState(() { _raster = r; _busy = false; });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _busy = false; });
    }
  }

  Offset _norm(Offset p, Size size) => Offset(
        (p.dx / size.width).clamp(0.0, 1.0),
        (p.dy / size.height).clamp(0.0, 1.0),
      );

  Future<void> _saveAll() async {
    setState(() => _busy = true);
    try {
      final doc = sfpdf.PdfDocument(inputBytes: widget.bytes, password: widget.password);
      
      _pageStrokes.forEach((pIdx, strokes) {
        if (strokes.isEmpty || pIdx >= doc.pages.count) return;
        final page = doc.pages[pIdx];
        final g = page.graphics;
        final pw = page.size.width;
        final ph = page.size.height;
        for (final s in strokes) {
          final pen = sfpdf.PdfPen(_toPdf(s.color), width: s.widthFrac * pw);
          pen.lineCap = sfpdf.PdfLineCap.round;
          pen.lineJoin = sfpdf.PdfLineJoin.round;
          if (s.pts.length == 1) {
            final a = Offset(s.pts[0].dx * pw, s.pts[0].dy * ph);
            g.drawLine(pen, a, a.translate(0.1, 0));
            continue;
          }
          for (int i = 1; i < s.pts.length; i++) {
            g.drawLine(
              pen,
              Offset(s.pts[i - 1].dx * pw, s.pts[i - 1].dy * ph),
              Offset(s.pts[i].dx * pw, s.pts[i].dy * ph),
            );
          }
        }
      });

      final out = Uint8List.fromList(await doc.save());
      doc.dispose();
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Kayıt hatası: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _raster;
    final currentStrokes = _pageStrokes[_currentPage] ?? [];

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Kalem - Sayfa ${_currentPage + 1} / $_totalPages'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        actions: [
          IconButton(
            tooltip: 'Geri al',
            icon: const Icon(Icons.undo),
            onPressed: currentStrokes.isEmpty ? null : () => setState(() => currentStrokes.removeLast()),
          ),
          IconButton(
            tooltip: 'Kaydet ve Çık',
            icon: const Icon(Icons.check),
            onPressed: _busy ? null : _saveAll,
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    // SAYFA GEÇİŞ ÇUBUĞU (Acrobat Tarzı Üst Şerit)
                    Container(
                      color: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _currentPage > 0 && !_busy
                                ? () { setState(() => _currentPage--); _loadPage(_currentPage); }
                                : null,
                            icon: const Icon(Icons.chevron_left),
                            label: const Text('Önceki'),
                          ),
                          Text('Sayfa ${_currentPage + 1}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          TextButton.icon(
                            onPressed: _currentPage < _totalPages - 1 && !_busy
                                ? () { setState(() => _currentPage++); _loadPage(_currentPage); }
                                : null,
                            icon: const Icon(Icons.chevron_right),
                            label: const Text('Sonraki'),
                            style: TextButton.styleFrom(iconAlignment: IconAlignment.end),
                          ),
                        ],
                      ),
                    ),
                    // İKİ PARMAKLA BÜYÜTME (InteractiveViewer) DESTEKLİ ÇİZİM ALANI
                    Expanded(
                      child: Stack(
                        children: [
                          InteractiveViewer(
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
                                      onPointerDown: (e) {
                                        setState(() {
                                          _current = _Stroke([_norm(e.localPosition, size)], _color, _width / size.width);
                                        });
                                      },
                                      onPointerMove: (e) {
                                        if (_current == null) return;
                                        setState(() {
                                          _current!.pts.add(_norm(e.localPosition, size));
                                        });
                                      },
                                      onPointerUp: (e) {
                                        if (_current == null) return;
                                        setState(() {
                                          _pageStrokes.putIfAbsent(_currentPage, () => []).add(_current!);
                                          _current = null;
                                        });
                                      },
                                      child: Container(
                                        color: Colors.white,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            Image.memory(r.png, fit: BoxFit.fill),
                                            CustomPaint(painter: _InkPainter(currentStrokes, _current)),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                          if (_busy)
                            Container(color: Colors.black26, child: const Center(child: CircularProgressIndicator())),
                        ],
                      ),
                    ),
                    // ALT KONTROL PANELİ
                    SafeArea(
                      top: false,
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: [
                                for (final c in _palette)
                                  GestureDetector(
                                    onTap: () => setState(() => _color = c),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: c,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _color == c ? Colors.amber : Colors.grey.shade400,
                                          width: _color == c ? 3 : 1,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            Row(
                              children: [
                                const Text('Kalınlık'),
                                Expanded(
                                  child: Slider(min: 1, max: 14, value: _width, onChanged: (v) => setState(() => _width = v)),
                                ),
                                TextButton(
                                  onPressed: currentStrokes.isEmpty ? null : () => setState(() => currentStrokes.clear()),
                                  child: const Text('Temizle'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ===================== YAZI DÜZELT (TÜM SAYFALAR + ZOOM + FONT STİLİ) =====================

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
      final r = Rect.fromLTRB(
        l.bounds.left * sx,
        l.bounds.top * sy,
        l.bounds.right * sx,
        l.bounds.bottom * sy,
      );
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
    _loadDocInfo();
    _loadPageData(_currentPage);
  }

  Future<void> _loadDocInfo() async {
    try {
      final doc = sfpdf.PdfDocument(inputBytes: _bytes, password: widget.password);
      _totalPages = doc.pages.count;
      doc.dispose();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _loadPageData(int idx) async {
    setState(() { _busy = true; _raster = null; _error = null; });
    try {
      final doc = sfpdf.PdfDocument(inputBytes: _bytes, password: widget.password);
      final page = doc.pages[idx];
      final size = page.size;
      final raw = sfpdf.PdfTextExtractor(doc).extractTextLines(
        startPageIndex: idx,
        endPageIndex: idx,
      );
      final lines = <_Ln>[];
      for (final l in raw) {
        if (l.text.trim().isEmpty) continue;
        lines.add(_Ln(l.bounds, l.text, l.fontSize, l.fontName));
      }
      doc.dispose();

      final r = await _rasterPageFast(_bytes, idx, password: widget.password);
      if (mounted) {
        setState(() {
          _pageSize = Size(size.width, size.height);
          _lines = lines;
          _raster = r;
          _busy = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() { _error = '$e'; _busy = false; });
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
      _snack('Bu alanda düzenlenebilir yazı algılanamadı.');
      return;
    }

    // GELİŞMİŞ FONT & METİN DÜZENLEME DİYALOGU
    final ctrl = TextEditingController(text: hit.text);
    double chosenSize = hit.fontSize > 4 ? hit.fontSize : 12.0;
    bool isBold = hit.fontName.toLowerCase().contains('bold');
    bool isItalic = hit.fontName.toLowerCase().contains('italic');

    final result = await showDialog<({String text, double size, bool bold, bool italic})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: const Text('Yazıyı ve Fontu Düzenle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Yeni Metin'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text('Boyut: '),
                    Expanded(
                      child: Slider(
                        min: 8,
                        max: 32,
                        value: chosenSize,
                        onChanged: (v) => setDlgState(() => chosenSize = v),
                      ),
                    ),
                    Text('${chosenSize.round()}'),
                  ],
                ),
                Row(
                  children: [
                    Checkbox(value: isBold, onChanged: (v) => setDlgState(() => isBold = v ?? false)),
                    const Text('Kalın (Bold)'),
                    const SizedBox(width: 12),
                    Checkbox(value: isItalic, onChanged: (v) => setDlgState(() => isItalic = v ?? false)),
                    const Text('İtalik'),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, (text: ctrl.text, size: chosenSize, bold: isBold, italic: isItalic)),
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
    if (bold && italic) return sfpdf.PdfFontStyle.boldItalic;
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
      
      // Eski yazıyı beyaz kutu ile sil
      g.drawRectangle(
        brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255)),
        bounds: ln.bounds.inflate(1.5),
      );

      final style = _getStyle(bold, italic);
      sfpdf.PdfFont font;
      final needsUnicode = text.runes.any((r) => r > 255);
      if (needsUnicode && _ttf != null) {
        font = sfpdf.PdfTrueTypeFont(_ttf!, size, style: style);
      } else {
        font = sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size, style: style);
      }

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
      _snack('Düzeltme hatası: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _raster;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text('Yazı Düzelt - Sayfa ${_currentPage + 1} / $_totalPages'),
        leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        actions: [
          IconButton(
            tooltip: 'Tamam',
            icon: const Icon(Icons.check),
            onPressed: _busy ? null : () => Navigator.pop(context, _changed ? _bytes : null),
          ),
        ],
      ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
          : r == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    // SAYFA GEÇİŞ ÇUBUĞU
                    Container(
                      color: Colors.grey.shade100,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton.icon(
                            onPressed: _currentPage > 0 && !_busy
                                ? () { setState(() => _currentPage--); _loadPageData(_currentPage); }
                                : null,
                            icon: const Icon(Icons.chevron_left),
                            label: const Text('Önceki'),
                          ),
                          Text('Sayfa ${_currentPage + 1}', style: const TextStyle(fontWeight: FontWeight.bold)),
                          TextButton.icon(
                            onPressed: _currentPage < _totalPages - 1 && !_busy
                                ? () { setState(() => _currentPage++); _loadPageData(_currentPage); }
                                : null,
                            icon: const Icon(Icons.chevron_right),
                            label: const Text('Sonraki'),
                            style: TextButton.styleFrom(iconAlignment: IconAlignment.end),
                          ),
                        ],
                      ),
                    ),
                    // İKİ PARMAKLA ZOOM & PAN DESTEKLİ ALAN
                    Expanded(
                      child: Stack(
                        children: [
                          InteractiveViewer(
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
                                            Image.memory(r.png, fit: BoxFit.fill),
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
                          if (_busy)
                            Container(color: Colors.black26, child: const Center(child: CircularProgressIndicator())),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}
