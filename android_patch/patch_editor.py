# Derleme sirasinda page_editor.dart'i isolate kullanacak sekilde uyarlar.
# Yama tutmazsa dosya oldugu gibi birakilir (derleme bozulmaz).
import sys
p = sys.argv[1]
orig = open(p, encoding='utf-8').read()
s = orig
def rep(old, new):
    global s
    assert s.count(old) == 1, old[:60]
    s = s.replace(old, new)

rep("import 'dart:math' as math;\nimport 'dart:typed_data';\n",
    "import 'dart:isolate';\nimport 'dart:math' as math;\nimport 'dart:typed_data';\n")

HELPERS = '''
// ===== Arka plan (isolate) yardimcilari: buyuk PDF'lerde arayuz donmasin =====

class _StrokeData {
  final List<double> xy;
  final int r, g, b;
  final double w;
  _StrokeData(this.xy, this.r, this.g, this.b, this.w);
}

class _LnData {
  final double l, t, r, b, fontSize;
  final String text, fontName;
  _LnData(this.l, this.t, this.r, this.b, this.text, this.fontSize, this.fontName);
}

class _PageInfo {
  final double w, h;
  final bool rotated;
  final List<_LnData> lines;
  _PageInfo(this.w, this.h, this.rotated, this.lines);
}

Future<_PageInfo> _readPage(
  Uint8List bytes,
  String? password,
  int pageIndex,
  bool withLines,
) =>
    Isolate.run(() {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      try {
        final page = doc.pages[pageIndex];
        final rotated = page.rotation != sfpdf.PdfPageRotateAngle.rotateAngle0;
        final size = page.size;
        final lines = <_LnData>[];
        if (withLines && !rotated) {
          final raw = sfpdf.PdfTextExtractor(doc).extractTextLines(
            startPageIndex: pageIndex,
            endPageIndex: pageIndex,
          );
          for (final l in raw) {
            if (l.text.trim().isEmpty) continue;
            final bd = l.bounds;
            lines.add(_LnData(bd.left, bd.top, bd.right, bd.bottom, l.text,
                l.fontSize, l.fontName));
          }
        }
        return _PageInfo(size.width, size.height, rotated, lines);
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> _renderStrokes(
  Uint8List bytes,
  String? password,
  int pageIndex,
  List<_StrokeData> strokes,
) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final page = doc.pages[pageIndex];
      final g = page.graphics;
      final pw = page.size.width;
      final ph = page.size.height;
      for (final s in strokes) {
        final pen = sfpdf.PdfPen(sfpdf.PdfColor(s.r, s.g, s.b), width: s.w * pw);
        pen.lineCap = sfpdf.PdfLineCap.round;
        pen.lineJoin = sfpdf.PdfLineJoin.round;
        if (s.xy.length == 2) {
          final a = Offset(s.xy[0] * pw, s.xy[1] * ph);
          g.drawLine(pen, a, a.translate(0.1, 0));
          continue;
        }
        for (int i = 2; i < s.xy.length; i += 2) {
          g.drawLine(
            pen,
            Offset(s.xy[i - 2] * pw, s.xy[i - 1] * ph),
            Offset(s.xy[i] * pw, s.xy[i + 1] * ph),
          );
        }
      }
      final out = Uint8List.fromList(await doc.save());
      doc.dispose();
      return out;
    });

String _asciiOnly(String t) {
  const map = {'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ı': 'i', 'İ': 'I'};
  final b = StringBuffer();
  for (final rune in t.runes) {
    final ch = String.fromCharCode(rune);
    if (map.containsKey(ch)) {
      b.write(map[ch]);
    } else if (rune <= 255) {
      b.write(ch);
    } else {
      b.write('?');
    }
  }
  return b.toString();
}

Future<Uint8List> _applyLineEdit(
  Uint8List bytes,
  String? password,
  int pageIndex,
  _LnData ln,
  String text,
  Uint8List? ttf,
) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final page = doc.pages[pageIndex];
      final g = page.graphics;
      final size = ln.fontSize > 1 ? ln.fontSize : 12.0;
      final bounds = Rect.fromLTRB(ln.l, ln.t, ln.r, ln.b);
      g.drawRectangle(
        brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(255, 255, 255)),
        bounds: bounds.inflate(1.5),
      );
      final n = ln.fontName.toLowerCase();
      final bold =
          n.contains('bold') || n.contains('black') || n.contains('heavy');
      final italic = n.contains('italic') || n.contains('oblique');
      final style = bold
          ? sfpdf.PdfFontStyle.bold
          : (italic ? sfpdf.PdfFontStyle.italic : sfpdf.PdfFontStyle.regular);
      final needsUnicode = text.runes.any((r) => r > 255);
      sfpdf.PdfFont font;
      String shown;
      if (needsUnicode && ttf != null) {
        font = sfpdf.PdfTrueTypeFont(ttf, size, style: style);
        shown = text;
      } else {
        sfpdf.PdfFontFamily family = sfpdf.PdfFontFamily.helvetica;
        if (n.contains('courier') ||
            n.contains('mono') ||
            n.contains('consolas')) {
          family = sfpdf.PdfFontFamily.courier;
        } else if ((n.contains('times') ||
                n.contains('serif') ||
                n.contains('georgia') ||
                n.contains('garamond') ||
                n.contains('cambria')) &&
            !n.contains('sans')) {
          family = sfpdf.PdfFontFamily.timesRoman;
        }
        font = sfpdf.PdfStandardFont(family, size, style: style);
        shown = _asciiOnly(text);
      }
      if (shown.trim().isNotEmpty) {
        g.drawString(
          shown,
          font,
          brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(0, 0, 0)),
          bounds: Rect.fromLTWH(
            bounds.left,
            bounds.top,
            math.max(bounds.width, page.size.width - bounds.left - 8),
            bounds.height * 4,
          ),
        );
      }
      final out = Uint8List.fromList(await doc.save());
      doc.dispose();
      return out;
    });
'''
rep("// ===================== KALEM (SERBEST CIZIM) =====================\n",
    HELPERS + "\n// ===================== KALEM (SERBEST CIZIM) =====================\n")

# Kalem _load
i = s.index("  Future<void> _load() async {\n    try {\n      final doc = sfpdf.PdfDocument(\n        inputBytes: widget.bytes,")
j = s.index("  Offset _norm(")
s = s[:i] + '''  Future<void> _load() async {
    try {
      final info = await _readPage(
          widget.bytes, widget.password, widget.pageIndex, false);
      if (info.rotated) {
        throw Exception('Bu sayfa dondurulmus. Once 0 dereceye getirin.');
      }
      final r = await _rasterPage(widget.bytes, widget.pageIndex);
      if (mounted) setState(() => _raster = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

''' + s[j:]

# Kalem _save govdesi
i = s.index("      final doc = sfpdf.PdfDocument(\n        inputBytes: widget.bytes,\n        password: widget.password,\n      );\n      final page = doc.pages[widget.pageIndex];\n      final g = page.graphics;\n      final pw")
j = s.index("      if (mounted) Navigator.pop(context, out);")
s = s[:i] + '''      final data = <_StrokeData>[
        for (final st in _strokes)
          _StrokeData(
            [for (final p in st.pts) ...[p.dx, p.dy]],
            (st.color.r * 255).round(),
            (st.color.g * 255).round(),
            (st.color.b * 255).round(),
            st.widthFrac,
          ),
      ];
      final out = await _renderStrokes(
          widget.bytes, widget.password, widget.pageIndex, data);
''' + s[j:]

# Yazi duzelt _load
i = s.index("    setState(() => _busy = true);\n    try {\n      final doc = sfpdf.PdfDocument(\n        inputBytes: _bytes,")
j = s.index("      final r = await _rasterPage(_bytes, widget.pageIndex);")
s = s[:i] + '''    setState(() => _busy = true);
    try {
      final info =
          await _readPage(_bytes, widget.password, widget.pageIndex, true);
      if (info.rotated) {
        throw Exception('Bu sayfa dondurulmus. Once 0 dereceye getirin.');
      }
      final size = Size(info.w, info.h);
      final lines = <_Ln>[
        for (final d in info.lines)
          _Ln(Rect.fromLTRB(d.l, d.t, d.r, d.b), d.text, d.fontSize, d.fontName),
      ];
''' + s[j:]

# _apply govdesi
i = s.index("  static String _ascii(String t) {")
j = s.index("  Future<void> _apply(_Ln ln, String text) async {")
s = s[:i] + s[j:]
i = s.index("    try {\n      await _ensureFont();")
j = s.index("      _bytes = out;")
s = s[:i] + '''    try {
      if (text.runes.any((r) => r > 255)) await _ensureFont();
      final b = ln.bounds;
      final out = await _applyLineEdit(
        _bytes,
        widget.password,
        widget.pageIndex,
        _LnData(b.left, b.top, b.right, b.bottom, ln.text, ln.fontSize,
            ln.fontName),
        text,
        _ttf,
      );
''' + s[j:]

open(p, 'w', encoding='utf-8').write(s)
print('page_editor isolate yamasi uygulandi')
