import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

// Bağlantı ekleme ve düzenleme: sayfada bir alan çiz, web adresi veya sayfa numarası ver.
class LinkTool {
  static Future<void> run(BuildContext context) async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null || !context.mounted) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => LinkToolScreen(bytes: bytes, name: picked.name as String)),
    );
  }
}

class _Ln {
  final int index;
  final Rect rect; // 0..1
  final String label;
  _Ln(this.index, this.rect, this.label);
}

class LinkToolScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  const LinkToolScreen({super.key, required this.bytes, required this.name});

  @override
  State<LinkToolScreen> createState() => _LinkToolScreenState();
}

class _LinkToolScreenState extends State<LinkToolScreen> {
  late Uint8List _bytes;
  int _page = 0;
  int _count = 1;
  Uint8List? _png;
  List<_Ln> _links = [];
  Rect? _drag;
  Offset? _start;
  bool _dirty = false;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _bytes = widget.bytes;
    _reload();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  Future<void> _reload() async {
    setState(() => _busy = true);
    try {
      final doc = sfpdf.PdfDocument(inputBytes: _bytes);
      final ls = <_Ln>[];
      try {
        _count = doc.pages.count;
        if (_page >= _count) _page = _count - 1;
        final page = doc.pages[_page];
        final sz = page.size;
        final anns = page.annotations;
        for (var i = 0; i < anns.count; i++) {
          final a = anns[i];
          String? label;
          final tn = a.runtimeType.toString();
          if (tn.contains('UriAnnotation')) {
            try {
              label = (a as dynamic).uri.toString();
            } catch (_) {
              label = 'Web bağlantısı';
            }
          } else if (tn.contains('DocumentLinkAnnotation')) {
            label = 'Sayfa bağlantısı';
          }
          if (label == null) continue;
          final b = a.bounds;
          ls.add(_Ln(i, Rect.fromLTWH(b.left / sz.width, b.top / sz.height, b.width / sz.width, b.height / sz.height), label));
        }
      } finally {
        doc.dispose();
      }
      Uint8List? png;
      await for (final r in Printing.raster(_bytes, pages: [_page], dpi: 110)) {
        png = await r.toPng();
        break;
      }
      if (!mounted) return;
      setState(() {
        _links = ls;
        _png = png;
        _drag = null;
        _busy = false;
      });
    } catch (e) {
      _snack('Sayfa açılamadı: $e');
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add() async {
    final r = _drag;
    if (r == null) return;
    final urlCtrl = TextEditingController(text: 'https://');
    final pgCtrl = TextEditingController();
    var mode = 0;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Bağlantı ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Web adresi')),
                  ButtonSegment(value: 1, label: Text('Sayfa')),
                ],
                selected: {mode},
                onSelectionChanged: (s) => setS(() => mode = s.first),
              ),
              const SizedBox(height: 12),
              if (mode == 0)
                TextField(
                  controller: urlCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Adres', border: OutlineInputBorder()),
                )
              else
                TextField(
                  controller: pgCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Sayfa numarası (1 - $_count)', border: const OutlineInputBorder()),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final url = urlCtrl.text.trim();
    final pn = int.tryParse(pgCtrl.text.trim()) ?? 0;
    if (mode == 0 && (url.isEmpty || url == 'https://')) {
      _snack('Adres boş.');
      return;
    }
    if (mode == 1 && (pn < 1 || pn > _count)) {
      _snack('Geçerli bir sayfa numarası gir.');
      return;
    }
    try {
      final doc = sfpdf.PdfDocument(inputBytes: _bytes);
      try {
        final page = doc.pages[_page];
        if (page.rotation != sfpdf.PdfPageRotateAngle.rotateAngle0) {
          _snack('Döndürülmüş sayfalara bağlantı eklenemez.');
          return;
        }
        final sz = page.size;
        final b = Rect.fromLTWH(r.left * sz.width, r.top * sz.height, r.width * sz.width, r.height * sz.height);
        if (mode == 0) {
          final a = sfpdf.PdfUriAnnotation(bounds: b, uri: url);
          a.border = sfpdf.PdfAnnotationBorder(0);
          page.annotations.add(a);
        } else {
          final a = sfpdf.PdfDocumentLinkAnnotation(b, sfpdf.PdfDestination(doc.pages[pn - 1], const Offset(0, 0)));
          a.border = sfpdf.PdfAnnotationBorder(0);
          page.annotations.add(a);
        }
        _bytes = Uint8List.fromList(await doc.save());
        _dirty = true;
      } finally {
        doc.dispose();
      }
      await _reload();
    } catch (e) {
      _snack('Bağlantı eklenemedi: $e');
    }
  }

  Future<void> _remove(_Ln l) async {
    try {
      final doc = sfpdf.PdfDocument(inputBytes: _bytes);
      try {
        (doc.pages[_page] as dynamic).annotations.removeAt(l.index);
        _bytes = Uint8List.fromList(await doc.save());
        _dirty = true;
      } finally {
        doc.dispose();
      }
      await _reload();
    } catch (e) {
      _snack('Bağlantı silinemedi: $e');
    }
  }

  Future<void> _save() async {
    if (!_dirty) {
      Navigator.pop(context);
      return;
    }
    try {
      final file = await PdfService.saveBytesToLibrary(_bytes, 'Baglantili_${widget.name}');
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(initialBytes: _bytes, title: 'Baglantili_${widget.name}', sourceFile: file, displayFile: file),
        ),
      );
    } catch (e) {
      _snack('Kaydedilemedi: $e');
    }
  }

  void _go(int d) {
    final n = _page + d;
    if (n < 0 || n >= _count) return;
    _page = n;
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bağlantı ekle / düzenle'),
        actions: [
          TextButton(onPressed: _save, child: Text(_dirty ? 'Kaydet' : 'Kapat')),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(onPressed: _page > 0 ? () => _go(-1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                Text('Sayfa ${_page + 1} / $_count'),
                IconButton(onPressed: _page < _count - 1 ? () => _go(1) : null, icon: const Icon(Icons.chevron_right_rounded)),
              ],
            ),
          ),
          Expanded(
            child: _busy || _png == null
                ? const Center(child: CircularProgressIndicator())
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: LayoutBuilder(
                      builder: (ctx, box) {
                        return Center(
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: box.maxWidth,
                              child: Stack(
                                children: [
                                  Image.memory(_png!, width: box.maxWidth, fit: BoxFit.fitWidth, gaplessPlayback: true),
                                  Positioned.fill(
                                    child: LayoutBuilder(
                                      builder: (c2, b2) {
                                        final w = b2.maxWidth;
                                        final h = b2.maxHeight;
                                        Offset norm(Offset p) => Offset((p.dx / w).clamp(0.0, 1.0).toDouble(), (p.dy / h).clamp(0.0, 1.0).toDouble());
                                        return GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onPanStart: (d) {
                                            _start = norm(d.localPosition);
                                            setState(() => _drag = null);
                                          },
                                          onPanUpdate: (d) {
                                            final s = _start;
                                            if (s == null) return;
                                            setState(() => _drag = Rect.fromPoints(s, norm(d.localPosition)));
                                          },
                                          onPanEnd: (_) {
                                            final r = _drag;
                                            if (r != null && (r.width < 0.02 || r.height < 0.01)) {
                                              setState(() => _drag = null);
                                            }
                                          },
                                          child: CustomPaint(painter: _LinkPainter(_links.map((e) => e.rect).toList(), _drag, cs.primary)),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
          if (_drag != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_link_rounded), label: const Text('Bağlantı ekle')),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text('Bağlantı olacak alanı parmağınla çiz.', style: TextStyle(fontSize: 12)),
            ),
          SizedBox(
            height: 110,
            child: _links.isEmpty
                ? const Center(child: Text('Bu sayfada bağlantı yok.'))
                : ListView(
                    children: [
                      for (final l in _links)
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.link_rounded),
                          title: Text(l.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _remove(l)),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _LinkPainter extends CustomPainter {
  final List<Rect> links;
  final Rect? drag;
  final Color color;
  _LinkPainter(this.links, this.drag, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    Rect px(Rect r) => Rect.fromLTRB(r.left * size.width, r.top * size.height, r.right * size.width, r.bottom * size.height);
    final fill = Paint()..color = Colors.orange.withValues(alpha: 0.18);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = Colors.orange;
    for (final r in links) {
      canvas.drawRect(px(r), fill);
      canvas.drawRect(px(r), line);
    }
    final d = drag;
    if (d != null) {
      canvas.drawRect(px(d), Paint()..color = color.withValues(alpha: 0.2));
      canvas.drawRect(
        px(d),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LinkPainter old) => true;
}
