import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

class ProConvertersSection extends StatefulWidget {
  const ProConvertersSection({super.key});

  @override
  State<ProConvertersSection> createState() => _ProConvertersSectionState();
}

class _ProConvertersSectionState extends State<ProConvertersSection> {
  static Uint8List? _cachedFont;

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<T?> _busy<T>(String message, Future<T> Function() job) async {
    if (!mounted) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
    try {
      return await job();
    } catch (e) {
      _msg('Hata: $e');
      return null;
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  Future<Uint8List?> _getFontBytes() async {
    if (_cachedFont != null) return _cachedFont;
    try {
      final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _cachedFont = data.buffer.asUint8List();
      return _cachedFont;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveAndOpen(Uint8List bytes, String name) async {
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: bytes,
          title: name,
          sourceFile: file,
        ),
      ),
    );
  }

  Future<void> _shareFile(Uint8List bytes, String fileName) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$fileName');
    await f.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path)], subject: fileName),
    );
  }

  // ---------- 1. EXCEL / CSV -> PDF (TABLO) ----------

  List<List<String>> _parseCsv(String content) {
    final rows = <List<String>>[];
    for (var line in content.split('\n')) {
      line = line.trim();
      if (line.isEmpty) continue;
      final sep = line.contains(';') ? ';' : (line.contains('\t') ? '\t' : ',');
      final cells = line.split(sep).map((c) => c.replaceAll('"', '').trim()).toList();
      rows.add(cells);
    }
    return rows;
  }

  List<List<String>> _parseXlsxRows(Uint8List bytes) {
    final files = DocxUtils.readZip(bytes);
    final shared = <String>[];
    final ss = files['xl/sharedStrings.xml'];
    if (ss != null) {
      final xml = utf8.decode(ss, allowMalformed: true);
      for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(xml)) {
        final b = StringBuffer();
        for (final tm in RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true).allMatches(m.group(1) ?? '')) {
          b.write(tm.group(1) ?? '');
        }
        shared.add(b.toString());
      }
    }
    final sheetNames = files.keys
        .where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'))
        .toList()..sort();
    if (sheetNames.isEmpty) throw Exception('Excel sayfası bulunamadı.');

    final rows = <List<String>>[];
    final xml = utf8.decode(files[sheetNames.first]!, allowMalformed: true);
    for (final row in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true).allMatches(xml)) {
      final cells = <String>[];
      for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(row.group(1) ?? '')) {
        final attrs = c.group(1) ?? '';
        final body = c.group(2) ?? '';
        final type = RegExp(r'\bt="(\w+)"').firstMatch(attrs)?.group(1);
        final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
        String val = '';
        if (type == 's') {
          final idx = int.tryParse(v ?? '') ?? -1;
          val = (idx >= 0 && idx < shared.length) ? shared[idx] : '';
        } else {
          val = v ?? '';
        }
        cells.add(val.trim());
      }
      if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
    }
    return rows;
  }

  Future<void> _excelCsvToPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'csv'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;
    final isXlsx = name.toLowerCase().endsWith('.xlsx');

    final out = await _busy('Tablo PDF\'e dönüştürülüyor...', () async {
      final List<List<String>> rows = isXlsx
          ? _parseXlsxRows(bytes)
          : _parseCsv(utf8.decode(bytes, allowMalformed: true));
      if (rows.isEmpty) throw Exception('Tabloda veri bulunamadı.');

      int maxCols = 0;
      for (final r in rows) {
        if (r.length > maxCols) maxCols = r.length;
      }
      if (maxCols == 0) throw Exception('Geçerli sütun bulunamadı.');

      final doc = sfpdf.PdfDocument();
      final fontBytes = await _getFontBytes();
      final isLand = maxCols > 5;
      final sec = doc.sections!.add();
      sec.pageSettings.size = isLand
          ? Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width)
          : sfpdf.PdfPageSize.a4;
      sec.pageSettings.margins.all = 20;

      final font = (fontBytes != null)
          ? sfpdf.PdfTrueTypeFont(fontBytes, 9)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);
      final headerFont = (fontBytes != null)
          ? sfpdf.PdfTrueTypeFont(fontBytes, 10, style: sfpdf.PdfFontStyle.bold)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 10, style: sfpdf.PdfFontStyle.bold);

      final grid = sfpdf.PdfGrid();
      grid.columns.add(count: maxCols);
      grid.headers.add(1);
      final headerRow = grid.headers[0];
      headerRow.style = sfpdf.PdfGridRowStyle(
        backgroundBrush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(41, 128, 185)),
        textBrush: sfpdf.PdfBrushes.white,
        font: headerFont,
      );
      for (int c = 0; c < maxCols; c++) {
        headerRow.cells[c].value = (c < rows.first.length && rows.first[c].isNotEmpty)
            ? rows.first[c]
            : 'Sütun ${c + 1}';
      }

      for (int r = 1; r < rows.length; r++) {
        final gridRow = grid.rows.add();
        gridRow.style = sfpdf.PdfGridRowStyle(
          font: font,
          backgroundBrush: (r % 2 == 0)
              ? sfpdf.PdfSolidBrush(sfpdf.PdfColor(245, 247, 250))
              : sfpdf.PdfBrushes.white,
        );
        for (int c = 0; c < maxCols; c++) {
          gridRow.cells[c].value = c < rows[r].length ? rows[r][c] : '';
        }
      }

      grid.style.cellPadding = sfpdf.PdfPaddings(left: 6, right: 6, top: 4, bottom: 4);
      final page = sec.pages.add();
      grid.draw(page: page, bounds: Rect.fromLTWH(0, 0, sec.pageSettings.size.width - 40, 0));

      final outPdf = Uint8List.fromList(await doc.save());
      doc.dispose();
      return outPdf;
    });

    if (out == null) return;
    final stem = name.substring(0, name.lastIndexOf('.'));
    await _saveAndOpen(out, '$stem.pdf');
  }

  // ---------- 2. PDF -> EXCEL / CSV ----------

  Future<void> _pdfToExcelCsv() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final csvData = await _busy('Tablo verileri ayıklanıyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes);
      final extractor = sfpdf.PdfTextExtractor(doc);
      final sb = StringBuffer();
      try {
        for (int pi = 0; pi < doc.pages.count; pi++) {
          final lines = extractor.extractTextLines(startPageIndex: pi, endPageIndex: pi);
          for (final line in lines) {
            final t = line.text.trim();
            if (t.isEmpty) continue;
            final cells = t.split(RegExp(r'\s{2,}|\t')).map((c) => '"${c.replaceAll('"', '""')}"');
            sb.writeln(cells.join(','));
          }
        }
        return sb.toString();
      } finally {
        doc.dispose();
      }
    });

    if (csvData == null || csvData.trim().isEmpty) {
      _msg('PDF içinde ayıklanabilir tablo/liste bulunamadı (taranmış olabilir).');
      return;
    }

    final stem = name.substring(0, name.lastIndexOf('.'));
    final outBytes = Uint8List.fromList(utf8.encode(csvData));
    await _shareFile(outBytes, '$stem.csv');
    _msg('Excel uyumlu CSV hazırlandı ve paylaşıldı.');
  }

  // ---------- 3. POWERPOINT (.PPTX) -> PDF ----------

  Future<void> _pptxToPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pptx'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('Sunum slaytları PDF\'e aktarılıyor...', () async {
      final files = DocxUtils.readZip(bytes);
      final slideFiles = files.keys
          .where((k) => k.startsWith('ppt/slides/slide') && k.endsWith('.xml'))
          .toList();
      if (slideFiles.isEmpty) throw Exception('Sunumda slayt bulunamadı.');

      slideFiles.sort((a, b) {
        final na = int.tryParse(RegExp(r'\d+').firstMatch(a)?.group(0) ?? '0') ?? 0;
        final nb = int.tryParse(RegExp(r'\d+').firstMatch(b)?.group(0) ?? '0') ?? 0;
        return na.compareTo(nb);
      });

      final doc = sfpdf.PdfDocument();
      final fontBytes = await _getFontBytes();
      final titleFont = fontBytes != null
          ? sfpdf.PdfTrueTypeFont(fontBytes, 18, style: sfpdf.PdfFontStyle.bold)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 18, style: sfpdf.PdfFontStyle.bold);
      final bodyFont = fontBytes != null
          ? sfpdf.PdfTrueTypeFont(fontBytes, 12)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 12);
      final numFont = fontBytes != null
          ? sfpdf.PdfTrueTypeFont(fontBytes, 9)
          : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);

      for (int i = 0; i < slideFiles.length; i++) {
        final xml = utf8.decode(files[slideFiles[i]]!, allowMalformed: true);
        final texts = <String>[];
        for (final m in RegExp(r'<a:t>(.*?)</a:t>', dotAll: true).allMatches(xml)) {
          final t = m.group(1)?.trim();
          if (t != null && t.isNotEmpty) texts.add(t);
        }

        final sec = doc.sections!.add();
        sec.pageSettings.size = Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width);
        sec.pageSettings.margins.all = 0;
        final page = sec.pages.add();
        final sz = page.getClientSize();
        final g = page.graphics;

        // Üst başlık şeridi
        g.drawRectangle(
          brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(26, 82, 118)),
          bounds: Rect.fromLTWH(0, 0, sz.width, 70),
        );

        final title = texts.isNotEmpty ? texts.first : 'Slayt ${i + 1}';
        g.drawString(
          title,
          titleFont,
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(28, 22, sz.width - 56, 36),
        );

        // Gövde metinleri / Maddeler (Düzeltildi: bounds positional yapıldı)
        double y = 100;
        for (int ti = 1; ti < texts.length; ti++) {
          if (y > sz.height - 50) break;
          final line = texts[ti];
          g.drawEllipse(
            Rect.fromLTWH(36, y + 5, 5, 5),
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(41, 128, 185)),
          );
          g.drawString(
            line,
            bodyFont,
            brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(40, 40, 40)),
            bounds: Rect.fromLTWH(50, y, sz.width - 80, 24),
          );
          y += 26;
        }

        // Alt bilgi (Düzeltildi: grey fırçası PdfSolidBrush yapıldı)
        g.drawString(
          'Slayt ${i + 1} / ${slideFiles.length}',
          numFont,
          brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(128, 128, 128)),
          bounds: Rect.fromLTWH(0, sz.height - 24, sz.width - 24, 18),
          format: sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.right),
        );
      }

      final outPdf = Uint8List.fromList(await doc.save());
      doc.dispose();
      return outPdf;
    });

    if (out == null) return;
    final stem = name.substring(0, name.lastIndexOf('.'));
    await _saveAndOpen(out, '$stem.pdf');
  }

  // ---------- 4. HTML / MARKDOWN -> PDF ----------

  Future<void> _htmlMdToPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['html', 'htm', 'md', 'txt'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('Belge PDF\'e dönüştürülüyor...', () async {
      String raw = utf8.decode(bytes, allowMalformed: true);
      raw = raw.replaceAll(RegExp(r'<br\s*/?>|</p>|</div>', caseSensitive: false), '\n');
      raw = raw.replaceAll(RegExp(r'<[^>]+>'), '');
      raw = raw.replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
      return PdfService.createPdfFromText(
        title: name.substring(0, name.lastIndexOf('.')),
        body: raw.trim(),
      );
    });

    if (out == null) return;
    final stem = name.substring(0, name.lastIndexOf('.'));
    await _saveAndOpen(out, '$stem.pdf');
  }

  // ---------- 5. PDF -> PDF/A (RESMI ARSIV) ----------

  Future<void> _pdfToPdfA() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('PDF/A-1b arşiv standardına dönüştürülüyor...', () async {
      final src = sfpdf.PdfDocument(inputBytes: bytes);
      final outDoc = sfpdf.PdfDocument(conformanceLevel: sfpdf.PdfConformanceLevel.a1b);
      try {
        for (int i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final sec = outDoc.sections!.add();
          sec.pageSettings.size = tpl.size;
          sec.pageSettings.margins.all = 0;
          final dp = sec.pages.add();
          dp.graphics.drawPdfTemplate(tpl, Offset.zero);
          dp.rotation = sp.rotation;
        }
        return Uint8List.fromList(await outDoc.save());
      } finally {
        src.dispose();
        outDoc.dispose();
      }
    });

    if (out == null) return;
    final stem = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
    await _saveAndOpen(out, '${stem}_PDFA.pdf');
    _msg('Resmi PDF/A standardına dönüştürüldü.');
  }

  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Row(
            children: [
              Text(
                'Gelişmiş Dönüştürücüler',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'İNTERNETSİZ',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade800,
                  ),
                ),
              ),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.72,
          children: [
            _tile(Icons.table_chart_outlined, 'Excel/CSV → PDF',
                Colors.teal, _excelCsvToPdf),
            _tile(Icons.grid_on_outlined, 'PDF → Excel/CSV',
                Colors.green.shade700, _pdfToExcelCsv),
            _tile(Icons.slideshow_outlined, 'PowerPoint → PDF',
                Colors.deepOrange, _pptxToPdf),
            _tile(Icons.code_outlined, 'HTML/MD → PDF',
                Colors.indigo, _htmlMdToPdf),
            _tile(Icons.verified_outlined, 'PDF → PDF/A',
                Colors.blueGrey.shade700, _pdfToPdfA),
          ],
        ),
      ],
    );
  }
}
