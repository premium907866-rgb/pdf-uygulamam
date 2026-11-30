# 1) Okuyucu uyarilari ust ve kucuk, kendiliginden kaybolur. 2) Genis renk paleti dugmesi.
# 3) Post-it'i parmagin tam altinda tasima (ham dokunma, esik kaybi yok; zoom ve dondurme duzeltmesi).
# 4) Kalem ve Yazi Duzelt ekranlarinda carpiya/geri tusuna basinca kayip korumasi.
# Her grup bagimsiz ve tolerant.
import os
import re
import sys

L = sys.argv[1]
BV = os.path.join(L, 'big_viewer.dart')
PE = os.path.join(L, 'page_editor.dart')
PI = os.path.join(L, 'postit.dart')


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


# ---------- 1) ust uyari ----------
TOAST = """  OverlayEntry? _toast;
  Timer? _toastT;

  void _hideToast() {
    _toastT?.cancel();
    try {
      _toast?.remove();
    } catch (_) {}
    _toast = null;
  }

  void _snack(String msg) {
    if (!mounted) return;
    _hideToast();
    final entry = OverlayEntry(
      builder: (ctx) => Positioned(
        top: MediaQuery.of(ctx).padding.top + 10,
        left: 24,
        right: 24,
        child: Center(
          child: GestureDetector(
            onTap: _hideToast,
            child: Material(
              color: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 360),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xEE1B1B26),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24),
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
                ),
                child: Text(
                  msg,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    _toast = entry;
    Overlay.of(context).insert(entry);
    _toastT = Timer(const Duration(milliseconds: 2400), () {
      if (identical(_toast, entry)) _hideToast();
    });
  }
"""


def g1(s):
    assert '_hideToast' not in s
    s = rep1(s,
             "  void _snack(String msg) {\n    if (!mounted) return;\n    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));\n  }\n",
             TOAST)
    s = rep1(s, "    _tick.dispose();\n", "    _hideToast();\n    _tick.dispose();\n")
    return "import 'dart:async' show Timer;\n" + s


edit(BV, g1, 'okuyucu: uyarilar ustte, kucuk ve kisa sureli', 'ust uyari atlandi:')


# ---------- 2) renk paleti ----------
PAL_BTN = """  Widget _paletteBtn({void Function(Color)? onPick}) {
    return GestureDetector(
      onTap: () async {
        final cur = _toolColor[_tool] ?? Colors.black;
        final c = await showColorPalette(context, cur);
        if (c == null || !mounted) return;
        if (onPick != null) {
          onPick(c);
        } else {
          setState(() => _toolColor[_tool] = c);
        }
      },
      child: Container(
        width: 30,
        height: 30,
        margin: const EdgeInsets.fromLTRB(4, 7, 8, 7),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const SweepGradient(
            colors: [Colors.red, Colors.yellow, Colors.green, Colors.cyan, Colors.blue, Colors.purple, Colors.red],
          ),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: const Icon(Icons.palette_outlined, size: 16, color: Colors.white),
      ),
    );
  }

"""


def g2(s):
    assert '_paletteBtn' not in s
    s = rep1(s, "  void _pDown(PointerDownEvent e, int pn, Size size) {\n",
             PAL_BTN + "  void _pDown(PointerDownEvent e, int pn, Size size) {\n")
    s = rep1(s, "                  if (usesSize) ...[\n                    const SizedBox(width: 4),\n",
             "                  if (!isErase && !isRedact) _paletteBtn(),\n"
             "                  if (usesSize) ...[\n                    const SizedBox(width: 4),\n")
    return "import 'color_palette.dart';\n" + s


edit(BV, g2, 'okuyucu: genis renk paleti eklendi', 'renk paleti atlandi:')


def g2b(s):
    assert '_recolorSel' in s and '_paletteBtn' in s
    return rep1(s,
                "          for (final c in _palette)\n            GestureDetector(\n              onTap: () => _recolorSel(c),\n",
                "          _paletteBtn(onPick: _recolorSel),\n"
                "          for (final c in _palette)\n            GestureDetector(\n              onTap: () => _recolorSel(c),\n")


edit(BV, g2b, 'okuyucu: secimin rengi icin palet dugmesi', 'secim paleti atlandi:')


# ---------- 3) post-it tasima ----------
NOTE_STATE = """class _NoteViewState extends State<_NoteView> {
  final Map<int, Offset> _pp = {};
  int _hp = -1; // koseden boyutlandiran parmak
  double _s0 = 0.4;
  double _r0 = 0;
  double _d0 = 1;
  double _a0 = 0;

  PNote get n => widget.n;

  double _z() {
    final z = widget.zoom();
    return z <= 0 ? 1.0 : z;
  }

  void _start2() {
    final l = _pp.values.take(2).toList();
    _d0 = math.max((l[0] - l[1]).distance, 1.0);
    _a0 = (l[1] - l[0]).direction;
    _s0 = n.s;
    _r0 = n.rot;
  }

  void _down(PointerDownEvent e) {
    PostItHub.busy = true;
    if (e.pointer == _hp) return;
    _pp[e.pointer] = e.position;
    if (_pp.length == 2) _start2();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _hp || n.locked) return;
    if (!_pp.containsKey(e.pointer)) return;
    _pp[e.pointer] = e.position;
    final w = widget.pageSize.width;
    final h = widget.pageSize.height;
    final z = _z();
    if (_pp.length == 1) {
      n.fx += e.delta.dx / z / w;
      n.fy += e.delta.dy / z / h;
    } else {
      final l = _pp.values.take(2).toList();
      final d = (l[0] - l[1]).distance;
      final old = n.s;
      n.s = (_s0 * d / _d0).clamp(0.1, 0.9).toDouble();
      var da = (l[1] - l[0]).direction - _a0;
      while (da > math.pi) {
        da -= 2 * math.pi;
      }
      while (da < -math.pi) {
        da += 2 * math.pi;
      }
      n.rot = _r0 + da;
      n.fx -= (n.s - old) / 2;
      n.fy -= (n.s - old) * w / h / 2;
      n.fx += e.delta.dx / 2 / z / w;
      n.fy += e.delta.dy / 2 / z / h;
    }
    widget.c.changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer == _hp) _hp = -1;
    _pp.remove(e.pointer);
    if (_pp.isEmpty && _hp < 0) {
      Future.microtask(() {
        PostItHub.busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.pageSize.width;
    final h = widget.pageSize.height;
    final side = n.s * w;
    final hs = (side * 0.16).clamp(18.0, 60.0).toDouble();
    return Positioned(
      left: n.fx * w,
      top: n.fy * h,
      width: side,
      height: side,
      child: Transform.rotate(
        angle: n.rot,
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => widget.onEdit(n),
            onLongPress: () => widget.onMenu(n),
            onScaleStart: (_) {},
            onScaleUpdate: (_) {},
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _PaperPainter(kPaper[n.ci])),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side * 0.07, side * 0.12, side * 0.07, side * 0.08),
                    child: ClipRect(
                      child: Text(
                        n.text,
                        style: TextStyle(
                          fontSize: side * 0.085,
                          height: 1.2,
                          color: const Color(0xFF2B2B2B),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _InkPainter(n.strokes, null)),
                  ),
                ),
                if (n.locked)
                  Positioned(
                    top: side * 0.02,
                    right: side * 0.04,
                    child: Icon(Icons.lock, size: side * 0.09, color: Colors.black45),
                  ),
                if (!n.locked)
                  Positioned(
                    right: -hs * 0.25,
                    bottom: -hs * 0.25,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        _hp = e.pointer;
                        PostItHub.busy = true;
                      },
                      onPointerMove: (e) {
                        if (e.pointer != _hp) return;
                        final dd = (e.delta.dx + e.delta.dy) / 2 / _z() / w;
                        n.s = (n.s + dd).clamp(0.1, 0.9).toDouble();
                        widget.c.changed();
                      },
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: Container(
                        width: hs,
                        height: hs,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black26),
                        ),
                        child: Icon(Icons.open_in_full, size: hs * 0.55, color: Colors.black54),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

"""


def g3(s):
    assert '_start2' not in s
    a = s.find('class _NoteViewState extends State<_NoteView> {')
    b = s.find('// ---------------- Duzenleme penceresi')
    assert a > 0 and b > a, 'post-it sinifi bulunamadi'
    return s[:a] + NOTE_STATE + s[b:]


edit(PI, g3, 'post-it: parmagin altinda hassas tasima', 'post-it tasima atlandi:')


# ---------- 4) carpiya basinca kayip korumasi ----------
LEAVE_PEN = """  bool get _dirtyInk => _pageStrokes.values.any((l) => l.isNotEmpty);

  Future<void> _confirmLeave() async {
    if (!_dirtyInk) {
      Navigator.pop(context);
      return;
    }
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Çizimlerin kaybolacak. Ne yapmak istersin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Kaydetmeden çık', style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Kaydet ve çık')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'stay'), child: const Text('Vazgeç')),
        ],
      ),
    );
    if (!mounted) return;
    if (r == 'save') {
      await _saveAll();
    } else if (r == 'discard') {
      Navigator.pop(context);
    }
  }

"""

LEAVE_FIX = """  Future<void> _confirmLeaveFix() async {
    if (!_changed) {
      Navigator.pop(context);
      return;
    }
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Değişiklikler kaydedilmedi'),
        content: const Text('Yaptığın yazı düzeltmeleri kaybolacak. Ne yapmak istersin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'discard'),
            child: const Text('Kaydetmeden çık', style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Kaydet ve çık')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'stay'), child: const Text('Vazgeç')),
        ],
      ),
    );
    if (!mounted) return;
    if (r == 'save') {
      Navigator.pop(context, _bytes);
    } else if (r == 'discard') {
      Navigator.pop(context);
    }
  }

"""

CLOSE_OLD = "        leading: IconButton(\n          icon: const Icon(Icons.close),\n          onPressed: () => Navigator.pop(context),\n        ),\n        actions: [\n          IconButton(\n"


def g4(s):
    assert '_confirmLeave' not in s
    s = rep1(s, "  Future<void> _saveAll() async {\n    final data = <_InkData>[];\n",
             LEAVE_PEN + "  Future<void> _saveAll() async {\n    final data = <_InkData>[];\n")
    s = rep1(s,
             "  @override\n  Widget build(BuildContext context) {\n    final r = _raster;\n    final currentStrokes = _pageStrokes[_currentPage] ?? [];\n",
             "  @override\n  Widget build(BuildContext context) => PopScope(\n"
             "        canPop: !_dirtyInk,\n"
             "        onPopInvokedWithResult: (didPop, _) {\n"
             "          if (!didPop) _confirmLeave();\n"
             "        },\n"
             "        child: _buildBody(context),\n"
             "      );\n\n"
             "  Widget _buildBody(BuildContext context) {\n    final r = _raster;\n    final currentStrokes = _pageStrokes[_currentPage] ?? [];\n")
    s = rep1(s, CLOSE_OLD + "            tooltip: _draw",
             "        leading: IconButton(\n          icon: const Icon(Icons.close),\n          onPressed: _confirmLeave,\n        ),\n        actions: [\n          IconButton(\n            tooltip: _draw")
    s = rep1(s, "  Future<void> _ensureFont() async {\n", LEAVE_FIX + "  Future<void> _ensureFont() async {\n")
    s = rep1(s,
             "  @override\n  Widget build(BuildContext context) {\n    final r = _raster;\n    return Scaffold(\n",
             "  @override\n  Widget build(BuildContext context) => PopScope(\n"
             "        canPop: !_changed,\n"
             "        onPopInvokedWithResult: (didPop, _) {\n"
             "          if (!didPop) _confirmLeaveFix();\n"
             "        },\n"
             "        child: _buildBody(context),\n"
             "      );\n\n"
             "  Widget _buildBody(BuildContext context) {\n    final r = _raster;\n    return Scaffold(\n")
    s = rep1(s, CLOSE_OLD + "            icon: const Icon(Icons.check),\n",
             "        leading: IconButton(\n          icon: const Icon(Icons.close),\n          onPressed: _confirmLeaveFix,\n        ),\n        actions: [\n          IconButton(\n            icon: const Icon(Icons.check),\n")
    return s


edit(PE, g4, 'kalem / yazi duzelt: carpiya basinca kayip korumasi eklendi', 'kayip korumasi atlandi:')
