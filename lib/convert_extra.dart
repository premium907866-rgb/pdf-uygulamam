import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'docx_utils.dart';

// Eksik popüler dönüştürücüler (internetsiz): PDF -> PowerPoint, PDF -> Excel, PDF -> JPG.
class ConvertExtra {
  static void _msg(BuildContext c, String t) {
    if (!c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
  }

  static Future<T?> _busy<T>(
    BuildContext context,
    String message,
    Future<T> Function() job,
  ) async {
    if (!context.mounted) return null;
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
      _msg(context, 'Hata: $e');
      return null;
    } finally {
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  static Future<({String name, Uint8List bytes})?> _pick() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (name: picked.name as String, bytes: bytes);
  }

  static String _stem(String n) {
    final dot = n.lastIndexOf('.');
    return dot > 0 ? n.substring(0, dot) : n;
  }

  static Future<void> _share(List<(String, Uint8List)> files, String subject) async {
    final tmpBase = await getTemporaryDirectory();
    final dir = Directory('${tmpBase.path}/share_out');
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    await dir.create(recursive: true);
    final xs = <XFile>[];
    for (final f in files) {
      final file = File('${dir.path}/${f.$1}');
      await file.writeAsBytes(f.$2, flush: true);
      xs.add(XFile(file.path));
    }
    await SharePlus.instance.share(ShareParams(files: xs, subject: subject));
  }

  static Future<List<Uint8List>> _raster(Uint8List bytes, double dpi) async {
    final out = <Uint8List>[];
    await for (final page in Printing.raster(bytes, dpi: dpi)) {
      out.add(await page.toPng());
    }
    return out;
  }

  // ---------------- PDF -> JPG ----------------

  static Future<void> pdfToJpg(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final jpgs = await _busy<List<Uint8List>>(context, 'JPG oluşturuluyor...', () async {
      final pngs = await _raster(p.bytes, 150);
      if (pngs.isEmpty) throw 'Sayfalar okunamadı.';
      return Isolate.run<List<Uint8List>>(() {
        final out = <Uint8List>[];
        for (final png in pngs) {
          final im = img.decodePng(png);
          if (im == null) continue;
          out.add(Uint8List.fromList(img.encodeJpg(im, quality: 88)));
        }
        return out;
      });
    });
    if (jpgs == null || jpgs.isEmpty) return;
    final stem = _stem(p.name);
    final files = <(String, Uint8List)>[];
    for (int i = 0; i < jpgs.length; i++) {
      files.add(('${stem}_sayfa_${i + 1}.jpg', jpgs[i]));
    }
    await _share(files, '$stem (${jpgs.length} JPG)');
  }

  // ---------------- PDF -> PowerPoint ----------------

  static Future<void> pdfToPptx(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final out = await _busy<Uint8List>(context, 'PowerPoint oluşturuluyor...', () async {
      const dpi = 110.0;
      final pngs = await _raster(p.bytes, dpi);
      if (pngs.isEmpty) throw 'Sayfalar okunamadı.';
      return _buildPptx(pngs, dpi);
    });
    if (out == null) return;
    final stem = _stem(p.name);
    await _share([('$stem.pptx', out)], '$stem.pptx');
  }

  static (int, int) _pngSize(Uint8List b) {
    if (b.length < 24) return (800, 1100);
    final bd = ByteData.sublistView(b);
    return (bd.getUint32(16), bd.getUint32(20));
  }

  static const String _ns =
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
  static const String _hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  static const String _grp =
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
      '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';

  static Uint8List _u8(String s) => Uint8List.fromList(utf8.encode(s));

  static Uint8List _buildPptx(List<Uint8List> pngs, double dpi) {
    final first = _pngSize(pngs.first);
    final cx = (first.$1 * 72 / dpi * 12700).round();
    final cy = (first.$2 * 72 / dpi * 12700).round();
    final n = pngs.length;
    final files = <String, Uint8List>{};

    final ct = StringBuffer(
      '$_hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/>'
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
    );
    for (int i = 1; i <= n; i++) {
      ct.write(
        '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
      );
    }
    ct.write('</Types>');
    files['[Content_Types].xml'] = _u8(ct.toString());

    files['_rels/.rels'] = _u8(
      '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>'
      '</Relationships>',
    );

    final ids = StringBuffer();
    final prels = StringBuffer(
      '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>',
    );
    for (int i = 1; i <= n; i++) {
      ids.write('<p:sldId id="${255 + i}" r:id="rId${i + 1}"/>');
      prels.write(
        '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$i.xml"/>',
      );
    }
    prels.write(
      '<Relationship Id="rId${n + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>'
      '</Relationships>',
    );
    files['ppt/_rels/presentation.xml.rels'] = _u8(prels.toString());
    files['ppt/presentation.xml'] = _u8(
      '$_hdr<p:presentation $_ns>'
      '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
      '<p:sldIdLst>$ids</p:sldIdLst>'
      '<p:sldSz cx="$cx" cy="$cy"/><p:notesSz cx="6858000" cy="9144000"/>'
      '</p:presentation>',
    );

    files['ppt/slideMasters/slideMaster1.xml'] = _u8(
      '$_hdr<p:sldMaster $_ns><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
      '<p:spTree>$_grp</p:spTree></p:cSld>'
      '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
      '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
      '</p:sldMaster>',
    );
    files['ppt/slideMasters/_rels/slideMaster1.xml.rels'] = _u8(
      '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>'
      '</Relationships>',
    );
    files['ppt/slideLayouts/slideLayout1.xml'] = _u8(
      '$_hdr<p:sldLayout $_ns type="blank" preserve="1"><p:cSld name="Bos">'
      '<p:spTree>$_grp</p:spTree></p:cSld>'
      '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>',
    );
    files['ppt/slideLayouts/_rels/slideLayout1.xml.rels'] = _u8(
      '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>'
      '</Relationships>',
    );

    const clr =
        '<a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1>'
        '<a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
        '<a:dk2><a:srgbClr val="44546A"/></a:dk2><a:lt2><a:srgbClr val="E7E6E6"/></a:lt2>'
        '<a:accent1><a:srgbClr val="4472C4"/></a:accent1><a:accent2><a:srgbClr val="ED7D31"/></a:accent2>'
        '<a:accent3><a:srgbClr val="A5A5A5"/></a:accent3><a:accent4><a:srgbClr val="FFC000"/></a:accent4>'
        '<a:accent5><a:srgbClr val="5B9BD5"/></a:accent5><a:accent6><a:srgbClr val="70AD47"/></a:accent6>'
        '<a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink>';
    const fill = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const ln = '<a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>';
    const eff = '<a:effectStyle><a:effectLst/></a:effectStyle>';
    const font =
        '<a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/>';
    files['ppt/theme/theme1.xml'] = _u8(
      '$_hdr<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office"><a:themeElements>'
      '<a:clrScheme name="Office">$clr</a:clrScheme>'
      '<a:fontScheme name="Office"><a:majorFont>$font</a:majorFont><a:minorFont>$font</a:minorFont></a:fontScheme>'
      '<a:fmtScheme name="Office"><a:fillStyleLst>$fill$fill$fill</a:fillStyleLst>'
      '<a:lnStyleLst>$ln$ln$ln</a:lnStyleLst>'
      '<a:effectStyleLst>$eff$eff$eff</a:effectStyleLst>'
      '<a:bgFillStyleLst>$fill$fill$fill</a:bgFillStyleLst></a:fmtScheme>'
      '</a:themeElements></a:theme>',
    );

    for (int i = 1; i <= n; i++) {
      final sz = _pngSize(pngs[i - 1]);
      var w = sz.$1 * 72 / dpi * 12700;
      var h = sz.$2 * 72 / dpi * 12700;
      final k = math.min(cx / w, cy / h);
      w *= k;
      h *= k;
      final ox = ((cx - w) / 2).round();
      final oy = ((cy - h) / 2).round();
      files['ppt/slides/slide$i.xml'] = _u8(
        '$_hdr<p:sld $_ns><p:cSld><p:spTree>$_grp'
        '<p:pic><p:nvPicPr><p:cNvPr id="2" name="Sayfa $i"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$ox" y="$oy"/><a:ext cx="${w.round()}" cy="${h.round()}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>'
        '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>',
      );
      files['ppt/slides/_rels/slide$i.xml.rels'] = _u8(
        '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image$i.png"/>'
        '</Relationships>',
      );
      files['ppt/media/image$i.png'] = pngs[i - 1];
    }
    return DocxUtils.writeZip(files);
  }

  // ---------------- PDF -> Excel (.xlsx) ----------------

  static Future<void> pdfToXlsx(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final out = await _busy<Uint8List?>(context, 'Excel oluşturuluyor...', () async {
      final bytes = p.bytes;
      return Isolate.run<Uint8List?>(() => _xlsxCore(bytes));
    });
    if (!context.mounted) return;
    if (out == null) {
      _msg(context, 'PDF içinde tablo/metin bulunamadı.');
      return;
    }
    final stem = _stem(p.name);
    await _share([('$stem.xlsx', out)], '$stem.xlsx');
  }

  static String _col(int i) {
    var s = '';
    var n = i + 1;
    while (n > 0) {
      final m = (n - 1) % 26;
      s = String.fromCharCode(65 + m) + s;
      n = (n - 1) ~/ 26;
    }
    return s;
  }

  static String _x(String s) => s
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static Uint8List? _xlsxCore(Uint8List bytes) {
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      final ext = sf.PdfTextExtractor(doc);
      final sheets = <String>[];
      final numRe = RegExp(r'^-?(0|[1-9][0-9]*)([.,][0-9]{1,2}|[.,][0-9]{4,})?$');
      for (int pi = 0; pi < doc.pages.count; pi++) {
        List<sf.TextLine> lines;
        try {
          lines = ext.extractTextLines(startPageIndex: pi, endPageIndex: pi);
        } catch (_) {
          continue;
        }
        final rows = StringBuffer();
        var r = 0;
        for (final ln in lines) {
          // Kelimeleri boşluk boşluğuna göre hücrelere böl.
          final cells = <StringBuffer>[];
          double? prevR;
          for (final w in ln.wordCollection) {
            final t = w.text.trim();
            if (t.isEmpty) continue;
            final fs = (w.fontSize > 3 && w.fontSize < 200) ? w.fontSize : 11.0;
            final b = w.bounds;
            if (cells.isEmpty || prevR == null || b.left - prevR > math.max(fs * 0.9, 6.0)) {
              cells.add(StringBuffer(t));
            } else {
              cells.last.write(' $t');
            }
            prevR = b.right;
          }
          if (cells.isEmpty) continue;
          r++;
          rows.write('<row r="$r">');
          for (int c = 0; c < cells.length; c++) {
            final t = cells[c].toString();
            final ref = '${_col(c)}$r';
            if (numRe.hasMatch(t)) {
              rows.write('<c r="$ref"><v>${t.replaceAll(',', '.')}</v></c>');
            } else {
              rows.write(
                '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_x(t)}</t></is></c>',
              );
            }
          }
          rows.write('</row>');
        }
        if (r == 0) continue;
        sheets.add(
          '$_hdr<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>$rows</sheetData></worksheet>',
        );
      }
      if (sheets.isEmpty) return null;

      final files = <String, Uint8List>{};
      final ct = StringBuffer(
        '$_hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>',
      );
      final wb = StringBuffer(
        '$_hdr<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>',
      );
      final rels = StringBuffer(
        '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
      );
      for (int i = 1; i <= sheets.length; i++) {
        ct.write(
          '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
        );
        wb.write('<sheet name="Sayfa $i" sheetId="$i" r:id="rId$i"/>');
        rels.write(
          '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>',
        );
        files['xl/worksheets/sheet$i.xml'] = _u8(sheets[i - 1]);
      }
      ct.write('</Types>');
      wb.write('</sheets></workbook>');
      rels.write('</Relationships>');
      files['[Content_Types].xml'] = _u8(ct.toString());
      files['xl/workbook.xml'] = _u8(wb.toString());
      files['xl/_rels/workbook.xml.rels'] = _u8(rels.toString());
      files['_rels/.rels'] = _u8(
        '$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>',
      );
      return DocxUtils.writeZip(files);
    } finally {
      doc.dispose();
    }
  }
}
