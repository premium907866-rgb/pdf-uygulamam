import 'dart:convert';
import 'dart:typed_data';

import 'docx_utils.dart';

/// Basit XLSX -> metin donusturucu (harici paket yok).
class XlsxUtils {
  static String _unesc(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');

  static String _texts(String xml) {
    final b = StringBuffer();
    for (final m
        in RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>', dotAll: true).allMatches(xml)) {
      b.write(m.group(1) ?? '');
    }
    return _unesc(b.toString());
  }

  static String xlsxToText(Uint8List bytes) {
    final files = DocxUtils.readZip(bytes);
    final shared = <String>[];
    final ss = files['xl/sharedStrings.xml'];
    if (ss != null) {
      final xml = utf8.decode(ss, allowMalformed: true);
      for (final m in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(xml)) {
        shared.add(_texts(m.group(1) ?? ''));
      }
    }
    final names = files.keys
        .where((k) => k.startsWith('xl/worksheets/sheet') && k.endsWith('.xml'))
        .toList();
    names.sort();
    if (names.isEmpty) {
      throw const FormatException('Excel sayfasi bulunamadi.');
    }

    final out = StringBuffer();
    for (int i = 0; i < names.length; i++) {
      final xml = utf8.decode(files[names[i]]!, allowMalformed: true);
      out.writeln('--- Sayfa ${i + 1} ---');
      for (final row
          in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true).allMatches(xml)) {
        final cells = <String>[];
        for (final c in RegExp(r'<c\b([^>]*?)(?:/>|>(.*?)</c>)', dotAll: true)
            .allMatches(row.group(1) ?? '')) {
          final attrs = c.group(1) ?? '';
          final body = c.group(2) ?? '';
          final type = RegExp(r'\bt="(\w+)"').firstMatch(attrs)?.group(1);
          final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1);
          String text;
          if (type == 'inlineStr') {
            text = _texts(body);
          } else if (type == 's') {
            final idx = int.tryParse(v ?? '') ?? -1;
            text = (idx >= 0 && idx < shared.length) ? shared[idx] : '';
          } else {
            text = _unesc(v ?? '');
          }
          cells.add(text);
        }
        out.writeln(cells.join('\t'));
      }
      out.writeln();
    }
    return out.toString().trim();
  }
}
