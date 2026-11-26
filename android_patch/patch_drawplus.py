# Cizim araclari: lasso (sec/tasi/buyut/dondur/kopyala/sil), sekil duzeltme, cikartma.
# Hepsi birlikte uygulanir ya da hic. Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

CLASSES = '''class _AuxPaint {
  final Rect? box;
  final List<Offset>? lasso;
  _AuxPaint(this.box, this.lasso);
}

class _SelPainter extends CustomPainter {
  final _AuxPaint? Function() get;
  _SelPainter(this.get, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final a = get();
    if (a == null) return;
    final lp = a.lasso;
    if (lp != null && lp.length > 1) {
      final path = Path()..moveTo(lp.first.dx * size.width, lp.first.dy * size.height);
      for (final p in lp.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF00B0FF),
      );
      canvas.drawLine(
        Offset(lp.last.dx * size.width, lp.last.dy * size.height),
        Offset(lp.first.dx * size.width, lp.first.dy * size.height),
        Paint()
          ..strokeWidth = 1.2
          ..color = const Color(0x6600B0FF),
      );
    }
    final b = a.box;
    if (b != null) {
      final r = Rect.fromLTRB(
        b.left * size.width,
        b.top * size.height,
        b.right * size.width,
        b.bottom * size.height,
      ).inflate(6);
      canvas.drawRect(r, Paint()..color = const Color(0x1AB388FF));
      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFB388FF),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

'''

METHODS = '''  // ---- Lasso / cikartma / sekil duzeltme ----
  int _aux = 0; // 0 yok, 1 sec (lasso), 2 cikartma
  bool _shapeFix = false;
  List<Offset>? _lassoPath;
  final Set<_Item> _sel = {};
  int _selPage = 0;
  Offset? _selDrag;
  bool _selMoved = false;
  String _sticker = '⭐';

  void _setAux(int a) {
    setState(() {
      _aux = _aux == a ? 0 : a;
      if (_tool == _Tool.off) _tool = _Tool.pen;
      _nav = false;
      _sel.clear();
      _lassoPath = null;
    });
    _cancelLive();
  }

  Rect? _selBox() {
    if (_sel.isEmpty) return null;
    var l = 2.0, t = 2.0, r = -1.0, b = -1.0;
    for (final it in _sel) {
      if (it is _BStroke) {
        for (final p in it.pts) {
          l = math.min(l, p.dx);
          t = math.min(t, p.dy);
          r = math.max(r, p.dx);
          b = math.max(b, p.dy);
        }
      } else if (it is _BText) {
        l = math.min(l, it.rect.left);
        t = math.min(t, it.rect.top);
        r = math.max(r, it.rect.right);
        b = math.max(b, it.rect.bottom);
      }
    }
    if (r < l || b < t) return null;
    return Rect.fromLTRB(l, t, r, b);
  }

  _AuxPaint? _auxPaint(int pn) {
    if (_aux != 1) return null;
    if (_lassoPath != null && _livePage == pn) return _AuxPaint(null, _lassoPath);
    final list = _items[_selPage];
    if (list == null) return null;
    _sel.retainAll(list);
    if (_sel.isNotEmpty && _selPage == pn) return _AuxPaint(_selBox(), null);
    return null;
  }

  bool _inPoly(Offset p, List<Offset> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i];
      final b = poly[j];
      if (((a.dy > p.dy) != (b.dy > p.dy)) &&
          (p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx)) {
        inside = !inside;
      }
    }
    return inside;
  }

  void _auxDown(PointerDownEvent e, int pn, Size size) {
    _ptr = e.pointer;
    _livePage = pn;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    if (_aux == 2) {
      final sz = _pageSz[pn] ?? const Size(595, 842);
      const fs = 0.045;
      final wN = fs * sz.height / sz.width * 1.35;
      final hN = fs * 1.3;
      final r = Rect.fromLTWH(
        (n.dx - wN / 2).clamp(0.0, math.max(0.0, 1.0 - wN)).toDouble(),
        (n.dy - hN / 2).clamp(0.0, math.max(0.0, 1.0 - hN)).toDouble(),
        wN,
        hN,
      );
      _pushHist();
      _items.putIfAbsent(pn, () => []).add(_BText(r, _sticker, Colors.black, fs, false));
      setState(() => _ver++);
      _tick.value++;
      return;
    }
    final box = (_sel.isNotEmpty && _selPage == pn) ? _selBox() : null;
    if (box != null && box.inflate(0.02).contains(n)) {
      _selDrag = e.localPosition;
      _selMoved = false;
      return;
    }
    _sel.clear();
    _lassoPath = [n];
    _selPage = pn;
    setState(() {});
    _tick.value++;
  }

  void _auxMove(PointerMoveEvent e, Size size) {
    final drag = _selDrag;
    if (drag != null) {
      final d = Offset(
        (e.localPosition.dx - drag.dx) / size.width,
        (e.localPosition.dy - drag.dy) / size.height,
      );
      _selDrag = e.localPosition;
      if (!_selMoved) {
        _pushHist();
        _selMoved = true;
      }
      _applyToSel((p) => p + d);
      return;
    }
    final lp = _lassoPath;
    if (lp != null) {
      lp.add(_normPt(e.localPosition, size));
      _tick.value++;
    }
  }

  void _auxUp() {
    final lp = _lassoPath;
    _selDrag = null;
    if (lp != null) {
      _lassoPath = null;
      if (lp.length > 4) {
        final sz = _pageSz[_selPage] ?? const Size(595, 842);
        final poly = lp.map((p) => Offset(p.dx * sz.width, p.dy * sz.height)).toList();
        final list = _items[_selPage] ?? const <_Item>[];
        for (final it in list) {
          if (it is _BStroke) {
            var inside = 0;
            for (final p in it.pts) {
              if (_inPoly(Offset(p.dx * sz.width, p.dy * sz.height), poly)) inside++;
            }
            if (inside > 0 && inside * 2 >= it.pts.length) _sel.add(it);
          } else if (it is _BText) {
            final c = it.rect.center;
            if (_inPoly(Offset(c.dx * sz.width, c.dy * sz.height), poly)) _sel.add(it);
          }
        }
        if (_sel.isEmpty) {
          _snack('Seçilen çizim yok. Çizimin çevresini tamamen saracak şekilde çiz (kaydedilmemiş çizimler seçilir).');
        }
      }
    }
    if (mounted) setState(() {});
    _tick.value++;
  }

  void _applyToSel(Offset Function(Offset) f, {double fsScale = 1.0, double wScale = 1.0}) {
    final list = _items[_selPage];
    if (list == null) return;
    final next = <_Item>{};
    for (var i = 0; i < list.length; i++) {
      final it = list[i];
      if (!_sel.contains(it)) continue;
      _Item? repl;
      if (it is _BStroke) {
        repl = _BStroke(it.pts.map(f).toList(), it.color, it.widthFrac * wScale, it.kind);
      } else if (it is _BText) {
        final a = f(it.rect.topLeft);
        final b = f(it.rect.bottomRight);
        repl = _BText(Rect.fromPoints(a, b), it.text, it.color, it.fs * fsScale, it.cover, it.font);
      }
      if (repl != null) {
        list[i] = repl;
        next.add(repl);
      }
    }
    _sel
      ..clear()
      ..addAll(next);
    setState(() => _ver++);
    _tick.value++;
  }

  void _selOp({double scale = 1.0, double rot = 0.0}) {
    final box = _selBox();
    if (box == null) return;
    _pushHist();
    final sz = _pageSz[_selPage] ?? const Size(595, 842);
    final c = box.center;
    final cs = math.cos(rot);
    final sn = math.sin(rot);
    _applyToSel((p) {
      final dx = (p.dx - c.dx) * sz.width * scale;
      final dy = (p.dy - c.dy) * sz.height * scale;
      final rx = dx * cs - dy * sn;
      final ry = dx * sn + dy * cs;
      return Offset(c.dx + rx / sz.width, c.dy + ry / sz.height);
    }, fsScale: scale, wScale: scale);
  }

  void _copySel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final add = <_Item>[];
    const d = Offset(0.03, 0.03);
    for (final it in List<_Item>.of(list)) {
      if (!_sel.contains(it)) continue;
      if (it is _BStroke) {
        add.add(_BStroke(it.pts.map((p) => p + d).toList(), it.color, it.widthFrac, it.kind));
      } else if (it is _BText) {
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font));
      }
    }
    list.addAll(add);
    _sel
      ..clear()
      ..addAll(add);
    setState(() => _ver++);
    _tick.value++;
  }

  void _delSel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    list.removeWhere(_sel.contains);
    _sel.clear();
    setState(() => _ver++);
    _tick.value++;
  }

  Widget _auxRow() {
    Widget chip(String label, VoidCallback onTap, IconData icon) => Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ActionChip(
            avatar: Icon(icon, size: 16),
            label: Text(label, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            onPressed: onTap,
          ),
        );
    final children = <Widget>[];
    if (_aux == 2) {
      for (final s in const ['⭐', '❤️', '✅', '❌', '⚠️', '❓', '❗', '👍', '💡', '📌', '✏️', '➡️', '⬆️']) {
        children.add(Padding(
          padding: const EdgeInsets.only(right: 4),
          child: ChoiceChip(
            label: Text(s, style: const TextStyle(fontSize: 18)),
            visualDensity: VisualDensity.compact,
            selected: _sticker == s,
            onSelected: (_) => setState(() => _sticker = s),
          ),
        ));
      }
    } else if (_aux == 1) {
      if (_sel.isEmpty) {
        children.add(const Padding(
          padding: EdgeInsets.only(top: 13),
          child: Text('Çizimin çevresini çizerek seç (kaydedilmemiş çizimler).', style: TextStyle(fontSize: 12)),
        ));
      } else {
        children.addAll([
          chip('Büyüt', () => _selOp(scale: 1.15), Icons.zoom_in),
          chip('Küçült', () => _selOp(scale: 1 / 1.15), Icons.zoom_out),
          chip('Sola döndür', () => _selOp(rot: -math.pi / 12), Icons.rotate_left),
          chip('Sağa döndür', () => _selOp(rot: math.pi / 12), Icons.rotate_right),
          chip('Kopyala', _copySel, Icons.copy),
          chip('Sil', _delSel, Icons.delete_outline),
          chip('Bitti', () => setState(() {
                _sel.clear();
                _tick.value++;
              }), Icons.check),
        ]);
      }
    }
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: children,
      ),
    );
  }

'''

try:
    s = open(P, encoding='utf-8').read()
    assert 'shape_fix.dart' not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:70]
        s = s.replace(old, new)

    one("class _BInkPainter extends CustomPainter {\n", CLASSES + "class _BInkPainter extends CustomPainter {\n")
    one("  void _pDown(PointerDownEvent e, int pn, Size size) {\n", METHODS + "  void _pDown(PointerDownEvent e, int pn, Size size) {\n")
    one("      _tool = t;\n      _nav = false;\n", "      _tool = t;\n      _nav = false;\n      _aux = 0;\n      _sel.clear();\n")
    one("    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {\n",
        "    if (_aux != 0 && _drawing && size.width > 0 && size.height > 0 && _ptr == null) {\n"
        "      _auxDown(e, pn, size);\n"
        "      return;\n"
        "    }\n"
        "    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {\n")
    one("  void _pMove(PointerMoveEvent e, Size size) {\n    if (e.pointer != _ptr) return;\n",
        "  void _pMove(PointerMoveEvent e, Size size) {\n    if (e.pointer != _ptr) return;\n"
        "    if (_aux != 0) {\n      _auxMove(e, size);\n      return;\n    }\n")
    one("    _ptr = null;\n    final pn = _livePage;\n",
        "    _ptr = null;\n"
        "    if (_aux != 0) {\n      _auxUp();\n      return;\n    }\n"
        "    final pn = _livePage;\n")
    one("          var fin = s;\n",
        "          var fin = s;\n"
        "          if (_shapeFix && s.kind == 0) {\n"
        "            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));\n"
        "            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);\n"
        "          }\n")
    one("                    _tick,\n                  ),\n                ),\n",
        "                    _tick,\n                  ),\n                ),\n"
        "                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),\n")
    one("                  _toolBtn(Icons.cleaning_services_outlined, 'Silgi',\n                      _tool == _Tool.eraser, () => _setTool(_Tool.eraser)),\n",
        "                  _toolBtn(Icons.cleaning_services_outlined, 'Silgi',\n                      _tool == _Tool.eraser, () => _setTool(_Tool.eraser)),\n"
        "                  _toolBtn(Icons.gesture, 'Seç', _aux == 1, () => _setAux(1)),\n"
        "                  _toolBtn(Icons.auto_fix_high, 'Şekil', _shapeFix,\n"
        "                      () => setState(() => _shapeFix = !_shapeFix)),\n"
        "                  _toolBtn(Icons.emoji_emotions_outlined, 'Çıkartma', _aux == 2,\n"
        "                      () => _setAux(2)),\n")
    one("            if (big || isRedact || _tool == _Tool.fix)\n            Padding(\n",
        "            if (_aux != 0) _auxRow(),\n"
        "            if (big || isRedact || _tool == _Tool.fix)\n            Padding(\n")
    s = "import 'shape_fix.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: lasso, sekil duzeltme, cikartma eklendi')
except Exception as e:
    print('cizim araclari yamasi atlandi:', e)
