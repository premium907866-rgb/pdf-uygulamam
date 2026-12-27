import 'page_copy.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// PDF'e resim ekle / degistir: galeri-kamera-dosyadan resim sec, sayfada tasi, iki parmakla buyut-dondur.
// 'Altini beyazla kapat' acikken sayfadaki eski resmin/alanin ustu kapatilir (resim degistirme).
// Sonuc: degistirilmis PDF baytlari (Navigator.pop) ya da null.
class ImagePlaceScreen extends StatefulWidget {
  final Uint8List bytes;
  final int pageIndex;
  // Doluysa imza modu: hazir imza sayfaya yerlestirilir, sayfa oklarla secilir.
  final Uint8List? signature;
  const ImagePlaceScreen({super.key, required this.bytes, required this.pageIndex, this.signature});

  @override
  State<ImagePlaceScreen> createState() => _ImagePlaceScreenState();
}

class _ImagePlaceScreenState extends State<ImagePlaceScreen> {
  Uint8List? _pagePng;
  double _pageAr = 0.7;
  Size _pt = const Size(595, 842);
  Uint8List? _img;
  double _ar = 1;
  Offset _cn = const Offset(0.5, 0.5);
  double _wn = 0.4;
  double _rot = 0;
  double _w0 = 0.4;
  double _r0 = 0;
  bool _cover = false;
  bool _busy = false;
  Size _box = const Size(1, 1);
  int _pageNo = 0;
  int _pageCount = 1;

  bool get _sign => widget.signature != null;

  @override
  void initState() {
    super.initState();
    _pageNo = widget.pageIndex;
    _load();
    if (_sign) _useSignature(widget.signature!);
  }

  Future<void> _useSignature(Uint8List b) async {
    final codec = await ui.instantiateImageCodec(b);
    final fr = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _img = b;
      _ar = fr.image.width / fr.image.height;
      _cn = const Offset(0.5, 0.75);
      _wn = 0.35;
    });
  }

  void _goPage(int d) {
    final n = _pageNo + d;
    if (n < 0 || n >= _pageCount) return;
    setState(() {
      _pageNo = n;
      _pagePng = null;
    });
    _load();
  }

  Future<void> _load() async {
    try {
      final doc = sf.PdfDocument(inputBytes: widget.bytes);
      try {
        _pageCount = doc.pages.count;
        _pageNo = _pageNo.clamp(0, _pageCount - 1).toInt();
        final pg0 = doc.pages[_pageNo];
        final s = pg0.rotation.index.isOdd ? Size(pg0.size.height, pg0.size.width) : pg0.size;
        _pt = Size(s.width, s.height);
        _pageAr = s.width / s.height;
      } finally {
        doc.dispose();
      }
      final want = _pageNo;
      await for (final p in Printing.raster(widget.bytes, pages: [want], dpi: 130)) {
        final png = await p.toPng();
        if (want == _pageNo) _pagePng = png;
        break;
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfa açılamadı: $e')));
      }
    }
  }

  Future<void> _pick() async {
    final src = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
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
    if (src == null) return;
    Uint8List? b;
    if (src == 'g') {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
      b = await x?.readAsBytes();
    } else if (src == 'c') {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 92);
      b = await x?.readAsBytes();
    } else {
      final f = await FilePicker.pickFile(type: FileType.image);
      b = await f?.readAsBytes();
    }
    if (b == null) return;
    final codec = await ui.instantiateImageCodec(b);
    final fr = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _img = b;
      _ar = fr.image.width / fr.image.height;
      _cn = const Offset(0.5, 0.5);
      _wn = 0.4;
      _rot = 0;
    });
  }

  Future<void> _apply() async {
    final img = _img;
    if (img == null) return;
    setState(() => _busy = true);
    try {
      final doc = sf.PdfDocument(inputBytes: widget.bytes);
      try {
        final i = _pageNo.clamp(0, doc.pages.count - 1).toInt();
        final page = doc.pages[i];
        final k = _pt.width / _box.width;
        final w = _wn * _box.width * k;
        final h = w / _ar;
        final cx = _cn.dx * _box.width * k;
        final cy = _cn.dy * _box.height * k;
        final g = page.graphics;
        final st = g.save();
        uprightGraphics(g, page.size, page.rotation.index);
        g.translateTransform(cx, cy);
        g.rotateTransform(_rot * 180 / math.pi);
        final r = Rect.fromLTWH(-w / 2, -h / 2, w, h);
        if (_cover) {
          g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)), bounds: r.inflate(2));
        }
        g.drawImage(sf.PdfBitmap(img), r);
        g.restore(st);
        final out = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        Navigator.pop(context, out);
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Eklenemedi: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_sign ? 'İmza Ekle' : 'Resim Ekle / Değiştir'),
        actions: [
          TextButton(onPressed: _busy || _img == null ? null : _apply, child: const Text('Uygula')),
        ],
      ),
      body: _pagePng == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _sign
                        ? 'İmzayı sürükleyin, iki parmakla büyütün. Sonra Uygula.'
                        : (_img == null ? 'Önce aşağıdan bir resim seçin.' : 'Resmi sürükleyerek taşıyın, iki parmakla büyütün / döndürün.'),
                    style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                  ),
                ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _pageAr,
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          _box = Size(c.maxWidth, c.maxHeight);
                          final w = _wn * _box.width;
                          final h = w / _ar;
                          return Stack(
                            clipBehavior: Clip.hardEdge,
                            children: [
                              Positioned.fill(child: Image.memory(_pagePng!, fit: BoxFit.fill)),
                              if (_img != null)
                                Positioned(
                                  left: _cn.dx * _box.width - w / 2,
                                  top: _cn.dy * _box.height - h / 2,
                                  width: w,
                                  height: h,
                                  child: Transform.rotate(
                                    angle: _rot,
                                    child: GestureDetector(
                                      onScaleStart: (_) {
                                        _w0 = _wn;
                                        _r0 = _rot;
                                      },
                                      onScaleUpdate: (d) => setState(() {
                                        _cn += Offset(d.focalPointDelta.dx / _box.width, d.focalPointDelta.dy / _box.height);
                                        _wn = (_w0 * d.scale).clamp(0.05, 1.5).toDouble();
                                        _rot = _r0 + d.rotation;
                                      }),
                                      child: Container(
                                        decoration: BoxDecoration(border: Border.all(color: const Color(0xFF1E88E5), width: 1.5)),
                                        child: Image.memory(_img!, fit: BoxFit.fill),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_sign || _pageCount > 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(tooltip: 'Önceki sayfa', icon: const Icon(Icons.chevron_left), onPressed: _pageNo > 0 ? () => _goPage(-1) : null),
                              Text('Sayfa ${_pageNo + 1} / $_pageCount'),
                              IconButton(tooltip: 'Sonraki sayfa', icon: const Icon(Icons.chevron_right), onPressed: _pageNo < _pageCount - 1 ? () => _goPage(1) : null),
                            ],
                          ),
                        if (!_sign) SwitchListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Altını beyazla kapat (eski resmi değiştir)'),
                          value: _cover,
                          onChanged: (v) => setState(() => _cover = v),
                        ),
                        if (!_sign) Row(
                          children: [
                            FilledButton.tonalIcon(onPressed: _pick, icon: const Icon(Icons.add_photo_alternate_outlined), label: Text(_img == null ? 'Resim seç' : 'Başka resim')),
                            const Spacer(),
                            if (_img != null) IconButton(tooltip: 'Ortala / sıfırla', icon: const Icon(Icons.center_focus_strong), onPressed: () => setState(() { _cn = const Offset(0.5, 0.5); _rot = 0; })),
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
