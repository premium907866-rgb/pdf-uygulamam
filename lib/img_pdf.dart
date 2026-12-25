import 'page_copy.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Resimlerden PDF: sayfa boyutu, yon, sigdir/doldur, kenar boslugu, sayfa basina resim, siralama, dondurme.
class ImgPdf {
  static Future<Uint8List?> edit(BuildContext context, List<Uint8List> images) {
    return Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => _ImgPdfScreen(images)),
    );
  }
}

class _Img {
  Uint8List b;
  final int id;
  _Img(this.b, this.id);
}

class _ImgPdfScreen extends StatefulWidget {
  final List<Uint8List> images;
  const _ImgPdfScreen(this.images);

  @override
  State<_ImgPdfScreen> createState() => _ImgPdfScreenState();
}

class _ImgPdfScreenState extends State<_ImgPdfScreen> {
  final List<_Img> _imgs = [];
  int _nextId = 0;
  int _size = 0; // 0 A4, 1 Letter, 2 A5, 3 Resim boyutu
  bool _land = false;
  int _fit = 0; // 0 sigdir, 1 doldur
  int _per = 1;
  double _margin = 12;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final b in widget.images) {
      _imgs.add(_Img(b, _nextId++));
    }
  }

  Size _pageSize() {
    const base = [Size(595.28, 841.89), Size(612, 792), Size(419.53, 595.28)];
    final s = base[_size.clamp(0, 2)];
    return _land ? Size(s.height, s.width) : s;
  }

  List<Rect> _cells(double w, double h, int per, double m) {
    final inner = Rect.fromLTWH(m, m, w - 2 * m, h - 2 * m);
    const g = 8.0;
    if (per == 1) return [inner];
    if (per == 2) {
      if (h >= w) {
        final ch = (inner.height - g) / 2;
        return [
          Rect.fromLTWH(inner.left, inner.top, inner.width, ch),
          Rect.fromLTWH(inner.left, inner.top + ch + g, inner.width, ch),
        ];
      }
      final cw = (inner.width - g) / 2;
      return [
        Rect.fromLTWH(inner.left, inner.top, cw, inner.height),
        Rect.fromLTWH(inner.left + cw + g, inner.top, cw, inner.height),
      ];
    }
    final cw = (inner.width - g) / 2;
    final ch = (inner.height - g) / 2;
    return [
      for (var r = 0; r < 2; r++)
        for (var c = 0; c < 2; c++)
          Rect.fromLTWH(inner.left + c * (cw + g), inner.top + r * (ch + g), cw, ch),
    ];
  }

  Future<Uint8List> _rot(Uint8List b) async {
    final codec = await ui.instantiateImageCodec(b);
    final fi = await codec.getNextFrame();
    final im = fi.image;
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.translate(im.height.toDouble(), 0);
    cv.rotate(math.pi / 2);
    cv.drawImage(im, Offset.zero, Paint());
    final out = await rec.endRecording().toImage(im.height, im.width);
    final d = await out.toByteData(format: ui.ImageByteFormat.png);
    return d!.buffer.asUint8List();
  }

  Future<void> _addMore() async {
    try {
      final list = await ImagePicker().pickMultiImage(imageQuality: 92);
      for (final x in list) {
        _imgs.add(_Img(await x.readAsBytes(), _nextId++));
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _draw(sf.PdfPage page, sf.PdfBitmap b, Rect cell) {
    final iw = b.width.toDouble();
    final ih = b.height.toDouble();
    if (iw <= 0 || ih <= 0) return;
    var fill = _fit == 1;
    final s = fill
        ? math.max(cell.width / iw, cell.height / ih)
        : math.min(cell.width / iw, cell.height / ih);
    final dw = iw * s;
    final dh = ih * s;
    final r = Rect.fromLTWH(
      cell.left + (cell.width - dw) / 2,
      cell.top + (cell.height - dh) / 2,
      dw,
      dh,
    );
    dynamic st;
    final dynamic g = page.graphics;
    if (fill) {
      try {
        st = g.save();
        g.setClip(bounds: cell);
      } catch (_) {
        fill = false;
      }
    }
    if (!fill && _fit == 1) {
      // kirpma desteklenmiyorsa sigdir
      final s2 = math.min(cell.width / iw, cell.height / ih);
      page.graphics.drawImage(
        b,
        Rect.fromLTWH(
          cell.left + (cell.width - iw * s2) / 2,
          cell.top + (cell.height - ih * s2) / 2,
          iw * s2,
          ih * s2,
        ),
      );
      return;
    }
    page.graphics.drawImage(b, r);
    if (fill) {
      try {
        g.restore(st);
      } catch (_) {}
    }
  }

  Future<void> _make() async {
    if (_imgs.isEmpty) return;
    setState(() => _busy = true);
    try {
      final doc = sf.PdfDocument();
      try {
        doc.pageSettings.margins.all = 0;
        final per = _size == 3 ? 1 : _per;
        var i = 0;
        while (i < _imgs.length) {
          final group = _imgs.skip(i).take(per).toList();
          i += per;
          final bmps = [for (final g in group) sf.PdfBitmap(g.b)];
          Size ps;
          if (_size == 3) {
            var w = bmps.first.width * 0.75;
            var h = bmps.first.height * 0.75;
            final big = math.max(w, h);
            if (big > 1400) {
              w = w * 1400 / big;
              h = h * 1400 / big;
            }
            ps = Size(w, h);
          } else {
            ps = _pageSize();
          }
          doc.pageSettings.orientation = pageOrientation(ps);
          doc.pageSettings.size = ps;
          final page = doc.pages.add();
          final cells = _cells(ps.width, ps.height, per, _size == 3 ? 0 : _margin);
          for (var k = 0; k < bmps.length; k++) {
            _draw(page, bmps[k], cells[k]);
          }
        }
        final bytes = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        Navigator.pop(context, bytes);
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('PDF oluşturulamadı: $e')));
    }
  }

  Widget _chips(List<String> names, int sel, void Function(int) on) {
    return Wrap(
      spacing: 8,
      children: [
        for (var i = 0; i < names.length; i++)
          ChoiceChip(label: Text(names[i]), selected: sel == i, onSelected: (_) => setState(() => on(i))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final per = _size == 3 ? 1 : _per;
    final ps = _size == 3 ? const Size(595, 842) : _pageSize();
    final pages = (_imgs.length / per).ceil();
    return Scaffold(
      appBar: AppBar(title: Text('PDF Düzeni · $pages sayfa')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: SizedBox(
              height: 190,
              child: AspectRatio(
                aspectRatio: ps.width / ps.height,
                child: CustomPaint(
                  painter: _PrevPainter(_cells(ps.width, ps.height, per, _size == 3 ? 0 : _margin), ps, _imgs.length),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Sayfa boyutu'),
          _chips(const ['A4', 'Letter', 'A5', 'Resim boyutu'], _size, (i) => _size = i),
          if (_size != 3) ...[
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Yatay sayfa'),
              value: _land,
              onChanged: (v) => setState(() => _land = v),
            ),
            const Text('Yerleşim'),
            _chips(const ['Sığdır', 'Doldur (kırp)'], _fit, (i) => _fit = i),
            const SizedBox(height: 10),
            const Text('Sayfa başına resim'),
            _chips(const ['1', '2', '4'], _per == 1 ? 0 : (_per == 2 ? 1 : 2), (i) => _per = const [1, 2, 4][i]),
            const SizedBox(height: 10),
            Text('Kenar boşluğu: ${_margin.round()} pt'),
            Slider(value: _margin, min: 0, max: 48, divisions: 24, onChanged: (v) => setState(() => _margin = v)),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Resimler (${_imgs.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              TextButton.icon(onPressed: _addMore, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Ekle')),
            ],
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            onReorder: (o, n) {
              setState(() {
                if (n > o) n -= 1;
                _imgs.insert(n, _imgs.removeAt(o));
              });
            },
            children: [
              for (var i = 0; i < _imgs.length; i++)
                ListTile(
                  key: ValueKey(_imgs[i].id),
                  contentPadding: EdgeInsets.zero,
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.memory(_imgs[i].b, width: 48, height: 48, fit: BoxFit.cover, cacheWidth: 120),
                  ),
                  title: Text('Resim ${i + 1}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Döndür',
                        icon: const Icon(Icons.rotate_right),
                        onPressed: () async {
                          final nb = await _rot(_imgs[i].b);
                          if (mounted) setState(() => _imgs[i].b = nb);
                        },
                      ),
                      IconButton(
                        tooltip: 'Kaldır',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _imgs.removeAt(i)),
                      ),
                      ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || _imgs.isEmpty ? null : _make,
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(_busy ? 'Hazırlanıyor…' : 'PDF Oluştur'),
          ),
        ],
      ),
    );
  }
}

class _PrevPainter extends CustomPainter {
  final List<Rect> cells;
  final Size page;
  final int count;
  _PrevPainter(this.cells, this.page, this.count);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / page.width;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    for (var i = 0; i < cells.length; i++) {
      final c = cells[i];
      final r = Rect.fromLTWH(c.left * k, c.top * k, c.width * k, c.height * k);
      canvas.drawRect(r, Paint()..color = const Color(0xFFB0BEC5));
      final tp = TextPainter(
        text: TextSpan(text: '${i + 1}', style: const TextStyle(color: Colors.black54, fontSize: 18)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PrevPainter o) => true;
}
