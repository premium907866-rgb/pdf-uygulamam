import 'dart:convert';
import 'dart:typed_data';

import 'docx_utils.dart';

/// Sifirdan .docx uretir: stiller (Normal, Baslik 1-3, Baslik), madde isaretli/numarali
/// listeler, tablolar ve hazir sablonlar. Word ve WPS ile acilir.
class NewDocx {
  static Uint8List build(String id) {
    final b = _B();
    switch (id) {
      case 'cv':
        _cv(b);
        break;
      case 'petition':
        _petition(b);
        break;
      case 'letter':
        _letter(b);
        break;
      case 'report':
        _report(b);
        break;
      case 'minutes':
        _minutes(b);
        break;
      case 'todo':
        _todo(b);
        break;
      default:
        b.empty();
    }
    return b.finish(margin: id == 'cv' ? 1020 : 1417);
  }

  // ---------------- sablonlar ----------------

  static void _cv(_B b) {
    b.p('Ad Soyad', jc: 'center', bold: true, sz: 26, color: '1F3864', after: 40);
    b.p('Telefon  •  E-posta  •  Şehir  •  LinkedIn', jc: 'center', color: '595959', after: 60);
    b.rule();
    b.h('Özet', 2);
    b.p('Kendinizi 2-3 cümleyle tanıtın: alanınız, deneyiminiz ve hedefiniz.');
    b.h('Deneyim', 2);
    b.pr([_R('Şirket Adı', bold: true), _R('  —  Pozisyon')], after: 0);
    b.p('2022 – Günümüz  |  Şehir', italic: true, color: '7F7F7F', after: 60);
    b.bullet('Sorumlu olduğunız iş ve elde ettiğiniz sonuç (mümkünse rakamla).');
    b.bullet('Kullandığınız araçlar ve yöntemler.');
    b.bullet('Ekip içindeki katkınız.');
    b.h('Eğitim', 2);
    b.pr([_R('Üniversite Adı', bold: true), _R('  —  Bölüm')], after: 0);
    b.p('2018 – 2022', italic: true, color: '7F7F7F');
    b.h('Beceriler', 2);
    b.bullet('Beceri 1');
    b.bullet('Beceri 2');
    b.bullet('Beceri 3');
    b.h('Diller', 2);
    b.p('Türkçe (Ana dil)  •  İngilizce (İleri)');
  }

  static void _petition(_B b) {
    b.p('……………… MAKAMINA', jc: 'center', bold: true, sz: 13, after: 360);
    b.pr([_R('Konu: ', bold: true), _R('……………………')], after: 240);
    b.p('İlgili hususta gereğini arz ederim. Talebimin nedenini ve ayrıntılarını buraya yazınız. '
        'Gerekli gördüğünüz belge ve bilgileri ekte sunuyorum.', jc: 'both', after: 240);
    b.p('Gereğini saygılarımla arz ederim.', jc: 'both', after: 480);
    b.p('Tarih: … / … / 20…', jc: 'right', after: 0);
    b.p('Ad Soyad', jc: 'right', bold: true, after: 0);
    b.p('İmza', jc: 'right', after: 360);
    b.pr([_R('Adres: ', bold: true), _R('……………………')], after: 0);
    b.pr([_R('Telefon: ', bold: true), _R('…………')], after: 0);
    b.pr([_R('TC Kimlik No: ', bold: true), _R('…………')], after: 240);
    b.pr([_R('EK: ', bold: true), _R('1- …………   2- …………')]);
  }

  static void _letter(_B b) {
    b.p('Gönderen Ad Soyad', bold: true, after: 0);
    b.p('Adres satırı 1', after: 0, color: '595959');
    b.p('Telefon  •  E-posta', after: 240, color: '595959');
    b.p('Tarih: … / … / 20…', jc: 'right', after: 240);
    b.p('Alıcı Adı / Kurum', bold: true, after: 0);
    b.p('Unvan', after: 0);
    b.p('Adres', after: 240);
    b.pr([_R('Konu: ', bold: true), _R('Mektubun konusu')], after: 240);
    b.p('Sayın …………,', after: 160);
    b.p('Giriş paragrafı: mektubun amacını bir iki cümleyle belirtin.', jc: 'both');
    b.p('Gelişme paragrafı: ayrıntıları, tarihleri ve rakamları yazın.', jc: 'both');
    b.p('Sonuç paragrafı: beklentinizi ve iletişim bilginizi belirtin.', jc: 'both', after: 240);
    b.p('Saygılarımla,', after: 480);
    b.p('Ad Soyad', bold: true, after: 0);
    b.p('Unvan', color: '595959');
  }

  static void _report(_B b) {
    b.p('Rapor Başlığı', style: 'Title', after: 60);
    b.p('Alt başlık veya kurum adı', color: '595959', sz: 13, after: 40);
    b.p('Hazırlayan: Ad Soyad  •  Tarih: … / … / 20…', color: '7F7F7F', after: 120);
    b.rule();
    b.h('1. Giriş', 1);
    b.p('Raporun amacını, kapsamını ve okuyucudan beklentiyi açıklayın.', jc: 'both');
    b.h('2. Yöntem', 1);
    b.p('Veriyi nasıl toplandığını ve hangi araçların kullanıldığını yazın.', jc: 'both');
    b.h('3. Bulgular', 1);
    b.p('Ana bulguları madde madde veya tabloyla sunun:');
    b.table(<List<String>>[
      <String>['Başlık', 'Değer', 'Açıklama'],
      <String>['Ölçüt 1', '…', '…'],
      <String>['Ölçüt 2', '…', '…'],
    ], <int>[3000, 2000, 4000]);
    b.empty();
    b.h('4. Sonuç ve Öneriler', 1);
    b.numbered(<String>['Öneri 1', 'Öneri 2', 'Öneri 3']);
    b.h('Kaynakça', 1);
    b.p('Yazar, Başlık, Yıl.', color: '595959');
  }

  static void _minutes(_B b) {
    b.p('Toplantı Tutanağı', style: 'Title', after: 120);
    b.table(<List<String>>[
      <String>['Toplantı', '…………'],
      <String>['Tarih / Saat', '… / … / 20…   …:…'],
      <String>['Yer', '…………'],
      <String>['Katılımcılar', '…………'],
    ], <int>[2400, 6600], header: false);
    b.h('Gündem', 1);
    b.numbered(<String>['Gündem maddesi 1', 'Gündem maddesi 2', 'Gündem maddesi 3']);
    b.h('Alınan Kararlar', 1);
    b.table(<List<String>>[
      <String>['Karar', 'Sorumlu', 'Tarih'],
      <String>['…', '…', '…'],
      <String>['…', '…', '…'],
    ], <int>[5000, 2200, 1800]);
    b.empty();
    b.h('Notlar', 1);
    b.p('…');
  }

  static void _todo(_B b) {
    b.p('Yapılacaklar', style: 'Title', after: 120);
    b.p('Tarih: … / … / 20…', color: '7F7F7F');
    b.h('Bugün', 2);
    for (var i = 0; i < 4; i++) {
      b.p('☐  Görev', after: 60);
    }
    b.h('Bu hafta', 2);
    for (var i = 0; i < 4; i++) {
      b.p('☐  Görev', after: 60);
    }
    b.h('Notlar', 2);
    b.p('…');
  }
}

class _R {
  final String t;
  final bool bold, italic;
  final double? sz;
  final String? color;
  _R(this.t, {this.bold = false, this.italic = false, this.sz, this.color});
}

class _B {
  final StringBuffer body = StringBuffer();
  final List<String> _nums = <String>[];

  static String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

  String _run(_R r) {
    final rp = StringBuffer();
    if (r.bold) rp.write('<w:b/><w:bCs/>');
    if (r.italic) rp.write('<w:i/><w:iCs/>');
    if (r.color != null) rp.write('<w:color w:val="${r.color}"/>');
    if (r.sz != null) {
      final v = (r.sz! * 2).round();
      rp.write('<w:sz w:val="$v"/><w:szCs w:val="$v"/>');
    }
    final pr = rp.isEmpty ? '' : '<w:rPr>$rp</w:rPr>';
    return '<w:r>$pr<w:t xml:space="preserve">${esc(r.t)}</w:t></w:r>';
  }

  String _ppr({String? style, int? numId, bool rule = false, int? before, int? after, String? jc, bool keepNext = false}) {
    final b = StringBuffer();
    if (style != null) b.write('<w:pStyle w:val="$style"/>');
    if (keepNext) b.write('<w:keepNext/>');
    if (numId != null) b.write('<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$numId"/></w:numPr>');
    if (rule) b.write('<w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="808080"/></w:pBdr>');
    if (before != null || after != null) {
      b.write('<w:spacing${before != null ? ' w:before="$before"' : ''}${after != null ? ' w:after="$after"' : ''}/>');
    }
    if (jc != null) b.write('<w:jc w:val="$jc"/>');
    return b.isEmpty ? '' : '<w:pPr>$b</w:pPr>';
  }

  void pr(List<_R> runs, {String? style, int? numId, int? before, int? after, String? jc}) {
    body.write('<w:p>${_ppr(style: style, numId: numId, before: before, after: after, jc: jc)}');
    for (final r in runs) {
      body.write(_run(r));
    }
    body.write('</w:p>');
  }

  void p(String t, {String? style, bool bold = false, bool italic = false, double? sz, String? color, String? jc, int? after, int? before}) {
    pr(<_R>[_R(t, bold: bold, italic: italic, sz: sz, color: color)], style: style, jc: jc, after: after, before: before);
  }

  void h(String t, int level) {
    body.write('<w:p>${_ppr(style: 'Heading$level')}${_run(_R(t))}</w:p>');
  }

  void empty() => body.write('<w:p/>');

  void rule() => body.write('<w:p>${_ppr(rule: true, after: 120)}</w:p>');

  void bullet(String t) {
    body.write('<w:p>${_ppr(numId: 1, after: 40)}${_run(_R(t))}</w:p>');
  }

  void numbered(List<String> items) {
    final id = 3 + _nums.length;
    _nums.add('<w:num w:numId="$id"><w:abstractNumId w:val="1"/>'
        '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>');
    for (final t in items) {
      body.write('<w:p>${_ppr(numId: id, after: 40)}${_run(_R(t))}</w:p>');
    }
  }

  void table(List<List<String>> rows, List<int> widths, {bool header = true}) {
    final tw = widths.fold<int>(0, (a, b) => a + b);
    const sides = <String>['top', 'left', 'bottom', 'right', 'insideH', 'insideV'];
    final t = StringBuffer('<w:tbl><w:tblPr><w:tblW w:w="$tw" w:type="dxa"/><w:tblBorders>');
    for (final s in sides) {
      t.write('<w:$s w:val="single" w:sz="4" w:space="0" w:color="A6A6A6"/>');
    }
    t.write('</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="60" w:type="dxa"/>'
        '<w:left w:w="100" w:type="dxa"/><w:bottom w:w="60" w:type="dxa"/><w:right w:w="100" w:type="dxa"/>'
        '</w:tblCellMar></w:tblPr><w:tblGrid>');
    for (final w in widths) {
      t.write('<w:gridCol w:w="$w"/>');
    }
    t.write('</w:tblGrid>');
    for (var r = 0; r < rows.length; r++) {
      t.write('<w:tr>');
      final isHead = header && r == 0;
      for (var c = 0; c < rows[r].length; c++) {
        final labelCol = !header && c == 0;
        final fill = (isHead || labelCol) ? '<w:shd w:val="clear" w:color="auto" w:fill="D9E2F3"/>' : '';
        t.write('<w:tc><w:tcPr><w:tcW w:w="${widths[c]}" w:type="dxa"/>$fill</w:tcPr>'
            '<w:p>${_ppr(after: 0)}${_run(_R(rows[r][c], bold: isHead || labelCol))}</w:p></w:tc>');
      }
      t.write('</w:tr>');
    }
    t.write('</w:tbl>');
    body.write(t.toString());
  }

  Uint8List finish({int margin = 1417}) {
    const hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    const w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"';
    const r = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
    final doc = '$hdr<w:document $w $r><w:body>$body'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="$margin" w:right="$margin" w:bottom="$margin" w:left="$margin" w:header="709" w:footer="709" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>';
    final ct = '$hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>'
        '</Types>';
    final rels = '$hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    final docRels = '$hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering" Target="numbering.xml"/>'
        '</Relationships>';
    final numbering = '$hdr<w:numbering $w>'
        '<w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>'
        '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/><w:lvlText w:val="•"/><w:lvlJc w:val="left"/>'
        '<w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
        '<w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>'
        '<w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/><w:lvlJc w:val="left"/>'
        '<w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
        '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
        '<w:num w:numId="2"><w:abstractNumId w:val="1"/></w:num>'
        '${_nums.join()}</w:numbering>';
    final styles = '$hdr<w:styles $w>'
        '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>'
        '<w:sz w:val="22"/><w:szCs w:val="22"/><w:lang w:val="tr-TR" w:eastAsia="en-US" w:bidi="ar-SA"/></w:rPr></w:rPrDefault>'
        '<w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="264" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        '<w:style w:type="character" w:default="1" w:styleId="DefaultParagraphFont"><w:name w:val="Default Paragraph Font"/><w:uiPriority w:val="1"/><w:semiHidden/></w:style>'
        '<w:style w:type="table" w:default="1" w:styleId="TableNormal"><w:name w:val="Normal Table"/><w:uiPriority w:val="99"/><w:semiHidden/>'
        '<w:tblPr><w:tblInd w:w="0" w:type="dxa"/><w:tblCellMar><w:top w:w="0" w:type="dxa"/><w:left w:w="108" w:type="dxa"/>'
        '<w:bottom w:w="0" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar></w:tblPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:spacing w:after="120"/></w:pPr><w:rPr><w:b/><w:bCs/><w:color w:val="1F3864"/><w:sz w:val="52"/><w:szCs w:val="52"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:keepNext/><w:spacing w:before="320" w:after="100"/><w:outlineLvl w:val="0"/></w:pPr><w:rPr><w:b/><w:bCs/><w:color w:val="1F3864"/><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:keepNext/><w:spacing w:before="240" w:after="80"/><w:outlineLvl w:val="1"/></w:pPr><w:rPr><w:b/><w:bCs/><w:color w:val="2F5496"/><w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Heading3"><w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:keepNext/><w:spacing w:before="200" w:after="60"/><w:outlineLvl w:val="2"/></w:pPr><w:rPr><w:b/><w:bCs/><w:color w:val="2F5496"/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr></w:style>'
        '</w:styles>';
    Uint8List u(String s) => Uint8List.fromList(utf8.encode(s));
    return DocxUtils.writeZip(<String, Uint8List>{
      '[Content_Types].xml': u(ct),
      '_rels/.rels': u(rels),
      'word/document.xml': u(doc),
      'word/_rels/document.xml.rels': u(docRels),
      'word/styles.xml': u(styles),
      'word/numbering.xml': u(numbering),
    });
  }
}
