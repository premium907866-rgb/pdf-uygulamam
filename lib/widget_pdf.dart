import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Widget'lari ekran disinda cizip PDF sayfasina cevirir (Word, sunum, HTML donusturme).
// Gorunum korunur; aranabilmesi icin uzerine gorunmez metin yazilir.
class PdfPageBuilder {
  final sf.PdfDocument doc = sf.PdfDocument();
  Uint8List? _font;
  bool _fontTried = false;

  Future<sf.PdfFont?> _textFont() async {
    if (!_fontTried) {
      _fontTried = true;
      try {
        _font = (await rootBundle.load('assets/fonts/Roboto-Regular.ttf')).buffer.asUint8List();
      } catch (_) {}
    }
    final f = _font;
    return f == null ? null : sf.PdfTrueTypeFont(f, 6);
  }

  // size: sayfa olcusu (punto). png sayfayi tam kaplar.
  Future<void> addPage(Size size, Uint8List png, List<(Rect, String)> texts) async {
    final sec = doc.sections!.add();
    sec.pageSettings.orientation = size.width > size.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;
    sec.pageSettings.size = size;
    sec.pageSettings.margins.all = 0;
    final g = sec.pages.add().graphics;
    g.drawImage(sf.PdfBitmap(png), Rect.fromLTWH(0, 0, size.width, size.height));
    final font = await _textFont();
    if (font == null) return;
    final st = g.save();
    g.setTransparency(0);
    for (final t in texts) {
      if (t.$2.trim().isEmpty || t.$1.width < 4 || t.$1.height < 4) continue;
      g.drawString(t.$2, font, brush: sf.PdfBrushes.black, bounds: t.$1);
    }
    g.restore(st);
  }

  Future<Uint8List> finish() async {
    try {
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }
}

// Bir widget'i verilen genislikte ekran disinda kurar; olcum/goruntu alindiktan sonra kaldirir.
Future<T> withOffscreen<T>(
  BuildContext context,
  double width,
  Widget child,
  Future<T> Function(RenderRepaintBoundary boundary) use, {
  List<ImageProvider> images = const [],
}) async {
  for (final im in images) {
    if (!context.mounted) break;
    await precacheImage(im, context, onError: (_, __) {});
  }
  if (!context.mounted) throw 'Dönüştürme iptal edildi.';
  final key = GlobalKey();
  final entry = OverlayEntry(
    builder: (ctx) => Positioned(
      left: -(width + 4000),
      top: 0,
      width: width,
      child: IgnorePointer(
        child: MediaQuery(
          data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.noScaling),
          child: RepaintBoundary(
            key: key,
            child: Material(
              color: Colors.white,
              child: DefaultTextStyle(
                style: const TextStyle(color: Color(0xFF1B1B1B), fontSize: 11, fontFamily: 'Roboto'),
                child: child,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  try {
    for (var i = 0; i < 3; i++) {
      WidgetsBinding.instance.scheduleFrame();
      await WidgetsBinding.instance.endOfFrame;
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final ro = key.currentContext?.findRenderObject();
    if (ro is! RenderRepaintBoundary) throw 'Sayfa çizilemedi.';
    return await use(ro);
  } finally {
    entry.remove();
  }
}

Future<Uint8List> boundaryPng(RenderRepaintBoundary b, double ratio) async {
  final h = math.max(1.0, b.size.height);
  final r = math.min(ratio, 6000 / math.max(h, b.size.width));
  final ui.Image img = await b.toImage(pixelRatio: r);
  try {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw 'Sayfa görüntüsü alınamadı.';
    return data.buffer.asUint8List();
  } finally {
    img.dispose();
  }
}

class PdfBlock {
  final Widget child;
  final String text;
  const PdfBlock(this.child, this.text);
}

// Bloklari sirayla sayfalara yerlestirir. Sayfaya sigmayan blok sonraki sayfaya gecer;
// sayfadan uzun blok dilimlenir.
Future<Uint8List> blocksToPdf(
  BuildContext context,
  List<PdfBlock> blocks, {
  Size page = const Size(595, 842),
  double left = 56,
  double right = 56,
  double top = 56,
  double bottom = 56,
  List<ImageProvider> images = const [],
  void Function(int done)? onPage,
}) async {
  if (blocks.isEmpty) throw 'Belgede gösterilecek içerik bulunamadı.';
  final inner = math.max(60.0, page.width - left - right);
  final usable = math.max(60.0, page.height - top - bottom);

  // 1) Olcum
  final keys = [for (final _ in blocks) GlobalKey()];
  final heights = await withOffscreen(
    context,
    inner,
    Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (var i = 0; i < blocks.length; i++) KeyedSubtree(key: keys[i], child: blocks[i].child)],
    ),
    (_) async => [for (final k in keys) (k.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0.0],
    images: images,
  );

  // 2) Sayfalara bolme: (blok, dilimin baslangici, yukseklik)
  final pages = <List<(int, double, double)>>[[]];
  var y = 0.0;
  for (var i = 0; i < blocks.length; i++) {
    final h = heights[i];
    if (h <= 0) continue;
    if (h <= usable) {
      if (y + h > usable && pages.last.isNotEmpty) {
        pages.add([]);
        y = 0;
      }
      pages.last.add((i, 0, h));
      y += h;
    } else {
      for (var off = 0.0; off < h; off += usable) {
        if (pages.last.isNotEmpty) pages.add([]);
        final part = math.min(usable, h - off);
        pages.last.add((i, off, part));
        y = part;
      }
    }
    if (pages.length > 300) throw 'Belge çok uzun (300 sayfadan fazla).';
  }

  // 3) Cizim
  final out = PdfPageBuilder();
  for (var p = 0; p < pages.length; p++) {
    if (!context.mounted) throw 'Dönüştürme iptal edildi.';
    final kids = <Widget>[];
    final texts = <(Rect, String)>[];
    var at = top;
    for (final (i, off, h) in pages[p]) {
      final whole = off == 0 && h >= heights[i];
      kids.add(whole
          ? blocks[i].child
          : SizedBox(
              height: h,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topCenter,
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: Transform.translate(offset: Offset(0, -off), child: blocks[i].child),
                ),
              ),
            ));
      if (off == 0) texts.add((Rect.fromLTWH(left, at, inner, h), blocks[i].text));
      at += h;
    }
    final png = await withOffscreen(
      context,
      page.width,
      SizedBox(
        height: page.height,
        child: Padding(
          padding: EdgeInsets.fromLTRB(left, top, right, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: kids),
        ),
      ),
      (b) => boundaryPng(b, 2.2),
      images: images,
    );
    await out.addPage(page, png, texts);
    onPage?.call(p + 1);
  }
  return out.finish();
}
