import 'page_copy.dart';
import 'tool_registry.dart';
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
import 'html_pdf.dart';
import 'pptx_view.dart' show pptxToPdfBytes;
import 'table_extract.dart';
import 'convert_extra.dart';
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(text)));
  }

  Future<T?> _busy<T>(String message, Future<T> Function() job) async {
    if (!mounted) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          content: Row(
            children: [
              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, strokeCap: StrokeCap.round)),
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
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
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
          displayFile: file,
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

  // Tirnakli alanlar (icinde ayirici, satir sonu ya da "" olabilir) korunur.
  List<List<String>> _parseCsv(String content) {
    var text = content.startsWith('\uFEFF') ? content.substring(1) : content;
    text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    // Ayirici ilk satirdan bulunur.
    final count = <String, int>{';': 0, '\t': 0, ',': 0};
    var inQ = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch == '"') inQ = !inQ;
      if (!inQ && ch == '\n') break;
      if (!inQ && count.containsKey(ch)) count[ch] = count[ch]! + 1;
    }
    var sep = ',';
    if (count[';']! > 0) {
      sep = ';';
    } else if (count['\t']! > 0) {
      sep = '\t';
    }

    final rows = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quoted = false;
    void endCell() {
      row.add(cell.toString().trim());
      cell.clear();
    }

    void endRow() {
      endCell();
      if (row.any((c) => c.isNotEmpty)) rows.add(row);
      row = <String>[];
    }

    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (quoted) {
        if (ch == '"') {
          if (i + 1 < text.length && text[i + 1] == '"') {
            cell.write('"');
            i++;
          } else {
            quoted = false;
          }
        } else {
          cell.write(ch);
        }
      } else if (ch == '"' && cell.toString().trim().isEmpty) {
        cell.clear();
        quoted = true;
      } else if (ch == sep) {
        endCell();
      } else if (ch == '\n') {
        endRow();
      } else {
        cell.write(ch);
      }
    }
    if (cell.isNotEmpty || row.isNotEmpty) endRow();
    return rows;
  }

  static String _xmlText(String s) => s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);'), (m) {
        final e = m.group(1)!;
        switch (e) {
          case 'amp':
            return '&';
          case 'lt':
            return '<';
          case 'gt':
            return '>';
          case 'quot':
            return '"';
          case 'apos':
            return "'";
        }
        final code = e.startsWith('#x') ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
        return (code == null || code > 0x10FFFF) ? m.group(0)! : String.fromCharCode(code);
      });

  List<List<String>> _parseXlsxRows(Uint8List bytes) {
    final files = DocxUtils.readZip(bytes);
    final tText = RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true);
    String joinText(String xml) => _xmlText(tText.allMatches(xml).map((m) => m.group(1) ?? '').join());
    final shared = <String>[];
    final ss = files['xl/sharedStrings.xml'];
    if (ss != null) {
      final xml = utf8.decode(ss, allowMalformed: true);
      for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(xml)) {
        shared.add(joinText(m.group(1) ?? ''));
      }
    }
    final sheetNames = files.keys
        .where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'))
        .toList()..sort();
    if (sheetNames.isEmpty) throw Exception('Excel sayfası bulunamadı.');

    final rows = <List<String>>[];
    final xml = utf8.decode(files[sheetNames.first]!, allowMalformed: true);
    for (final row in RegExp(r'<row\b[^>]*?(?:/>|>(.*?)</row>)', dotAll: true).allMatches(xml)) {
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
        } else if (type == 'inlineStr') {
          val = joinText(body);
        } else {
          val = _xmlText(v ?? '');
        }
        // Bos hucreler dosyada yazilmaz: sutun, hucre adresinden bulunur.
        final ref = RegExp(r'\br="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
        if (ref != null) {
          var col = 0;
          for (final u in ref.codeUnits) {
            col = col * 26 + (u - 64);
          }
          while (cells.length < col - 1 && cells.length < 16384) {
            cells.add('');
          }
        }
        cells.add(val.trim());
      }
      if (cells.any((c) => c.isNotEmpty)) rows.add(cells);
    }
    return rows;
  }

  Future<void> _excelCsvToPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['xlsx', 'csv']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;
    final isXlsx = name.toLowerCase().endsWith('.xlsx');

    final out = await _busy('Tablo PDF\'e dönüştürülüyor...', () async {
      final List<List<String>> rows = isXlsx ? _parseXlsxRows(bytes) : _parseCsv(utf8.decode(bytes, allowMalformed: true));
      if (rows.isEmpty) throw Exception('Tabloda veri bulunamadı.');

      int maxCols = 0;
      for (final r in rows) { if (r.length > maxCols) maxCols = r.length; }
      if (maxCols == 0) throw Exception('Geçerli sütun bulunamadı.');

      final doc = sfpdf.PdfDocument();
      final fontBytes = await _getFontBytes();
      final isLand = maxCols > 5;
      final sec = doc.sections!.add();
      sec.pageSettings.orientation = pageOrientation(isLand ? Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width) : sfpdf.PdfPageSize.a4);
      sec.pageSettings.size = isLand ? Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width) : sfpdf.PdfPageSize.a4;
      sec.pageSettings.margins.all = 20;

      final font = (fontBytes != null) ? sfpdf.PdfTrueTypeFont(fontBytes, 9) : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 9);
      final headerFont = (fontBytes != null) ? sfpdf.PdfTrueTypeFont(fontBytes, 10, style: sfpdf.PdfFontStyle.bold) : sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, 10, style: sfpdf.PdfFontStyle.bold);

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
        headerRow.cells[c].value = (c < rows.first.length && rows.first[c].isNotEmpty) ? rows.first[c] : 'Sütun ${c + 1}';
      }

      for (int r = 1; r < rows.length; r++) {
        final gridRow = grid.rows.add();
        gridRow.style = sfpdf.PdfGridRowStyle(
          font: font,
          backgroundBrush: (r % 2 == 0) ? sfpdf.PdfSolidBrush(sfpdf.PdfColor(245, 247, 250)) : sfpdf.PdfBrushes.white,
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

  Future<void> _pdfToExcelCsv() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final csvData = await _busy('Tablo verileri ayıklanıyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes);
      final extractor = sfpdf.PdfTextExtractor(doc);
      // Excel'in Turkce ayarinda sutunlar dogru acilsin diye ';' ve BOM.
      final sb = StringBuffer('\uFEFF');
      var count = 0;
      try {
        for (int pi = 0; pi < doc.pages.count; pi++) {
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

    if (csvData == null || csvData.trim().isEmpty) {
      _msg('Tablo bulunamadı.');
      return;
    }

    final stem = name.substring(0, name.lastIndexOf('.'));
    await _shareFile(Uint8List.fromList(utf8.encode(csvData)), '$stem.csv');
    _msg('CSV hazırlandı ve paylaşıldı.');
  }

  Future<void> _pptxToPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pptx']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('Sunum dönüştürülüyor...', () async {
      if (!mounted) throw 'İptal edildi.';
      return pptxToPdfBytes(context, bytes);
    });

    if (out == null) return;
    final stem = name.substring(0, name.lastIndexOf('.'));
    await _saveAndOpen(out, '$stem.pdf');
  }

  Future<void> _htmlMdToPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['html', 'htm', 'md', 'txt']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('Dönüştürülüyor...', () async {
      final raw = utf8.decode(bytes, allowMalformed: true);
      if (!mounted) throw 'İptal edildi.';
      return htmlMdToPdf(context, raw, name);
    });

    if (out == null) return;
    final stem = name.substring(0, name.lastIndexOf('.'));
    await _saveAndOpen(out, '$stem.pdf');
  }

  Future<void> _pdfToPdfA() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final name = picked.name as String;

    final out = await _busy('PDF/A standardına dönüştürülüyor...', () async {
      final src = sfpdf.PdfDocument(inputBytes: bytes);
      final outDoc = sfpdf.PdfDocument(conformanceLevel: sfpdf.PdfConformanceLevel.a1b);
      try {
        for (int i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final sec = outDoc.sections!.add();
          sec.pageSettings.orientation = pageOrientation(tpl.size);
          sec.pageSettings.size = tpl.size;
          sec.pageSettings.margins.all = 0;
          sec.pageSettings.rotate = sp.rotation;
          final dp = sec.pages.add();
          dp.graphics.drawPdfTemplate(tpl, Offset.zero);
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
  }

  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {
    ToolRegistry.reg(icon, label, color, onTap);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.10)],
                ),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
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
              Text('Ek Dönüştürücüler', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                child: const Text('PRO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green)),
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
            _tile(Icons.table_chart_outlined, 'Excel/CSV → PDF', Colors.teal, _excelCsvToPdf),
            _tile(Icons.grid_on_outlined, 'PDF → Excel/CSV', Colors.green.shade700, _pdfToExcelCsv),
            _tile(Icons.slideshow_outlined, 'PowerPoint → PDF', Colors.deepOrange, _pptxToPdf),
            _tile(Icons.code_outlined, 'HTML/MD → PDF', Colors.indigo, _htmlMdToPdf),
            _tile(Icons.verified_outlined, 'PDF → PDF/A', Colors.blueGrey.shade700, _pdfToPdfA),
            _tile(Icons.slideshow, 'PDF → PowerPoint', Colors.orange.shade800, () => ConvertExtra.pdfToPptx(context)),
            _tile(Icons.table_view, 'PDF → Excel (.xlsx)', Colors.green.shade800, () => ConvertExtra.pdfToXlsx(context)),
            _tile(Icons.image_outlined, 'PDF → JPG', Colors.pink.shade400, () => ConvertExtra.pdfToJpg(context)),
          ],
        ),
      ],
    );
  }
}
