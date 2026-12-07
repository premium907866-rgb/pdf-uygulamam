import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

/// Tek bir Excel sayfasi.
class SheetData {
  String name;
  List<List<String>> rows;
  SheetData(this.name, this.rows);

  int get cols {
    var m = 0;
    for (final r in rows) {
      if (r.length > m) m = r.length;
    }
    return m;
  }
}

/// Excel (.xlsx) okuma / yazma (harici paket yok).
class SheetIo {
  static String _unesc(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  static String _esc(String s) => s
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _texts(String xml) {
    final b = StringBuffer();
    for (final m in RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true).allMatches(xml)) {
      b.write(m.group(1) ?? '');
    }
    return _unesc(b.toString());
  }

  static String? _attr(String s, String n) => RegExp('\\b$n="([^"]*)"').firstMatch(s)?.group(1);

  static int colIndex(String letters) {
    var n = 0;
    for (final u in letters.toUpperCase().codeUnits) {
      if (u < 65 || u > 90) break;
      n = n * 26 + (u - 64);
    }
    return n - 1;
  }

  static String colName(int i) {
    var n = i + 1;
    final b = <int>[];
    while (n > 0) {
      final r = (n - 1) % 26;
      b.add(65 + r);
      n = (n - 1) ~/ 26;
    }
    return String.fromCharCodes(b.reversed);
  }

  static String _num(String v) {
    final d = double.tryParse(v);
    if (d == null) return _unesc(v);
    if (d.isNaN || d.isInfinite) return v;
    if (d == d.roundToDouble() && d.abs() < 1e15) return d.toInt().toString();
    return double.parse(d.toStringAsPrecision(12)).toString();
  }

  static List<SheetData> parse(Uint8List bytes) {
    final files = DocxUtils.readZip(bytes);
    final shared = <String>[];
    final ss = files['xl/sharedStrings.xml'];
    if (ss != null) {
      final xml = utf8.decode(ss, allowMalformed: true);
      for (final m in RegExp(r'<si>(.*?)</si>|<si/>', dotAll: true).allMatches(xml)) {
        shared.add(_texts(m.group(1) ?? ''));
      }
    }

    // Sayfa adlari ve dosyalari
    final order = <MapEntry<String, String>>[]; // ad -> dosya yolu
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

    final out = <SheetData>[];
    for (final e in order) {
      final xml = utf8.decode(files[e.value]!, allowMalformed: true);
      final rows = <List<String>>[];
      var rowNo = 0;
      for (final row in RegExp(r'<row\b([^>]*?)(?:/>|>(.*?)</row>)', dotAll: true).allMatches(xml)) {
        final rAttr = row.group(1) ?? '';
        final rn = int.tryParse(_attr(rAttr, 'r') ?? '');
        final idx = (rn != null && rn > 0) ? rn - 1 : rowNo;
        rowNo = idx + 1;
        if (idx > 20000) break;
        while (rows.length <= idx) {
          rows.add(<String>[]);
        }
        final cells = rows[idx];
        var colNo = 0;
        for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true).allMatches(row.group(2) ?? '')) {
          final attrs = c.group(1) ?? '';
          final body = c.group(2) ?? '';
          final ref = _attr(attrs, 'r');
          var ci = colNo;
          if (ref != null) {
            final lm = RegExp(r'^[A-Za-z]+').firstMatch(ref);
            if (lm != null) ci = colIndex(lm.group(0)!);
          }
          colNo = ci + 1;
          if (ci > 300) continue;
          final type = _attr(attrs, 't');
          final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
          String text;
          if (type == 'inlineStr') {
            text = _texts(body);
          } else if (type == 's') {
            final k = int.tryParse(v ?? '') ?? -1;
            text = (k >= 0 && k < shared.length) ? shared[k] : '';
          } else if (type == 'str' || type == 'e') {
            text = _unesc(v ?? '');
          } else if (type == 'b') {
            text = v == '1' ? 'DOĞRU' : 'YANLIŞ';
          } else {
            text = v == null ? '' : _num(v);
          }
          while (cells.length <= ci) {
            cells.add('');
          }
          cells[ci] = text;
        }
      }
      out.add(SheetData(e.key, rows));
    }
    return out;
  }

  static bool _isNum(String s) {
    if (!RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s)) return false;
    final t = s.startsWith('-') ? s.substring(1) : s;
    if (t.length > 1 && t.startsWith('0') && !t.startsWith('0.')) return false;
    return t.length < 16;
  }

  static Uint8List write(List<SheetData> sheets) {
    const h = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
    Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));
    final ct = StringBuffer('$h<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>');
    final wbSheets = StringBuffer();
    final wbRels = StringBuffer('$h<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
    final files = <String, Uint8List>{};
    for (var i = 0; i < sheets.length; i++) {
      final n = i + 1;
      var nm = sheets[i].name.replaceAll(RegExp(r'[\\/*?:\[\]]'), '_');
      if (nm.length > 31) nm = nm.substring(0, 31);
      if (nm.isEmpty) nm = 'Sayfa $n';
      ct.write('<Override PartName="/xl/worksheets/sheet$n.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>');
      wbSheets.write('<sheet name="${_esc(nm)}" sheetId="$n" r:id="rId$n"/>');
      wbRels.write('<Relationship Id="rId$n" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$n.xml"/>');
      final sb = StringBuffer('$h<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
      final rows = sheets[i].rows;
      for (var r = 0; r < rows.length; r++) {
        final cells = StringBuffer();
        for (var c = 0; c < rows[r].length; c++) {
          final v = rows[r][c];
          if (v.isEmpty) continue;
          final ref = '${colName(c)}${r + 1}';
          if (_isNum(v)) {
            cells.write('<c r="$ref"><v>$v</v></c>');
          } else {
            cells.write('<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>');
          }
        }
        if (cells.isNotEmpty) sb.write('<row r="${r + 1}">$cells</row>');
      }
      sb.write('</sheetData></worksheet>');
      files['xl/worksheets/sheet$n.xml'] = b(sb.toString());
    }
    ct.write('</Types>');
    wbRels.write('</Relationships>');
    files['[Content_Types].xml'] = b(ct.toString());
    files['_rels/.rels'] = b('$h<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>');
    files['xl/workbook.xml'] = b('$h<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>$wbSheets</sheets></workbook>');
    files['xl/_rels/workbook.xml.rels'] = b(wbRels.toString());
    return DocxUtils.writeZip(files);
  }

  static String toText(List<SheetData> sheets) {
    final o = StringBuffer();
    for (var i = 0; i < sheets.length; i++) {
      if (sheets.length > 1) o.writeln('--- ${sheets[i].name} ---');
      for (final r in sheets[i].rows) {
        o.writeln(r.join('\t'));
      }
      o.writeln();
    }
    return o.toString().trim();
  }
}

/// Excel dosyasini kendi bicimiyle (tablo) acan ekran.
class SheetViewScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final File? file;
  const SheetViewScreen({super.key, required this.bytes, required this.name, this.file});

  @override
  State<SheetViewScreen> createState() => _SheetViewScreenState();
}

class _SheetViewScreenState extends State<SheetViewScreen> {
  List<SheetData> _sheets = [];
  String? _error;
  int _cur = 0;
  int _selR = -1;
  int _selC = -1;
  bool _dirty = false;
  File? _savedAs;
  final Map<int, List<double>> _wCache = {};

  static const double _rowH = 42;
  static const double _hdrH = 34;
  static const double _numW = 46;

  @override
  void initState() {
    super.initState();
    try {
      _sheets = SheetIo.parse(widget.bytes);
    } catch (e) {
      _error = '$e';
    }
  }

  SheetData get _s => _sheets[_cur];
  int get _rowCount => _s.rows.length < 40 ? 40 : _s.rows.length + 10;
  int get _colCount => _s.cols < 8 ? 8 : _s.cols + 2;

  String _get(int r, int c) {
    final rows = _s.rows;
    if (r >= rows.length || c >= rows[r].length) return '';
    return rows[r][c];
  }

  void _set(int r, int c, String v) {
    final rows = _s.rows;
    while (rows.length <= r) {
      rows.add(<String>[]);
    }
    while (rows[r].length <= c) {
      rows[r].add('');
    }
    rows[r][c] = v;
    _wCache.remove(_cur);
    _dirty = true;
  }

  List<double> _widths() {
    return _wCache.putIfAbsent(_cur, () {
      final n = _colCount;
      final w = List<double>.filled(n, 84);
      final rows = _s.rows;
      final lim = rows.length < 300 ? rows.length : 300;
      for (var r = 0; r < lim; r++) {
        for (var c = 0; c < rows[r].length && c < n; c++) {
          final l = rows[r][c].length;
          final need = l * 8.2 + 26;
          if (need > w[c]) w[c] = need > 240 ? 240 : need;
        }
      }
      return w;
    });
  }

  Future<void> _edit(int r, int c) async {
    final tc = TextEditingController(text: _get(r, c));
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${SheetIo.colName(c)}${r + 1}'),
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
    setState(() => _set(r, c, v));
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String get _base {
    final n = widget.name;
    final d = n.lastIndexOf('.');
    return d > 0 ? n.substring(0, d) : n;
  }

  Future<void> _save() async {
    try {
      final bytes = SheetIo.write(_sheets);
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
      await PdfService.sharePdf(SheetIo.write(_sheets), '$_base.xlsx');
    } catch (e) {
      _snack('Paylaşılamadı: $e');
    }
  }

  Future<void> _toPdf() async {
    try {
      final pdf = await PdfService.createPdfFromText(title: '', body: SheetIo.toText(_sheets));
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

  Widget _cell(int r, int c, double w, Color txt, Color line) {
    final sel = r == _selR && c == _selC;
    final v = _get(r, c);
    final isNum = v.isNotEmpty && double.tryParse(v) != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (sel) {
          _edit(r, c);
        } else {
          setState(() {
            _selR = r;
            _selC = c;
          });
        }
      },
      child: Container(
        width: w,
        height: _rowH,
        alignment: isNum ? Alignment.centerRight : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: sel ? AppTheme.accentSoft(context) : null,
          border: sel
              ? Border.all(color: AppTheme.accent(context), width: 2)
              : Border(right: BorderSide(color: line, width: 0.8), bottom: BorderSide(color: line, width: 0.8)),
        ),
        child: Text(v, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: txt)),
      ),
    );
  }

  Widget _grid() {
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    final line = AppTheme.line(context);
    final head = AppTheme.accentSoft(context);
    final w = _widths();
    final cols = w.length;
    var total = _numW;
    for (final x in w) {
      total += x;
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: total,
        child: Column(
          children: [
            Row(
              children: [
                Container(width: _numW, height: _hdrH, color: head),
                for (var c = 0; c < cols; c++)
                  Container(
                    width: w[c],
                    height: _hdrH,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c == _selC ? line : head),
                    child: Text(SheetIo.colName(c), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: sub)),
                  ),
              ],
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _rowCount,
                itemExtent: _rowH,
                itemBuilder: (_, r) => Row(
                  children: [
                    Container(
                      width: _numW,
                      height: _rowH,
                      alignment: Alignment.center,
                      color: r == _selR ? line : head,
                      child: Text('${r + 1}', style: TextStyle(fontSize: 12, color: sub, fontWeight: FontWeight.w600)),
                    ),
                    for (var c = 0; c < cols; c++) _cell(r, c, w[c], txt, line),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    final line = AppTheme.line(context);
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
          actions: [
            if (_dirty) IconButton(tooltip: 'Kaydet', icon: const Icon(Icons.save_rounded), onPressed: _save),
            if (_error == null)
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'row') {
                    setState(() => _set(_rowCount - 1, 0, _get(_rowCount - 1, 0)));
                  } else if (v == 'col') {
                    setState(() => _set(0, _colCount, _get(0, _colCount)));
                  } else if (v == 'pdf') {
                    _toPdf();
                  } else if (v == 'share') {
                    _share();
                  } else if (v == 'save') {
                    _save();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'save', child: Text('Kopya olarak kaydet')),
                  PopupMenuItem(value: 'row', child: Text('Satır ekle')),
                  PopupMenuItem(value: 'col', child: Text('Sütun ekle')),
                  PopupMenuItem(value: 'pdf', child: Text('PDF\'e çevir')),
                  PopupMenuItem(value: 'share', child: Text('Paylaş')),
                ],
              ),
          ],
        ),
        body: _error != null
            ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Excel açılamadı: $_error', style: TextStyle(color: sub))))
            : Column(
                children: [
                  InkWell(
                    onTap: _selR >= 0 ? () => _edit(_selR, _selC) : null,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.card(context),
                        border: Border(top: BorderSide(color: line), bottom: BorderSide(color: line)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 52,
                            child: Text(
                              _selR >= 0 ? '${SheetIo.colName(_selC)}${_selR + 1}' : '—',
                              style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.accent(context)),
                            ),
                          ),
                          Container(width: 1, height: 22, color: line),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _selR >= 0 ? _get(_selR, _selC) : 'Bir hücreye dokun, düzenlemek için tekrar dokun',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: _selR >= 0 ? txt : sub, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: _grid()),
                  if (_sheets.length > 1)
                    Container(
                      height: 48,
                      decoration: BoxDecoration(color: AppTheme.card(context), border: Border(top: BorderSide(color: line))),
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        children: [
                          for (var i = 0; i < _sheets.length; i++)
                            GestureDetector(
                              onTap: () => setState(() {
                                _cur = i;
                                _selR = -1;
                                _selC = -1;
                              }),
                              child: Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: i == _cur ? AppTheme.accent(context) : AppTheme.accentSoft(context),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _sheets[i].name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: i == _cur ? AppTheme.onAccent(context) : txt,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  SizedBox(height: MediaQuery.of(context).padding.bottom),
                ],
              ),
      ),
    );
  }
}
