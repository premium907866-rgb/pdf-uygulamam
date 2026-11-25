# 1) Kaldigi yer: sayfa degisim anindaki (cizgide) konum degil, kaydirma durunca konum kaydedilir.
# 2) Arama: bulunan kelimeyi ekranin ortasina getirir (arama dinleyicisine dokunmadan, gecikmeli). Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()


def step(name, fn):
    global s
    try:
        s = fn(s)
        print('ok:', name)
    except Exception as e:
        print('atlandi:', name, e)


def one(t, old, new):
    assert t.count(old) == 1, old[:60]
    return t.replace(old, new)


step('sayfa degisiminde kaydetme kaldirildi', lambda t: one(
    t,
    "    _setPage(p);\n    _syncPage();\n    ResumeStore.saveFrom(widget.file.path, _controller);\n",
    "    _setPage(p);\n    _syncPage();\n"))

step('durunca kaydet', lambda t: one(
    t,
    "  void _syncPage() {\n    _noteScroll();\n",
    "  Timer? _saveT;\n\n  void _syncPage() {\n    _noteScroll();\n"
    "    _saveT?.cancel();\n"
    "    _saveT = Timer(const Duration(milliseconds: 700), () {\n"
    "      if (mounted) ResumeStore.saveFrom(widget.file.path, _controller);\n"
    "    });\n"))

CENTER = """  void _centerSoon() {
    Future.delayed(const Duration(milliseconds: 700), _centerOnMatch);
    Future.delayed(const Duration(milliseconds: 1500), _centerOnMatch);
  }

  // Bulunan kelimeyi ekranin tam ortasina alir (yakinlastirmayi degistirmez).
  Future<void> _centerOnMatch() async {
    try {
      final i = _searcher.currentIndex;
      if (!mounted || i == null || i >= _searcher.matches.length) return;
      final dynamic m = _searcher.matches[i];
      final dynamic c = _controller;
      final dynamic r = c.calcRectForRectInsidePage(
        pageNumber: m.pageNumber,
        rect: m.bounds,
      );
      final dynamic mat = c.calcMatrixFor(r.center);
      await c.goTo(mat);
    } catch (_) {}
  }

"""

step('ortalama yardimcisi', lambda t: one(t, "  void _runSearch(String text) {\n", CENTER + "  void _runSearch(String text) {\n"))
step('ara', lambda t: one(
    t, "      startPageNumber: 1,\n    );\n    setState(() {});\n",
    "      startPageNumber: 1,\n    );\n    setState(() {});\n    _centerSoon();\n"))
step('sonraki', lambda t: one(
    t, "    if (_searcher.matches.isNotEmpty) _searcher.goToNextMatch();\n",
    "    if (_searcher.matches.isNotEmpty) {\n      _searcher.goToNextMatch();\n      _centerSoon();\n    }\n"))
step('onceki', lambda t: one(
    t, "    if (_searcher.matches.isNotEmpty) _searcher.goToPrevMatch();\n",
    "    if (_searcher.matches.isNotEmpty) {\n      _searcher.goToPrevMatch();\n      _centerSoon();\n    }\n"))

open(P, 'w', encoding='utf-8').write(s)
