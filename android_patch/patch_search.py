# PDF icinde arama: bulunan kelimeyi ekranin ortasina getirir. Tolerant; surum farki olursa sessizce atlar.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
s = open(P, encoding='utf-8').read()

OLD = "  void _onSearch() {\n    if (mounted) setState(() {});\n  }\n"
NEW = """  int? _centeredIdx;
  int _centeredSess = -1;

  void _onSearch() {
    if (mounted) setState(() {});
    final i = _searcher.currentIndex;
    if (i == null) return;
    var sess = 0;
    try {
      final dynamic sd = _searcher;
      sess = sd.searchSession as int;
    } catch (_) {}
    if (i == _centeredIdx && sess == _centeredSess) return;
    _centeredIdx = i;
    _centeredSess = sess;
    Future.delayed(const Duration(milliseconds: 380), _centerOnMatch);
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
try:
    assert s.count(OLD) == 1
    s = s.replace(OLD, NEW)
    open(P, 'w', encoding='utf-8').write(s)
    print('arama ortalama eklendi')
except Exception as e:
    print('arama ortalama atlandi:', e)
