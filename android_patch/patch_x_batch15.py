# 1) Kaydedilmis cizimleri sonradan duzenleme: kayitta ham cizim bilgisi + kayit oncesi PDF kopyasi saklanir;
#    menu 'Cizimleri Duzenle' PDF'i kayit oncesine dondurup cizimleri tekrar secilebilir yapar.
# 2) Kalemle cizip ~0.55 sn hareketsiz tutup kaldirinca sekil duzeltme (cizgi, daire, ucgen, dortgen).
# NOT: patch_x_batch9 (sonra calisir) _pMove/_pUp imzasi ve sonraki satiri arar; burada o satirlara dokunulmaz.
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


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


SIDE = r'''// ---- Duzenlenebilir cizim yan katmani ----

Map<String, dynamic>? _inkJson(_Item it) {
  if (it is _BStroke) {
    final flat = <double>[];
    for (final o in it.pts) {
      flat.add(o.dx);
      flat.add(o.dy);
    }
    return {'t': 's', 'p': flat, 'c': it.color.toARGB32(), 'w': it.widthFrac, 'k': it.kind};
  }
  if (it is _BText) {
    return {
      't': 'x',
      'r': [it.rect.left, it.rect.top, it.rect.right, it.rect.bottom],
      'x': it.text,
      'c': it.color.toARGB32(),
      's': it.fs,
      'v': it.cover,
      'f': it.font,
    };
  }
  return null;
}

_Item? _inkFromJson(dynamic j) {
  try {
    if (j is! Map) return null;
    if (j['t'] == 's') {
      final p = (j['p'] as List).map((e) => (e as num).toDouble()).toList();
      final pts = <Offset>[];
      for (var i = 0; i + 1 < p.length; i += 2) {
        pts.add(Offset(p[i], p[i + 1]));
      }
      return _BStroke(pts, Color((j['c'] as num).toInt()), (j['w'] as num).toDouble(), (j['k'] as num).toInt());
    }
    if (j['t'] == 'x') {
      final r = (j['r'] as List).map((e) => (e as num).toDouble()).toList();
      return _BText(
        Rect.fromLTRB(r[0], r[1], r[2], r[3]),
        j['x'] as String,
        Color((j['c'] as num).toInt()),
        (j['s'] as num).toDouble(),
        j['v'] == true,
        (j['f'] as String?) ?? '',
      );
    }
  } catch (_) {}
  return null;
}

Future<void> _inkSideClear(String path) async {
  try {
    final a = File('$path.base');
    final b = File('$path.ink.json');
    if (await a.exists()) await a.delete();
    if (await b.exists()) await b.delete();
  } catch (_) {}
}

Future<void> _inkSideStash(String path, Map<int, List<_Item>> items, bool overwrite) async {
  try {
    final base = File('$path.base');
    final js = File('$path.ink.json');
    if (!await base.exists()) await File(path).copy(base.path);
    final all = <String, List<dynamic>>{};
    if (!overwrite && await js.exists()) {
      final m = jsonDecode(await js.readAsString());
      if (m is Map) {
        for (final e in m.entries) {
          all[e.key as String] = List<dynamic>.of(e.value as List);
        }
      }
    }
    for (final e in items.entries) {
      final l = all.putIfAbsent('${e.key}', () => []);
      for (final it in e.value) {
        final j = _inkJson(it);
        if (j != null) l.add(j);
      }
    }
    await js.writeAsString(jsonEncode(all));
  } catch (_) {}
}

Future<Map<int, List<_Item>>?> _inkSideLoad(String path) async {
  try {
    final js = File('$path.ink.json');
    if (!await js.exists() || !await File('$path.base').exists()) return null;
    final m = jsonDecode(await js.readAsString());
    if (m is! Map) return null;
    final out = <int, List<_Item>>{};
    for (final e in m.entries) {
      final pn = int.tryParse('${e.key}');
      if (pn == null) continue;
      final l = <_Item>[];
      for (final j in (e.value as List)) {
        final it = _inkFromJson(j);
        if (it != null) l.add(it);
      }
      if (l.isNotEmpty) out[pn] = l;
    }
    return out.isEmpty ? null : out;
  } catch (_) {
    return null;
  }
}

'''


def g_side(s):
    assert '_inkSideStash' not in s
    s = one(s, "// ---- Font yardimcilari ----\n", SIDE + "// ---- Font yardimcilari ----\n")
    s = one(s, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  bool _keepSide = false;\n  bool _editingInk = false;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    s = one(s, "  Future<void> _applyBytes(Uint8List out, String done) async {\n",
            "  Future<void> _applyBytes(Uint8List out, String done) async {\n"
            "    if (!_keepSide) await _inkSideClear(widget.file.path);\n"
            "    _keepSide = false;\n")
    s = one(s,
            "      final out = await _burn(widget.file.path, inks, txts, reds);\n"
            "      await _applyBytes(out, 'Değişiklikler PDF\\'e kaydedildi.');\n",
            "      final out = await _burn(widget.file.path, inks, txts, reds);\n"
            "      if (redRects.isEmpty) {\n"
            "        await _inkSideStash(widget.file.path, _items, _editingInk);\n"
            "        _keepSide = true;\n"
            "      }\n"
            "      _editingInk = false;\n"
            "      await _applyBytes(out, 'Değişiklikler PDF\\'e kaydedildi.');\n")
    old = "_mi('jump', Icons.pin_outlined, 'Sayfaya Git'),"
    assert s.count(old) == 1
    s = s.replace(old, old + "\n                  if (File('${widget.file.path}.ink.json').existsSync()) _mi('editink', Icons.gesture, 'Çizimleri Düzenle (seçilebilir)'),")
    s = one(s, "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n",
            "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n"
            "    if (v == 'editink') {\n"
            "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
            "      final loaded = await _inkSideLoad(widget.file.path);\n"
            "      if (loaded == null) {\n        _snack('Düzenlenebilir çizim bulunamadı.');\n        return;\n      }\n"
            "      await _busyRun(() async {\n"
            "        final baseBytes = await File('${widget.file.path}.base').readAsBytes();\n"
            "        _keepSide = true;\n"
            "        await _applyBytes(baseBytes, 'Çizimler düzenlenebilir hale getirildi.');\n"
            "        if (!mounted) return;\n"
            "        setState(() {\n"
            "          _items = loaded;\n"
            "          _editingInk = true;\n"
            "          _tool = _Tool.pen;\n"
            "          _nav = false;\n"
            "          _ver++;\n"
            "        });\n"
            "        _tick.value++;\n"
            "      });\n"
            "      return;\n    }\n")
    if "import 'dart:convert'" not in s:
        s = "import 'dart:convert' show jsonDecode, jsonEncode;\n" + s
    return s


edit(g_side, 'okuyucu: kayitli cizimler duzenlenebilir', 'duzenlenebilir cizim atlandi:')


def g_hold(s):
    assert '_holdP' not in s
    s = one(s, "  bool get _drawing => _tool != _Tool.off && !_nav;\n",
            "  Offset? _holdP;\n  int _holdT = 0;\n\n  bool get _drawing => _tool != _Tool.off && !_nav;\n")
    # _pMove: imza + 'if (e.pointer != _ptr) return;' satirindan SONRA (batch9 ayni oneki arar)
    a = "  void _pMove(PointerMoveEvent e, Size size) {\n    if (e.pointer != _ptr) return;\n"
    s = one(s, a, a +
            "    final hp = e.localPosition;\n"
            "    if (_holdP == null || (hp - _holdP!).distance > 8) {\n"
            "      _holdP = hp;\n      _holdT = e.timeStamp.inMilliseconds;\n    }\n")
    # _pDown: imza satirindan sonra sifirla (batch9 yalniz imza satirini arar, sonrasina dokunmaz)
    d = "  void _pDown(PointerDownEvent e, int pn, Size size) {\n"
    s = one(s, d, d + "    _holdP = null;\n")
    s = one(s, "          var fin = s;\n",
            "          var fin = s;\n"
            "          if (s.kind == 0 && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550) {\n"
            "            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));\n"
            "            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);\n"
            "          }\n")
    if "'shape_fix.dart'" not in s:
        s = "import 'shape_fix.dart';\n" + s
    return s


edit(g_hold, 'okuyucu: bekleyince sekil duzeltme eklendi', 'sekil duzeltme atlandi:')
