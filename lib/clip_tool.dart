import 'page_copy.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;

// PDF'ten parca kes: sayfadan dikdortgen sec, yeni deftere ya da var olan deftere ekle ya da paylas.
class ClipTool {
  static const double _dpi = 170;

  static Future<void> run(BuildContext context, File pdf, int pageIndex) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      messenger.showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfa hazırlanıyor…')));
      final bytes = await pdf.readAsBytes();
      Uint8List? png;
      await for (final p in Printing.raster(bytes, pages: [pageIndex < 0 ? 0 : pageIndex], dpi: _dpi)) {
        png = await p.toPng();
        break;
      }
      if (png == null || !context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _ClipScreen(png!)),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Parça kesilemedi: $e')));
    }
  }
}

class _ClipScreen extends StatefulWidget {
  final Uint8List png;
  const _ClipScreen(this.png);

  @override
  State<_ClipScreen> createState() => _ClipScreenState();
}

class _ClipScreenState extends State<_ClipScreen> {
  ui.Image? _img;
  Rect? _sel; // 0..1
  Offset? _start;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ui.instantiateImageCodec(widget.png).then((c) => c.getNextFrame()).then((f) {
      if (mounted) setState(() => _img = f.image);
    });
  }

  Future<Uint8List?> _crop() async {
    final img = _img;
    final s = _sel;
    if (img == null || s == null || s.width < 0.01 || s.height < 0.01) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Önce parmağınızla bir alan seçin.')));
      return null;
    }
    final w = img.width.toDouble();
    final h = img.height.toDouble();
    final src = Rect.fromLTRB(s.left * w, s.top * h, s.right * w, s.bottom * h);
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec);
    cv.drawImageRect(img, src, Rect.fromLTWH(0, 0, src.width, src.height), Paint());
    final out = await rec.endRecording().toImage(math.max(1, src.width.round()), math.max(1, src.height.round()));
    final d = await out.toByteData(format: ui.ImageByteFormat.png);
    return d?.buffer.asUint8List();
  }

  void _place(sf.PdfDocument doc, Uint8List clip) {
    final page = doc.pages.add();
    final bmp = sf.PdfBitmap(clip);
    final pw = page.getClientSize().width;
    var w = bmp.width * 72.0 / ClipTool._dpi;
    var h = bmp.height * 72.0 / ClipTool._dpi;
    final maxW = pw - 72;
    final maxH = page.getClientSize().height - 72;
    final k = math.min(1.0, math.min(maxW / w, maxH / h));
    w *= k;
    h *= k;
    page.graphics.drawImage(bmp, Rect.fromLTWH((pw - w) / 2, 36, w, h));
  }

  Future<void> _toNew() async {
    final clip = await _crop();
    if (clip == null) return;
    setState(() => _busy = true);
    try {
      final doc = sf.PdfDocument();
      try {
        doc.pageSettings.orientation = pageOrientation(sf.PdfPageSize.a4);
        doc.pageSettings.size = sf.PdfPageSize.a4;
        doc.pageSettings.margins.all = 0;
        _place(doc, clip);
        final out = Uint8List.fromList(await doc.save());
        final name = 'Kesit_${DateTime.now().millisecondsSinceEpoch}.pdf';
        await PdfService.saveBytesToLibrary(out, name);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('$name kütüphaneye kaydedildi.')));
        Navigator.pop(context);
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kaydedilemedi: $e')));
      }
    }
  }

  Future<void> _toExisting() async {
    final clip = await _crop();
    if (clip == null) return;
    final dir = await PdfService.getSavedPdfsDir();
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.toLowerCase().endsWith('.pdf')) files.add(e);
    }
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    if (!mounted) return;
    final pick = await showModalBottomSheet<File>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text('Hangi deftere eklensin?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              Expanded(
                child: files.isEmpty
                    ? const Center(child: Text('Kütüphanede PDF yok.'))
                    : ListView(
                        children: [
                          for (final f in files)
                            ListTile(
                              leading: const Icon(Icons.menu_book_outlined),
                              title: Text(f.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
                              onTap: () => Navigator.pop(ctx, f),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final doc = sf.PdfDocument(inputBytes: await pick.readAsBytes());
      try {
        var size = const Size(595.28, 841.89);
        if (doc.pages.count > 0) {
          final s = doc.pages[doc.pages.count - 1].size;
          size = Size(s.width, s.height);
        }
        doc.pageSettings.margins.all = 0;
        doc.pageSettings.orientation = pageOrientation(size);
        doc.pageSettings.size = size;
        _place(doc, clip);
        final out = Uint8List.fromList(await doc.save());
        await PdfService.backupBeforeOverwrite(pick);
        await pick.writeAsBytes(out, flush: true);
      } finally {
        doc.dispose();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('${pick.uri.pathSegments.last} dosyasına yeni sayfa olarak eklendi.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Eklenemedi: $e')));
      }
    }
  }

  Future<void> _share() async {
    final clip = await _crop();
    if (clip == null) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/kesit_${DateTime.now().millisecondsSinceEpoch}.png');
    await f.writeAsBytes(clip);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    return Scaffold(
      appBar: AppBar(title: const Text('Parça Kes')),
      body: img == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text('Kesmek istediğiniz alanı parmağınızla sürükleyerek seçin.', style: TextStyle(color: Colors.white60, fontSize: 12.5)),
                ),
                Expanded(
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: img.width / img.height,
                      child: LayoutBuilder(
                        builder: (ctx, c) {
                          final sz = Size(c.maxWidth, c.maxHeight);
                          Offset n(Offset p) => Offset((p.dx / sz.width).clamp(0.0, 1.0), (p.dy / sz.height).clamp(0.0, 1.0));
                          return GestureDetector(
                            onPanStart: (d) => setState(() {
                              _start = n(d.localPosition);
                              _sel = null;
                            }),
                            onPanUpdate: (d) => setState(() {
                              if (_start != null) _sel = Rect.fromPoints(_start!, n(d.localPosition));
                            }),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(widget.png, fit: BoxFit.fill),
                                if (_sel != null)
                                  Positioned.fromRect(
                                    rect: Rect.fromLTRB(_sel!.left * sz.width, _sel!.top * sz.height, _sel!.right * sz.width, _sel!.bottom * sz.height),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0x331E88E5),
                                        border: Border.all(color: const Color(0xFF1E88E5), width: 2),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.icon(onPressed: _busy ? null : _toNew, icon: const Icon(Icons.note_add_outlined), label: const Text('Yeni deftere')),
                        FilledButton.tonalIcon(onPressed: _busy ? null : _toExisting, icon: const Icon(Icons.menu_book_outlined), label: const Text('Var olan deftere ekle')),
                        OutlinedButton.icon(onPressed: _busy ? null : _share, icon: const Icon(Icons.share_outlined), label: const Text('Paylaş')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
