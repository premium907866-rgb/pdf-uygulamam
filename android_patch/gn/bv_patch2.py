import sys
# 2. asama: ekran goruntusu, Ogelerim, nesnelere hizalama, gorsel cetvel, PDF'te fosforlu arkada
src = open(sys.argv[1], encoding='utf-8').read()
cut = src.rfind('successfully downloaded')
if cut > 0:
    src = src[:cut].rstrip() + '\n'
s = src
ok = True


def rep(a, b, n=1):
    global s, ok
    c = s.count(a)
    if c != n:
        print('BULUNAMADI', c, a[:80].replace('\n', ' '))
        ok = False
        return
    s = s.replace(a, b)


# ---- alanlar
rep("  List<double> _guides = [];\n", """  List<double> _guides = [];
  List<Rect>? _alignCache;
  double _rulerCx = 0.5;
  double _rulerCy = 0.5;
  double _rulerRot = 0.0;
  int _rulerMode = 0;
  int? _rulerPtr;
  Offset _rulerLast = Offset.zero;
""")

# ---- hizalama: diger nesnelere
rep("""      final gb = _selBox();
      if (gb != null) {
        final nc = gb.shift(d).center;
        var gx = -1.0;
        var gy = -1.0;
        if ((nc.dx - 0.5).abs() < 0.012) {
          d = Offset(d.dx + (0.5 - nc.dx), d.dy);
          gx = 0.5;
        }
        if ((nc.dy - 0.5).abs() < 0.012) {
          d = Offset(d.dx, d.dy + (0.5 - nc.dy));
          gy = 0.5;
        }
        _guides = [gx, gy];
      }
""", """      final gb = _selBox();
      if (gb != null) {
        _alignCache ??= _otherBoxes();
        final sb = gb.shift(d);
        final xs = <double>[0.5];
        final ys = <double>[0.5];
        for (final r in _alignCache!) {
          xs..add(r.left)..add(r.center.dx)..add(r.right);
          ys..add(r.top)..add(r.center.dy)..add(r.bottom);
        }
        var bx = 0.012;
        var by = 0.012;
        var gx = -1.0;
        var gy = -1.0;
        var ox = 0.0;
        var oy = 0.0;
        for (final t in xs) {
          for (final m in [sb.left, sb.center.dx, sb.right]) {
            final df = t - m;
            if (df.abs() < bx) {
              bx = df.abs();
              ox = df;
              gx = t;
            }
          }
        }
        for (final t in ys) {
          for (final m in [sb.top, sb.center.dy, sb.bottom]) {
            final df = t - m;
            if (df.abs() < by) {
              by = df.abs();
              oy = df;
              gy = t;
            }
          }
        }
        if (gx >= 0) d = Offset(d.dx + ox, d.dy);
        if (gy >= 0) d = Offset(d.dx, d.dy + oy);
        _guides = [gx, gy];
      }
""")
rep("    _hMode = 0;\n    _guides = [];\n", "    _hMode = 0;\n    _guides = [];\n    _alignCache = null;\n")

# ---- yuzen cetvel: dokunma / hareket / birakma
rep("    if (_aux == 1 && _selPinchDown(e, pn, size)) return;\n", """    if (_ruler && _aux == 0 && _drawing && _tool != _Tool.eraser && _ptr == null && size.width > 0) {
      final z = _rulerZone(pn, e.localPosition, size);
      if (z != 0) {
        _rulerMode = z;
        _rulerPtr = e.pointer;
        _rulerLast = e.localPosition;
        HapticFeedback.selectionClick();
        return;
      }
    }
    if (_aux == 1 && _selPinchDown(e, pn, size)) return;
""")
rep("  void _pMove(PointerMoveEvent e, Size size) {\n", "  void _pMove(PointerMoveEvent e, Size size) {\n    if (_rulerMove(e, size)) return;\n")
rep("  Future<void> _pUp0(PointerUpEvent e) async {\n", "  Future<void> _pUp0(PointerUpEvent e) async {\n    if (_rulerPtr != null && e.pointer == _rulerPtr) {\n      _rulerPtr = null;\n      _rulerMode = 0;\n      return;\n    }\n")
rep("  void _pCancel(PointerCancelEvent e) {\n", "  void _pCancel(PointerCancelEvent e) {\n    if (_rulerPtr != null && e.pointer == _rulerPtr) {\n      _rulerPtr = null;\n      _rulerMode = 0;\n      return;\n    }\n")
rep("""          if (_ruler && s.kind == 0 && s.pts.length > 1) {
            final rEnd = _rulerEnd(pn, s.pts.first, s.pts.last);
            fin = _BStroke([s.pts.first, rEnd], s.color, s.widthFrac, 0)..sh = s.sh;
            _rulerMsg(pn, s.pts.first, rEnd);
          }
""", """          if (_ruler && s.kind == 0 && s.pts.length > 1) {
            final sn = _rulerSnap(pn, s.pts.first, s.pts.last);
            if (sn != null) {
              fin = _BStroke([sn.$1, sn.$2], s.color, s.widthFrac, 0)..sh = s.sh;
              _rulerMsg(pn, sn.$1, sn.$2);
            } else {
              final rEnd = _rulerEnd(pn, s.pts.first, s.pts.last);
              fin = _BStroke([s.pts.first, rEnd], s.color, s.widthFrac, 0)..sh = s.sh;
              _rulerMsg(pn, s.pts.first, rEnd);
            }
          }
""")
rep("          _rulerUnit = (int.tryParse(n.substring(12)) ?? 0).clamp(0, 1).toInt();\n", "          _rulerUnit = (int.tryParse(n.substring(12)) ?? 0).clamp(0, 1).toInt();\n          _tick.value++;\n")
rep("                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),\n", """                CustomPaint(painter: _SelPainter(() => _auxPaint(pn), _tick)),
                CustomPaint(
                  painter: _RulerPainter(
                    () => (_ruler && _page.value == pn) ? [_rulerCx, _rulerCy, _rulerRot, _rulerUnit.toDouble(), (_pageSz[pn] ?? const Size(595, 842)).width] : null,
                    _tick,
                  ),
                ),
""")

# ---- PDF'e islerken fosforlu hep yazinin arkasinda
rep("      final out = await _burn(widget.file.path, inks, txts, reds);",
    "      final inksOrd = [...inks.where((d) => d.$5 % 10 == 1), ...inks.where((d) => d.$5 % 10 != 1)];\n      final out = await _burn(widget.file.path, inksOrd, txts, reds);")

# ---- yüzen çubuk: Ogelerim / ekran görüntüsü yardımcıları
rep("            b(Icons.flip_to_front, 'Öne getir', () => _zSel(true)),\n            b(Icons.flip_to_back, 'Arkaya gönder', () => _zSel(false)),\n",
    "")
rep("            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),\n            b(Icons.check, 'Bitti', () {",
    "            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),\n            b(Icons.more_horiz, 'Daha fazla', _selMore),\n            b(Icons.check, 'Bitti', () {")
rep("        if (_clip.isNotEmpty) children.add(chip('Yapıştır', _pasteClip, Icons.paste));\n",
    "        children.add(chip('Öğelerim', _elemSheet, Icons.widgets_outlined));\n        if (_clip.isNotEmpty) children.add(chip('Yapıştır', _pasteClip, Icons.paste));\n")

rep("  void _copyClip() {\n", r"""  // ---- Ogeler / ekran goruntusu / hizalama / cetvel ----

  List<Rect> _otherBoxes() {
    final out = <Rect>[];
    for (final it in _items[_selPage] ?? const <_Item>[]) {
      if (_sel.contains(it)) continue;
      if (it is _BStroke && it.pts.isNotEmpty) {
        var l = it.pts.first.dx, t = it.pts.first.dy, r = l, b = t;
        for (final p in it.pts) {
          l = math.min(l, p.dx);
          t = math.min(t, p.dy);
          r = math.max(r, p.dx);
          b = math.max(b, p.dy);
        }
        out.add(Rect.fromLTRB(l, t, r, b));
      } else if (it is _BText) {
        out.add(it.rect);
      }
    }
    return out;
  }

  _Item _shiftItem(_Item it, Offset d) {
    if (it is _BStroke) {
      return _BStroke(it.pts.map((q) => q + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev;
    }
    if (it is _BText) return _BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font);
    return it;
  }

  void _selMore() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flip_to_front),
              title: const Text('Öne getir'),
              onTap: () {
                Navigator.pop(ctx);
                _zSel(true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.flip_to_back),
              title: const Text('Arkaya gönder'),
              onTap: () {
                Navigator.pop(ctx);
                _zSel(false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.crop_free),
              title: const Text('Ekran görüntüsü'),
              onTap: () {
                Navigator.pop(ctx);
                _shotSel();
              },
            ),
            ListTile(
              leading: const Icon(Icons.widgets_outlined),
              title: const Text('Öğe olarak kaydet'),
              onTap: () {
                Navigator.pop(ctx);
                _saveElem();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shotSel() async {
    final box = _selBox();
    if (box == null) return;
    final pn = _selPage;
    try {
      final bytes = await widget.file.readAsBytes();
      ui.Image? img;
      await for (final pg in Printing.raster(bytes, pages: [pn - 1], dpi: 170.0)) {
        final codec = await ui.instantiateImageCodec(await pg.toPng());
        img = (await codec.getNextFrame()).image;
        break;
      }
      if (img == null) {
        _snack('Sayfa görüntüsü alınamadı.');
        return;
      }
      final w = img.width.toDouble();
      final h = img.height.toDouble();
      final l = (box.left - 0.012).clamp(0.0, 1.0).toDouble();
      final t = (box.top - 0.012).clamp(0.0, 1.0).toDouble();
      final r = (box.right + 0.012).clamp(0.0, 1.0).toDouble();
      final b = (box.bottom + 0.012).clamp(0.0, 1.0).toDouble();
      final cw = math.max(8, ((r - l) * w).ceil());
      final ch = math.max(8, ((b - t) * h).ceil());
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.translate(-l * w, -t * h);
      c.drawImage(img, Offset.zero, Paint());
      _BInkPainter(List<_Item>.from(_items[pn] ?? const <_Item>[]), _ver).paint(c, Size(w, h));
      final out = await rec.endRecording().toImage(cw, ch);
      final bd = await out.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      out.dispose();
      if (bd == null) {
        _snack('Görüntü oluşturulamadı.');
        return;
      }
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/ekran_goruntusu_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(bd.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Ekran görüntüsü'));
    } catch (e) {
      _snack('Ekran görüntüsü alınamadı: $e');
    }
  }

  Future<File> _elemFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/elements.json');
  }

  Future<List<Map<String, dynamic>>> _elemLoad() async {
    try {
      final f = await _elemFile();
      if (!await f.exists()) return [];
      final m = jsonDecode(await f.readAsString());
      if (m is List) return [for (final e in m) if (e is Map) Map<String, dynamic>.from(e)];
    } catch (_) {}
    return [];
  }

  Future<void> _elemSave(List<Map<String, dynamic>> all) async {
    try {
      await (await _elemFile()).writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<void> _saveElem() async {
    final box = _selBox();
    final list = _items[_selPage];
    if (box == null || list == null || _sel.isEmpty) return;
    final d = Offset(-box.left, -box.top);
    final js = <Map<String, dynamic>>[];
    for (final it in list) {
      if (!_sel.contains(it)) continue;
      final j = _inkJson(_shiftItem(it, d));
      if (j != null) js.add(j);
    }
    if (js.isEmpty) return;
    final all = await _elemLoad();
    all.add({'n': 'Öğe ${all.length + 1}', 'w': box.width, 'h': box.height, 'i': js});
    await _elemSave(all);
    _snack('Öğelerim\'e kaydedildi.');
  }

  void _insertElem(Map<String, dynamic> e) {
    final w = (e['w'] as num).toDouble();
    final h = (e['h'] as num).toDouble();
    final d = Offset(math.max(0.0, 0.5 - w / 2), math.max(0.0, 0.5 - h / 2));
    final add = <_Item>[];
    for (final j in (e['i'] as List)) {
      final it = _inkFromJson(j);
      if (it != null) add.add(_shiftItem(it, d));
    }
    if (add.isEmpty) return;
    final pn = _page.value;
    _pushHist();
    _items.putIfAbsent(pn, () => []).addAll(add);
    setState(() {
      _aux = 1;
      _selPage = pn;
      _nav = false;
      _sel
        ..clear()
        ..addAll(add);
      _ver++;
    });
    _tick.value++;
  }

  Future<void> _elemSheet() async {
    final all = await _elemLoad();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.55,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Align(alignment: Alignment.centerLeft, child: Text('Öğelerim', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                ),
                Expanded(
                  child: all.isEmpty
                      ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('Henüz öğe yok. Bir şeyi seçip ⋯ menüsünden "Öğe olarak kaydet" de.', textAlign: TextAlign.center)))
                      : ListView(
                          children: [
                            for (var i = 0; i < all.length; i++)
                              ListTile(
                                leading: SizedBox(width: 56, height: 56, child: _elemPreview(all[i])),
                                title: Text('${all[i]['n']}'),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _insertElem(all[i]);
                                },
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () async {
                                    all.removeAt(i);
                                    await _elemSave(all);
                                    setS(() {});
                                  },
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _elemPreview(Map<String, dynamic> e) {
    final its = <_Item>[];
    for (final j in (e['i'] as List)) {
      final it = _inkFromJson(j);
      if (it != null) its.add(it);
    }
    final w = ((e['w'] as num).toDouble() * 595).clamp(8.0, 595.0).toDouble();
    final h = ((e['h'] as num).toDouble() * 842).clamp(8.0, 842.0).toDouble();
    return ClipRect(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: w,
          height: h,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 595,
            maxWidth: 595,
            minHeight: 842,
            maxHeight: 842,
            child: CustomPaint(size: const Size(595, 842), painter: _BInkPainter(its, 0)),
          ),
        ),
      ),
    );
  }

  int _rulerZone(int pn, Offset local, Size size) {
    if (!_ruler || _page.value != pn) return 0;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final k = sz.width / size.width;
    final c = Offset(_rulerCx * sz.width, _rulerCy * sz.height);
    final d = Offset(local.dx * k, local.dy * k) - c;
    final a = d.dx * math.cos(_rulerRot) + d.dy * math.sin(_rulerRot);
    final b = -d.dx * math.sin(_rulerRot) + d.dy * math.cos(_rulerRot);
    final len = sz.width * 0.78;
    final th = sz.width * 0.085;
    if (a.abs() > len / 2 || b.abs() > th / 2) return 0;
    return a > len / 2 - th * 1.1 ? 2 : 1;
  }

  bool _rulerMove(PointerMoveEvent e, Size size) {
    if (_rulerMode == 0 || e.pointer != _rulerPtr || size.width <= 0) return false;
    if (_rulerMode == 1) {
      final dl = e.localPosition - _rulerLast;
      _rulerCx = (_rulerCx + dl.dx / size.width).clamp(0.0, 1.0).toDouble();
      _rulerCy = (_rulerCy + dl.dy / size.height).clamp(0.0, 1.0).toDouble();
    } else {
      final c = Offset(_rulerCx * size.width, _rulerCy * size.height);
      final v = e.localPosition - c;
      var ang = math.atan2(v.dy, v.dx);
      for (final dg in const [0, 45, 90, 135, 180, -45, -90, -135, -180]) {
        final r = dg * math.pi / 180.0;
        if ((ang - r).abs() < 0.05) ang = r;
      }
      _rulerRot = ang;
    }
    _rulerLast = e.localPosition;
    _tick.value++;
    return true;
  }

  (Offset, Offset)? _rulerSnap(int pn, Offset a, Offset b) {
    if (!_ruler || _page.value != pn) return null;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final c = Offset(_rulerCx * sz.width, _rulerCy * sz.height);
    final ca = math.cos(_rulerRot);
    final sa = math.sin(_rulerRot);
    Offset loc(Offset n) {
      final d = Offset(n.dx * sz.width, n.dy * sz.height) - c;
      return Offset(d.dx * ca + d.dy * sa, -d.dx * sa + d.dy * ca);
    }

    final len = sz.width * 0.78;
    final th = sz.width * 0.085;
    final la = loc(a);
    final lb = loc(b);
    if (la.dx.abs() > len / 2 + 24 || la.dy.abs() > th / 2 + 40) return null;
    final edge = la.dy >= 0 ? th / 2 : -th / 2;
    Offset back(double x) {
      final lx = x.clamp(-len / 2, len / 2).toDouble();
      final px = c.dx + lx * ca - edge * sa;
      final py = c.dy + lx * sa + edge * ca;
      return Offset(px / sz.width, py / sz.height);
    }

    final p1 = back(la.dx);
    final p2 = back(lb.dx);
    if ((p1 - p2).distance < 0.0005) return null;
    return (p1, p2);
  }

  void _copyClip() {
""")

# ---- cetvel boyayicisi (ust duzey sinif)
rep("class _SelPainter extends CustomPainter {", r"""class _RulerPainter extends CustomPainter {
  final List<double>? Function() get; // cx, cy, aci, birim(0 cm,1 inc), sayfa genisligi (pt)
  _RulerPainter(this.get, Listenable repaint) : super(repaint: repaint);

  void _txt(Canvas c, String t, Offset at, double fs, Color col) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: TextStyle(fontSize: fs, color: col, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, at - Offset(tp.width / 2, 0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = get();
    if (v == null) return;
    final len = size.width * 0.78;
    final th = size.width * 0.085;
    final k = size.width / v[4];
    canvas.save();
    canvas.translate(v[0] * size.width, v[1] * size.height);
    canvas.rotate(v[2]);
    final body = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: len, height: th), const Radius.circular(8));
    canvas.drawRRect(body, Paint()..color = const Color(0xC8F5F5F5));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF9E9E9E),
    );
    final cm = v[3] < 0.5;
    final step = (cm ? 72 / 2.54 / 2 : 72 / 8) * k;
    final per = cm ? 2 : 8;
    final tick = Paint()
      ..strokeWidth = 1
      ..color = const Color(0xFF424242);
    var i = 0;
    for (var x = -len / 2 + 6; x <= len / 2 - th * 1.2; x += step, i++) {
      final major = i % per == 0;
      final mid = !cm && i % 4 == 0;
      final tl = th * (major ? 0.38 : (mid ? 0.28 : 0.17));
      canvas.drawLine(Offset(x, -th / 2), Offset(x, -th / 2 + tl), tick);
      if (major) _txt(canvas, '${i ~/ per}', Offset(x, -th / 2 + tl + 1), 9, const Color(0xFF424242));
    }
    var deg = (v[2] * 180 / math.pi) % 180;
    if (deg < 0) deg += 180;
    _txt(canvas, '${deg.round()}°', Offset(-len / 2 + 22, th / 2 - 15), 10, const Color(0xFF616161));
    final hc = Offset(len / 2 - th * 0.55, 0);
    canvas.drawCircle(hc, th * 0.3, Paint()..color = const Color(0xFF305BEA));
    canvas.drawCircle(
      hc,
      th * 0.3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _SelPainter extends CustomPainter {""")

if not ok:
    print('HATA: dosya yazilmadi')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK')

