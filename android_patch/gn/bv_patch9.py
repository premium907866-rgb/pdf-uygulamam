import sys
s = open(sys.argv[1], encoding='utf-8').read()
ok = True


def rep(a, b, n=1):
    global s, ok
    c = s.count(a)
    if c != n:
        print('BULUNAMADI', c, a[:70].replace('\n', ' '))
        ok = False
        return
    s = s.replace(a, b)


rep("  bool _snapHl = true;\n", "  bool _snapHl = true;\n  Offset? _eRing;\n  double _eRingR = 0;\n")
rep("  _BLivePainter(this.stroke, this.rect, Listenable repaint)\n      : super(repaint: repaint);\n", "  final (Offset, double)? Function()? ring;\n  _BLivePainter(this.stroke, this.rect, Listenable repaint, [this.ring])\n      : super(repaint: repaint);\n")
rep("    final s = stroke();\n    if (s != null) _paintBStroke(canvas, size, s);\n    final r = rect();\n", """    final s = stroke();
    if (s != null) _paintBStroke(canvas, size, s);
    final rg = ring?.call();
    if (rg != null) {
      canvas.drawCircle(rg.$1, rg.$2, Paint()..color = Colors.white.withValues(alpha: 0.55));
      canvas.drawCircle(
        rg.$1,
        rg.$2,
        Paint()
          ..color = const Color(0x99606060)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
    final r = rect();
""")
rep("                    () => _livePage == pn ? _liveRect : null,\n                    _tick,\n                  ),", "                    () => _livePage == pn ? _liveRect : null,\n                    _tick,\n                    () => (_tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,\n                  ),")
rep("                                          () => _livePage == pn ? _liveRect : null,\n                                          _tick,\n                                        ),", "                                          () => _livePage == pn ? _liveRect : null,\n                                          _tick,\n                                          () => (_tool == _Tool.eraser && _ptr != null && _eRing != null && _livePage == pn) ? (_eRing!, _eRingR) : null,\n                                        ),")
rep("        _erased = false;\n        _eraseAt(pn, e.localPosition, size);\n", "        _erased = false;\n        _eRing = e.localPosition;\n        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;\n        _eraseAt(pn, e.localPosition, size);\n")
rep("        _eraseAt(_livePage, e.localPosition, size);\n", "        _eRing = e.localPosition;\n        _eRingR = _eraseR[_sizeIdx] * _eraseMul * size.width;\n        _eraseAt(_livePage, e.localPosition, size);\n")
rep("    if (e.pointer != _ptr) return;\n    _ptr = null;\n    if (_aux != 0) {\n", "    if (e.pointer != _ptr) return;\n    _ptr = null;\n    _eRing = null;\n    _tick.value++;\n    if (_aux != 0) {\n")
rep("transitionDuration: const Duration(milliseconds: 160),", "transitionDuration: const Duration(milliseconds: 240),")
rep("begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOut))", "begin: 0.86, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic))")
if not ok:
    print('HATA')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK')
