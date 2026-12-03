# Sekil duzeltme: cizimin sonunda parmagi/kalemi bekletince duz cizgi, elips veya dikdortgene cevirir. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('sekil: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep('  int _penStyle = 0;\n', '  int _penStyle = 0;\n  DateTime _lastMv = DateTime.now();\n', 'alan')
    rep('        _live?.pts.add(n);\n', '        _live?.pts.add(n);\n        _lastMv = DateTime.now();\n', 'hareket')
    rep('        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool), kind);\n',
        '        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool), kind);\n        _lastMv = DateTime.now();\n', 'baslangic')
    rep('          var fin = s;\n', '          var fin = s;\n          if (s.kind != 1 && s.kind != 2) fin = _snapShape(s);\n', 'bitis')

    fn = '''  _BStroke _snapShape(_BStroke s) {
    if (DateTime.now().difference(_lastMv).inMilliseconds < 450 || s.pts.length < 4) return s;
    final p = s.pts;
    double minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    for (final o in p) {
      minX = math.min(minX, o.dx);
      maxX = math.max(maxX, o.dx);
      minY = math.min(minY, o.dy);
      maxY = math.max(maxY, o.dy);
    }
    final w = maxX - minX;
    final h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    if (diag < 0.02) return s;
    final a = p.first;
    final b = p.last;
    final closed = (b - a).distance < diag * 0.25;
    if (!closed) {
      final len = (b - a).distance;
      if (len < 0.02) return s;
      double dev = 0;
      for (final o in p) {
        final d = ((b.dx - a.dx) * (a.dy - o.dy) - (a.dx - o.dx) * (b.dy - a.dy)).abs() / len;
        dev = math.max(dev, d);
      }
      if (dev > len * 0.12) return s;
      HapticFeedback.mediumImpact();
      return _BStroke([a, b], s.color, s.widthFrac, 0);
    }
    if (w < 0.01 || h < 0.01) return s;
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    final ra = w / 2;
    final rb = h / 2;
    double err = 0;
    for (final o in p) {
      final dx = (o.dx - cx) / ra;
      final dy = (o.dy - cy) / rb;
      err += (math.sqrt(dx * dx + dy * dy) - 1).abs();
    }
    err /= p.length;
    final out = <Offset>[];
    if (err < 0.14) {
      for (int i = 0; i <= 48; i++) {
        final t = i * 2 * math.pi / 48;
        out.add(Offset(cx + ra * math.cos(t), cy + rb * math.sin(t)));
      }
    } else {
      out.addAll([
        Offset(minX, minY),
        Offset(maxX, minY),
        Offset(maxX, maxY),
        Offset(minX, maxY),
        Offset(minX, minY),
      ]);
    }
    HapticFeedback.mediumImpact();
    return _BStroke(out, s.color, s.widthFrac, 0);
  }

'''
    rep('  Future<void> _pUp(PointerUpEvent e) async {', fn + '  Future<void> _pUp(PointerUpEvent e) async {', 'govde')

    if all(oks) and len(oks) == 5:
        open(P, 'w', encoding='utf-8').write(s)
        print('sekil: tamam')
    else:
        print('sekil: eksik adim, dosya degismedi')
except Exception as e:
    print('sekil atlandi:', e)
