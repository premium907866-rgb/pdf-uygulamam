import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'docx_utils.dart';
import 'studio_models.dart';

// Slayt ve belge dışa aktarma: PDF, PPTX, DOCX.
class StudioExport {
  static Uint8List? _fontBytes;
  static bool _fontTried = false;

  static Future<void> _loadFont() async {
    if (_fontTried) return;
    _fontTried = true;
    try {
      final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _fontBytes = d.buffer.asUint8List();
    } catch (_) {}
  }

  static sf.PdfFont _font(double size, bool bold) {
    final style = bold ? sf.PdfFontStyle.bold : sf.PdfFontStyle.regular;
    final b = _fontBytes;
    if (b != null) return sf.PdfTrueTypeFont(b, size, style: style);
    return sf.PdfStandardFont(sf.PdfFontFamily.helvetica, size, style: style);
  }

  static String _t(String s) {
    if (_fontBytes != null) return s;
    const m = {'ç': 'c', 'Ç': 'C', 'ı': 'i', 'İ': 'I', 'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ö': 'o', 'Ö': 'O', 'ü': 'u', 'Ü': 'U', '•': '-'};
    var o = s;
    m.forEach((k, v) => o = o.replaceAll(k, v));
    return o;
  }

  static sf.PdfColor _pc(Color c) {
    final v = c.toARGB32();
    return sf.PdfColor((v >> 16) & 255, (v >> 8) & 255, v & 255);
  }

  static String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  static String _esc(String s) => s
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static Uint8List _u8(String s) => Uint8List.fromList(utf8.encode(s));

  static bool _isPng(Uint8List b) => b.length > 4 && b[0] == 0x89 && b[1] == 0x50;

  // ---------------- Slayt -> PDF ----------------
  static Future<Uint8List> slidesToPdf(List<Slide> slides) async {
    await _loadFont();
    final doc = sf.PdfDocument();
    try {
      doc.pageSettings.size = const Size(960, 540);
      doc.pageSettings.margins.all = 0;
      for (final s in slides) {
        final page = doc.pages.add();
        final g = page.graphics;
        g.drawRectangle(brush: sf.PdfSolidBrush(_pc(s.bg)), bounds: const Rect.fromLTWH(0, 0, 960, 540));
        for (final e in s.els) {
          final r = Rect.fromLTWH(e.r.left * 960, e.r.top * 540, e.r.width * 960, e.r.height * 540);
          if (e.type == 's') {
            final b = sf.PdfSolidBrush(_pc(e.fill));
            if (e.shape == 1) {
              g.drawEllipse(r, brush: b);
            } else {
              g.drawRectangle(brush: b, bounds: r);
            }
          } else if (e.type == 'i' && e.img != null) {
            g.drawImage(sf.PdfBitmap(e.img!), r);
          } else if (e.type == 't' && e.text.trim().isNotEmpty) {
            final al = e.align == 1 ? sf.PdfTextAlignment.center : (e.align == 2 ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left);
            g.drawString(
              _t(e.text),
              _font(e.fs * 540, e.bold),
              brush: sf.PdfSolidBrush(_pc(e.color)),
              bounds: r,
              format: sf.PdfStringFormat(alignment: al),
            );
          }
        }
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }

  // ---------------- Slayt -> PPTX ----------------
  static const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
  static const _hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  static const _grp = '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';

  static Uint8List slidesToPptx(List<Slide> slides) {
    const w = 12192000;
    const h = 6858000;
    final files = <String, Uint8List>{};
    final ct = StringBuffer('$_hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
        '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
        '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
        '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>');
    final presRels = StringBuffer('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>');
    final sldIds = StringBuffer();
    var media = 0;
    for (var i = 0; i < slides.length; i++) {
      final s = slides[i];
      final n = i + 1;
      final rels = StringBuffer('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>');
      final sp = StringBuffer();
      var id = 2;
      var rid = 2;
      for (final e in s.els) {
        final x = (e.r.left * w).round();
        final y = (e.r.top * h).round();
        final cx = (e.r.width * w).round();
        final cy = (e.r.height * h).round();
        final xf = '<a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>';
        if (e.type == 's') {
          final prst = e.shape == 1 ? 'ellipse' : 'rect';
          sp.write('<p:sp><p:nvSpPr><p:cNvPr id="${id++}" name="Şekil"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
              '<p:spPr>$xf<a:prstGeom prst="$prst"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="${_hex(e.fill)}"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr></p:sp>');
        } else if (e.type == 'i' && e.img != null) {
          media++;
          final ext = _isPng(e.img!) ? 'png' : 'jpeg';
          files['ppt/media/image$media.$ext'] = e.img!;
          rels.write('<Relationship Id="rId$rid" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image$media.$ext"/>');
          sp.write('<p:pic><p:nvPicPr><p:cNvPr id="${id++}" name="Resim"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
              '<p:blipFill><a:blip r:embed="rId$rid"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
              '<p:spPr>$xf<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>');
          rid++;
        } else if (e.type == 't') {
          final algn = e.align == 1 ? 'ctr' : (e.align == 2 ? 'r' : 'l');
          final sz = (e.fs * 540 * 100).round();
          final paras = StringBuffer();
          for (final line in e.text.split('\n')) {
            paras.write('<a:p><a:pPr algn="$algn"/><a:r><a:rPr lang="tr-TR" sz="$sz" b="${e.bold ? 1 : 0}" dirty="0">'
                '<a:solidFill><a:srgbClr val="${_hex(e.color)}"/></a:solidFill></a:rPr><a:t>${_esc(line)}</a:t></a:r></a:p>');
          }
          sp.write('<p:sp><p:nvSpPr><p:cNvPr id="${id++}" name="Metin"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
              '<p:spPr>$xf<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
              '<p:txBody><a:bodyPr wrap="square" rtlCol="0"><a:noAutofit/></a:bodyPr><a:lstStyle/>$paras</p:txBody></p:sp>');
        }
      }
      rels.write('</Relationships>');
      final slideXml = '$_hdr<p:sld $_ns><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="${_hex(s.bg)}"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>'
          '<p:spTree>$_grp$sp</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
      files['ppt/slides/slide$n.xml'] = _u8(slideXml);
      files['ppt/slides/_rels/slide$n.xml.rels'] = _u8(rels.toString());
      ct.write('<Override PartName="/ppt/slides/slide$n.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>');
      presRels.write('<Relationship Id="rId${n + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$n.xml"/>');
      sldIds.write('<p:sldId id="${255 + n}" r:id="rId${n + 1}"/>');
    }
    presRels.write('<Relationship Id="rId${slides.length + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/></Relationships>');
    ct.write('</Types>');

    files['[Content_Types].xml'] = _u8(ct.toString());
    files['_rels/.rels'] = _u8('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>');
    files['ppt/presentation.xml'] = _u8('$_hdr<p:presentation $_ns><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '<p:sldIdLst>$sldIds</p:sldIdLst><p:sldSz cx="$w" cy="$h"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>');
    files['ppt/_rels/presentation.xml.rels'] = _u8(presRels.toString());
    files['ppt/slideMasters/slideMaster1.xml'] = _u8('$_hdr<p:sldMaster $_ns><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
        '<p:spTree>$_grp</p:spTree></p:cSld>'
        '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
        '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
        '<p:txStyles><p:titleStyle><a:lvl1pPr><a:defRPr/></a:lvl1pPr></p:titleStyle><p:bodyStyle><a:lvl1pPr><a:defRPr/></a:lvl1pPr></p:bodyStyle><p:otherStyle><a:lvl1pPr><a:defRPr/></a:lvl1pPr></p:otherStyle></p:txStyles></p:sldMaster>');
    files['ppt/slideMasters/_rels/slideMaster1.xml.rels'] = _u8('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/></Relationships>');
    files['ppt/slideLayouts/slideLayout1.xml'] = _u8('$_hdr<p:sldLayout $_ns type="blank" preserve="1"><p:cSld name="Boş"><p:spTree>$_grp</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>');
    files['ppt/slideLayouts/_rels/slideLayout1.xml.rels'] = _u8('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>');
    const fill3 = '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const ln = '<a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>';
    const eff = '<a:effectStyle><a:effectLst/></a:effectStyle>';
    files['ppt/theme/theme1.xml'] = _u8('$_hdr<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Tema"><a:themeElements>'
        '<a:clrScheme name="Tema"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1>'
        '<a:dk2><a:srgbClr val="1F2937"/></a:dk2><a:lt2><a:srgbClr val="E5E7EB"/></a:lt2>'
        '<a:accent1><a:srgbClr val="4472C4"/></a:accent1><a:accent2><a:srgbClr val="ED7D31"/></a:accent2><a:accent3><a:srgbClr val="A5A5A5"/></a:accent3>'
        '<a:accent4><a:srgbClr val="FFC000"/></a:accent4><a:accent5><a:srgbClr val="5B9BD5"/></a:accent5><a:accent6><a:srgbClr val="70AD47"/></a:accent6>'
        '<a:hlink><a:srgbClr val="0563C1"/></a:hlink><a:folHlink><a:srgbClr val="954F72"/></a:folHlink></a:clrScheme>'
        '<a:fontScheme name="Tema"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
        '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>'
        '<a:fmtScheme name="Tema"><a:fillStyleLst>$fill3</a:fillStyleLst><a:lnStyleLst>$ln$ln$ln</a:lnStyleLst>'
        '<a:effectStyleLst>$eff$eff$eff</a:effectStyleLst><a:bgFillStyleLst>$fill3</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>');
    return DocxUtils.writeZip(files);
  }

  // ---------------- Belge -> PDF ----------------
  static Future<Uint8List> docToPdf(String title, List<DBlock> blocks) async {
    await _loadFont();
    final doc = sf.PdfDocument();
    try {
      doc.pageSettings.size = sf.PdfPageSize.a4;
      doc.pageSettings.margins.all = 0;
      var page = doc.pages.add();
      final pw = page.getClientSize().width;
      final ph = page.getClientSize().height;
      const mx = 50.0;
      const top = 54.0;
      final cw = pw - 2 * mx;
      var y = top;
      final black = sf.PdfSolidBrush(sf.PdfColor(25, 25, 30));

      void textBlock(String text, double size, bool bold, {bool center = false, double gap = 8, double indent = 0}) {
        final f = _font(size, bold);
        final t = _t(text);
        final h = f.measureString(t, layoutArea: Size(cw - indent, 0)).height + 2;
        if (y + h > ph - top && y > top) {
          page = doc.pages.add();
          y = top;
        }
        page.graphics.drawString(
          t,
          f,
          brush: black,
          bounds: Rect.fromLTWH(mx + indent, y, cw - indent, h),
          format: sf.PdfStringFormat(alignment: center ? sf.PdfTextAlignment.center : sf.PdfTextAlignment.left),
        );
        y += h + gap;
      }

      if (title.trim().isNotEmpty) textBlock(title.trim(), 26, true, center: true, gap: 18);
      for (final b in blocks) {
        if (b.type == 'img' && b.img != null) {
          final bmp = sf.PdfBitmap(b.img!);
          var w = bmp.width.toDouble();
          var h = bmp.height.toDouble();
          final k = (cw * 0.9 / w).clamp(0.0, 1.0).toDouble();
          w *= k;
          h *= k;
          final maxH = ph - 2 * top;
          if (h > maxH) {
            w *= maxH / h;
            h = maxH;
          }
          if (y + h > ph - top) {
            page = doc.pages.add();
            y = top;
          }
          page.graphics.drawImage(bmp, Rect.fromLTWH(mx + (cw - w) / 2, y, w, h));
          y += h + 10;
        } else if (b.type == 'h1') {
          textBlock(b.text, 20, true, gap: 8);
        } else if (b.type == 'h2') {
          textBlock(b.text, 15.5, true, gap: 6);
        } else if (b.type == 'b') {
          for (final line in b.text.split('\n')) {
            textBlock('• $line', 11.5, false, gap: 3, indent: 14);
          }
          y += 4;
        } else if (b.type == 'p') {
          for (final line in b.text.split('\n')) {
            if (line.trim().isEmpty) {
              y += 8;
            } else {
              textBlock(line, 11.5, false, gap: 5);
            }
          }
        }
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }

  // ---------------- Belge -> DOCX ----------------
  static Uint8List docToDocx(String title, List<DBlock> blocks) {
    final body = StringBuffer();
    final files = <String, Uint8List>{};
    final rels = StringBuffer('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    var media = 0;

    String para(String text, int sz, bool bold, {String jc = 'left', int ind = 0, int after = 120}) {
      final ppr = '<w:pPr><w:spacing w:after="$after"/>${ind > 0 ? '<w:ind w:left="$ind"/>' : ''}<w:jc w:val="$jc"/></w:pPr>';
      final rpr = '<w:rPr>${bold ? '<w:b/>' : ''}<w:sz w:val="$sz"/><w:szCs w:val="$sz"/></w:rPr>';
      return '<w:p>$ppr<w:r>$rpr<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
    }

    if (title.trim().isNotEmpty) body.write(para(title.trim(), 52, true, jc: 'center', after: 240));
    for (final b in blocks) {
      if (b.type == 'img' && b.img != null) {
        media++;
        final png = _isPng(b.img!);
        final ext = png ? 'png' : 'jpeg';
        files['word/media/image$media.$ext'] = b.img!;
        rels.write('<Relationship Id="rIdI$media" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image$media.$ext"/>');
        final bmp = sf.PdfBitmap(b.img!);
        const maxW = 5400000.0;
        var cx = bmp.width * 9525.0;
        var cy = bmp.height * 9525.0;
        if (cx > maxW) {
          cy = cy * maxW / cx;
          cx = maxW;
        }
        body.write('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
            '<wp:extent cx="${cx.round()}" cy="${cy.round()}"/><wp:docPr id="$media" name="Resim $media"/>'
            '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
            '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="$media" name="image$media.$ext"/><pic:cNvPicPr/></pic:nvPicPr>'
            '<pic:blipFill><a:blip r:embed="rIdI$media"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
            '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${cx.round()}" cy="${cy.round()}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
            '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>');
      } else if (b.type == 'h1') {
        body.write(para(b.text, 40, true, after: 160));
      } else if (b.type == 'h2') {
        body.write(para(b.text, 30, true));
      } else if (b.type == 'b') {
        for (final line in b.text.split('\n')) {
          body.write(para('• $line', 24, false, ind: 360, after: 60));
        }
      } else {
        for (final line in b.text.split('\n')) {
          body.write(line.trim().isEmpty ? '<w:p/>' : para(line, 24, false));
        }
      }
    }
    rels.write('</Relationships>');

    files['[Content_Types].xml'] = _u8('$_hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>');
    files['_rels/.rels'] = _u8('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>');
    files['word/_rels/document.xml.rels'] = _u8(rels.toString());
    files['word/document.xml'] = _u8('$_hdr<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">'
        '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return DocxUtils.writeZip(files);
  }
}
