import 'dart:math' as math;

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// PDF sayfasindaki yazilari konumlarina gore satir ve sutunlara ayirir.
class _W {
  final String t;
  final double l, r, cy, h, fs;
  _W(this.t, this.l, this.r, this.cy, this.h, this.fs);
}

List<List<String>> pageTable(sf.PdfTextExtractor ext, int page) {
  final words = <_W>[];
  for (final ln in ext.extractTextLines(startPageIndex: page, endPageIndex: page)) {
    for (final w in ln.wordCollection) {
      final t = w.text.trim();
      if (t.isEmpty) continue;
      final b = w.bounds;
      final fs = (w.fontSize > 3 && w.fontSize < 200) ? w.fontSize : 11.0;
      words.add(_W(t, b.left, b.right, b.center.dy, b.height, fs));
    }
  }
  words.sort((a, b) => a.cy.compareTo(b.cy));
  // Ayni yukseklikteki kelimeler tek satir (tablo hucreleri ayri yazilmis olabilir).
  final lines = <List<_W>>[];
  for (final w in words) {
    if (lines.isNotEmpty && (w.cy - lines.last.first.cy).abs() < math.max(3.0, w.h * 0.6)) {
      lines.last.add(w);
    } else {
      lines.add([w]);
    }
  }
  final rows = <List<(double, String)>>[];
  for (final line in lines) {
    line.sort((a, b) => a.l.compareTo(b.l));
    final cells = <(double, String)>[];
    double? prevR;
    for (final w in line) {
      if (prevR == null || w.l - prevR > math.max(w.fs * 0.9, 6.0)) {
        cells.add((w.l, w.t));
      } else {
        cells.last = (cells.last.$1, '${cells.last.$2} ${w.t}');
      }
      prevR = w.r;
    }
    rows.add(cells);
  }
  // Sutun baslangiclari: birden fazla hucreli satirlardan.
  final xs = [for (final r in rows) if (r.length > 1) for (final c in r) c.$1]..sort();
  final cols = <double>[];
  double? last;
  for (final x in xs) {
    if (last == null || x - last > 14) cols.add(x);
    last = x;
  }
  return [
    for (final r in rows) _place(r, cols),
  ];
}

List<String> _place(List<(double, String)> row, List<double> cols) {
  if (cols.isEmpty) return [for (final c in row) c.$2];
  final out = <String>[];
  for (final c in row) {
    var i = 0;
    while (i + 1 < cols.length && cols[i + 1] <= c.$1 + 7) {
      i++;
    }
    while (out.length <= i) {
      out.add('');
    }
    out[i] = out[i].isEmpty ? c.$2 : '${out[i]} ${c.$2}';
  }
  return out;
}
