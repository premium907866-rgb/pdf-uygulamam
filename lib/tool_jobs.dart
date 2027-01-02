// Araclarin agir PDF isleri arka planda (ayri isolate) yapilir: buyuk
// dosyada ekran donmaz. Fonksiyonlar bilerek en ust duzeyde: isolate'a
// yalniz parametreler gider, ekran nesneleri gitmez.
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'page_copy.dart';
import 'table_extract.dart';

// Sayfalari tek tek resme cevirip dosyaya yazar; hepsi birden bellekte tutulmaz.
Future<List<XFile>> rasterToFiles(Uint8List bytes, {required double dpi, required String folder, required String stem, bool jpg = false}) async {
  final tmp = await getTemporaryDirectory();
  final dir = Directory('${tmp.path}/$folder');
  try {
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (_) {}
  await dir.create(recursive: true);
  final safe = stem.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final out = <XFile>[];
  var n = 0;
  await for (final page in Printing.raster(bytes, dpi: dpi)) {
    n++;
    var data = await page.toPng();
    if (jpg) data = await _toJpg(data);
    final f = File('${dir.path}/${safe}_sayfa_$n.${jpg ? 'jpg' : 'png'}');
    await f.writeAsBytes(data, flush: true);
    out.add(XFile(f.path));
  }
  if (out.isEmpty) throw 'Sayfalar okunamadı.';
  return out;
}

Future<Uint8List> _toJpg(Uint8List png) => Isolate.run(() {
      final im = img.decodePng(png);
      if (im == null) throw 'Sayfa resme çevrilemedi.';
      return Uint8List.fromList(img.encodeJpg(im, quality: 88));
    });

const Map<String, String> _tr = {
  'ğ': 'g', 'Ğ': 'G', 'ü': 'u', 'Ü': 'U', 'ş': 's', 'Ş': 'S',
  'ı': 'i', 'İ': 'I', 'ö': 'o', 'Ö': 'O', 'ç': 'c', 'Ç': 'C',
};

String _asciiSafe(String s) => s.split('').map((c) => _tr[c] ?? c).join();

void _draw(sf.PdfGraphics g, String text, sf.PdfFont font, double size, {required sf.PdfBrush brush, required Rect bounds, sf.PdfStringFormat? format, required bool unicode}) {
  try {
    g.drawString(unicode ? text : _asciiSafe(text), font, brush: brush, bounds: bounds, format: format);
  } catch (_) {
    g.drawString(_asciiSafe(text), sf.PdfStandardFont(sf.PdfFontFamily.helvetica, size), brush: brush, bounds: bounds, format: format);
  }
}

sf.PdfFont _font(Uint8List? bytes, double size) => bytes != null ? sf.PdfTrueTypeFont(bytes, size) : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, size);

Future<Uint8List> _saveAll(sf.PdfDocument doc) async => Uint8List.fromList(await doc.save());

Future<Uint8List> watermarkJob(Uint8List bytes, {required String label, required int r, required int g, required int b, required double opacity, required double angle, Uint8List? font}) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final brush = sf.PdfSolidBrush(sf.PdfColor(r, g, b));
        final format = sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center, lineAlignment: sf.PdfVerticalAlignment.middle);
        final fonts = <int, sf.PdfFont>{};
        for (var i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final gr = page.graphics;
          final state = gr.save();
          final sz = uprightGraphics(gr, page.getClientSize(), page.rotation.index);
          final size = (sz.width / 8).clamp(24.0, 68.0);
          gr.translateTransform(sz.width / 2, sz.height / 2);
          gr.setTransparency(opacity);
          if (angle != 0) gr.rotateTransform(angle);
          // Yazi tipi boyut basina bir kez olusturulur: dosya sismez.
          final f = fonts[size.round()] ??= _font(font, size.roundToDouble());
          _draw(gr, label, f, size, brush: brush, bounds: Rect.fromCenter(center: Offset.zero, width: sz.width * 1.4, height: size * 2), format: format, unicode: font != null);
          gr.restore(state);
        }
        return await _saveAll(doc);
      } finally {
        doc.dispose();
      }
    });

Future<({Uint8List bytes, int count})> replaceTextJob(Uint8List bytes, {required String find, required String rep, required bool matchCase, Uint8List? font}) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      var count = 0;
      try {
        final extractor = sf.PdfTextExtractor(doc);
        // Turkce i/I harfleri buyuk-kucuk duyarsiz aramada elle eslenir.
        const turkish = {'i': '[iİI]', 'I': '[Iıi]', 'ı': '[ıI]', 'İ': '[İi]'};
        final pattern = matchCase ? RegExp.escape(find) : find.split('').map((c) => turkish[c] ?? RegExp.escape(c)).join();
        final re = RegExp(pattern, caseSensitive: matchCase);
        final fonts = <int, sf.PdfFont>{};
        for (var pi = 0; pi < doc.pages.count; pi++) {
          final page = doc.pages[pi];
          for (final line in extractor.extractTextLines(startPageIndex: pi, endPageIndex: pi)) {
            if (!re.hasMatch(line.text)) continue;
            count++;
            final updated = line.text.replaceAll(re, rep);
            final size = (line.fontSize > 4 && line.fontSize < 96) ? line.fontSize : 11.0;
            page.graphics.drawRectangle(brush: sf.PdfBrushes.white, bounds: Rect.fromLTWH(line.bounds.left - 1, line.bounds.top - 1, line.bounds.width + 2, line.bounds.height + 2));
            if (updated.isNotEmpty) {
              final f = fonts[(size * 4).round()] ??= _font(font, size);
              _draw(page.graphics, updated, f, size, brush: sf.PdfBrushes.black, bounds: Rect.fromLTWH(line.bounds.left, line.bounds.top, 0, 0), unicode: font != null);
            }
          }
        }
        if (count == 0) return (bytes: Uint8List(0), count: 0);
        return (bytes: await _saveAll(doc), count: count);
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> pageNumberJob(Uint8List bytes, {required String pos, required String style, required String prefix, Uint8List? font}) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final total = doc.pages.count;
        final brush = sf.PdfSolidBrush(sf.PdfColor(60, 60, 60));
        final f = _font(font, 10);
        final isTop = pos == 'top_right';
        final isCenter = pos == 'bottom_center';
        for (var i = 0; i < total; i++) {
          final page = doc.pages[i];
          final gr = page.graphics;
          final state = gr.save();
          final sz = uprightGraphics(gr, page.getClientSize(), page.rotation.index);
          final n = i + 1;
          final text = style == 'sayfa' ? 'Sayfa $n' : (style == 'bates' ? '$prefix${n.toString().padLeft(4, '0')}' : '$n / $total');
          final bounds = isCenter ? Rect.fromLTWH(0, sz.height - 28, sz.width, 20) : Rect.fromLTWH(0, isTop ? 12 : sz.height - 28, sz.width - 24, 20);
          final align = isCenter ? sf.PdfTextAlignment.center : sf.PdfTextAlignment.right;
          _draw(gr, text, f, 10, brush: brush, bounds: bounds, format: sf.PdfStringFormat(alignment: align), unicode: font != null);
          gr.restore(state);
        }
        return await _saveAll(doc);
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> flattenJob(Uint8List bytes) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        try {
          doc.form.flattenAllFields();
        } catch (_) {}
        for (var i = 0; i < doc.pages.count; i++) {
          try {
            doc.pages[i].annotations.flattenAllAnnotations();
          } catch (_) {}
        }
        return await _saveAll(doc);
      } finally {
        doc.dispose();
      }
    });

// Her sayfa yeni belgeye sablon olarak cizilir: A4'e uyarlama ve PDF/A.
Future<Uint8List> a4Job(Uint8List bytes) => Isolate.run(() async {
      final src = sf.PdfDocument(inputBytes: bytes);
      final out = sf.PdfDocument();
      try {
        for (var i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final isLand = tpl.size.width > tpl.size.height;
          final target = isLand ? Size(sf.PdfPageSize.a4.height, sf.PdfPageSize.a4.width) : sf.PdfPageSize.a4;
          final sec = out.sections!.add();
          sec.pageSettings.orientation = pageOrientation(target);
          sec.pageSettings.size = target;
          sec.pageSettings.margins.all = 0;
          sec.pageSettings.rotate = sp.rotation;
          // En-boy orani korunur, sayfaya ortalanir.
          final wr = target.width / tpl.size.width;
          final hr = target.height / tpl.size.height;
          final k = wr < hr ? wr : hr;
          final fit = Size(tpl.size.width * k, tpl.size.height * k);
          sec.pages.add().graphics.drawPdfTemplate(tpl, Offset((target.width - fit.width) / 2, (target.height - fit.height) / 2), fit);
        }
        return await _saveAll(out);
      } finally {
        src.dispose();
        out.dispose();
      }
    });

Future<Uint8List> pdfAJob(Uint8List bytes) => Isolate.run(() async {
      final src = sf.PdfDocument(inputBytes: bytes);
      final out = sf.PdfDocument(conformanceLevel: sf.PdfConformanceLevel.a1b);
      try {
        for (var i = 0; i < src.pages.count; i++) {
          copyPage(out, src.pages[i]);
        }
        return await _saveAll(out);
      } finally {
        src.dispose();
        out.dispose();
      }
    });

// Excel'in Turkce ayarinda sutunlar dogru acilsin diye ';' ve BOM.
Future<String> pdfCsvJob(Uint8List bytes) => Isolate.run(() {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final extractor = sf.PdfTextExtractor(doc);
        final sb = StringBuffer('\uFEFF');
        var count = 0;
        for (var pi = 0; pi < doc.pages.count; pi++) {
          for (final row in pageTable(extractor, pi)) {
            sb.writeln(row.map((c) => '"${c.replaceAll('"', '""')}"').join(';'));
            count++;
          }
        }
        return count == 0 ? '' : sb.toString();
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> tablePdfJob(List<List<String>> rows, Uint8List? fontBytes) => Isolate.run(() async {
      var maxCols = 0;
      for (final r in rows) {
        if (r.length > maxCols) maxCols = r.length;
      }
      if (maxCols == 0) throw Exception('Geçerli sütun bulunamadı.');

      final doc = sf.PdfDocument();
      try {
        final isLand = maxCols > 5;
        final size = isLand ? Size(sf.PdfPageSize.a4.height, sf.PdfPageSize.a4.width) : sf.PdfPageSize.a4;
        final sec = doc.sections!.add();
        sec.pageSettings.orientation = pageOrientation(size);
        sec.pageSettings.size = size;
        sec.pageSettings.margins.all = 20;

        final font = _font(fontBytes, 9);
        final headerFont = fontBytes != null ? sf.PdfTrueTypeFont(fontBytes, 10, style: sf.PdfFontStyle.bold) : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 10, style: sf.PdfFontStyle.bold);

        final grid = sf.PdfGrid();
        grid.columns.add(count: maxCols);
        grid.headers.add(1);
        final header = grid.headers[0];
        header.style = sf.PdfGridRowStyle(backgroundBrush: sf.PdfSolidBrush(sf.PdfColor(41, 128, 185)), textBrush: sf.PdfBrushes.white, font: headerFont);
        for (var c = 0; c < maxCols; c++) {
          header.cells[c].value = (c < rows.first.length && rows.first[c].isNotEmpty) ? rows.first[c] : 'Sütun ${c + 1}';
        }
        final shade = sf.PdfSolidBrush(sf.PdfColor(245, 247, 250));
        for (var r = 1; r < rows.length; r++) {
          final row = grid.rows.add();
          row.style = sf.PdfGridRowStyle(font: font, backgroundBrush: r % 2 == 0 ? shade : sf.PdfBrushes.white);
          for (var c = 0; c < maxCols; c++) {
            row.cells[c].value = c < rows[r].length ? rows[r][c] : '';
          }
        }
        grid.style.cellPadding = sf.PdfPaddings(left: 6, right: 6, top: 4, bottom: 4);
        grid.draw(page: sec.pages.add(), bounds: Rect.fromLTWH(0, 0, size.width - 40, 0));
        return await _saveAll(doc);
      } finally {
        doc.dispose();
      }
    });

Future<({String? title, String? author})> readDocInfoJob(Uint8List bytes) => Isolate.run(() {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        return (title: doc.documentInformation.title, author: doc.documentInformation.author);
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> cleanDocInfoJob(Uint8List bytes, String title, String author) => Isolate.run(() async {
      final d = sf.PdfDocument(inputBytes: bytes);
      try {
        d.documentInformation.title = title;
        d.documentInformation.author = author;
        d.documentInformation.creator = 'PDF';
        d.documentInformation.producer = 'PDF';
        d.documentInformation.subject = '';
        d.documentInformation.keywords = '';
        return await _saveAll(d);
      } finally {
        d.dispose();
      }
    });

// PDFium ile sayfa dizme (birlestir, bol, tasi): vurgu, not ve baglantilar
// korunur. [plan] sonuctaki sayfalari (belge, sayfa) olarak verir; sonuc ilk
// belgenin uzerine kurulur. Olmazsa null doner ve eski yontem kullanilir.
Future<Uint8List?> nativeArrange(List<Uint8List> sources, List<(int, int)> Function(List<int> counts) plan) async {
  final docs = <rx.PdfDocument>[];
  try {
    rx.pdfrxFlutterInitialize();
    for (var i = 0; i < sources.length; i++) {
      final d = await rx.PdfDocument.openData(sources[i], sourceName: 'arrange-$i-${DateTime.now().microsecondsSinceEpoch}');
      docs.add(d);
      await d.loadPagesProgressively();
    }
    final order = plan([for (final d in docs) d.pages.length]);
    if (order.isEmpty) return null;
    final pages = <rx.PdfPage>[for (final p in order) docs[p.$1].pages[p.$2]];
    docs.first.pages = pages;
    final bytes = await docs.first.encodePdf();
    // Sayfa kaybina karsi sayfa sayisi dogrulanir.
    final check = await rx.PdfDocument.openData(Uint8List.fromList(bytes), sourceName: 'arrange-check-${DateTime.now().microsecondsSinceEpoch}');
    await check.loadPagesProgressively();
    final count = check.pages.length;
    await check.dispose();
    return count == pages.length ? bytes : null;
  } catch (_) {
    return null;
  } finally {
    for (final d in docs) {
      await d.dispose();
    }
  }
}

Future<Uint8List?> nativeMerge(List<Uint8List> sources) => nativeArrange(sources, (counts) => [
      for (var d = 0; d < counts.length; d++)
        for (var p = 0; p < counts[d]; p++) (d, p),
    ]);

// PDF'e gomulu fotograflari (JPEG) sayfa resmi yapmadan, oldugu gibi cikarir.
Future<List<Uint8List>> embeddedJpegs(Uint8List b) => Isolate.run(() {
      final s = String.fromCharCodes(b);
      final out = <Uint8List>[];
      var at = 0;
      while (true) {
        final i = s.indexOf('stream', at);
        if (i < 0) break;
        at = i + 6;
        var start = i + 6;
        if (start < b.length && b[start] == 13) start++;
        if (start < b.length && b[start] == 10) start++;
        if (start + 2 > b.length || b[start] != 0xFF || b[start + 1] != 0xD8) continue;
        final head = s.lastIndexOf('obj', i);
        if (head < 0) continue;
        final dict = s.substring(head, i);
        if (!dict.contains('/Image') || !dict.contains('DCTDecode')) continue;
        var end = s.indexOf('endstream', start);
        if (end < 0) break;
        at = end + 9;
        while (end > start && (b[end - 1] == 10 || b[end - 1] == 13)) {
          end--;
        }
        // Cok kucuk parcalar (simge, cizgi) atlanir.
        if (end - start >= 4096) out.add(b.sublist(start, end));
      }
      return out;
    });
