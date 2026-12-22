import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'app_theme.dart';
import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

// ---------------------------------------------------------------------------
// Yardimcilar
// ---------------------------------------------------------------------------

String _unesc(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.tryParse(m.group(1)!) ?? 32))
    .replaceAll('&amp;', '&');

String _esc(String s) => s
    .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _texts(String xml) {
  final b = StringBuffer();
  for (final m in RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true).allMatches(xml)) {
    b.write(m.group(1) ?? '');
  }
  return _unesc(b.toString());
}

String? _attr(String s, String n) => RegExp('\\b$n="([^"]*)"').firstMatch(s)?.group(1);

int _colIndex(String letters) {
  var n = 0;
  for (final u in letters.toUpperCase().codeUnits) {
    if (u < 65 || u > 90) break;
    n = n * 26 + (u - 64);
  }
  return n - 1;
}

String _colName(int i) {
  var n = i + 1;
  final b = <int>[];
  while (n > 0) {
    final r = (n - 1) % 26;
    b.add(65 + r);
    n = (n - 1) ~/ 26;
  }
  return String.fromCharCodes(b.reversed);
}

// en buyuk i: p[i] <= v
int _lower(List<double> p, double v) {
  var lo = 0;
  var hi = p.length - 1;
  while (lo < hi) {
    final m = (lo + hi + 1) >> 1;
    if (p[m] <= v) {
      lo = m;
    } else {
      hi = m - 1;
    }
  }
  return lo;
}

// ---------------------------------------------------------------------------
// Stil modeli
// ---------------------------------------------------------------------------

class _Fnt {
  bool b = false;
  bool i = false;
  bool u = false;
  double sz = 11;
  Color? color;
}

class _Brd {
  String l = '';
  String r = '';
  String t = '';
  String b = '';
  Color? lc;
  Color? rc;
  Color? tc;
  Color? bc;
}

class _Xf {
  int numFmt = 0;
  int font = 0;
  int fill = 0;
  int border = 0;
  String h = '';
  String v = '';
  bool wrap = false;
  int indent = 0;
}

class _Styles {
  final List<_Fnt> fonts = [];
  final List<Color?> fills = [];
  final List<_Brd> borders = [];
  final List<_Xf> xfs = [];
  final Map<int, String> fmts = {};
}

class _Cell {
  String raw;
  bool num;
  double n;
  int s;
  String? disp;
  _Cell(this.raw, this.num, this.n, this.s);
}

class _Pic {
  int r1 = 0;
  int c1 = 0;
  double dx1 = 0;
  double dy1 = 0;
  int r2 = 0;
  int c2 = 0;
  double dx2 = 0;
  double dy2 = 0;
  double w = 0;
  double h = 0;
  String media = '';
  ui.Image? img;
}

class _Sheet {
  final String name;
  final String path;
  _Sheet(this.name, this.path);
  final Map<int, _Cell> cells = {};
  final Map<int, List<int>> merges = {};
  final Set<int> covered = {};
  final List<_Pic> pics = [];
  int maxR = 0;
  int maxC = 0;
  int nR = 50;
  int nC = 10;
  int fr = 0;
  int fc = 0;
  bool grid = true;
  List<double> colX = [0];
  List<double> rowY = [0];
}

const List<int> _idxPal = [
  0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
  0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF, 0xFFFF00, 0xFF00FF, 0x00FFFF,
  0x800000, 0x008000, 0x000080, 0x808000, 0x800080, 0x008080, 0xC0C0C0, 0x808080,
  0x9999FF, 0x993366, 0xFFFFCC, 0xCCFFFF, 0x660066, 0xFF8080, 0x0066CC, 0xCCCCFF,
  0x000080, 0xFF00FF, 0xFFFF00, 0x00FFFF, 0x800080, 0x800000, 0x008080, 0x0000FF,
  0x00CCFF, 0xCCFFFF, 0xCCFFCC, 0xFFFF99, 0x99CCFF, 0xFF99CC, 0xCC99FF, 0xFFCC99,
  0x3366FF, 0x33CCCC, 0x99CC00, 0xFFCC00, 0xFF9900, 0xFF6600, 0x666699, 0x969696,
  0x003366, 0x339966, 0x003300, 0x333300, 0x993300, 0x993366, 0x333399, 0x333333,
];

const List<int> _defTheme = [
  0x000000, 0xFFFFFF, 0x44546A, 0xE7E6E6, 0x4472C4, 0xED7D31, 0xA5A5A5, 0xFFC000, 0x5B9BD5, 0x70AD47,
];

// ---------------------------------------------------------------------------
// Sayi / tarih bicimleri
// ---------------------------------------------------------------------------

class _Fmt {
  static const Map<int, String> _builtin = {
    1: '0',
    2: '0.00',
    3: '#,##0',
    4: '#,##0.00',
    9: '0%',
    10: '0.00%',
    14: 'dd.mm.yyyy',
    15: 'd-mmm-yy',
    16: 'd-mmm',
    17: 'mmm-yy',
    18: 'h:mm AM/PM',
    19: 'h:mm:ss AM/PM',
    20: 'h:mm',
    21: 'h:mm:ss',
    22: 'dd.mm.yyyy h:mm',
    37: '#,##0;-#,##0',
    38: '#,##0;-#,##0',
    39: '#,##0.00;-#,##0.00',
    40: '#,##0.00;-#,##0.00',
    45: 'mm:ss',
    46: 'h:mm:ss',
    47: 'mm:ss',
  };

  static const List<String> _mn = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'
  ];
  static const List<String> _dn = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];

  static String gen(double n) {
    if (n.isNaN || n.isInfinite) return n.toString();
    if (n == n.roundToDouble() && n.abs() < 1e15) return n.toInt().toString();
    return double.parse(n.toStringAsPrecision(10)).toString().replaceAll('.', ',');
  }

  static List<String> _split(String code) {
    final out = <String>[];
    final b = StringBuffer();
    var q = false;
    for (var i = 0; i < code.length; i++) {
      final ch = code[i];
      if (ch == '"') q = !q;
      if (ch == ';' && !q) {
        out.add(b.toString());
        b.clear();
      } else {
        b.write(ch);
      }
    }
    out.add(b.toString());
    return out;
  }

  static bool _isDate(String sec) {
    final t = sec
        .replaceAll(RegExp(r'"[^"]*"'), '')
        .replaceAll(RegExp(r'\\.'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '');
    if (RegExp(r'[0#]').hasMatch(t)) return false;
    return RegExp(r'[ymdhsYMDHS]').hasMatch(t);
  }

  static String _clean(String s) {
    return s
        .replaceAllMapped(RegExp(r'\\(.)'), (m) => m.group(1)!)
        .replaceAll('"', '')
        .replaceAll(RegExp(r'_.'), ' ')
        .replaceAll(RegExp(r'\*.'), '')
        .replaceAll('?', '');
  }

  static String apply(double n, int id, Map<int, String> custom) {
    final code = custom[id] ?? _builtin[id] ?? 'General';
    if (code == 'General' || code == '@' || code.isEmpty) return gen(n);
    final secs = _split(code);
    var sec = secs[0];
    var v = n;
    var neg = false;
    if (n < 0) {
      if (secs.length > 1) {
        sec = secs[1];
        v = -n;
      } else {
        neg = true;
        v = -n;
      }
    } else if (n == 0 && secs.length > 2) {
      sec = secs[2];
    }
    sec = sec.replaceAll(RegExp(r'\[(?:red|black|blue|green|yellow|magenta|cyan|white|color\s*\d+)\]', caseSensitive: false), '');
    sec = sec.replaceAllMapped(RegExp(r'\[\$([^\]\-]*)(?:-[^\]]*)?\]'), (m) => '"${m.group(1)}"');
    if (sec.trim().isEmpty) return '';
    if (_isDate(sec)) return _date(n, sec);
    final m = RegExp(r'[#0?,]*[#0?](?:\.[0#?]+)?').firstMatch(sec);
    if (m == null) return _clean(sec);
    final pat = m.group(0)!;
    final pre = sec.substring(0, m.start);
    final suf = sec.substring(m.end);
    if ((pre + suf).contains('%')) v *= 100;
    final dot = pat.indexOf('.');
    final dec = dot < 0 ? 0 : pat.length - dot - 1;
    final intPat = dot < 0 ? pat : pat.substring(0, dot);
    final minInt = '0'.allMatches(intPat).length;
    final thou = intPat.contains(',');
    final parts = v.toStringAsFixed(dec).split('.');
    var ip = parts[0];
    while (ip.length < minInt) {
      ip = '0$ip';
    }
    if (thou) {
      ip = ip.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (mm) => '.');
    }
    final body = dec > 0 ? '$ip,${parts[1]}' : ip;
    return '${neg ? '-' : ''}${_clean(pre)}$body${_clean(suf)}';
  }

  static String _date(double n, String sec) {
    final dt = DateTime.utc(1899, 12, 30).add(Duration(milliseconds: (n * 86400000).round()));
    final up = sec.toUpperCase();
    final ampm = up.contains('AM/PM') || up.contains('A/P');
    final toks = <List<String>>[];
    var i = 0;
    while (i < sec.length) {
      final ch = sec[i];
      final rest = sec.substring(i).toUpperCase();
      if (ch == '"') {
        final j = sec.indexOf('"', i + 1);
        final e = j < 0 ? sec.length : j;
        toks.add(['l', sec.substring(i + 1, e)]);
        i = e + 1;
      } else if (ch == '\\' && i + 1 < sec.length) {
        toks.add(['l', sec[i + 1]]);
        i += 2;
      } else if (ch == '[') {
        final j = sec.indexOf(']', i);
        i = j < 0 ? sec.length : j + 1;
      } else if (rest.startsWith('AM/PM')) {
        toks.add(['a', 'AM/PM']);
        i += 5;
      } else if (rest.startsWith('A/P')) {
        toks.add(['a', 'A/P']);
        i += 3;
      } else if (RegExp(r'[yYmMdDhHsS]').hasMatch(ch)) {
        final lc = ch.toLowerCase();
        var j = i;
        while (j < sec.length && sec[j].toLowerCase() == lc) {
          j++;
        }
        toks.add([lc, sec.substring(i, j)]);
        i = j;
      } else {
        toks.add(['l', ch]);
        i++;
      }
    }
    String p2(int x) => x.toString().padLeft(2, '0');
    final b = StringBuffer();
    for (var k = 0; k < toks.length; k++) {
      final t = toks[k][0];
      final len = toks[k][1].length;
      if (t == 'l') {
        b.write(toks[k][1]);
      } else if (t == 'y') {
        b.write(len <= 2 ? p2(dt.year % 100) : dt.year.toString());
      } else if (t == 'd') {
        if (len == 1) {
          b.write('${dt.day}');
        } else if (len == 2) {
          b.write(p2(dt.day));
        } else if (len == 3) {
          b.write(_dn[dt.weekday - 1].substring(0, 3));
        } else {
          b.write(_dn[dt.weekday - 1]);
        }
      } else if (t == 'm') {
        var minute = false;
        for (var q = k - 1; q >= 0; q--) {
          if (toks[q][0] != 'l') {
            minute = toks[q][0] == 'h';
            break;
          }
        }
        if (!minute) {
          for (var q = k + 1; q < toks.length; q++) {
            if (toks[q][0] != 'l') {
              minute = toks[q][0] == 's';
              break;
            }
          }
        }
        if (minute) {
          b.write(len == 1 ? '${dt.minute}' : p2(dt.minute));
        } else if (len == 1) {
          b.write('${dt.month}');
        } else if (len == 2) {
          b.write(p2(dt.month));
        } else if (len == 3) {
          b.write(_mn[dt.month - 1].substring(0, 3));
        } else {
          b.write(_mn[dt.month - 1]);
        }
      } else if (t == 'h') {
        final h = ampm ? (dt.hour % 12 == 0 ? 12 : dt.hour % 12) : dt.hour;
        b.write(len == 1 ? '$h' : p2(h));
      } else if (t == 's') {
        b.write(len == 1 ? '${dt.second}' : p2(dt.second));
      } else if (t == 'a') {
        b.write(dt.hour < 12 ? (len == 5 ? 'AM' : 'A') : (len == 5 ? 'PM' : 'P'));
      }
    }
    return b.toString();
  }
}

// ---------------------------------------------------------------------------
// XLSX okuma / yama
// ---------------------------------------------------------------------------

class _Book {
  final Map<String, Uint8List> files;
  final List<_Sheet> sheets = [];
  final _Styles st = _Styles();
  _Book(this.files);

  static Color? _clr(String a, List<Color> theme) {
    Color? c;
    final rgb = _attr(a, 'rgb');
    if (rgb != null && rgb.length >= 6) {
      final v = int.tryParse(rgb.substring(rgb.length - 6), radix: 16);
      if (v != null) c = Color(0xFF000000 | v);
    } else {
      final th = int.tryParse(_attr(a, 'theme') ?? '');
      final ix = int.tryParse(_attr(a, 'indexed') ?? '');
      if (th != null && theme.length >= 10) {
        const map = [1, 0, 3, 2, 4, 5, 6, 7, 8, 9];
        c = theme[th >= 0 && th < 10 ? map[th] : 0];
      } else if (ix != null) {
        if (ix >= 0 && ix < _idxPal.length) {
          c = Color(0xFF000000 | _idxPal[ix]);
        } else if (ix == 64) {
          c = const Color(0xFF000000);
        }
      }
    }
    if (c == null) return null;
    final tint = double.tryParse(_attr(a, 'tint') ?? '');
    if (tint != null && tint != 0) {
      final v = c.toARGB32();
      int ch(int x) {
        final y = tint > 0 ? x + (255 - x) * tint : x * (1 + tint);
        return y.round().clamp(0, 255).toInt();
      }

      c = Color.fromARGB(255, ch((v >> 16) & 255), ch((v >> 8) & 255), ch(v & 255));
    }
    return c;
  }

  List<Color> _theme() {
    final out = <Color>[];
    final d = files['xl/theme/theme1.xml'];
    final xml = d == null ? '' : utf8.decode(d, allowMalformed: true);
    const names = ['dk1', 'lt1', 'dk2', 'lt2', 'accent1', 'accent2', 'accent3', 'accent4', 'accent5', 'accent6'];
    for (var i = 0; i < names.length; i++) {
      Color? c;
      final m = RegExp('<a:${names[i]}>(.*?)</a:${names[i]}>', dotAll: true).firstMatch(xml);
      if (m != null) {
        final body = m.group(1) ?? '';
        final h = RegExp(r'lastClr="([0-9A-Fa-f]{6})"').firstMatch(body)?.group(1) ??
            RegExp(r'srgbClr val="([0-9A-Fa-f]{6})"').firstMatch(body)?.group(1);
        if (h != null) c = Color(0xFF000000 | int.parse(h, radix: 16));
      }
      out.add(c ?? Color(0xFF000000 | _defTheme[i]));
    }
    return out;
  }

  void _parseStyles(List<Color> theme) {
    final d = files['xl/styles.xml'];
    final xml = d == null ? '' : utf8.decode(d, allowMalformed: true);
    for (final m in RegExp(r'<numFmt\b([^>]*?)/?>').allMatches(xml)) {
      final a = m.group(1) ?? '';
      final id = int.tryParse(_attr(a, 'numFmtId') ?? '');
      final code = _attr(a, 'formatCode');
      if (id != null && code != null) st.fmts[id] = _unesc(code);
    }
    final fb = RegExp(r'<fonts\b[^>]*>(.*?)</fonts>', dotAll: true).firstMatch(xml)?.group(1) ?? '';
    for (final m in RegExp(r'<font\s*/>|<font(?:\s[^>]*)?>(.*?)</font>', dotAll: true).allMatches(fb)) {
      final f = _Fnt();
      final body = m.group(1) ?? '';
      f.b = RegExp(r'<b(?:\s+val="(?:1|true)")?\s*/>').hasMatch(body);
      f.i = RegExp(r'<i(?:\s+val="(?:1|true)")?\s*/>').hasMatch(body);
      f.u = RegExp(r'<u\b').hasMatch(body);
      f.sz = double.tryParse(RegExp(r'<sz val="([\d.]+)"').firstMatch(body)?.group(1) ?? '') ?? 11;
      final ca = RegExp(r'<color\b([^>]*?)/?>').firstMatch(body)?.group(1);
      if (ca != null) f.color = _clr(ca, theme);
      st.fonts.add(f);
    }
    if (st.fonts.isEmpty) st.fonts.add(_Fnt());
    final flb = RegExp(r'<fills\b[^>]*>(.*?)</fills>', dotAll: true).firstMatch(xml)?.group(1) ?? '';
    for (final m in RegExp(r'<fill>(.*?)</fill>', dotAll: true).allMatches(flb)) {
      final body = m.group(1) ?? '';
      Color? c;
      if (body.contains('patternType="solid"')) {
        final fa = RegExp(r'<fgColor\b([^>]*?)/?>').firstMatch(body)?.group(1);
        if (fa != null) c = _clr(fa, theme);
      }
      st.fills.add(c);
    }
    if (st.fills.isEmpty) st.fills.add(null);
    final bb = RegExp(r'<borders\b[^>]*>(.*?)</borders>', dotAll: true).firstMatch(xml)?.group(1) ?? '';
    for (final m in RegExp(r'<border\b[^>]*?(?:/>|>(.*?)</border>)', dotAll: true).allMatches(bb)) {
      final body = m.group(1) ?? '';
      final br = _Brd();
      void side(String tag, void Function(String, Color?) set) {
        final sm = RegExp('<$tag\\b([^>]*?)(?:/>|>(.*?)</$tag>)', dotAll: true).firstMatch(body);
        if (sm == null) return;
        final style = _attr(sm.group(1) ?? '', 'style') ?? '';
        Color? c;
        final ca = RegExp(r'<color\b([^>]*?)/?>').firstMatch(sm.group(2) ?? '')?.group(1);
        if (ca != null) c = _clr(ca, theme);
        set(style, c);
      }

      side('left', (s, c) {
        br.l = s;
        br.lc = c;
      });
      side('right', (s, c) {
        br.r = s;
        br.rc = c;
      });
      side('top', (s, c) {
        br.t = s;
        br.tc = c;
      });
      side('bottom', (s, c) {
        br.b = s;
        br.bc = c;
      });
      st.borders.add(br);
    }
    if (st.borders.isEmpty) st.borders.add(_Brd());
    final xb = RegExp(r'<cellXfs\b[^>]*>(.*?)</cellXfs>', dotAll: true).firstMatch(xml)?.group(1) ?? '';
    for (final m in RegExp(r'<xf\b([^>]*?)(?:/>|>(.*?)</xf>)', dotAll: true).allMatches(xb)) {
      final a = m.group(1) ?? '';
      final x = _Xf();
      x.numFmt = int.tryParse(_attr(a, 'numFmtId') ?? '') ?? 0;
      x.font = int.tryParse(_attr(a, 'fontId') ?? '') ?? 0;
      x.fill = int.tryParse(_attr(a, 'fillId') ?? '') ?? 0;
      x.border = int.tryParse(_attr(a, 'borderId') ?? '') ?? 0;
      final al = RegExp(r'<alignment\b([^>]*?)/?>').firstMatch(m.group(2) ?? '')?.group(1);
      if (al != null) {
        x.h = _attr(al, 'horizontal') ?? '';
        x.v = _attr(al, 'vertical') ?? '';
        final w = _attr(al, 'wrapText');
        x.wrap = w == '1' || w == 'true';
        x.indent = int.tryParse(_attr(al, 'indent') ?? '') ?? 0;
      }
      st.xfs.add(x);
    }
    if (st.xfs.isEmpty) st.xfs.add(_Xf());
  }

  static _Book parse(Uint8List bytes) {
    final book = _Book(DocxUtils.readZip(bytes));
    final files = book.files;
    final theme = book._theme();
    book._parseStyles(theme);

    final shared = <String>[];
    final ss = files['xl/sharedStrings.xml'];
    if (ss != null) {
      final xml = utf8.decode(ss, allowMalformed: true);
      for (final m in RegExp(r'<si>(.*?)</si>|<si/>', dotAll: true).allMatches(xml)) {
        shared.add(_texts(m.group(1) ?? ''));
      }
    }

    final order = <MapEntry<String, String>>[];
    final wb = files['xl/workbook.xml'];
    final rels = files['xl/_rels/workbook.xml.rels'];
    if (wb != null && rels != null) {
      final target = <String, String>{};
      for (final m in RegExp(r'<Relationship\b([^>]*?)/?>').allMatches(utf8.decode(rels, allowMalformed: true))) {
        final a = m.group(1) ?? '';
        final id = _attr(a, 'Id');
        var t = _attr(a, 'Target');
        if (id != null && t != null) {
          t = t.startsWith('/') ? t.substring(1) : 'xl/$t';
          target[id] = t;
        }
      }
      for (final m in RegExp(r'<sheet\b([^>]*?)/?>').allMatches(utf8.decode(wb, allowMalformed: true))) {
        final a = m.group(1) ?? '';
        final n = _unesc(_attr(a, 'name') ?? 'Sayfa');
        final rid = RegExp(r'\br:id="([^"]*)"').firstMatch(a)?.group(1);
        final path = rid == null ? null : target[rid];
        if (path != null && files.containsKey(path)) order.add(MapEntry(n, path));
      }
    }
    if (order.isEmpty) {
      final names = files.keys.where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml')).toList()..sort();
      for (var i = 0; i < names.length; i++) {
        order.add(MapEntry('Sayfa ${i + 1}', names[i]));
      }
    }
    if (order.isEmpty) throw const FormatException('Excel sayfasi bulunamadi.');
    for (final e in order) {
      book.sheets.add(book._parseSheet(e.key, e.value, shared));
    }
    return book;
  }

  _Sheet _parseSheet(String name, String path, List<String> shared) {
    final xml = utf8.decode(files[path]!, allowMalformed: true);
    final sh = _Sheet(name, path);

    final fp = RegExp(r'<sheetFormatPr\b([^>]*?)/?>').firstMatch(xml)?.group(1) ?? '';
    final drh = double.tryParse(_attr(fp, 'defaultRowHeight') ?? '') ?? 15;
    final dcw = double.tryParse(_attr(fp, 'defaultColWidth') ?? '');
    final defColPx = dcw != null ? dcw * 7 + 5 : 64.0;
    final defRowPx = drh * 4 / 3;

    final sv = RegExp(r'<sheetView\b([^>]*?)/?>').firstMatch(xml)?.group(1) ?? '';
    sh.grid = _attr(sv, 'showGridLines') != '0';
    final pane = RegExp(r'<pane\b([^>]*?)/?>').firstMatch(xml)?.group(1);
    if (pane != null && (_attr(pane, 'state') ?? '').startsWith('frozen')) {
      sh.fc = int.tryParse(_attr(pane, 'xSplit') ?? '') ?? 0;
      sh.fr = int.tryParse(_attr(pane, 'ySplit') ?? '') ?? 0;
    }

    final colW = <int, double>{};
    final colBlock = RegExp(r'<cols>(.*?)</cols>', dotAll: true).firstMatch(xml)?.group(1) ?? '';
    for (final m in RegExp(r'<col\b([^>]*?)/?>').allMatches(colBlock)) {
      final a = m.group(1) ?? '';
      final mn = int.tryParse(_attr(a, 'min') ?? '') ?? 1;
      final mx = int.tryParse(_attr(a, 'max') ?? '') ?? mn;
      final w = double.tryParse(_attr(a, 'width') ?? '') ?? 0;
      final hid = _attr(a, 'hidden') == '1';
      for (var c = mn; c <= mx && c <= 700; c++) {
        colW[c - 1] = hid ? 0 : w * 7 + 5;
      }
    }

    final rowH = <int, double>{};
    var rowNo = 0;
    for (final row in RegExp(r'<row\b([^>]*?)(?:/>|>(.*?)</row>)', dotAll: true).allMatches(xml)) {
      final ra = row.group(1) ?? '';
      final rn = int.tryParse(_attr(ra, 'r') ?? '');
      final idx = (rn != null && rn > 0) ? rn - 1 : rowNo;
      rowNo = idx + 1;
      if (idx > 5000) break;
      final ht = double.tryParse(_attr(ra, 'ht') ?? '');
      if (_attr(ra, 'hidden') == '1') {
        rowH[idx] = 0;
      } else if (ht != null) {
        rowH[idx] = ht * 4 / 3;
      }
      var colNo = 0;
      for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(row.group(2) ?? '')) {
        final attrs = c.group(1) ?? '';
        final body = c.group(2) ?? '';
        final ref = _attr(attrs, 'r');
        var ci = colNo;
        if (ref != null) {
          final lm = RegExp(r'^[A-Za-z]+').firstMatch(ref);
          if (lm != null) ci = _colIndex(lm.group(0)!);
        }
        colNo = ci + 1;
        if (ci > 700 || ci < 0) continue;
        final s = int.tryParse(_attr(attrs, 's') ?? '') ?? 0;
        final type = _attr(attrs, 't');
        final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
        var text = '';
        var isNum = false;
        var n = 0.0;
        if (type == 'inlineStr') {
          text = _texts(body);
        } else if (type == 's') {
          final k = int.tryParse(v ?? '') ?? -1;
          text = (k >= 0 && k < shared.length) ? shared[k] : '';
        } else if (type == 'str' || type == 'e') {
          text = _unesc(v ?? '');
        } else if (type == 'b') {
          text = v == '1' ? 'DOĞRU' : 'YANLIŞ';
        } else if (v != null) {
          final d = double.tryParse(v);
          if (d != null) {
            isNum = true;
            n = d;
            text = v;
          } else {
            text = _unesc(v);
          }
        }
        if (text.isEmpty && s == 0) continue;
        sh.cells[idx * 1000 + ci] = _Cell(text, isNum, n, s);
        if (text.isNotEmpty || s != 0) {
          if (idx + 1 > sh.maxR) sh.maxR = idx + 1;
          if (ci + 1 > sh.maxC) sh.maxC = ci + 1;
        }
      }
    }

    for (final m in RegExp(r'<mergeCell\b([^>]*?)/?>').allMatches(xml)) {
      final ref = _attr(m.group(1) ?? '', 'ref');
      if (ref == null) continue;
      final p = ref.split(':');
      final a = RegExp(r'^([A-Za-z]+)(\d+)$').firstMatch(p[0]);
      final b = RegExp(r'^([A-Za-z]+)(\d+)$').firstMatch(p.length > 1 ? p[1] : p[0]);
      if (a == null || b == null) continue;
      final c1 = _colIndex(a.group(1)!);
      final r1 = int.parse(a.group(2)!) - 1;
      final c2 = _colIndex(b.group(1)!);
      final r2 = int.parse(b.group(2)!) - 1;
      if (c2 > 700 || r2 > 5000 || (c1 == c2 && r1 == r2)) continue;
      sh.merges[r1 * 1000 + c1] = [r2, c2];
      if ((r2 - r1 + 1) * (c2 - c1 + 1) < 100000) {
        for (var r = r1; r <= r2; r++) {
          for (var c = c1; c <= c2; c++) {
            if (r != r1 || c != c1) sh.covered.add(r * 1000 + c);
          }
        }
      }
      if (r2 + 1 > sh.maxR) sh.maxR = r2 + 1;
      if (c2 + 1 > sh.maxC) sh.maxC = c2 + 1;
    }

    _parsePics(sh, xml);

    for (final p in sh.pics) {
      final er = p.w > 0 ? p.r1 + 1 : p.r2 + 1;
      final ec = p.w > 0 ? p.c1 + 1 : p.c2 + 1;
      if (er > sh.maxR && er < 5000) sh.maxR = er;
      if (ec > sh.maxC && ec < 700) sh.maxC = ec;
    }

    sh.nR = math.min(5100, math.max(sh.maxR + 30, 50));
    sh.nC = math.min(700, math.max(sh.maxC + 3, 10));
    sh.colX = List<double>.filled(sh.nC + 1, 0);
    for (var c = 0; c < sh.nC; c++) {
      sh.colX[c + 1] = sh.colX[c] + (colW[c] ?? defColPx);
    }
    sh.rowY = List<double>.filled(sh.nR + 1, 0);
    for (var r = 0; r < sh.nR; r++) {
      sh.rowY[r + 1] = sh.rowY[r] + (rowH[r] ?? defRowPx);
    }
    if (sh.fc > sh.nC) sh.fc = 0;
    if (sh.fr > sh.nR) sh.fr = 0;
    return sh;
  }

  void _parsePics(_Sheet sh, String xml) {
    try {
      final rid = RegExp(r'<drawing\b[^>]*r:id="([^"]*)"').firstMatch(xml)?.group(1);
      if (rid == null) return;
      final slash = sh.path.lastIndexOf('/');
      final dir = sh.path.substring(0, slash);
      final relPath = '$dir/_rels/${sh.path.substring(slash + 1)}.rels';
      final rel = files[relPath];
      if (rel == null) return;
      String? target;
      for (final m in RegExp(r'<Relationship\b([^>]*?)/?>').allMatches(utf8.decode(rel, allowMalformed: true))) {
        final a = m.group(1) ?? '';
        if (_attr(a, 'Id') == rid) target = _attr(a, 'Target');
      }
      if (target == null) return;
      final dpath = _resolve(dir, target);
      final dx = files[dpath];
      if (dx == null) return;
      final dxml = utf8.decode(dx, allowMalformed: true);
      final dslash = dpath.lastIndexOf('/');
      final ddir = dpath.substring(0, dslash);
      final drels = files['$ddir/_rels/${dpath.substring(dslash + 1)}.rels'];
      final media = <String, String>{};
      if (drels != null) {
        for (final m in RegExp(r'<Relationship\b([^>]*?)/?>').allMatches(utf8.decode(drels, allowMalformed: true))) {
          final a = m.group(1) ?? '';
          final id = _attr(a, 'Id');
          final t = _attr(a, 'Target');
          if (id != null && t != null) media[id] = _resolve(ddir, t);
        }
      }
      int num(String s, String tag) => int.tryParse(RegExp('<(?:xdr:)?$tag>(\\d+)<').firstMatch(s)?.group(1) ?? '') ?? 0;
      for (final m in RegExp(r'<(?:xdr:)?(twoCellAnchor|oneCellAnchor)\b[^>]*>(.*?)</(?:xdr:)?(?:twoCellAnchor|oneCellAnchor)>',
              dotAll: true)
          .allMatches(dxml)) {
        final body = m.group(2) ?? '';
        if (!RegExp(r'<(?:xdr:)?pic\b').hasMatch(body)) continue;
        final emb = RegExp(r'r:embed="([^"]*)"').firstMatch(body)?.group(1);
        final mp = emb == null ? null : media[emb];
        if (mp == null) continue;
        final from = RegExp(r'<(?:xdr:)?from>(.*?)</(?:xdr:)?from>', dotAll: true).firstMatch(body)?.group(1) ?? '';
        final p = _Pic();
        p.media = mp;
        p.c1 = num(from, 'col');
        p.r1 = num(from, 'row');
        p.dx1 = num(from, 'colOff') / 9525;
        p.dy1 = num(from, 'rowOff') / 9525;
        if (m.group(1) == 'twoCellAnchor') {
          final to = RegExp(r'<(?:xdr:)?to>(.*?)</(?:xdr:)?to>', dotAll: true).firstMatch(body)?.group(1) ?? '';
          p.c2 = num(to, 'col');
          p.r2 = num(to, 'row');
          p.dx2 = num(to, 'colOff') / 9525;
          p.dy2 = num(to, 'rowOff') / 9525;
        } else {
          final ex = RegExp(r'<(?:xdr:)?ext\b[^>]*?cx="(\d+)"[^>]*?cy="(\d+)"').firstMatch(body);
          if (ex == null) continue;
          p.w = int.parse(ex.group(1)!) / 9525;
          p.h = int.parse(ex.group(2)!) / 9525;
        }
        if (p.c1 > 700 || p.r1 > 5000) continue;
        sh.pics.add(p);
      }
    } catch (_) {}
  }

  static String _resolve(String dir, String t) {
    if (t.startsWith('/')) return t.substring(1);
    final parts = dir.split('/');
    for (final seg in t.split('/')) {
      if (seg == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else if (seg != '.' && seg.isNotEmpty) {
        parts.add(seg);
      }
    }
    return parts.join('/');
  }

  // Degisiklikleri orijinal XML uzerine isle (bicim korunur).
  static String _cellXml(String ref, String? s, String v) {
    final sa = s == null ? '' : ' s="$s"';
    if (v.isEmpty) return '<c r="$ref"$sa/>';
    final t = v.replaceAll(',', '.');
    final isNum = RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t) && !(RegExp(r'^-?0\d').hasMatch(t)) && t.length < 16;
    if (isNum) return '<c r="$ref"$sa><v>$t</v></c>';
    return '<c r="$ref"$sa t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>';
  }

  static String patchXml(String xml, Map<int, String> edits) {
    final byRow = <int, Map<int, String>>{};
    edits.forEach((k, v) {
      (byRow[k ~/ 1000] ??= <int, String>{})[k % 1000] = v;
    });
    var out = xml;
    final rows = byRow.keys.toList()..sort();
    for (final r in rows) {
      final n = r + 1;
      final re = RegExp('<row\\b(?=[^>]*\\sr="$n")([^>]*?)(?:/>|>(.*?)</row>)', dotAll: true);
      final m = re.firstMatch(out);
      final ed = byRow[r]!;
      final entries = <int, String>{};
      var attrs = ' r="$n"';
      if (m != null) {
        attrs = (m.group(1) ?? '').replaceAll(RegExp(r'\sspans="[^"]*"'), '');
        final inner = m.group(2) ?? '';
        for (final cm in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(inner)) {
          final ca = cm.group(1) ?? '';
          final ref = _attr(ca, 'r') ?? '';
          final lm = RegExp(r'^[A-Za-z]+').firstMatch(ref);
          if (lm == null) continue;
          entries[_colIndex(lm.group(0)!)] = cm.group(0)!;
        }
        for (final e in ed.entries) {
          String? sAttr;
          final old = entries[e.key];
          if (old != null) {
            sAttr = _attr(RegExp(r'<c\b([^>]*?)(?:/>|>)').firstMatch(old)?.group(1) ?? '', 's');
          }
          entries[e.key] = _cellXml('${_colName(e.key)}$n', sAttr, e.value);
        }
      } else {
        for (final e in ed.entries) {
          entries[e.key] = _cellXml('${_colName(e.key)}$n', null, e.value);
        }
      }
      final keys = entries.keys.toList()..sort();
      final rowXml = '<row$attrs>${keys.map((k) => entries[k]!).join()}</row>';
      if (m != null) {
        out = out.replaceRange(m.start, m.end, rowXml);
      } else {
        var pos = -1;
        for (final rm in RegExp(r'<row\b[^>]*\sr="(\d+)"').allMatches(out)) {
          if (int.parse(rm.group(1)!) > n) {
            pos = rm.start;
            break;
          }
        }
        if (pos >= 0) {
          out = out.replaceRange(pos, pos, rowXml);
        } else if (out.contains('</sheetData>')) {
          final i = out.indexOf('</sheetData>');
          out = out.replaceRange(i, i, rowXml);
        } else {
          out = out.replaceFirst(RegExp(r'<sheetData\s*/>'), '<sheetData>$rowXml</sheetData>');
        }
      }
    }
    return out;
  }
}

// ---------------------------------------------------------------------------
// Ekran
// ---------------------------------------------------------------------------

class SheetViewScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final File? file;
  const SheetViewScreen({super.key, required this.bytes, required this.name, this.file});

  @override
  State<SheetViewScreen> createState() => _SheetViewScreenState();
}

class _SheetViewScreenState extends State<SheetViewScreen> with SingleTickerProviderStateMixin {
  static const double hdrW = 42;
  static const double hdrH = 28;

  _Book? _book;
  String? _error;
  int _cur = 0;
  int _selR = -1;
  int _selC = -1;
  bool _dirty = false;
  File? _savedAs;
  double _scale = 1;
  double _sx = 0;
  double _sy = 0;
  double _vw = 360;
  double _vh = 600;
  bool _needFit = true;
  final Map<int, Map<int, String>> _edits = {};
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  late final AnimationController _fling = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  FrictionSimulation? _fx;
  FrictionSimulation? _fy;
  double _s0 = 1;
  double _cx0 = 0;
  double _cy0 = 0;
  bool _zooming = false;
  final Map<String, TextPainter> _tpCache = {};
  final TextEditingController _findC = TextEditingController();
  final TextEditingController _replC = TextEditingController();

  _Sheet get _sh => _book!.sheets[_cur];

  @override
  void initState() {
    super.initState();
    try {
      _book = _Book.parse(widget.bytes);
      _loadPics();
    } catch (e) {
      _error = '$e';
    }
    _fling.addListener(() {
      final t = _fling.value * 1.6;
      if (_fx != null) _sx = _fx!.x(t);
      if (_fy != null) _sy = _fy!.x(t);
      _clamp();
      _tick.value++;
    });
  }

  @override
  void dispose() {
    _fling.dispose();
    _tick.dispose();
    _findC.dispose();
    _replC.dispose();
    super.dispose();
  }

  Future<void> _loadPics() async {
    final book = _book!;
    for (final sh in book.sheets) {
      for (final p in sh.pics) {
        final d = book.files[p.media];
        if (d == null) continue;
        try {
          final codec = await ui.instantiateImageCodec(d);
          final fr = await codec.getNextFrame();
          p.img = fr.image;
        } catch (_) {}
      }
    }
    if (mounted) _tick.value++;
  }

  _Xf _xf(int s) {
    final x = _book!.st.xfs;
    return s >= 0 && s < x.length ? x[s] : x.first;
  }

  String _disp(_Cell c) {
    final d = c.disp;
    if (d != null) return d;
    final r = c.num ? _Fmt.apply(c.n, _xf(c.s).numFmt, _book!.st.fmts) : c.raw;
    c.disp = r;
    return r;
  }

  void _fit() {
    final sh = _sh;
    final avail = _vw - hdrW;
    final total = sh.colX[sh.nC];
    _scale = total <= 0 ? 1.0 : (avail / total).clamp(0.4, 1.0).toDouble();
    _sx = 0;
    _sy = 0;
    _needFit = false;
    _tpCache.clear();
  }

  void _clamp() {
    final sh = _sh;
    final maxX = math.max(0.0, sh.colX[sh.nC] * _scale - (_vw - hdrW));
    final maxY = math.max(0.0, sh.rowY[sh.nR] * _scale - (_vh - hdrH) + 110);
    _sx = _sx.clamp(0.0, maxX).toDouble();
    _sy = _sy.clamp(0.0, maxY).toDouble();
  }

  void _onScaleStart(ScaleStartDetails d) {
    _fling.stop();
    _s0 = _scale;
    _zooming = false;
    _cx0 = (d.localFocalPoint.dx - hdrW + _sx) / _scale;
    _cy0 = (d.localFocalPoint.dy - hdrH + _sy) / _scale;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (d.scale != 1.0) {
      _zooming = true;
      final ns = (_s0 * d.scale).clamp(0.3, 4.0).toDouble();
      if (ns != _scale) {
        _scale = ns;
        _tpCache.clear();
      }
      _sx = _cx0 * _scale - (d.localFocalPoint.dx - hdrW);
      _sy = _cy0 * _scale - (d.localFocalPoint.dy - hdrH);
    } else {
      _sx -= d.focalPointDelta.dx;
      _sy -= d.focalPointDelta.dy;
    }
    _clamp();
    _tick.value++;
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_zooming) return;
    final v = d.velocity.pixelsPerSecond;
    if (v.distance < 200) return;
    _fx = FrictionSimulation(0.135, _sx, -v.dx);
    _fy = FrictionSimulation(0.135, _sy, -v.dy);
    _fling.forward(from: 0);
  }

  void _tap(Offset p) {
    if (p.dx < hdrW || p.dy < hdrH) return;
    final sh = _sh;
    final s = _scale;
    final fw = sh.colX[sh.fc] * s;
    final fh = sh.rowY[sh.fr] * s;
    final cx = p.dx < hdrW + fw ? (p.dx - hdrW) / s : (p.dx - hdrW + _sx) / s;
    final cy = p.dy < hdrH + fh ? (p.dy - hdrH) / s : (p.dy - hdrH + _sy) / s;
    var c = math.min(_lower(sh.colX, cx), sh.nC - 1);
    var r = math.min(_lower(sh.rowY, cy), sh.nR - 1);
    for (final e in sh.merges.entries) {
      final mr = e.key ~/ 1000;
      final mc = e.key % 1000;
      if (r >= mr && r <= e.value[0] && c >= mc && c <= e.value[1]) {
        r = mr;
        c = mc;
        break;
      }
    }
    if (r == _selR && c == _selC) {
      _edit(r, c);
    } else {
      setState(() {
        _selR = r;
        _selC = c;
      });
      _tick.value++;
    }
  }

  String _rawAt(int r, int c) => _sh.cells[r * 1000 + c]?.raw ?? '';

  void _setCell(int r, int c, String v) {
    final sh = _sh;
    final key = r * 1000 + c;
    final cell = sh.cells[key] ?? (sh.cells[key] = _Cell('', false, 0, 0));
    final t = v.replaceAll(',', '.');
    final isNum = RegExp(r'^-?\d+(\.\d+)?$').hasMatch(t) && !RegExp(r'^-?0\d').hasMatch(t) && t.length < 16;
    cell.raw = v;
    cell.num = isNum;
    cell.n = isNum ? (double.tryParse(t) ?? 0) : 0;
    cell.disp = null;
    (_edits[_cur] ??= <int, String>{})[key] = v;
    _dirty = true;
  }

  Future<void> _edit([int? rr, int? cc]) async {
    final r = rr ?? _selR;
    final c = cc ?? _selC;
    if (r < 0 || c < 0) {
      _snack('Önce bir hücre seç.');
      return;
    }
    final tc = TextEditingController(text: _rawAt(r, c));
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_colName(c)}${r + 1}'),
        content: TextField(
          controller: tc,
          autofocus: true,
          minLines: 1,
          maxLines: 6,
          decoration: const InputDecoration(hintText: 'Değer'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, tc.text), child: const Text('Tamam')),
        ],
      ),
    );
    if (v == null) return;
    setState(() => _setCell(r, c, v));
    _tick.value++;
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  String get _base {
    final n = widget.name;
    final d = n.lastIndexOf('.');
    return d > 0 ? n.substring(0, d) : n;
  }

  Uint8List _buildBytes() {
    if (_edits.isEmpty) return widget.bytes;
    final book = _book!;
    final files = Map<String, Uint8List>.from(book.files);
    _edits.forEach((i, ed) {
      final path = book.sheets[i].path;
      final xml = utf8.decode(files[path]!, allowMalformed: true);
      files[path] = Uint8List.fromList(utf8.encode(_Book.patchXml(xml, ed)));
    });
    files.remove('xl/calcChain.xml');
    final ct = files['[Content_Types].xml'];
    if (ct != null) {
      files['[Content_Types].xml'] = Uint8List.fromList(
          utf8.encode(utf8.decode(ct, allowMalformed: true).replaceAll(RegExp(r'<Override\b[^>]*calcChain[^>]*/>'), '')));
    }
    final rl = files['xl/_rels/workbook.xml.rels'];
    if (rl != null) {
      files['xl/_rels/workbook.xml.rels'] = Uint8List.fromList(
          utf8.encode(utf8.decode(rl, allowMalformed: true).replaceAll(RegExp(r'<Relationship\b[^>]*calcChain[^>]*/>'), '')));
    }
    return DocxUtils.writeZip(files);
  }

  Future<void> _save() async {
    try {
      final bytes = _buildBytes();
      File f;
      if (_savedAs != null) {
        f = _savedAs!;
      } else {
        final dir = widget.file?.parent ?? await PdfService.getSavedPdfsDir();
        f = File('${dir.path}/$_base (düzenlendi).xlsx');
      }
      await f.writeAsBytes(bytes);
      _savedAs = f;
      if (mounted) setState(() => _dirty = false);
      _snack('Kaydedildi: ${f.path.split('/').last}');
    } catch (e) {
      _snack('Kaydedilemedi: $e');
    }
  }

  Future<void> _share() async {
    try {
      await PdfService.sharePdf(_buildBytes(), '$_base.xlsx');
    } catch (e) {
      _snack('Paylaşılamadı: $e');
    }
  }

  String _toText() {
    final o = StringBuffer();
    final sheets = _book!.sheets;
    for (var i = 0; i < sheets.length; i++) {
      final sh = sheets[i];
      if (sheets.length > 1) o.writeln('--- ${sh.name} ---');
      for (var r = 0; r < sh.maxR; r++) {
        final line = <String>[];
        for (var c = 0; c < sh.maxC; c++) {
          final cell = sh.cells[r * 1000 + c];
          line.add(cell == null ? '' : _disp(cell));
        }
        o.writeln(line.join('\t'));
      }
      o.writeln();
    }
    return o.toString().trim();
  }

  Future<void> _toPdf() async {
    try {
      final pdf = await PdfService.createPdfFromText(title: '', body: _toText());
      final title = '$_base.pdf';
      final saved = await PdfService.saveBytesToLibrary(pdf, title);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: pdf, title: title, sourceFile: saved)),
      );
    } catch (e) {
      _snack('PDF\'e çevrilemedi: $e');
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Değişiklikler kaydedilsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: const Text('Kaydetme')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'yes'), child: const Text('Kaydet')),
        ],
      ),
    );
    if (r == 'yes') {
      await _save();
      return true;
    }
    return r == 'no';
  }

  void _scrollTo(int r, int c) {
    final sh = _sh;
    final s = _scale;
    final x = sh.colX[c] * s;
    final y = sh.rowY[r] * s;
    final fw = sh.colX[sh.fc] * s;
    final fh = sh.rowY[sh.fr] * s;
    if (c >= sh.fc) {
      final left = hdrW + fw;
      if (hdrW + x - _sx < left || hdrW + sh.colX[c + 1] * s - _sx > _vw) {
        _sx = x - (_vw - hdrW) * 0.25;
      }
    }
    if (r >= sh.fr) {
      final top = hdrH + fh;
      if (hdrH + y - _sy < top || hdrH + sh.rowY[r + 1] * s - _sy > _vh - 230) {
        _sy = y - (_vh - hdrH) * 0.2;
      }
    }
    _clamp();
  }

  bool _findNext() {
    final q = _findC.text.toLowerCase();
    if (q.isEmpty) return false;
    final sh = _sh;
    final keys = sh.cells.keys.toList()..sort();
    final cur = _selR * 1000 + _selC;
    int? hit;
    for (final k in keys) {
      if (k > cur && _disp(sh.cells[k]!).toLowerCase().contains(q)) {
        hit = k;
        break;
      }
    }
    if (hit == null) {
      for (final k in keys) {
        if (_disp(sh.cells[k]!).toLowerCase().contains(q)) {
          hit = k;
          break;
        }
      }
    }
    if (hit == null) {
      _snack('Bulunamadı.');
      return false;
    }
    final h = hit;
    setState(() {
      _selR = h ~/ 1000;
      _selC = h % 1000;
      _scrollTo(_selR, _selC);
    });
    _tick.value++;
    return true;
  }

  void _replaceOne() {
    if (_selR < 0) {
      _findNext();
      return;
    }
    final q = _findC.text;
    if (q.isEmpty) return;
    final cell = _sh.cells[_selR * 1000 + _selC];
    if (cell != null && !cell.num && cell.raw.toLowerCase().contains(q.toLowerCase())) {
      final nv = cell.raw.replaceAll(RegExp(RegExp.escape(q), caseSensitive: false), _replC.text);
      setState(() => _setCell(_selR, _selC, nv));
      _tick.value++;
    }
    _findNext();
  }

  void _replaceAll() {
    final q = _findC.text;
    if (q.isEmpty) return;
    final re = RegExp(RegExp.escape(q), caseSensitive: false);
    final sh = _sh;
    var n = 0;
    for (final k in sh.cells.keys.toList()) {
      final cell = sh.cells[k]!;
      if (!cell.num && cell.raw.isNotEmpty && re.hasMatch(cell.raw)) {
        setState(() => _setCell(k ~/ 1000, k % 1000, cell.raw.replaceAll(re, _replC.text)));
        n++;
      }
    }
    _tick.value++;
    _snack('$n hücre değiştirildi.');
  }

  void _findSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      barrierColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _findC,
              decoration: const InputDecoration(hintText: 'Bul', prefixIcon: Icon(Icons.search_rounded)),
              onSubmitted: (_) => _findNext(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _replC,
              decoration: const InputDecoration(hintText: 'Şununla değiştir', prefixIcon: Icon(Icons.find_replace_rounded)),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: OutlinedButton(onPressed: _findNext, child: const Text('Sonraki'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: _replaceOne, child: const Text('Değiştir'))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: _replaceAll, child: const Text('Tümü'))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _tools() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.fit_screen_rounded),
              title: const Text('Ekrana sığdır'),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _fit());
                _tick.value++;
              },
            ),
            ListTile(
              leading: const Icon(Icons.save_alt_rounded),
              title: const Text('Kopya olarak kaydet'),
              onTap: () {
                Navigator.pop(ctx);
                _save();
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share_rounded),
              title: const Text('Paylaş'),
              onTap: () {
                Navigator.pop(ctx);
                _share();
              },
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_rounded),
              title: const Text('PDF\'e çevir (metin)'),
              onTap: () {
                Navigator.pop(ctx);
                _toPdf();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs() {
    final sheets = _book!.sheets;
    if (sheets.length < 2) return const SizedBox.shrink();
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (var i = 0; i < sheets.length; i++)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (i == _cur) return;
                setState(() {
                  _cur = i;
                  _selR = -1;
                  _selC = -1;
                  _needFit = true;
                });
                _tick.value++;
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: i == _cur ? AppTheme.accent(context) : Colors.transparent, width: 3),
                  ),
                ),
                child: Text(
                  sheets[i].name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: i == _cur ? FontWeight.w800 : FontWeight.w500,
                    color: i == _cur ? AppTheme.accent(context) : AppTheme.text2(context),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _formulaBar() {
    final sub = AppTheme.sub(context);
    final line = AppTheme.line(context);
    return InkWell(
      onTap: _selR >= 0 ? () => _edit() : null,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          border: Border(bottom: BorderSide(color: line)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: Text(
                _selR >= 0 ? '${_colName(_selC)}${_selR + 1}' : '—',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.accent(context)),
              ),
            ),
            Container(width: 1, height: 20, color: line),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _selR >= 0 ? _rawAt(_selR, _selC) : 'Bir hücreye dokun',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _selR >= 0 ? AppTheme.text(context) : sub, fontSize: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillItem(IconData ic, String label, VoidCallback onTap, {bool hot = false}) {
    final col = hot ? AppTheme.accent(context) : AppTheme.text(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ic, color: col, size: 24),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: col, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        appBar: AppBar(
          title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
        ),
        body: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Excel açılamadı: $_error', style: TextStyle(color: AppTheme.sub(context))),
                ),
              )
            : Column(
                children: [
                  _tabs(),
                  _formulaBar(),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (ctx, cons) {
                        _vw = cons.maxWidth;
                        _vh = cons.maxHeight;
                        if (_needFit) _fit();
                        return Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onScaleStart: _onScaleStart,
                                onScaleUpdate: _onScaleUpdate,
                                onScaleEnd: _onScaleEnd,
                                onTapUp: (d) => _tap(d.localPosition),
                                child: ClipRect(
                                  child: CustomPaint(painter: _SheetPainter(this), size: Size.infinite),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 14,
                              right: 14,
                              bottom: 10 + MediaQuery.of(context).padding.bottom,
                              child: Container(
                                height: 64,
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.card(context),
                                  borderRadius: BorderRadius.circular(32),
                                  border: Border.all(color: AppTheme.line(context)),
                                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, 8))],
                                ),
                                child: Row(
                                  children: [
                                    _pillItem(Icons.edit_outlined, 'Düzenle', () => _edit()),
                                    _pillItem(Icons.search_rounded, 'Bul ve değiştir', _findSheet),
                                    _pillItem(Icons.apps_rounded, 'Araçlar', _tools),
                                    _pillItem(Icons.save_outlined, 'Kaydet', _save, hot: _dirty),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cizim
// ---------------------------------------------------------------------------

class _Vis {
  final int r;
  final int c;
  final Rect rect;
  final _Cell cell;
  final int r2;
  final int c2;
  _Vis(this.r, this.c, this.rect, this.cell, this.r2, this.c2);
}

class _SheetPainter extends CustomPainter {
  final _SheetViewScreenState st;
  _SheetPainter(this.st) : super(repaint: st._tick);

  static const double hw = _SheetViewScreenState.hdrW;
  static const double hh = _SheetViewScreenState.hdrH;

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    if (st._book == null || !st.mounted) return;
    final sh = st._sh;
    final s = st._scale;
    final bg = AppTheme.bg(st.context);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    canvas.drawRect(Rect.fromLTWH(hw, hh, size.width - hw, size.height - hh), Paint()..color = Colors.white);
    final fc = sh.fc;
    final fr = sh.fr;
    final fw = sh.colX[fc] * s;
    final fh = sh.rowY[fr] * s;
    for (final rowFrozen in [true, false]) {
      for (final colFrozen in [true, false]) {
        if (rowFrozen && fr == 0) continue;
        if (colFrozen && fc == 0) continue;
        final l = colFrozen ? hw : hw + fw;
        final r = colFrozen ? hw + fw : size.width;
        final t = rowFrozen ? hh : hh + fh;
        final b = rowFrozen ? hh + fh : size.height;
        if (r <= l || b <= t) continue;
        final offX = colFrozen ? 0.0 : st._sx;
        final offY = rowFrozen ? 0.0 : st._sy;
        final c0 = colFrozen ? 0 : math.max(fc, _lower(sh.colX, (l - hw + offX) / s));
        final c1 = colFrozen ? fc - 1 : math.min(sh.nC - 1, _lower(sh.colX, (r - hw + offX) / s));
        final r0 = rowFrozen ? 0 : math.max(fr, _lower(sh.rowY, (t - hh + offY) / s));
        final r1 = rowFrozen ? fr - 1 : math.min(sh.nR - 1, _lower(sh.rowY, (b - hh + offY) / s));
        canvas.save();
        canvas.clipRect(Rect.fromLTRB(l, t, r, b));
        _region(canvas, sh, s, offX, offY, r0, r1, c0, c1, Rect.fromLTRB(l, t, r, b), rowFrozen, colFrozen);
        canvas.restore();
      }
    }
    _headers(canvas, size, sh, s, fw, fh);
  }

  void _region(Canvas canvas, _Sheet sh, double s, double offX, double offY, int r0, int r1, int c0, int c1, Rect clip,
      bool rowFrozen, bool colFrozen) {
    double x(int c) => hw + sh.colX[c] * s - offX;
    double y(int r) => hh + sh.rowY[r] * s - offY;
    if (r1 < r0 || c1 < c0) return;
    final book = st._book!;
    final stl = book.st;

    if (sh.grid) {
      final gp = Paint()
        ..color = const Color(0xFFD9DCE2)
        ..strokeWidth = 1;
      for (var c = c0; c <= c1 + 1; c++) {
        final xx = x(c);
        canvas.drawLine(Offset(xx, y(r0)), Offset(xx, y(r1 + 1)), gp);
      }
      for (var r = r0; r <= r1 + 1; r++) {
        final yy = y(r);
        canvas.drawLine(Offset(x(c0), yy), Offset(x(c1 + 1), yy), gp);
      }
    }

    final vis = <_Vis>[];
    for (var r = r0; r <= r1; r++) {
      if (sh.rowY[r + 1] == sh.rowY[r]) continue;
      for (var c = c0; c <= c1; c++) {
        final key = r * 1000 + c;
        final cell = sh.cells[key];
        if (cell == null || sh.covered.contains(key) || sh.merges.containsKey(key)) continue;
        vis.add(_Vis(r, c, Rect.fromLTRB(x(c), y(r), x(c + 1), y(r + 1)), cell, r, c));
      }
    }
    final rowLo = rowFrozen ? 0 : sh.fr;
    final rowHi = rowFrozen ? sh.fr - 1 : sh.nR - 1;
    final colLo = colFrozen ? 0 : sh.fc;
    final colHi = colFrozen ? sh.fc - 1 : sh.nC - 1;
    for (final e in sh.merges.entries) {
      final mr = e.key ~/ 1000;
      final mc = e.key % 1000;
      if (mr < rowLo || mr > rowHi || mc < colLo || mc > colHi) continue;
      final rect = Rect.fromLTRB(x(mc), y(mr), x(math.min(e.value[1] + 1, sh.nC)), y(math.min(e.value[0] + 1, sh.nR)));
      if (!rect.overlaps(clip)) continue;
      vis.add(_Vis(mr, mc, rect, sh.cells[e.key] ?? _Cell('', false, 0, 0), e.value[0], e.value[1]));
    }

    // dolgular
    for (final v in vis) {
      final xf = st._xf(v.cell.s);
      final fill = xf.fill < stl.fills.length ? stl.fills[xf.fill] : null;
      if (fill != null) canvas.drawRect(v.rect, Paint()..color = fill);
    }

    // kenarliklar
    for (final v in vis) {
      final xf = st._xf(v.cell.s);
      if (xf.border <= 0 || xf.border >= stl.borders.length) continue;
      final b = stl.borders[xf.border];
      var br = b;
      var bb = b;
      if (v.r2 != v.r || v.c2 != v.c) {
        final cr = sh.cells[v.r * 1000 + v.c2];
        final cb = sh.cells[v.r2 * 1000 + v.c];
        if (cr != null) {
          final i = st._xf(cr.s).border;
          if (i > 0 && i < stl.borders.length) br = stl.borders[i];
        }
        if (cb != null) {
          final i = st._xf(cb.s).border;
          if (i > 0 && i < stl.borders.length) bb = stl.borders[i];
        }
      }
      final rc = v.rect;
      _line(canvas, rc.topLeft, rc.bottomLeft, b.l, b.lc);
      _line(canvas, rc.topLeft, rc.topRight, b.t, b.tc);
      _line(canvas, rc.topRight, rc.bottomRight, br.r, br.rc);
      _line(canvas, rc.bottomLeft, rc.bottomRight, bb.b, bb.bc);
    }

    // metinler
    for (final v in vis) {
      if (v.cell.raw.isEmpty) continue;
      _text(canvas, sh, s, v, x);
    }

    // resimler
    for (final p in sh.pics) {
      final img = p.img;
      if (img == null) continue;
      if (((p.r1 < sh.fr) != rowFrozen) || ((p.c1 < sh.fc) != colFrozen)) continue;
      final c1 = math.min(p.c1, sh.nC);
      final r1 = math.min(p.r1, sh.nR);
      final x1 = hw + (sh.colX[c1] + p.dx1) * s - offX;
      final y1 = hh + (sh.rowY[r1] + p.dy1) * s - offY;
      double x2;
      double y2;
      if (p.w > 0) {
        x2 = x1 + p.w * s;
        y2 = y1 + p.h * s;
      } else {
        final c2 = math.min(p.c2, sh.nC);
        final r2 = math.min(p.r2, sh.nR);
        x2 = hw + (sh.colX[c2] + p.dx2) * s - offX;
        y2 = hh + (sh.rowY[r2] + p.dy2) * s - offY;
      }
      final rect = Rect.fromLTRB(x1, y1, x2, y2);
      if (!rect.overlaps(clip) || rect.width < 1 || rect.height < 1) continue;
      paintImage(canvas: canvas, rect: rect, image: img, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
    }

    // secim
    if (st._selR >= 0 && (st._selR < sh.fr) == rowFrozen && (st._selC < sh.fc) == colFrozen) {
      final key = st._selR * 1000 + st._selC;
      final m = sh.merges[key];
      final rect = Rect.fromLTRB(
        x(st._selC),
        y(st._selR),
        x(m == null ? st._selC + 1 : math.min(m[1] + 1, sh.nC)),
        y(m == null ? st._selR + 1 : math.min(m[0] + 1, sh.nR)),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..color = AppTheme.accent(st.context),
      );
    }
  }

  void _line(Canvas canvas, Offset a, Offset b, String style, Color? col) {
    if (style.isEmpty || style == 'none') return;
    final w = style.startsWith('medium') || style == 'double' ? 2.0 : (style == 'thick' ? 3.0 : 1.0);
    canvas.drawLine(
      a,
      b,
      Paint()
        ..color = col ?? Colors.black
        ..strokeWidth = w,
    );
  }

  void _text(Canvas canvas, _Sheet sh, double s, _Vis v, double Function(int) x) {
    final xf = st._xf(v.cell.s);
    final f = xf.font < st._book!.st.fonts.length ? st._book!.st.fonts[xf.font] : st._book!.st.fonts.first;
    final fs = f.sz * 4 / 3 * s;
    if (fs < 3.5) return;
    final txt = st._disp(v.cell);
    if (txt.isEmpty) return;
    final rect = v.rect;
    if (rect.width < 3 || rect.height < 3) return;
    final pad = math.max(2.0, 3 * s);
    var hAlign = xf.h;
    if (hAlign.isEmpty || hAlign == 'general') hAlign = v.cell.num ? 'right' : 'left';
    final ta = (hAlign == 'center' || hAlign == 'centerContinuous')
        ? TextAlign.center
        : (hAlign == 'right' ? TextAlign.right : TextAlign.left);
    final wrap = xf.wrap;
    final maxW = wrap ? math.max(1.0, rect.width - pad * 2) : double.infinity;
    final key = '${v.r * 1000 + v.c}|${maxW.isInfinite ? 0 : maxW.round()}|${(s * 100).round()}|${txt.hashCode}';
    var tp = st._tpCache[key];
    if (tp == null) {
      tp = TextPainter(
        text: TextSpan(
          text: txt,
          style: TextStyle(
            fontSize: fs,
            height: 1.15,
            fontWeight: f.b ? FontWeight.w700 : FontWeight.w400,
            fontStyle: f.i ? FontStyle.italic : FontStyle.normal,
            decoration: f.u ? TextDecoration.underline : TextDecoration.none,
            color: f.color ?? Colors.black,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: ta,
        maxLines: wrap ? null : 1,
      )..layout(maxWidth: maxW);
      if (st._tpCache.length > 3000) st._tpCache.clear();
      st._tpCache[key] = tp;
    }
    var clipR = rect;
    if (!wrap && !v.cell.num && hAlign == 'left' && tp.width > rect.width - pad * 2) {
      var ext = rect.right;
      for (var c2 = v.c2 + 1; c2 < math.min(sh.nC, v.c2 + 40); c2++) {
        final k = v.r * 1000 + c2;
        final oc = sh.cells[k];
        if (sh.covered.contains(k) || sh.merges.containsKey(k) || (oc != null && oc.raw.isNotEmpty)) break;
        ext = x(c2 + 1);
      }
      clipR = Rect.fromLTRB(rect.left, rect.top, ext, rect.bottom);
    }
    double dx;
    if (hAlign == 'center' || hAlign == 'centerContinuous') {
      dx = rect.left + (rect.width - tp.width) / 2;
    } else if (hAlign == 'right') {
      dx = rect.right - pad - tp.width;
    } else {
      dx = rect.left + pad + xf.indent * 9 * s;
    }
    double dy;
    if (xf.v == 'top') {
      dy = rect.top + 1;
    } else if (xf.v == 'center') {
      dy = rect.top + (rect.height - tp.height) / 2;
    } else {
      dy = rect.bottom - tp.height - 1;
    }
    canvas.save();
    canvas.clipRect(clipR);
    tp.paint(canvas, Offset(dx, dy));
    canvas.restore();
  }

  void _headers(Canvas canvas, Size size, _Sheet sh, double s, double fw, double fh) {
    final card = AppTheme.card(st.context);
    final line = AppTheme.line(st.context);
    final sub = AppTheme.sub(st.context);
    final acc = AppTheme.accent(st.context);
    final soft = AppTheme.accentSoft(st.context);
    final fp = Paint()..color = card;
    final lp = Paint()
      ..color = line
      ..strokeWidth = 1;
    // sutun basliklari
    void cols(int a, int b, double offX, double l, double r) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(l, 0, r, hh));
      for (var c = a; c <= b; c++) {
        final x1 = hw + sh.colX[c] * s - offX;
        final x2 = hw + sh.colX[c + 1] * s - offX;
        if (x2 - x1 <= 0) continue;
        final sel = c == st._selC;
        canvas.drawRect(Rect.fromLTRB(x1, 0, x2, hh), Paint()..color = sel ? soft : card);
        canvas.drawLine(Offset(x2, 0), Offset(x2, hh), lp);
        final tp = TextPainter(
          text: TextSpan(
            text: _colName(c),
            style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? acc : sub),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        if (tp.width < x2 - x1) tp.paint(canvas, Offset(x1 + (x2 - x1 - tp.width) / 2, (hh - tp.height) / 2));
      }
      canvas.restore();
    }

    void rows(int a, int b, double offY, double t, double bt) {
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(0, t, hw, bt));
      for (var r = a; r <= b; r++) {
        final y1 = hh + sh.rowY[r] * s - offY;
        final y2 = hh + sh.rowY[r + 1] * s - offY;
        if (y2 - y1 <= 0) continue;
        final sel = r == st._selR;
        canvas.drawRect(Rect.fromLTRB(0, y1, hw, y2), Paint()..color = sel ? soft : card);
        canvas.drawLine(Offset(0, y2), Offset(hw, y2), lp);
        final tp = TextPainter(
          text: TextSpan(
            text: '${r + 1}',
            style: TextStyle(fontSize: 12, fontWeight: sel ? FontWeight.w800 : FontWeight.w600, color: sel ? acc : sub),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        if (tp.height < y2 - y1) tp.paint(canvas, Offset((hw - tp.width) / 2, y1 + (y2 - y1 - tp.height) / 2));
      }
      canvas.restore();
    }

    final fc = sh.fc;
    final fr = sh.fr;
    if (fc > 0) cols(0, fc - 1, 0, hw, hw + fw);
    final cs = math.max(fc, _lower(sh.colX, (fw + st._sx - 0) / s));
    final ce = math.min(sh.nC - 1, _lower(sh.colX, (size.width - hw + st._sx) / s));
    cols(cs, ce, st._sx, hw + fw, size.width);
    if (fr > 0) rows(0, fr - 1, 0, hh, hh + fh);
    final rs = math.max(fr, _lower(sh.rowY, (fh + st._sy) / s));
    final re = math.min(sh.nR - 1, _lower(sh.rowY, (size.height - hh + st._sy) / s));
    rows(rs, re, st._sy, hh + fh, size.height);
    canvas.drawRect(const Rect.fromLTWH(0, 0, hw, hh), fp);
    canvas.drawLine(const Offset(0, hh), Offset(size.width, hh), lp);
    canvas.drawLine(const Offset(hw, 0), Offset(hw, size.height), lp);
  }
}
