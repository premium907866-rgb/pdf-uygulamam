# Karalayarak silme: kalemle ustunu zikzak karalayinca altindaki cizgiler silinir. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('karalama: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep('          _pushHist();\n          _items.putIfAbsent(pn, () => []).add(fin);\n',
        '          if (s.kind != 1 && s.kind != 2 && _isScribble(s) && _scribbleErase(pn, s)) {\n'
        '            HapticFeedback.heavyImpact();\n'
        '          } else {\n'
        '            _pushHist();\n'
        '            _items.putIfAbsent(pn, () => []).add(fin);\n'
        '          }\n', 'ekleme')

    fn = '''  bool _isScribble(_BStroke s) {
    final p = s.pts;
    if (p.length < 12) return false;
    double minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    double path = 0;
    int rev = 0;
    int sign = 0;
    for (int i = 0; i < p.length; i++) {
      minX = math.min(minX, p[i].dx);
      maxX = math.max(maxX, p[i].dx);
      minY = math.min(minY, p[i].dy);
      maxY = math.max(maxY, p[i].dy);
      if (i == 0) continue;
      path += (p[i] - p[i - 1]).distance;
      final dx = p[i].dx - p[i - 1].dx;
      if (dx.abs() < 0.002) continue;
      final sg = dx > 0 ? 1 : -1;
      if (sign != 0 && sg != sign) rev++;
      sign = sg;
    }
    final w = maxX - minX;
    final h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    return rev >= 4 && diag < 0.3 && diag > 0.02 && path > diag * 3.5;
  }

  bool _scribbleErase(int pn, _BStroke s) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return false;
    double minX = s.pts.first.dx, maxX = minX, minY = s.pts.first.dy, maxY = minY;
    for (final o in s.pts) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final box = Rect.fromLTRB(minX - 0.01, minY - 0.01, maxX + 0.01, maxY + 0.01);
    bool hits(_Item it) {
      if (it is! _BStroke) return false;
      for (final o in it.pts) {
        if (box.contains(o)) return true;
      }
      return false;
    }

    if (!list.any(hits)) return false;
    _pushHist();
    list.removeWhere(hits);
    return true;
  }

'''
    rep('  Future<void> _pUp(PointerUpEvent e) async {', fn + '  Future<void> _pUp(PointerUpEvent e) async {', 'govde')

    if all(oks) and len(oks) == 2:
        open(P, 'w', encoding='utf-8').write(s)
        print('karalama: tamam')
    else:
        print('karalama: eksik adim, dosya degismedi')
except Exception as e:
    print('karalama atlandi:', e)
