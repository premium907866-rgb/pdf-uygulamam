import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'widget_pdf.dart';

// HTML ve Markdown dosyalarini basliklar, listeler, tablolar ve bicimle PDF'e cevirir.

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

String _inline(String s) {
  var t = _esc(s);
  t = t.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => '<code>${m[1]}</code>');
  t = t.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\((data:image/[^)\s]+)\)'), (m) => '<img src="${m[2]}">');
  t = t.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m[1] ?? '');
  t = t.replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)]*)\)'), (m) => '<u>${m[1]}</u>');
  t = t.replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*|__([^_]+)__'), (m) => '<b>${m[1] ?? m[2]}</b>');
  t = t.replaceAllMapped(RegExp(r'(?<![\w*])\*([^*\n]+)\*(?![\w*])'), (m) => '<i>${m[1]}</i>');
  return t;
}

String markdownToHtml(String md) {
  final lines = md.replaceAll('\r\n', '\n').split('\n');
  final out = StringBuffer();
  final para = <String>[];
  void flush() {
    if (para.isNotEmpty) out.write('<p>${_inline(para.join(' '))}</p>');
    para.clear();
  }

  var code = false;
  var table = false;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (l.trimLeft().startsWith('```')) {
      flush();
      code = !code;
      out.write(code ? '<pre>' : '</pre>');
      continue;
    }
    if (code) {
      out.write('${_esc(l)}\n');
      continue;
    }
    final t = l.trim();
    if (t.startsWith('|')) {
      flush();
      if (!table) out.write('<table>');
      table = true;
      if (!RegExp(r'^[|\s:\-]+$').hasMatch(t)) {
        final cells = t.replaceAll(RegExp(r'^\||\|$'), '').split('|');
        out.write('<tr>${cells.map((c) => '<td>${_inline(c.trim())}</td>').join()}</tr>');
      }
      continue;
    }
    if (table) {
      out.write('</table>');
      table = false;
    }
    if (t.isEmpty) {
      flush();
      continue;
    }
    final h = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(t);
    final ul = RegExp(r'^[-*+]\s+(.*)$').firstMatch(t);
    final ol = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(t);
    if (h != null) {
      flush();
      final n = h[1]!.length;
      out.write('<h$n>${_inline(h[2]!)}</h$n>');
    } else if (RegExp(r'^([-*_])\1{2,}$').hasMatch(t)) {
      flush();
      out.write('<hr>');
    } else if (ul != null) {
      flush();
      out.write('<ul><li>${_inline(ul[1]!)}</li></ul>');
    } else if (ol != null) {
      flush();
      out.write('<ol start="${ol[1]}"><li>${_inline(ol[2]!)}</li></ol>');
    } else if (t.startsWith('>')) {
      flush();
      out.write('<blockquote>${_inline(t.substring(1).trim())}</blockquote>');
    } else {
      para.add(t);
    }
  }
  flush();
  if (table) out.write('</table>');
  if (code) out.write('</pre>');
  return out.toString();
}

const Map<String, String> _ents = {
  'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': '\u00a0',
  'copy': '©', 'reg': '®', 'deg': '°', 'euro': '€', 'ndash': '–', 'mdash': '—', 'hellip': '…',
  'bull': '•', 'middot': '·', 'laquo': '«', 'raquo': '»', 'lsquo': '‘', 'rsquo': '’',
  'ldquo': '“', 'rdquo': '”', 'ccedil': 'ç', 'Ccedil': 'Ç', 'ouml': 'ö', 'Ouml': 'Ö',
  'uuml': 'ü', 'Uuml': 'Ü', 'times': '×',
};

String _decode(String s) => s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);'), (m) {
      final e = m[1]!;
      if (e.startsWith('#')) {
        final v = e.startsWith('#x') ? int.tryParse(e.substring(2), radix: 16) : int.tryParse(e.substring(1));
        return (v != null && v > 0 && v <= 0x10FFFF) ? String.fromCharCode(v) : '';
      }
      return _ents[e] ?? m[0]!;
    });

class _Builder {
  final List<PdfBlock> blocks = [];
  final List<ImageProvider> images = [];
  final List<InlineSpan> spans = [];
  final StringBuffer text = StringBuffer();
  int bold = 0, italic = 0, under = 0, mono = 0, strike = 0, quote = 0, pre = 0, head = 0;
  final List<int?> lists = []; // null: madde imli, sayi: sirali
  String? marker;
  List<List<String>>? table;
  List<String>? row;
  StringBuffer? cell;

  double get _size => head == 0 ? 11 : const [22.0, 18.0, 15.0, 13.0, 12.0, 11.0][head - 1];

  void addText(String raw) {
    var s = _decode(pre > 0 ? raw : raw.replaceAll(RegExp(r'\s+'), ' '));
    if (cell != null) {
      cell!.write(s);
      return;
    }
    if (table != null) return;
    if (pre == 0 && (spans.isEmpty || text.toString().endsWith('\n'))) s = s.trimLeft();
    if (s.isEmpty) return;
    text.write(s);
    spans.add(TextSpan(
      text: s,
      style: TextStyle(
        fontWeight: (bold > 0 || head > 0) ? FontWeight.w700 : FontWeight.w400,
        fontStyle: italic > 0 ? FontStyle.italic : FontStyle.normal,
        decoration: under > 0 ? TextDecoration.underline : (strike > 0 ? TextDecoration.lineThrough : TextDecoration.none),
        fontFamily: (mono > 0 || pre > 0) ? 'monospace' : 'Roboto',
      ),
    ));
  }

  void flush() {
    final mk = marker;
    if (spans.isEmpty) return;
    Widget w = Text.rich(TextSpan(
      children: List.of(spans),
      style: TextStyle(color: const Color(0xFF1B1B1B), fontSize: pre > 0 ? 9.5 : _size, height: 1.4),
    ));
    if (pre > 0) {
      w = Container(color: const Color(0xFFF2F4F7), padding: const EdgeInsets.all(8), child: w);
    } else if (quote > 0) {
      w = Container(
        decoration: const BoxDecoration(border: Border(left: BorderSide(color: Color(0xFFB0B6C0), width: 3))),
        padding: const EdgeInsets.only(left: 10),
        child: w,
      );
    }
    if (lists.isNotEmpty) {
      w = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 14.0 * lists.length + 6, child: Text(mk ?? '', textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, height: 1.4))),
        const SizedBox(width: 6),
        Expanded(child: w),
      ]);
    }
    blocks.add(PdfBlock(
      Padding(padding: EdgeInsets.only(top: head > 0 ? 8 : 0, bottom: lists.isNotEmpty ? 2 : 7), child: w),
      '${mk ?? ''} ${text.toString()}',
    ));
    spans.clear();
    text.clear();
    marker = null;
  }

  void endTable() {
    final t = table;
    table = null;
    row = null;
    cell = null;
    if (t == null || t.isEmpty) return;
    var cols = 0;
    for (final r in t) {
      if (r.length > cols) cols = r.length;
    }
    if (cols == 0) return;
    // Uzun tablolar sayfalara bolunebilsin diye her satir ayri blok.
    for (var i = 0; i < t.length; i++) {
      const side = BorderSide(color: Color(0xFF9AA0AA), width: 0.6);
      blocks.add(PdfBlock(
        Container(
          decoration: BoxDecoration(border: Border(top: i == 0 ? side : BorderSide.none, left: side)),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var c = 0; c < cols; c++)
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(color: i == 0 ? const Color(0xFFEEF1F6) : null, border: const Border(right: side, bottom: side)),
                    padding: const EdgeInsets.all(4),
                    child: Text(c < t[i].length ? t[i][c] : '', style: TextStyle(fontSize: 10, fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w400)),
                  ),
                ),
            ]),
          ),
        ),
        t[i].join('  '),
      ));
    }
    blocks.add(const PdfBlock(SizedBox(height: 8), ''));
  }

  void image(String tag) {
    final m = RegExp(r'''src\s*=\s*["']data:image/[^;]+;base64,([^"']+)["']''', caseSensitive: false).firstMatch(tag);
    if (m == null || table != null) return;
    try {
      final Uint8List b = base64Decode(m[1]!.replaceAll(RegExp(r'\s'), ''));
      flush();
      final provider = MemoryImage(b);
      images.add(provider);
      blocks.add(PdfBlock(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 600), child: Image(image: provider, fit: BoxFit.scaleDown)),
          ),
        ),
        '',
      ));
    } catch (_) {}
  }

  void run(String html) {
    final src = html
        .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
        .replaceAll(RegExp(r'<(script|style|head|title|noscript)\b[^>]*>.*?</\1\s*>', dotAll: true, caseSensitive: false), '');
    for (final m in RegExp(r'<[^>]*>|[^<]+|<').allMatches(src)) {
      final tok = m[0]!;
      if (tok.length < 2 || !tok.startsWith('<')) {
        addText(tok);
        continue;
      }
      final tm = RegExp(r'^<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)').firstMatch(tok);
      if (tm == null) continue;
      final open = tm[1]!.isEmpty;
      final tag = tm[2]!.toLowerCase();
      final d = open ? 1 : -1;
      int step(int v) => (v + d) < 0 ? 0 : v + d;
      switch (tag) {
        case 'b' || 'strong':
          bold = step(bold);
        case 'i' || 'em':
          italic = step(italic);
        case 'u' || 'a':
          under = step(under);
        case 's' || 'del' || 'strike':
          strike = step(strike);
        case 'code' || 'kbd':
          mono = step(mono);
        case 'br':
          if (cell != null) {
            cell!.write('\n');
          } else if (spans.isNotEmpty) {
            spans.add(const TextSpan(text: '\n'));
            text.write('\n');
          }
        case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
          flush();
          head = open ? int.parse(tag.substring(1)) : 0;
        case 'p' || 'div' || 'section' || 'article' || 'header' || 'footer' || 'main' || 'nav' || 'figure':
          if (cell == null) flush();
        case 'blockquote':
          flush();
          quote = step(quote);
        case 'pre':
          flush();
          pre = step(pre);
        case 'ul' || 'ol':
          flush();
          if (open) {
            final st = RegExp(r'start\s*=\s*["' "'" r']?(\d+)').firstMatch(tok);
            lists.add(tag == 'ol' ? (int.tryParse(st?[1] ?? '') ?? 1) : null);
          } else if (lists.isNotEmpty) {
            lists.removeLast();
          }
        case 'li':
          flush();
          if (open && lists.isNotEmpty) {
            final n = lists.last;
            marker = n == null ? '•' : '$n.';
            if (n != null) lists.last = n + 1;
          }
        case 'hr':
          flush();
          blocks.add(const PdfBlock(Divider(height: 16, thickness: 1, color: Color(0xFFB0B6C0)), ''));
        case 'img':
          image(tok);
        case 'table':
          flush();
          if (open) {
            table = [];
          } else {
            endTable();
          }
        case 'tr':
          if (table != null) {
            if (open) {
              row = [];
              table!.add(row!);
            } else {
              row = null;
            }
          }
        case 'td' || 'th':
          if (row != null) {
            if (open) {
              cell = StringBuffer();
            } else if (cell != null) {
              row!.add(cell.toString().trim());
              cell = null;
            }
          }
      }
    }
    flush();
    endTable();
  }
}

Future<Uint8List> htmlMdToPdf(BuildContext context, String raw, String fileName) {
  final n = fileName.toLowerCase();
  final isHtml = n.endsWith('.html') || n.endsWith('.htm');
  final b = _Builder();
  b.run(isHtml ? raw : markdownToHtml(raw));
  return blocksToPdf(context, b.blocks, images: b.images);
}
