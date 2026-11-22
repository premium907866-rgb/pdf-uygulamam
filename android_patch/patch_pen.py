# Kalem ekrani duzeltmesi: cok parmakla dev siyah sekiller olusmasin,
# Ciz / Yakinlastir modu, sayfa hazirlama arka planda. Tutmazsa dosya degismez.
import sys

p = sys.argv[1]
s = open(p, encoding='utf-8').read()


def rep(old, new, count=1):
    global s
    assert s.count(old) >= 1, 'Yama yeri bulunamadi: ' + old[:60]
    s = s.replace(old, new, count)


if '_draw' in s and '_ptr' in s:
    print('kalem yamasi zaten var')
    sys.exit(0)

rep("import 'dart:math' as math;\n", "import 'dart:isolate';\nimport 'dart:math' as math;\n")

# 1) Sayfa hazirlama + raster: arka planda, 130 dpi
i = s.index("Future<_Raster> _rasterPageFast(")
j = s.index("sfpdf.PdfColor _toPdf(")
s = s[:i] + '''Future<Uint8List> _singlePageBytes(
  Uint8List bytes,
  int pageIndex,
  String? password,
) =>
    Isolate.run(() async {
      final doc = sfpdf.PdfDocument(inputBytes: bytes, password: password);
      final singleDoc = sfpdf.PdfDocument();
      try {
        final sp = doc.pages[pageIndex];
        final tpl = sp.createTemplate();
        final sec = singleDoc.sections!.add();
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        final page = sec.pages.add();
        page.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(0, 0, tpl.size.width, tpl.size.height),
        );
        page.graphics.drawPdfTemplate(tpl, Offset.zero);
        return Uint8List.fromList(await singleDoc.save());
      } finally {
        doc.dispose();
        singleDoc.dispose();
      }
    });

Future<_Raster> _rasterPageFast(
  Uint8List bytes,
  int pageIndex, {
  String? password,
}) async {
  final singleBytes = await _singlePageBytes(bytes, pageIndex, password);
  await for (final r in Printing.raster(singleBytes, pages: [0], dpi: 130)) {
    final png = await r.toPng();
    return _Raster(png, r.width, r.height);
  }
  throw Exception('Sayfa goruntusu olusturulamadi.');
}

''' + s[j:]

# 2) Durum alanlari
rep("  double _width = 3;\n  bool _busy = false;\n",
    "  double _width = 3;\n  bool _busy = false;\n  bool _draw = true;\n  int? _ptr;\n")

# 3) Tek parmak cizim, ikinci parmakta iptal
rep("onPointerDown: (e) => setState(() => _current = _Stroke([_norm(e.localPosition, size)], _color, _width / size.width)),",
    "onPointerDown: (e) { if (!_draw || _ptr != null) { setState(() => _current = null); return; } _ptr = e.pointer; setState(() => _current = _Stroke([_norm(e.localPosition, size)], _color, _width / size.width)); },")
rep("onPointerMove: (e) => setState(() => _current?.pts.add(_norm(e.localPosition, size))),",
    "onPointerMove: (e) { if (e.pointer != _ptr || _current == null) return; setState(() => _current!.pts.add(_norm(e.localPosition, size))); },")
rep("onPointerUp: (e) => setState(() { if (_current != null) _pageStrokes.putIfAbsent(_currentPage, () => []).add(_current!); _current = null; }),",
    "onPointerUp: (e) { if (e.pointer != _ptr) return; _ptr = null; setState(() { if (_current != null) _pageStrokes.putIfAbsent(_currentPage, () => []).add(_current!); _current = null; }); },\n                                  onPointerCancel: (e) { if (e.pointer == _ptr) { _ptr = null; setState(() => _current = null); } },")

# 4) Cizim modunda kaydirma/yakinlastirma kapali (ilk InteractiveViewer = kalem ekrani)
rep("child: InteractiveViewer(\n                        minScale: 1.0,",
    "child: InteractiveViewer(\n                        panEnabled: !_draw,\n                        scaleEnabled: !_draw,\n                        minScale: 1.0,")

# 5) Mod dugmesi
rep("          IconButton(icon: const Icon(Icons.undo), onPressed:",
    "          IconButton(\n            tooltip: _draw ? 'Yakinlastirma moduna gec' : 'Cizim moduna gec',\n            icon: Icon(_draw ? Icons.zoom_in : Icons.edit),\n            onPressed: () => setState(() { _draw = !_draw; _current = null; _ptr = null; }),\n          ),\n          IconButton(icon: const Icon(Icons.undo), onPressed:")

open(p, 'w', encoding='utf-8').write(s)
print('kalem yamasi uygulandi')
