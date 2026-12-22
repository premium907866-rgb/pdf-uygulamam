import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, HapticFeedback;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Sayfaya istedigin kadar yapiskan not (post-it) ekle: surukle, iki parmakla buyut/kucult,
// dokunup duzenle/sil. Kaydedince hepsi sayfaya islenir.
class StickyNote {
  // Not eklenmis PDF baytlari doner (iptalde null).
  static Future<Uint8List?> make(BuildContext context, File file, int page) async {
    final bytes = await file.readAsBytes();
    if (!context.mounted) return null;
    return Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => _NoteEditor(bytes: bytes, page: page)),
    );
  }
}

const _colors = [
  Color(0xFFFFF59D), // sari
  Color(0xFFFFFFFF), // beyaz
  Color(0xFFF5DEB3), // bej
  Color(0xFFF8BBD0), // pembe
  Color(0xFFC8E6C9), // yesil
  Color(0xFFBBDEFB), // mavi
  Color(0xFFFFCC80), // turuncu
  Color(0xFFD1C4E9), // mor
  Color(0xFFE0E0E0), // gri
];
const _colorNames = ['Sarı', 'Beyaz', 'Bej', 'Pembe', 'Yeşil', 'Mavi', 'Turuncu', 'Mor', 'Gri'];

class _N {
  String text;
  int ci;
  double fx; // sol kenar / sayfa genisligi
  double fy; // ust kenar / sayfa yuksekligi
  double s; // kenar / sayfa genisligi
  _N(this.text, this.ci, this.fx, this.fy, this.s);
}

class _Edit {
  final String text;
  final int ci;
  final bool delete;
  _Edit(this.text, this.ci, this.delete);
}

class _NoteEditor extends StatefulWidget {
  final Uint8List bytes;
  final int page;
  const _NoteEditor({required this.bytes, required this.page});

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  Uint8List? _img;
  double _ratio = 1.4; // yukseklik / genislik
  String? _error;
  bool _saving = false;
  final List<_N> _notes = [];
  final _tc = TransformationController();
  double _startS = 0.3;

  @override
  void initState() {
    super.initState();
    _renderPage();
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Future<void> _renderPage() async {
    try {
      var idx = widget.page - 1;
      if (idx < 0) idx = 0;
      await for (final r in Printing.raster(widget.bytes, pages: [idx], dpi: 110)) {
        final png = await r.toPng();
        if (!mounted) return;
        setState(() {
          _img = png;
          _ratio = r.height / r.width;
        });
        break;
      }
      if (_img == null && mounted) setState(() => _error = 'Sayfa görüntüsü alınamadı.');
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<_Edit?> _dialog({_N? n}) {
    final t = TextEditingController(text: n?.text ?? '');
    var ci = n?.ci ?? 0;
    return showDialog<_Edit>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          title: Text(n == null ? 'Yeni not' : 'Notu düzenle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: t,
                  maxLines: 5,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Notunu yaz',
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(18)),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < _colors.length; i++)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setS(() => ci = i);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          width: ci == i ? 42 : 34,
                          height: ci == i ? 42 : 34,
                          decoration: BoxDecoration(
                            color: _colors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: ci == i ? const Color(0xFF2F7BFF) : Colors.white24,
                              width: ci == i ? 3 : 1,
                            ),
                          ),
                          child: ci == i
                              ? const Icon(Icons.check, size: 18, color: Colors.black87)
                              : null,
                        ),
                      ),
                  ],
                ),
                Text(_colorNames[ci], style: Theme.of(ctx).textTheme.bodySmall),
              ],
            ),
          ),
          actions: [
            if (n != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, _Edit('', ci, true)),
                child: const Text('Sil', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () {
                if (t.text.trim().isEmpty) return;
                Navigator.pop(ctx, _Edit(t.text.trim(), ci, false));
              },
              child: const Text('Tamam'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _add() async {
    final e = await _dialog();
    if (e == null || e.delete) return;
    // eklenen notlar ust uste binmesin diye hafif kaydirilir
    final k = _notes.length % 5;
    setState(() => _notes.add(_N(e.text, e.ci, 0.3 + k * 0.04, 0.25 + k * 0.04 / _ratio * 1.4, 0.34)));
  }

  Future<void> _edit(_N n) async {
    final e = await _dialog(n: n);
    if (e == null) return;
    setState(() {
      if (e.delete) {
        _notes.remove(n);
      } else {
        n.text = e.text;
        n.ci = e.ci;
      }
    });
  }

  Future<void> _save() async {
    if (_notes.isEmpty) {
      Navigator.pop(context);
      return;
    }
    setState(() => _saving = true);
    try {
      Uint8List? fontBytes;
      try {
        final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        fontBytes = d.buffer.asUint8List();
      } catch (_) {}
      final doc = sf.PdfDocument(inputBytes: widget.bytes);
      try {
        final idx = (widget.page - 1).clamp(0, doc.pages.count - 1);
        final pg = doc.pages[idx];
        final pw = pg.size.width;
        final ph = pg.size.height;
        final g = pg.graphics;
        for (final n in _notes) {
          final side = n.s * pw;
          final x = n.fx * pw;
          final y = n.fy * ph;
          g.save();
          g.setTransparency(0.22);
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
            bounds: Rect.fromLTWH(x + 3, y + 3, side, side),
          );
          g.restore();
          final c = _colors[n.ci];
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(c.red, c.green, c.blue)),
            pen: sf.PdfPen(sf.PdfColor(150, 150, 150), width: 0.5),
            bounds: Rect.fromLTWH(x, y, side, side),
          );
          final fs = (side * 0.095).clamp(7.0, 22.0);
          final dynamic font = (fontBytes != null && fontBytes.isNotEmpty)
              ? sf.PdfTrueTypeFont(fontBytes, fs)
              : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fs);
          g.drawString(
            n.text,
            font as sf.PdfFont,
            brush: sf.PdfSolidBrush(sf.PdfColor(30, 30, 30)),
            bounds: Rect.fromLTWH(x + 6, y + 6, side - 12, side - 12),
          );
        }
        final out = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        Navigator.pop(context, out);
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('Kaydedilemedi: $e')),
      );
    }
  }

  Widget _noteWidget(_N n, double w, double h) {
    final side = n.s * w;
    return Positioned(
      left: n.fx * w,
      top: n.fy * h,
      width: side,
      height: side,
      child: GestureDetector(
        onTap: () => _edit(n),
        onScaleStart: (_) => _startS = n.s,
        onScaleUpdate: (d) {
          final z = _tc.value.getMaxScaleOnAxis();
          setState(() {
            n.fx += d.focalPointDelta.dx / z / w;
            n.fy += d.focalPointDelta.dy / z / h;
            if (d.pointerCount >= 2) {
              n.s = (_startS * d.scale).clamp(0.08, 0.9);
            }
          });
        },
        child: Container(
          padding: EdgeInsets.all(side * 0.05),
          decoration: BoxDecoration(
            color: _colors[n.ci],
            border: Border.all(color: Colors.black26, width: 0.6),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 12, offset: const Offset(0, 5)),
            ],
          ),
          child: ClipRect(
            child: Text(
              n.text,
              style: TextStyle(
                color: const Color(0xFF1E1E1E),
                fontSize: (side * 0.095).clamp(6.0, 40.0),
                height: 1.15,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Sayfa ${widget.page} – Yapışkan Not'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Kaydediliyor…' : 'Kaydet'),
          ),
        ],
      ),
      floatingActionButton: _img == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              icon: const Icon(Icons.sticky_note_2),
              label: const Text('Not ekle'),
            ),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
          : _img == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text(
                        'Notu sürükleyerek taşı, iki parmakla büyüt/küçült, dokunarak düzenle/sil.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (ctx, cons) {
                          final w = cons.maxWidth;
                          final h = w * _ratio;
                          return InteractiveViewer(
                            transformationController: _tc,
                            minScale: 1,
                            maxScale: 4,
                            constrained: false,
                            child: SizedBox(
                              width: w,
                              height: h,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Positioned.fill(
                                    child: Image.memory(_img!, fit: BoxFit.fill),
                                  ),
                                  for (final n in _notes) _noteWidget(n, w, h),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
