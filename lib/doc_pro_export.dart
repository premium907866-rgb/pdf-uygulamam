import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'docx_utils.dart';

// Zengin belge bloğu: başlık, paragraf, madde, numaralı liste, alıntı, tablo, resim, ayırıcı.
class RBlock {
  String type; // h1 h2 p b n q table img hr
  String text;
  int align; // 0 sol, 1 orta, 2 sağ, 3 iki yana
  bool bold;
  bool italic;
  bool underline;
  Color? color;
  double scale;
  Uint8List? img;
  List<List<String>> cells;
  TextEditingController? c;
  List<List<TextEditingController>>? tc;

  RBlock(this.type, [this.text = ''])
      : align = 0,
        bold = false,
        italic = false,
        underline = false,
        scale = 1.0,
        cells = [];

  Map<String, dynamic> toJson() => {
        't': type,
        'x': text,
        'a': align,
        'b': bold,
        'i': italic,
        'u': underline,
        'c': color?.toARGB32(),
        's': scale,
        'img': img == null ? null : base64Encode(img!),
        'cells': cells,
      };

  static RBlock fromJson(Map j) {
    final b = RBlock((j['t'] as String?) ?? 'p', (j['x'] as String?) ?? '');
    b.align = (j['a'] as num?)?.toInt() ?? 0;
    b.bold = j['b'] == true;
    b.italic = j['i'] == true;
    b.underline = j['u'] == true;
    final c = j['c'];
    if (c is num) b.color = Color(c.toInt());
    b.scale = (j['s'] as num?)?.toDouble() ?? 1.0;
    final im = j['img'];
    if (im is String) b.img = base64Decode(im);
    final cl = j['cells'];
    if (cl is List) {
      b.cells = [for (final r in cl) [for (final x in (r as List)) '$x']];
    }
    return b;
  }
}

double kBaseSize(String t) {
  switch (t) {
    case 'h1':
      return 22;
    case 'h2':
      return 17;
    default:
      return 12;
  }
}

class DocProExport {
  static Uint8List? _fb;
  static bool _tried = false;

  static Future<void> _load() async {
    if (_tried) return;
    _tried = true;
    try {
      final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _fb = d.buffer.asUint8List();
    } catch (_) {}
  }

  static sf.PdfFont _font(double size, bool bold, bool italic, bool underline) {
    final st = bold
        ? sf.PdfFontStyle.bold
        : (italic ? sf.PdfFontStyle.italic : (underline ? sf.PdfFontStyle.underline : sf.PdfFontStyle.regular));
    final b = _fb;
    if (b != null) return sf.PdfTrueTypeFont(b, size, style: st);
    return sf.PdfStandardFont(sf.PdfFontFamily.helvetica, size, style: st);
  }

  static String _t(String s) {
    if (_fb != null) return s;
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

  static sf.PdfTextAlignment _al(int a) {
    switch (a) {
      case 1:
        return sf.PdfTextAlignment.center;
      case 2:
        return sf.PdfTextAlignment.right;
      case 3:
        return sf.PdfTextAlignment.justify;
      default:
        return sf.PdfTextAlignment.left;
    }
  }

  // ---------------- PDF ----------------
  static Future<Uint8List> toPdf(String title, List<RBlock> blocks, {String header = '', bool pageNums = true, String watermark = ''}) async {
    await _load();
    final doc = sf.PdfDocument();
    try {
      doc.pageSettings.size = sf.PdfPageSize.a4;
      doc.pageSettings.margins.all = 0;
      var page = doc.pages.add();
      final pw = page.getClientSize().width;
      final ph = page.getClientSize().height;
      const mx = 54.0;
      const top = 64.0;
      const bot = 60.0;
      final cw = pw - 2 * mx;
      var y = top;
      final dark = sf.PdfColor(28, 28, 34);

      void ensure(double h) {
        if (y + h > ph - bot && y > top) {
          page = doc.pages.add();
          y = top;
        }
      }

      double measure(String t, sf.PdfFont f, double w) => f.measureString(_t(t), layoutArea: Size(w, 0)).height + 2;

      void text(String t, double size, {bool bold = false, bool italic = false, bool underline = false, sf.PdfColor? color, int align = 0, double indent = 0, double gap = 6}) {
        final f = _font(size, bold, italic, underline);
        final w = cw - indent;
        final h = measure(t, f, w);
        ensure(h);
        page.graphics.drawString(
          _t(t),
          f,
          brush: sf.PdfSolidBrush(color ?? dark),
          bounds: Rect.fromLTWH(mx + indent, y, w, h),
          format: sf.PdfStringFormat(alignment: _al(align)),
        );
        y += h + gap;
      }

      if (title.trim().isNotEmpty) text(title.trim(), 26, bold: true, align: 1, gap: 16);
      var num = 0;
      for (final b in blocks) {
        if (b.type != 'n') num = 0;
        final size = kBaseSize(b.type) * b.scale;
        final col = b.color == null ? null : _pc(b.color!);
        switch (b.type) {
          case 'h1':
          case 'h2':
            for (final l in b.text.split('\n')) {
              text(l, size, bold: true, italic: b.italic, underline: b.underline, color: col, align: b.align, gap: 7);
            }
          case 'p':
            for (final l in b.text.split('\n')) {
              if (l.trim().isEmpty) {
                y += 8;
              } else {
                text(l, size, bold: b.bold, italic: b.italic, underline: b.underline, color: col, align: b.align);
              }
            }
          case 'b':
            for (final l in b.text.split('\n')) {
              if (l.trim().isNotEmpty) text('•  $l', size, bold: b.bold, italic: b.italic, color: col, indent: 14, gap: 3);
            }
            y += 4;
          case 'n':
            for (final l in b.text.split('\n')) {
              if (l.trim().isNotEmpty) {
                num++;
                text('$num.  $l', size, bold: b.bold, italic: b.italic, color: col, indent: 14, gap: 3);
              }
            }
            y += 4;
          case 'q':
            final f = _font(size, false, true, false);
            final h = measure(b.text, f, cw - 22);
            ensure(h);
            page.graphics.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(150, 150, 160)), bounds: Rect.fromLTWH(mx + 4, y, 3, h));
            page.graphics.drawString(_t(b.text), f, brush: sf.PdfSolidBrush(col ?? sf.PdfColor(90, 90, 100)), bounds: Rect.fromLTWH(mx + 18, y, cw - 22, h));
            y += h + 10;
          case 'hr':
            ensure(14);
            page.graphics.drawLine(sf.PdfPen(sf.PdfColor(170, 170, 180), width: 0.8), Offset(mx, y + 4), Offset(mx + cw, y + 4));
            y += 14;
          case 'table':
            if (b.cells.isEmpty) break;
            final cols = b.cells.first.length;
            if (cols == 0) break;
            final colW = cw / cols;
            for (var r = 0; r < b.cells.length; r++) {
              final row = b.cells[r];
              final f = _font(11, r == 0, false, false);
              var h = 18.0;
              for (final cell in row) {
                final mh = measure(cell, f, colW - 10) + 8;
                if (mh > h) h = mh;
              }
              ensure(h);
              for (var k = 0; k < cols; k++) {
                final rect = Rect.fromLTWH(mx + k * colW, y, colW, h);
                if (r == 0) page.graphics.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(235, 236, 242)), bounds: rect);
                page.graphics.drawRectangle(pen: sf.PdfPen(sf.PdfColor(150, 150, 165), width: 0.6), bounds: rect);
                final cell = k < row.length ? row[k] : '';
                page.graphics.drawString(_t(cell), f, brush: sf.PdfSolidBrush(dark), bounds: Rect.fromLTWH(rect.left + 5, rect.top + 4, colW - 10, h - 6));
              }
              y += h;
            }
            y += 10;
          case 'img':
            if (b.img == null) break;
            final bmp = sf.PdfBitmap(b.img!);
            var w = bmp.width.toDouble();
            var h = bmp.height.toDouble();
            final k = (cw * 0.9 / w).clamp(0.0, 1.0).toDouble();
            w *= k;
            h *= k;
            final maxH = ph - top - bot;
            if (h > maxH) {
              w *= maxH / h;
              h = maxH;
            }
            ensure(h);
            page.graphics.drawImage(bmp, Rect.fromLTWH(mx + (cw - w) / 2, y, w, h));
            y += h + 10;
        }
      }

      final n = doc.pages.count;
      for (var i = 0; i < n; i++) {
        final p = doc.pages[i];
        final g = p.graphics;
        if (header.trim().isNotEmpty) {
          g.drawString(_t(header.trim()), _font(9.5, false, false, false), brush: sf.PdfSolidBrush(sf.PdfColor(130, 130, 140)), bounds: Rect.fromLTWH(mx, 28, cw, 16));
          g.drawLine(sf.PdfPen(sf.PdfColor(200, 200, 210), width: 0.5), Offset(mx, 46), Offset(mx + cw, 46));
        }
        if (pageNums) {
          g.drawString(_t('Sayfa ${i + 1} / $n'), _font(9.5, false, false, false), brush: sf.PdfSolidBrush(sf.PdfColor(130, 130, 140)), bounds: Rect.fromLTWH(mx, ph - 38, cw, 16), format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center));
        }
        if (watermark.trim().isNotEmpty) {
          try {
            final st = g.save();
            g.translateTransform(pw / 2, ph / 2);
            g.rotateTransform(-45);
            g.setTransparency(0.10);
            g.drawString(_t(watermark.trim()), _font(70, true, false, false), brush: sf.PdfSolidBrush(sf.PdfColor(90, 90, 100)), bounds: Rect.fromLTWH(-pw / 2, -45, pw, 90), format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center, lineAlignment: sf.PdfVerticalAlignment.middle));
            g.restore(st);
          } catch (_) {}
        }
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }

  // ---------------- DOCX ----------------
  static const _hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  static const _wns = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"';

  static String _esc(String s) => s
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static Uint8List _u8(String s) => Uint8List.fromList(utf8.encode(s));

  static String _run(String t, {bool bold = false, bool italic = false, bool underline = false, Color? color, int sz = 24}) =>
      '<w:r><w:rPr>${bold ? '<w:b/>' : ''}${italic ? '<w:i/>' : ''}${color != null ? '<w:color w:val="${_hex(color)}"/>' : ''}<w:sz w:val="$sz"/><w:szCs w:val="$sz"/>${underline ? '<w:u w:val="single"/>' : ''}</w:rPr>'
      '<w:t xml:space="preserve">${_esc(t)}</w:t></w:r>';

  static String _jc(int a) => a == 1 ? 'center' : (a == 2 ? 'right' : (a == 3 ? 'both' : 'left'));

  static Uint8List toDocx(String title, List<RBlock> blocks, {String header = '', bool pageNums = true}) {
    final body = StringBuffer();
    final files = <String, Uint8List>{};
    final rels = StringBuffer('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    var media = 0;

    String para(String runs, {int jc = 0, int ind = 0, int after = 120, String extra = ''}) =>
        '<w:p><w:pPr><w:spacing w:after="$after"/>${ind > 0 ? '<w:ind w:left="$ind"/>' : ''}<w:jc w:val="${_jc(jc)}"/>$extra</w:pPr>$runs</w:p>';

    if (title.trim().isNotEmpty) body.write(para(_run(title.trim(), bold: true, sz: 52), jc: 1, after: 240));
    var num = 0;
    for (final b in blocks) {
      if (b.type != 'n') num = 0;
      final base = (kBaseSize(b.type) * 2 * b.scale).round();
      switch (b.type) {
        case 'h1':
        case 'h2':
          for (final l in b.text.split('\n')) {
            body.write(para(_run(l, bold: true, italic: b.italic, underline: b.underline, color: b.color, sz: base), jc: b.align, after: 140));
          }
        case 'p':
          for (final l in b.text.split('\n')) {
            body.write(l.trim().isEmpty ? '<w:p/>' : para(_run(l, bold: b.bold, italic: b.italic, underline: b.underline, color: b.color, sz: base), jc: b.align));
          }
        case 'b':
          for (final l in b.text.split('\n')) {
            if (l.trim().isNotEmpty) body.write(para(_run('•  $l', bold: b.bold, italic: b.italic, color: b.color, sz: base), ind: 360, after: 60));
          }
        case 'n':
          for (final l in b.text.split('\n')) {
            if (l.trim().isNotEmpty) {
              num++;
              body.write(para(_run('$num.  $l', bold: b.bold, italic: b.italic, color: b.color, sz: base), ind: 360, after: 60));
            }
          }
        case 'q':
          body.write(para(_run(b.text, italic: true, color: b.color ?? const Color(0xFF5A5A64), sz: base), ind: 480, extra: '<w:pBdr><w:left w:val="single" w:sz="18" w:space="8" w:color="9696A0"/></w:pBdr>'));
        case 'hr':
          body.write('<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="AAAAB4"/></w:pBdr></w:pPr></w:p>');
        case 'table':
          if (b.cells.isEmpty || b.cells.first.isEmpty) break;
          final cols = b.cells.first.length;
          final cw = (9638 / cols).floor();
          const bd = 'w:val="single" w:sz="4" w:space="0" w:color="96969F"';
          body.write('<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders><w:top $bd/><w:left $bd/><w:bottom $bd/><w:right $bd/><w:insideH $bd/><w:insideV $bd/></w:tblBorders></w:tblPr><w:tblGrid>');
          for (var k = 0; k < cols; k++) {
            body.write('<w:gridCol w:w="$cw"/>');
          }
          body.write('</w:tblGrid>');
          for (var r = 0; r < b.cells.length; r++) {
            body.write('<w:tr>');
            for (var k = 0; k < cols; k++) {
              final cell = k < b.cells[r].length ? b.cells[r][k] : '';
              body.write('<w:tc><w:tcPr><w:tcW w:w="$cw" w:type="dxa"/>${r == 0 ? '<w:shd w:val="clear" w:color="auto" w:fill="EBECF2"/>' : ''}</w:tcPr>'
                  '<w:p>${_run(cell, bold: r == 0, sz: 22)}</w:p></w:tc>');
            }
            body.write('</w:tr>');
          }
          body.write('</w:tbl><w:p/>');
        case 'img':
          if (b.img == null) break;
          media++;
          final png = b.img!.length > 4 && b.img![0] == 0x89 && b.img![1] == 0x50;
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
      }
    }

    final hasH = header.trim().isNotEmpty;
    var refs = '';
    var ctExtra = '';
    if (hasH) {
      files['word/header1.xml'] = _u8('$_hdr<w:hdr $_wns><w:p><w:pPr><w:jc w:val="left"/></w:pPr>${_run(header.trim(), color: const Color(0xFF82828C), sz: 19)}</w:p></w:hdr>');
      rels.write('<Relationship Id="rIdH" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/header" Target="header1.xml"/>');
      refs += '<w:headerReference w:type="default" r:id="rIdH"/>';
      ctExtra += '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>';
    }
    if (pageNums) {
      files['word/footer1.xml'] = _u8('$_hdr<w:ftr $_wns><w:p><w:pPr><w:jc w:val="center"/></w:pPr>${_run('Sayfa ', color: const Color(0xFF82828C), sz: 19)}'
          '<w:fldSimple w:instr=" PAGE "><w:r><w:t>1</w:t></w:r></w:fldSimple></w:p></w:ftr>');
      rels.write('<Relationship Id="rIdF" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/footer" Target="footer1.xml"/>');
      refs += '<w:footerReference w:type="default" r:id="rIdF"/>';
      ctExtra += '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>';
    }
    rels.write('</Relationships>');

    files['[Content_Types].xml'] = _u8('$_hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Default Extension="jpeg" ContentType="image/jpeg"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>$ctExtra</Types>');
    files['_rels/.rels'] = _u8('$_hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>');
    files['word/_rels/document.xml.rels'] = _u8(rels.toString());
    files['word/document.xml'] = _u8('$_hdr<w:document $_wns><w:body>$body<w:sectPr>$refs<w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/></w:sectPr></w:body></w:document>');
    return DocxUtils.writeZip(files);
  }
}
