import 'dart:convert';
import 'dart:typed_data';

import 'docx_utils.dart';

/// Sifirdan .xlsx uretir: bicimli hucreler, formuller (onbellek degerleriyle),
/// sutun genislikleri, dondurulmus ust satir ve hazir sablonlar.
class NewXlsx {
  // stil indeksleri
  static const int sDef = 0, sTitle = 1, sHead = 2, sText = 3, sMoney = 4, sPct = 5, sDate = 6, sTotal = 7, sInt = 8, sBold = 9;

  static Uint8List build(String id) {
    final s = _S();
    var sheetName = 'Sayfa1';
    switch (id) {
      case 'budget':
        sheetName = 'Bütçe';
        _budget(s);
        break;
      case 'expense':
        sheetName = 'Harcamalar';
        _expense(s);
        break;
      case 'invoice':
        sheetName = 'Fatura';
        _invoice(s);
        break;
      case 'todo':
        sheetName = 'Yapılacaklar';
        _todo(s);
        break;
      case 'grades':
        sheetName = 'Notlar';
        _grades(s);
        break;
      default:
        s.widths = <double>[14, 14, 14, 14, 14, 14, 14, 14];
    }
    return s.finish(sheetName);
  }

  static void _budget(_S s) {
    s.widths = <double>[26, 16, 16, 16];
    s.text('A1', 'Aylık Bütçe', sTitle);
    s.row(3, <dynamic>['Kategori', 'Planlanan', 'Gerçekleşen', 'Fark'], sHead);
    final data = <List<dynamic>>[
      <dynamic>['Maaş (gelir)', 30000, 30000],
      <dynamic>['Ek gelir', 2000, 1500],
      <dynamic>['Kira', -9000, -9000],
      <dynamic>['Faturalar', -2500, -2740],
      <dynamic>['Market', -6000, -6350],
      <dynamic>['Ulaşım', -1500, -1320],
      <dynamic>['Eğlence', -1500, -1800],
    ];
    var r = 4;
    double tp = 0, ta = 0;
    for (final d in data) {
      final p = (d[1] as num).toDouble();
      final a = (d[2] as num).toDouble();
      s.text('A$r', d[0] as String, sText);
      s.number('B$r', p, sMoney);
      s.number('C$r', a, sMoney);
      s.formula('D$r', 'C$r-B$r', a - p, sMoney);
      tp += p;
      ta += a;
      r++;
    }
    final last = r - 1;
    s.text('A$r', 'Net', sTotal);
    s.formula('B$r', 'SUM(B4:B$last)', tp, sTotal);
    s.formula('C$r', 'SUM(C4:C$last)', ta, sTotal);
    s.formula('D$r', 'C$r-B$r', ta - tp, sTotal);
    s.freezeRows = 3;
  }

  static void _expense(_S s) {
    s.widths = <double>[14, 22, 18, 16];
    s.text('A1', 'Harcama Takibi', sTitle);
    s.row(3, <dynamic>['Tarih', 'Açıklama', 'Kategori', 'Tutar'], sHead);
    final data = <List<dynamic>>[
      <dynamic>[46023, 'Market alışverişi', 'Gıda', 640.5],
      <dynamic>[46024, 'Akbil', 'Ulaşım', 200],
      <dynamic>[46026, 'Sinema', 'Eğlence', 350],
      <dynamic>[46028, 'Eczane', 'Sağlık', 180.75],
    ];
    var r = 4;
    double t = 0;
    for (final d in data) {
      final amt = (d[3] as num).toDouble();
      s.number('A$r', (d[0] as num).toDouble(), sDate);
      s.text('B$r', d[1] as String, sText);
      s.text('C$r', d[2] as String, sText);
      s.number('D$r', amt, sMoney);
      t += amt;
      r++;
    }
    for (var i = 0; i < 8; i++) {
      s.blank('A$r', sDate);
      s.blank('B$r', sText);
      s.blank('C$r', sText);
      s.blank('D$r', sMoney);
      r++;
    }
    s.text('C$r', 'Toplam', sTotal);
    s.formula('D$r', 'SUM(D4:D${r - 1})', t, sTotal);
    s.freezeRows = 3;
  }

  static void _invoice(_S s) {
    s.widths = <double>[30, 10, 14, 16];
    s.text('A1', 'FATURA', sTitle);
    s.text('A2', 'Şirket / Kişi adı', sBold);
    s.text('A3', 'Fatura No: 0001', sDef);
    s.row(5, <dynamic>['Açıklama', 'Adet', 'Birim Fiyat', 'Tutar'], sHead);
    final data = <List<dynamic>>[
      <dynamic>['Hizmet / Ürün 1', 2, 500],
      <dynamic>['Hizmet / Ürün 2', 1, 1200],
      <dynamic>['Hizmet / Ürün 3', 5, 80],
    ];
    var r = 6;
    double sub = 0;
    for (final d in data) {
      final q = (d[1] as num).toDouble(), p = (d[2] as num).toDouble();
      s.text('A$r', d[0] as String, sText);
      s.number('B$r', q, sInt);
      s.number('C$r', p, sMoney);
      s.formula('D$r', 'B$r*C$r', q * p, sMoney);
      sub += q * p;
      r++;
    }
    for (var i = 0; i < 4; i++) {
      s.blank('A$r', sText);
      s.blank('B$r', sInt);
      s.blank('C$r', sMoney);
      s.formula('D$r', 'B$r*C$r', 0, sMoney);
      r++;
    }
    final end = r - 1;
    s.text('C$r', 'Ara toplam', sBold);
    s.formula('D$r', 'SUM(D6:D$end)', sub, sMoney);
    final sr = r;
    r++;
    s.text('C$r', 'KDV oranı', sBold);
    s.number('D$r', 0.20, sPct);
    final kr = r;
    r++;
    s.text('C$r', 'KDV', sBold);
    s.formula('D$r', 'D$sr*D$kr', sub * 0.2, sMoney);
    final vr = r;
    r++;
    s.text('C$r', 'GENEL TOPLAM', sTotal);
    s.formula('D$r', 'D$sr+D$vr', sub * 1.2, sTotal);
  }

  static void _todo(_S s) {
    s.widths = <double>[34, 16, 14, 14];
    s.text('A1', 'Yapılacaklar', sTitle);
    s.row(3, <dynamic>['Görev', 'Sorumlu', 'Bitiş', 'Durum'], sHead);
    final data = <List<String>>[
      <String>['Örnek görev 1', 'Ben', '', 'Bekliyor'],
      <String>['Örnek görev 2', 'Ben', '', 'Devam'],
      <String>['Örnek görev 3', 'Ben', '', 'Bitti'],
    ];
    var r = 4;
    for (final d in data) {
      s.text('A$r', d[0], sText);
      s.text('B$r', d[1], sText);
      s.blank('C$r', sDate);
      s.text('D$r', d[3], sText);
      r++;
    }
    for (var i = 0; i < 10; i++) {
      s.blank('A$r', sText);
      s.blank('B$r', sText);
      s.blank('C$r', sDate);
      s.blank('D$r', sText);
      r++;
    }
    s.freezeRows = 3;
  }

  static void _grades(_S s) {
    s.widths = <double>[20, 12, 12, 12, 14];
    s.text('A1', 'Not Çizelgesi', sTitle);
    s.row(3, <dynamic>['Öğrenci', 'Sınav 1', 'Sınav 2', 'Proje', 'Ortalama'], sHead);
    final data = <List<dynamic>>[
      <dynamic>['Öğrenci 1', 80, 70, 90],
      <dynamic>['Öğrenci 2', 65, 75, 85],
      <dynamic>['Öğrenci 3', 90, 95, 100],
    ];
    var r = 4;
    for (final d in data) {
      final a = (d[1] as num).toDouble(), b = (d[2] as num).toDouble(), c = (d[3] as num).toDouble();
      s.text('A$r', d[0] as String, sText);
      s.number('B$r', a, sInt);
      s.number('C$r', b, sInt);
      s.number('D$r', c, sInt);
      s.formula('E$r', 'AVERAGE(B$r:D$r)', (a + b + c) / 3, sMoney);
      r++;
    }
    for (var i = 0; i < 7; i++) {
      s.blank('A$r', sText);
      s.blank('B$r', sInt);
      s.blank('C$r', sInt);
      s.blank('D$r', sInt);
      s.blank('E$r', sMoney);
      r++;
    }
    s.freezeRows = 3;
  }
}

class _S {
  final Map<int, Map<int, String>> _cells = <int, Map<int, String>>{};
  List<double> widths = <double>[14, 14, 14, 14];
  int freezeRows = 0;

  static String esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

  static (int, int) _pos(String ref) {
    var i = 0, col = 0;
    while (i < ref.length) {
      final c = ref.codeUnitAt(i);
      if (c >= 65 && c <= 90) {
        col = col * 26 + (c - 64);
        i++;
      } else {
        break;
      }
    }
    return (int.parse(ref.substring(i)), col);
  }

  void _put(String ref, String xml) {
    final p = _pos(ref);
    (_cells[p.$1] ??= <int, String>{})[p.$2] = xml;
  }

  void text(String ref, String v, int st) =>
      _put(ref, '<c r="$ref" s="$st" t="inlineStr"><is><t xml:space="preserve">${esc(v)}</t></is></c>');

  void number(String ref, double v, int st) => _put(ref, '<c r="$ref" s="$st"><v>${_n(v)}</v></c>');

  void blank(String ref, int st) => _put(ref, '<c r="$ref" s="$st"/>');

  void formula(String ref, String f, double cached, int st) =>
      _put(ref, '<c r="$ref" s="$st"><f>${esc(f)}</f><v>${_n(cached)}</v></c>');

  void row(int r, List<dynamic> vals, int st) {
    for (var i = 0; i < vals.length; i++) {
      final ref = '${String.fromCharCode(65 + i)}$r';
      final v = vals[i];
      if (v is int || v is double) {
        number(ref, double.parse(v.toString()), st);
      } else {
        text(ref, v.toString(), st);
      }
    }
  }

  static String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  Uint8List finish(String sheetName) {
    const hdr = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    const ns = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"';
    const rns = 'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
    final rows = _cells.keys.toList()..sort();
    final data = StringBuffer();
    for (final r in rows) {
      final cols = _cells[r]!.keys.toList()..sort();
      data.write('<row r="$r">');
      for (final c in cols) {
        data.write(_cells[r]![c]);
      }
      data.write('</row>');
    }
    final cols = StringBuffer('<cols>');
    for (var i = 0; i < widths.length; i++) {
      cols.write('<col min="${i + 1}" max="${i + 1}" width="${widths[i]}" customWidth="1"/>');
    }
    cols.write('</cols>');
    final pane = freezeRows > 0
        ? '<pane ySplit="$freezeRows" topLeftCell="A${freezeRows + 1}" activePane="bottomLeft" state="frozen"/>'
        : '';
    final sheet = '$hdr<worksheet $ns $rns><sheetViews><sheetView workbookViewId="0" showGridLines="1">$pane</sheetView></sheetViews>'
        '<sheetFormatPr defaultRowHeight="15"/>$cols<sheetData>$data</sheetData></worksheet>';
    const b = '<border><left style="thin"><color rgb="FFBFBFBF"/></left><right style="thin"><color rgb="FFBFBFBF"/></right>'
        '<top style="thin"><color rgb="FFBFBFBF"/></top><bottom style="thin"><color rgb="FFBFBFBF"/></bottom><diagonal/></border>';
    final styles = '$hdr<styleSheet $ns>'
        '<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0.00"/></numFmts>'
        '<fonts count="4"><font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="16"/><color rgb="FF1F3864"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="4"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF2F5496"/><bgColor indexed="64"/></patternFill></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFD9E2F3"/><bgColor indexed="64"/></patternFill></fill></fills>'
        '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>$b</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="10">'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '<xf numFmtId="0" fontId="2" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>'
        '<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1"/>'
        '<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
        '<xf numFmtId="9" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
        '<xf numFmtId="14" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
        '<xf numFmtId="164" fontId="3" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1"/>'
        '<xf numFmtId="1" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1"/>'
        '<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1"/>'
        '</cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>';
    final wb = '$hdr<workbook $ns $rns><sheets><sheet name="${esc(sheetName)}" sheetId="1" r:id="rId1"/></sheets>'
        '<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>';
    final ct = '$hdr<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>';
    final rels = '$hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>';
    final wbRels = '$hdr<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>';
    Uint8List u(String x) => Uint8List.fromList(utf8.encode(x));
    return DocxUtils.writeZip(<String, Uint8List>{
      '[Content_Types].xml': u(ct),
      '_rels/.rels': u(rels),
      'xl/workbook.xml': u(wb),
      'xl/_rels/workbook.xml.rels': u(wbRels),
      'xl/styles.xml': u(styles),
      'xl/worksheets/sheet1.xml': u(sheet),
    });
  }
}
