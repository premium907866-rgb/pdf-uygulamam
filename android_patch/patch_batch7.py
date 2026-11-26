# 1) Favori kalemler (kaydet / uygula / uzun basip sil). 2) Secilen cizim ve yazilarin rengini sonradan degistirme.
# 3) Secim (lasso) yazilari daha kolay alsin. Her grup bagimsiz, tolerant.
import os
import sys

BV = os.path.join(sys.argv[1], 'big_viewer.dart')


def edit(fn, ok, fail):
    try:
        s = open(BV, encoding='utf-8').read()
        s = fn(s)
        open(BV, 'w', encoding='utf-8').write(s)
        print(ok)
    except Exception as e:
        print(fail, e)


def rep1(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


FAV_ROW = """  bool _favsLoaded = false;
  final List<FavPen> _favs = [];

  Widget _favRow() {
    if (!_favsLoaded) {
      _favsLoaded = true;
      FavStore.load().then((l) {
        if (!mounted) return;
        setState(() {
          _favs
            ..clear()
            ..addAll(l);
        });
      });
    }
    const tools = [_Tool.pen, _Tool.hl, _Tool.line];
    final ti = tools.indexOf(_tool);
    const icons = [Icons.edit, Icons.highlight, Icons.horizontal_rule];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              avatar: const Icon(Icons.star_border, size: 16),
              label: const Text('Favori ekle', style: TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (ti < 0) return;
                if (_favs.length >= 8) {
                  _snack('En fazla 8 favori kalem.');
                  return;
                }
                setState(() => _favs.add(FavPen(
                      ti,
                      (_toolColor[_tool] ?? Colors.black).toARGB32(),
                      _sizeIdx,
                      _wMul,
                    )));
                FavStore.save(_favs);
                _snack('Favori kalem kaydedildi. Silmek için üzerine uzun bas.');
              },
            ),
          ),
          for (var i = 0; i < _favs.length; i++)
            GestureDetector(
              onTap: () {
                final f = _favs[i];
                final t = tools[f.tool.clamp(0, 2).toInt()];
                _setTool(t);
                setState(() {
                  _toolColor[t] = Color(f.color);
                  _sizeIdx = f.size.clamp(0, 2).toInt();
                  _wMul = f.mul;
                });
              },
              onLongPress: () {
                setState(() => _favs.removeAt(i));
                FavStore.save(_favs);
                _snack('Favori kalem silindi.');
              },
              child: Container(
                width: 34,
                height: 34,
                margin: const EdgeInsets.fromLTRB(0, 5, 8, 5),
                decoration: BoxDecoration(
                  color: Color(_favs[i].color),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54, width: 1.5),
                ),
                child: Icon(
                  icons[_favs[i].tool.clamp(0, 2).toInt()],
                  size: 10.0 + _favs[i].mul * 4 + _favs[i].size * 2,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

"""


def g1(s):
    assert 'FavPen' not in s and '_wMul' in s and '_auxRow' in s
    s = rep1(s, "  void _pDown(PointerDownEvent e, int pn, Size size) {\n",
             FAV_ROW + "  void _pDown(PointerDownEvent e, int pn, Size size) {\n")
    s = rep1(s, "            if (_aux != 0) _auxRow(),\n",
             "            if (_aux == 0 &&\n                (_tool == _Tool.pen || _tool == _Tool.hl || _tool == _Tool.line))\n              _favRow(),\n"
             "            if (_aux != 0) _auxRow(),\n")
    return "import 'fav_pens.dart';\n" + s


edit(g1, 'okuyucu: favori kalemler eklendi', 'favori kalem yamasi atlandi:')


RECOLOR = """  void _recolorSel(Color c) {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final next = <_Item>{};
    for (var i = 0; i < list.length; i++) {
      final it = list[i];
      if (!_sel.contains(it)) continue;
      _Item? r;
      if (it is _BStroke) {
        r = _BStroke(it.pts, c, it.widthFrac, it.kind);
      } else if (it is _BText) {
        r = _BText(it.rect, it.text, c, it.fs, it.cover, it.font);
      }
      if (r != null) {
        list[i] = r;
        next.add(r);
      }
    }
    _sel
      ..clear()
      ..addAll(next);
    setState(() => _ver++);
    _tick.value++;
  }

"""

DOTS = """          chip('Sil', _delSel, Icons.delete_outline),
          for (final c in _palette)
            GestureDetector(
              onTap: () => _recolorSel(c),
              child: Container(
                width: 26,
                height: 26,
                margin: const EdgeInsets.fromLTRB(4, 9, 4, 9),
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
              ),
            ),
"""

OLD_TEXT_SEL = """            final c = it.rect.center;
            if (_inPoly(Offset(c.dx * sz.width, c.dy * sz.height), poly)) _sel.add(it);
"""

NEW_TEXT_SEL = """            final r = it.rect;
            var hit = false;
            for (final c in [r.center, r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
              if (_inPoly(Offset(c.dx * sz.width, c.dy * sz.height), poly)) {
                hit = true;
                break;
              }
            }
            if (hit) _sel.add(it);
"""


def g2(s):
    assert '_recolorSel' not in s and '_delSel' in s
    s = rep1(s, "  void _delSel() {\n", RECOLOR + "  void _delSel() {\n")
    s = rep1(s, "          chip('Sil', _delSel, Icons.delete_outline),\n", DOTS)
    s = rep1(s, OLD_TEXT_SEL, NEW_TEXT_SEL)
    return s


edit(g2, 'okuyucu: secimin rengi degistirilebilir, secim yazilari kolay aliyor', 'secim renk yamasi atlandi:')
