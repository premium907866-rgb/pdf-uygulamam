# 1) Post-it uzerine yazilan cizgi post-it'e baglanir (post-it ile tasinir).
# 2) Kalem/silgi kalinlik kaydiricisi. 3) Cikartma kategorileri + damgalar.
# 4) Uc nokta menusu icin yaylanan acilis animasyonu. 5) Ana ekran basligindaki kare simge kalkar.
# 6) Cop kutusu: geri yukle + kalici sil (yeni ekran). Her grup bagimsiz, tolerant.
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


# ---------- 1) post-it uzerine yazi ----------
DROP = """  // Post-it kagidinin ustune cizilen cizgiyi post-it'e baglar (post-it tasininca birlikte gider).
  bool _dropOnPostIt(int pn, _BStroke st) {
    if (st.pts.length < 2) return false;
    final sz = _pageSz[pn];
    if (sz == null) return false;
    final notes = _postits.forPage(pn);
    for (final n in notes.reversed) {
      final side = n.s * sz.width;
      if (side <= 0) continue;
      final cx = n.fx * sz.width + side / 2;
      final cy = n.fy * sz.height + side / 2;
      final cs = math.cos(n.rot);
      final sn = math.sin(n.rot);
      final loc = <Offset>[];
      var inside = 0;
      for (final p in st.pts) {
        final vx = p.dx * sz.width - cx;
        final vy = p.dy * sz.height - cy;
        final u = (vx * cs + vy * sn) / side + 0.5;
        final v = (-vx * sn + vy * cs) / side + 0.5;
        loc.add(Offset(u, v));
        if (u >= 0 && u <= 1 && v >= 0 && v <= 1) inside++;
      }
      if (inside * 100 >= st.pts.length * 60) {
        final hl = st.kind == 1;
        n.strokes.add(PStroke(
          st.color.toARGB32(),
          st.widthFrac * sz.width / side / (hl ? 3.0 : 1.0),
          hl ? 2 : 0,
          loc,
        ));
        _postits.changed();
        return true;
      }
    }
    return false;
  }

"""


def g1(s):
    assert '_dropOnPostIt' not in s and '_postits' in s
    s = rep1(s, "  void _pDown(PointerDownEvent e, int pn, Size size) {\n", DROP + "  void _pDown(PointerDownEvent e, int pn, Size size) {\n")
    s = rep1(s,
             "          _pushHist();\n          _items.putIfAbsent(pn, () => []).add(fin);\n",
             "          if (_dropOnPostIt(pn, fin)) {\n"
             "            _tick.value++;\n"
             "            if (mounted) setState(() => _ver++);\n"
             "            return;\n"
             "          }\n"
             "          _pushHist();\n          _items.putIfAbsent(pn, () => []).add(fin);\n")
    return s


edit(BV, g1, 'okuyucu: post-it uzerine yazi post-it ile birlikte tasinir', 'post-it yazi baglama atlandi:')


# ---------- 2) kalinlik ----------
SLIDER = """                    _sizeChip(2, 'Kalın'),
                    SizedBox(
                      width: 150,
                      child: Slider(
                        min: 0.4,
                        max: 3.0,
                        value: (isErase ? _eraseMul : _wMul).clamp(0.4, 3.0).toDouble(),
                        onChanged: (v) => setState(() {
                          if (isErase) {
                            _eraseMul = v;
                          } else {
                            _wMul = v;
                          }
                        }),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 13, right: 8),
                      child: Text(
                        '%${((isErase ? _eraseMul : _wMul) * 100).round()}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
"""


def g2(s):
    assert '_eraseMul' not in s
    s = rep1(s, "  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil\n",
             "  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil\n  double _wMul = 1.0; // kalem/fosforlu/cizgi/yazi kalinlik carpani\n  double _eraseMul = 1.0; // silgi boyut carpani\n")
    s = rep1(s, "  double _widthFor(_Tool t) {\n    switch (t) {\n",
             "  double _widthFor(_Tool t) => _widthBase(t) * _wMul;\n\n  double _widthBase(_Tool t) {\n    switch (t) {\n")
    s = rep1(s, "    final rad = _eraseR[_sizeIdx] * size.width;\n",
             "    final rad = _eraseR[_sizeIdx] * _eraseMul * size.width;\n")
    s = rep1(s, "    final fs = _textFs[_sizeIdx];\n", "    final fs = _textFs[_sizeIdx] * _wMul;\n")
    s = rep1(s, "                    _sizeChip(2, 'Kalın'),\n", SLIDER)
    return s


edit(BV, g2, 'okuyucu: kalinlik kaydiricisi eklendi', 'kalinlik yamasi atlandi:')


# ---------- 3) cikartma kategorileri ----------
STK_FIELDS = """  String _sticker = '⭐';
  Color _stickerColor = Colors.black;
  int _stCat = 0;
  static const List<String> _stCatNames = ['İşaret', 'Ok', 'Yüz', 'Nesne', 'Damga'];
  static const List<List<String>> _stEmoji = [
    ['⭐', '✅', '❌', '⚠️', '❓', '❗', '✔️', '➕', '➖', '🔴', '🟢', '🟡', '🔵', '💯'],
    ['➡️', '⬅️', '⬆️', '⬇️', '↗️', '↘️', '↩️', '🔄', '🔁', '⤴️'],
    ['😀', '😍', '🤔', '😎', '😅', '😢', '😡', '🙌', '👍', '👎', '👏', '🙏'],
    ['💡', '📌', '📎', '✏️', '📖', '📅', '⏰', '🔔', '🔒', '🔑', '🎯', '🏆', '❤️', '💬'],
  ];
  static const List<(String, int)> _stStamps = [
    ('ONAYLANDI', 0xFF2E7D32),
    ('TASLAK', 0xFF1565C0),
    ('GİZLİ', 0xFFC62828),
    ('ACİL', 0xFFC62828),
    ('İPTAL', 0xFFC62828),
    ('ÖNEMLİ', 0xFFEF6C00),
    ('İNCELENDİ', 0xFF2E7D32),
    ('KOPYA', 0xFF6A1B9A),
    ('İMZALANDI', 0xFF1565C0),
  ];
"""

AUXROW_EMOJI = """    if (_aux == 2) {
      if (_stCat == 4) {
        for (final st in _stStamps) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(st.$1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(st.$2))),
              visualDensity: VisualDensity.compact,
              selected: _sticker == st.$1,
              onSelected: (_) => setState(() {
                _sticker = st.$1;
                _stickerColor = Color(st.$2);
              }),
            ),
          ));
        }
      } else {
        for (final s in _stEmoji[_stCat]) {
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
      }
"""

AUXROW_RETURN_OLD = """    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: children,
      ),
    );
  }
"""

AUXROW_RETURN_NEW = """    final row = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: children,
      ),
    );
    if (_aux != 2) return row;
    final cats = SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          for (var i = 0; i < _stCatNames.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(_stCatNames[i], style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                selected: _stCat == i,
                onSelected: (_) => setState(() {
                  _stCat = i;
                  if (i == 4) {
                    _sticker = _stStamps.first.$1;
                    _stickerColor = Color(_stStamps.first.$2);
                  } else {
                    _sticker = _stEmoji[i].first;
                  }
                }),
              ),
            ),
          const SizedBox(width: 6),
          _sizeChip(0, 'Küçük'),
          _sizeChip(1, 'Orta'),
          _sizeChip(2, 'Büyük'),
        ],
      ),
    );
    return Column(mainAxisSize: MainAxisSize.min, children: [cats, row]);
  }
"""


def g3(s):
    assert '_stCat' not in s and '_auxRow' in s
    s = rep1(s, "  String _sticker = '⭐';\n", STK_FIELDS)
    s = rep1(s,
             "      const fs = 0.045;\n      final wN = fs * sz.height / sz.width * 1.35;\n",
             "      final stamp = _stCat == 4;\n"
             "      final fs = stamp ? const [0.02, 0.03, 0.045][_sizeIdx] : const [0.03, 0.045, 0.075][_sizeIdx];\n"
             "      final wN = fs * sz.height / sz.width * (stamp ? 0.62 * _sticker.length + 0.8 : 1.35);\n")
    s = rep1(s, "_BText(r, _sticker, Colors.black, fs, false)",
             "_BText(r, _sticker, stamp ? _stickerColor : Colors.black, fs, false)")
    s, n = re.subn(r"    if \(_aux == 2\) \{\n      for \(final s in const \[.*?\n(?=    \} else if \(_aux == )",
                   lambda m: AUXROW_EMOJI, s, count=1, flags=re.S)
    assert n == 1, 'cikartma satiri bulunamadi'
    s = rep1(s, AUXROW_RETURN_OLD, AUXROW_RETURN_NEW)
    return s


edit(BV, g3, 'okuyucu: cikartma kategorileri ve damgalar eklendi', 'cikartma yamasi atlandi:')


# ---------- 4) menu animasyonu ----------
def g4(s):
    assert 'popUpAnimationStyle' not in s
    return rep1(s,
                "                tooltip: 'Menü',\n                icon: const Icon(Icons.more_vert, size: 22),\n",
                "                tooltip: 'Menü',\n"
                "                popUpAnimationStyle: AnimationStyle(\n"
                "                  curve: Curves.easeOutBack,\n"
                "                  reverseCurve: Curves.easeIn,\n"
                "                  duration: const Duration(milliseconds: 420),\n"
                "                  reverseDuration: const Duration(milliseconds: 160),\n"
                "                ),\n"
                "                icon: const Icon(Icons.more_vert, size: 22),\n")


edit(BV, g4, 'okuyucu: menu animasyonu eklendi', 'menu animasyonu atlandi:')


# ---------- 5) ana ekran basligi ----------
def g5(s):
    s, n = re.subn(r"          SizedBox\(\n            width: 52,\n            height: 52,.*?          const SizedBox\(width: 12\),\n",
                   "", s, count=1, flags=re.S)
    assert n == 1, 'logo kutusu bulunamadi'
    return s


edit(os.path.join(L, 'app_main.dart'), g5, 'ana ekran: kare simge kaldirildi, yazi sola hizalandi', 'baslik yamasi atlandi:')


# ---------- 6) cop kutusu ----------
def g6(s):
    assert 'trash_view.dart' not in s
    m = '// ==================== GERİ DÖNÜŞÜM KUTUSU ====================\n'
    i = s.find(m)
    assert i > 0, 'cop kutusu bolumu yok'
    tail = s[i:]
    assert 'class TrashScreen ' in tail and tail.count('class ') == 2, 'beklenmeyen cop kutusu kodu'
    s = s[:i]
    s = rep1(s, "import 'pro_viewer.dart' show ProPdfViewerScreen;\n",
             "import 'pro_viewer.dart' show ProPdfViewerScreen;\nimport 'trash_view.dart';\nexport 'trash_view.dart' show TrashScreen;\n")
    return s


edit(os.path.join(L, 'tools_screen.dart'), g6, 'cop kutusu: geri yukle + kalici sil ekrani baglandi', 'cop kutusu yamasi atlandi:')
