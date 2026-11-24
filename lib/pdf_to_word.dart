import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'docx_utils.dart';

// PDF -> Word (.docx), internetsiz. Satirlari paragraflara birlestirir;
// font ailesi, boyut, kalin/italik, ortalama, girinti ve sayfa sonlarini korur.
// Resim ve tablolar aktarilmaz (sadece metin ve bicim).
class PdfToWord {
  // Dosya yolundan (buyuk dosyada veri kopyalanmaz). Metin yoksa null doner.
  static Future<Uint8List?> convert(String path) =>
      Isolate.run<Uint8List?>(() => _convertCore(File(path).readAsBytesSync()));

  static Future<Uint8List?> convertBytes(Uint8List bytes) =>
      Isolate.run<Uint8List?>(() => _convertCore(bytes));
}

class _W2 {
  final String text;
  final bool bold;
  final bool italic;
  final int fam; // 0 sans, 1 serif, 2 mono
  final double fs;
  _W2(this.text, this.bold, this.italic, this.fam, this.fs);
}

class _Ln {
  final double l, t, r, b, fs;
  final List<_W2> words;
  _Ln(this.l, this.t, this.r, this.b, this.fs, this.words);
}

class _Run {
  final bool b, i;
  final int fam;
  final int hp; // yari punto
  final StringBuffer t = StringBuffer();
  _Run(this.b, this.i, this.fam, this.hp);
}

int _fam2(String name) {
  final n = name.toLowerCase();
  if (n.contains('courier') ||
      n.contains('mono') ||
      n.contains('consolas') ||
      n.contains('menlo')) {
    return 2;
  }
  if (n.contains('sans') || n.contains('arial') || n.contains('helvet')) {
    return 0;
  }
  if (n.contains('times') ||
      n.contains('serif') ||
      n.contains('georgia') ||
      n.contains('garamond') ||
      n.contains('cambria') ||
      n.contains('minion') ||
      n.contains('palatino') ||
      n.contains('book')) {
    return 1;
  }
  return 0;
}

bool _bold2(String name) {
  final n = name.toLowerCase();
  return n.contains('bold') ||
      n.contains('black') ||
      n.contains('heavy') ||
      n.contains('semibold');
}

bool _italic2(String name) {
  final n = name.toLowerCase();
  return n.contains('italic') || n.contains('oblique');
}

String _esc(String s) => s
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');

String _famName(int f) =>
    f == 1 ? 'Times New Roman' : (f == 2 ? 'Courier New' : 'Arial');

Uint8List? _convertCore(Uint8List bytes) {
  final doc = sf.PdfDocument(inputBytes: bytes);
  try {
    final ext = sf.PdfTextExtractor(doc);
    final body = StringBuffer();
    var any = false;
    var pageW = 595.0;
    var pageH = 842.0;
    if (doc.pages.count > 0) {
      pageW = doc.pages[0].size.width;
      pageH = doc.pages[0].size.height;
    }
    for (int pi = 0; pi < doc.pages.count; pi++) {
      final pw = doc.pages[pi].size.width;
      List<sf.TextLine> lines;
      try {
        lines = ext.extractTextLines(startPageIndex: pi, endPageIndex: pi);
      } catch (_) {
        continue;
      }
      final ls = <_Ln>[];
      for (final ln in lines) {
        final ws = <_W2>[];
        for (final w in ln.wordCollection) {
          final t = w.text.trim();
          if (t.isEmpty) continue;
          final fs = (w.fontSize > 3 && w.fontSize < 200) ? w.fontSize : 11.0;
          ws.add(_W2(
            t,
            _bold2(w.fontName) || w.fontStyle.contains(sf.PdfFontStyle.bold),
            _italic2(w.fontName) || w.fontStyle.contains(sf.PdfFontStyle.italic),
            _fam2(w.fontName),
            fs,
          ));
        }
        if (ws.isEmpty) continue;
        final b = ln.bounds;
        ls.add(_Ln(b.left, b.top, b.right, b.bottom, ws.first.fs, ws));
      }
      if (ls.isEmpty) continue;

      final minL = ls.map((e) => e.l).reduce(math.min);
      final maxR = ls.map((e) => e.r).reduce(math.max);

      // Satirlari paragraflara topla.
      final paras = <List<_Ln>>[];
      for (final cur in ls) {
        if (paras.isEmpty) {
          paras.add([cur]);
          continue;
        }
        final prev = paras.last.last;
        final gap = cur.t - prev.b;
        final newP = gap > prev.fs * 0.55 ||
            prev.r < maxR - pw * 0.12 ||
            cur.l - prev.l > cur.fs * 1.2 ||
            (cur.fs - prev.fs).abs() > 1.0 ||
            cur.t < prev.t - 2;
        if (newP) {
          paras.add([cur]);
        } else {
          paras.last.add(cur);
        }
      }

      var pageBreak = any;
      any = true;
      double prevBottom = ls.first.t;
      var firstPara = true;
      for (final para in paras) {
        final f = para.first;
        final before = firstPara ? 0.0 : (f.t - prevBottom).clamp(0.0, 40.0);
        final cx = (f.l + f.r) / 2;
        final centered = para.length <= 3 &&
            (cx - pw / 2).abs() < pw * 0.03 &&
            f.l > minL + pw * 0.1;
        final ind = centered ? 0.0 : (f.l - minL).clamp(0.0, pw * 0.5);

        final pr = StringBuffer();
        if (firstPara && pageBreak) pr.write('<w:pageBreakBefore/>');
        if (before > 1) {
          pr.write('<w:spacing w:before="${(before * 20).round()}" w:after="0"/>');
        }
        if (ind > 1) pr.write('<w:ind w:left="${(ind * 20).round()}"/>');
        if (centered) pr.write('<w:jc w:val="center"/>');

        final runs = <_Run>[];
        var firstWord = true;
        for (final ln in para) {
          for (final w in ln.words) {
            final hp = (w.fs * 2).round().clamp(8, 144).toInt();
            final text = firstWord ? w.text : ' ${w.text}';
            firstWord = false;
            if (runs.isNotEmpty) {
              final lr = runs.last;
              if (lr.b == w.bold && lr.i == w.italic && lr.fam == w.fam && lr.hp == hp) {
                lr.t.write(text);
                continue;
              }
            }
            final nr = _Run(w.bold, w.italic, w.fam, hp);
            nr.t.write(text);
            runs.add(nr);
          }
        }

        body.write('<w:p>');
        if (pr.isNotEmpty) body.write('<w:pPr>$pr</w:pPr>');
        for (final r in runs) {
          final fn = _famName(r.fam);
          body.write('<w:r><w:rPr>'
              '<w:rFonts w:ascii="$fn" w:hAnsi="$fn" w:cs="$fn"/>'
              '${r.b ? '<w:b/>' : ''}${r.i ? '<w:i/>' : ''}'
              '<w:sz w:val="${r.hp}"/><w:szCs w:val="${r.hp}"/>'
              '</w:rPr><w:t xml:space="preserve">${_esc(r.t.toString())}</w:t></w:r>');
        }
        body.write('</w:p>');

        prevBottom = para.last.b;
        firstPara = false;
        pageBreak = false;
      }
    }
    if (!any) return null;

    const header = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    final contentTypes = '$header'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    final rels = '$header'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    final document = '$header'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body>$body'
        '<w:sectPr><w:pgSz w:w="${(pageW * 20).round()}" w:h="${(pageH * 20).round()}"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>';

    return DocxUtils.writeZip({
      '[Content_Types].xml': Uint8List.fromList(utf8.encode(contentTypes)),
      '_rels/.rels': Uint8List.fromList(utf8.encode(rels)),
      'word/document.xml': Uint8List.fromList(utf8.encode(document)),
    });
  } finally {
    doc.dispose();
  }
}
