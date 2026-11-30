# 1) Cift dokunarak yakinlastirma (tek dokunus tam ekran 300 ms gecikmeli).
# 2) Secim: iki parmakla buyut/kucult/dondur, secimin ustunde yuzen arac cubugu (kopyala, renk, sil, bitti).
# 3) Tum acilir menu ve alttan acilan panellere yumusak animasyon.
# Her grup bagimsiz ve tolerant.
import glob
import os
import re
import sys

L = sys.argv[1]
BV = os.path.join(L, 'big_viewer.dart')


def edit(path, fn, ok, fail):
    try:
        s = open(path, encoding='utf-8').read()
        s = fn(s)
        open(path, 'w', encoding='utf-8').write(s)
        print(ok)
    except Exception as e:
        print(fail, e)


def rep1(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


PDOWN = "  void _pDown(PointerDownEvent e, int pn, Size size) {\n"

# ---------- 1) cift dokunma ----------
TAP = """  Timer? _tapT;
  Offset? _lastTapPos;
  int _lastTapMs = 0;

  void _onTapUp(Offset p) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prev = _lastTapPos;
    if (prev != null && now - _lastTapMs < 320 && (p - prev).distance < 56) {
      _tapT?.cancel();
      _lastTapPos = null;
      _doubleTapZoom(p);
      return;
    }
    _lastTapPos = p;
    _lastTapMs = now;
    _tapT?.cancel();
    _tapT = Timer(const Duration(milliseconds: 300), () {
      _lastTapPos = null;
      if (mounted) _toggleFs();
    });
  }

  Future<void> _doubleTapZoom(Offset p) async {
    try {
      final dynamic c = _controller;
      await c.zoomUp(loop: true, zoomCenter: p);
    } catch (_) {}
  }

"""


def g1(s):
    assert '_onTapUp' not in s
    s = rep1(s, PDOWN, TAP + PDOWN)
    s = rep1(s,
             "                      e.timeStamp.inMilliseconds - _downMs < 250) {\n                    _toggleFs();\n",
             "                      e.timeStamp.inMilliseconds - _downMs < 250) {\n                    _onTapUp(e.localPosition);\n")
    return "import 'dart:async' show Timer;\n" + s


edit(BV, g1, 'okuyucu: cift dokunarak yakinlastirma eklendi', 'cift dokunma atlandi:')


# ---------- 2) secim: iki parmak + yuzen cubuk ----------
SEL = """  final Map<int, Offset> _sp = {};
  double _pinchD = 1;
  double _pinchA = 0;

  bool _selPinchDown(PointerDownEvent e, int pn, Size size) {
    if (_aux != 1 ||
        _sel.isEmpty ||
        _ptr == null ||
        _selDrag == null ||
        _selPage != pn ||
        _sp.containsKey(e.pointer)) {
      return false;
    }
    _sp[_ptr!] = _lastPx ?? _selDrag!;
    _sp[e.pointer] = e.localPosition;
    final l = _sp.values.toList();
    _pinchD = math.max((l[0] - l[1]).distance, 1.0);
    _pinchA = (l[1] - l[0]).direction;
    _pushHist();
    return true;
  }

  void _selPinchMove(PointerMoveEvent e, Size size) {
    _sp[e.pointer] = e.localPosition;
    if (_sp.length != 2) return;
    final l = _sp.values.toList();
    final d = math.max((l[0] - l[1]).distance, 1.0);
    final a = (l[1] - l[0]).direction;
    var da = a - _pinchA;
    while (da > math.pi) {
      da -= 2 * math.pi;
    }
    while (da < -math.pi) {
      da += 2 * math.pi;
    }
    final f = (d / _pinchD).clamp(0.5, 2.0).toDouble();
    _pinchD = d;
    _pinchA = a;
    _selOp(scale: f, rot: da, hist: false);
  }

  Rect? _barRect(int pn, Size size) {
    if (_aux != 1 || _sel.isEmpty || _selPage != pn) return null;
    final box = _selBox();
    if (box == null) return null;
    const w = 176.0;
    const h = 44.0;
    var top = box.top * size.height - h - 14;
    if (top < 0) top = box.bottom * size.height + 18;
    final left = (box.center.dx * size.width - w / 2).clamp(0.0, math.max(0.0, size.width - w)).toDouble();
    return Rect.fromLTWH(left, top, w, h);
  }

  bool _barHit(Offset p, int pn, Size size) {
    final r = _barRect(pn, size);
    return r != null && r.inflate(4).contains(p);
  }

  Widget _floatBar(int pn, Size size) {
    final r = _barRect(pn, size);
    if (r == null) return const SizedBox.shrink();
    Widget b(IconData i, String tip, VoidCallback f, {Color? c}) => IconButton(
          tooltip: tip,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          icon: Icon(i, size: 20, color: c ?? Colors.white),
          onPressed: f,
        );
    return Positioned(
      left: r.left,
      top: r.top,
      width: r.width,
      height: r.height,
      child: Material(
        color: const Color(0xEE1B1B26),
        elevation: 6,
        borderRadius: BorderRadius.circular(22),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            b(Icons.copy, 'Kopyala', _copySel),
            b(Icons.palette_outlined, 'Renk', () async {
              final c = await showColorPalette(context, Colors.black);
              if (c != null && mounted) _recolorSel(c);
            }),
            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),
            b(Icons.check, 'Bitti', () {
              setState(() => _sel.clear());
              _tick.value++;
            }),
          ],
        ),
      ),
    );
  }

"""


def g2(s):
    assert '_selPinchDown' not in s and '_recolorSel' in s and 'showColorPalette' in s
    s = rep1(s, PDOWN, SEL + PDOWN)
    s = rep1(s,
             "  void _selOp({double scale = 1.0, double rot = 0.0}) {\n    final box = _selBox();\n    if (box == null) return;\n    _pushHist();\n",
             "  void _selOp({double scale = 1.0, double rot = 0.0, bool hist = true}) {\n    final box = _selBox();\n    if (box == null) return;\n    if (hist) _pushHist();\n")
    s = rep1(s,
             "    if (_aux != 0 && _drawing && size.width > 0 && size.height > 0 && _ptr == null) {\n",
             "    if (_aux == 1 && _selPinchDown(e, pn, size)) return;\n"
             "    if (_aux != 0 && _drawing && size.width > 0 && size.height > 0 && _ptr == null) {\n")
    s = rep1(s,
             "  void _pMove(PointerMoveEvent e, Size size) {\n    if (e.pointer != _ptr) return;\n",
             "  void _pMove(PointerMoveEvent e, Size size) {\n"
             "    if (_aux == 1 && _sp.length == 2 && _sp.containsKey(e.pointer)) {\n"
             "      _selPinchMove(e, size);\n      return;\n    }\n"
             "    if (e.pointer != _ptr) return;\n")
    s = rep1(s,
             "  Future<void> _pUp(PointerUpEvent e) async {\n    if (e.pointer != _ptr) return;\n",
             "  Future<void> _pUp(PointerUpEvent e) async {\n"
             "    if (_sp.containsKey(e.pointer)) {\n"
             "      _sp.remove(e.pointer);\n"
             "      if (e.pointer != _ptr) return;\n"
             "    }\n"
             "    if (e.pointer != _ptr) return;\n")
    s = rep1(s,
             "  void _pCancel(PointerCancelEvent e) {\n    if (e.pointer != _ptr) return;\n",
             "  void _pCancel(PointerCancelEvent e) {\n    _sp.remove(e.pointer);\n    if (e.pointer != _ptr) return;\n")
    s = rep1(s,
             "  void _auxDown(PointerDownEvent e, int pn, Size size) {\n    _ptr = e.pointer;\n",
             "  void _auxDown(PointerDownEvent e, int pn, Size size) {\n"
             "    if (_barHit(e.localPosition, pn, size)) return;\n"
             "    _ptr = e.pointer;\n")
    s = rep1(s,
             "      _selDrag = e.localPosition;\n      _selMoved = false;\n      return;\n",
             "      _selDrag = e.localPosition;\n      _selMoved = false;\n      _sp[e.pointer] = e.localPosition;\n      return;\n")
    s = rep1(s, "  void _auxUp() {\n", "  void _auxUp() {\n    _sp.clear();\n")
    s = rep1(s,
             "                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),\n",
             "                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),\n"
             "                if (_aux == 1 && _sel.isNotEmpty && _selPage == pn) _floatBar(pn, size),\n")
    s = rep1(s, "  Widget _auxRow() {\n",
             "  Widget _auxRow() {\n    if (_aux == 1 && _sel.isNotEmpty) return const SizedBox.shrink();\n")
    return s


edit(BV, g2, 'okuyucu: secimde iki parmak ve yuzen arac cubugu eklendi', 'secim kontrolleri atlandi:')


# ---------- 3) menu / panel animasyonlari ----------
POP = "popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),\n"
SHEET = "sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),\n"


def anim(s):
    def pop(m):
        if 'popUpAnimationStyle' in s[m.end():m.end() + 500]:
            return m.group(0)
        return m.group(0) + POP

    def sheet(m):
        if 'sheetAnimationStyle' in s[m.end():m.end() + 500]:
            return m.group(0)
        return m.group(0) + SHEET

    s = re.sub(r"PopupMenuButton<[^>\n]*>\(\n", pop, s)
    s = re.sub(r"showModalBottomSheet<[^>\n]*>\(\n", sheet, s)
    return s


for path in glob.glob(os.path.join(L, '*.dart')):
    try:
        old = open(path, encoding='utf-8').read()
        if 'PopupMenuButton<' not in old and 'showModalBottomSheet<' not in old:
            continue
        new = anim(old)
        if new != old:
            open(path, 'w', encoding='utf-8').write(new)
            print('animasyon eklendi:', os.path.basename(path))
    except Exception as e:
        print('animasyon atlandi:', path, e)
