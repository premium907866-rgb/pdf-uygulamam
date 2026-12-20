import sys
f = sys.argv[1]
s = open(f, encoding='utf-8').read()
cut = s.rfind('successfully downloaded')
if cut > 0:
    s = s[:cut].rstrip() + '\n'
ok = True


def rep(a, b, n=1):
    global s, ok
    c = s.count(a)
    if c != n:
        print('BULUNAMADI', c, a[:90].replace('\n', '|'))
        ok = False
        return
    s = s.replace(a, b)


def slice_rep(a, b, new):
    global s, ok
    if s.count(a) != 1 or s.count(b) != 1:
        print('BULUNAMADI ARALIK', s.count(a), s.count(b), a[:60].replace('\n', '|'))
        ok = False
        return
    i = s.index(a)
    j = s.index(b, i) + len(b)
    s = s[:i] + new + s[j:]


# ---------- 0) mevcut kopyalama noktalarina yeni alanlar ----------
rep("..pen = it.pen..opt = it.opt", "..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev", 5)
rep("..pen = cur.pen..opt = cur.opt", "..pen = cur.pen..opt = cur.opt..sh = cur.sh..fill = cur.fill..rev = cur.rev")
rep("..pen = s.pen..opt = s.opt;", "..pen = s.pen..opt = s.opt..sh = s.sh;")

# ---------- 1) _BStroke alanlari + json ----------
rep("  _BStroke(this.pts, this.color, this.widthFrac, this.kind);\n",
    "  int sh = 5; // dolma kalem uc keskinligi 0..10\n  bool fill = false; // kapali sekil dolgusu\n  bool rev = false; // bant (kind 3): acik = alti gorunur\n  _BStroke(this.pts, this.color, this.widthFrac, this.kind);\n")
rep("if (it.pen != 0) 'pn': it.pen, if (it.opt != 0) 'ds': it.opt};",
    "if (it.pen != 0) 'pn': it.pen, if (it.opt != 0) 'ds': it.opt, if (it.sh != 5) 'sh': it.sh, if (it.fill) 'fl': 1, if (it.rev) 'rv': 1};")
rep("..pen = ((j['pn'] as num?)?.toInt() ?? 0)..opt = ((j['ds'] as num?)?.toInt() ?? 0);",
    "..pen = ((j['pn'] as num?)?.toInt() ?? 0)..opt = ((j['ds'] as num?)?.toInt() ?? 0)..sh = ((j['sh'] as num?)?.toInt() ?? 5)..fill = j['fl'] == 1..rev = j['rv'] == 1;")

# ---------- 2) kalem ucu keskinligi ----------
rep("List<double> _penSegW(List<Offset> p, double w, int pen) {", "List<double> _penSegW(List<Offset> p, double w, int pen, {int sh = 5}) {")
rep("    raw[i] = 1.35 - 0.7 * (len / (w * 4)).clamp(0.0, 1.0).toDouble();",
    "    raw[i] = 1.0 + (sh / 5.0) * (0.35 - 0.7 * (len / (w * 4)).clamp(0.0, 1.0).toDouble());")
rep("      final ws = _penSegW(px, w, s.pen);", "      final ws = _penSegW(px, w, s.pen, sh: s.sh);")
rep("wf * pw, penT);\n            }", "wf * pw, penT, sh: shB);\n            }")

# ---------- 3) boyama: bant acik/kapali, dolgu, fosforlu arkada ----------
rep("void _paintBStroke(Canvas canvas, Size size, _BStroke s) {\n  if (s.pts.isEmpty) return;\n",
    """void _paintBStroke(Canvas canvas, Size size, _BStroke s, {bool flat = false}) {
  if (s.pts.isEmpty) return;
  if (s.kind == 3 && s.rev) {
    final rpath = Path()..moveTo(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
    for (var i = 1; i < s.pts.length; i++) {
      rpath.lineTo(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
    }
    canvas.drawPath(
      rpath,
      Paint()
        ..color = s.color.withValues(alpha: 0.12)
        ..strokeWidth = s.widthFrac * size.width
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    return;
  }
""")
rep("      ? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.35)\n      : (s.kind == 3 ? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.88) : s.color);",
    "      ? (flat ? s.color.withValues(alpha: 1.0) : s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 0.35))\n      : (s.kind == 3 ? s.color.withValues(alpha: s.color.a < 0.999 ? s.color.a : 1.0) : s.color);")
rep("  if (pts.length == 1) {\n    final p = Offset(pts[0].dx * size.width, pts[0].dy * size.height);\n    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = color);",
    """  if (s.fill && s.kind == 0 && pts.length > 2) {
    final fp = Path()..moveTo(pts[0].dx * size.width, pts[0].dy * size.height);
    for (var i = 1; i < pts.length; i++) {
      fp.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
    }
    fp.close();
    canvas.drawPath(fp, Paint()..color = color.withValues(alpha: color.a * 0.25)..style = PaintingStyle.fill);
  }
  if (pts.length == 1) {
    final p = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = color);""")
rep("  void paint(Canvas canvas, Size size) {\n    for (final it in items) {\n      if (it is _BStroke) {\n        _paintBStroke(canvas, size, it);",
    """  void paint(Canvas canvas, Size size) {
    final hls = items.whereType<_BStroke>().where((x) => x.kind == 1).toList();
    if (hls.isNotEmpty) {
      final ha = hls.first.color.a < 0.999 ? hls.first.color.a : 0.35;
      canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: ha));
      for (final h in hls) {
        _paintBStroke(canvas, size, h, flat: true);
      }
      canvas.restore();
    }
    for (final it in items) {
      if (it is _BStroke && it.kind == 1) continue;
      if (it is _BStroke) {
        _paintBStroke(canvas, size, it);""")

# ---------- 4) PDF'e isleme ----------
rep("inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind + (it.kind == 0 ? it.pen * 10 : 0) + it.opt * 100));",
    "if (!(it.kind == 3 && it.rev)) inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind + (it.kind == 0 ? it.pen * 10 : 0) + it.opt * 100 + (it.kind == 0 ? it.sh * 1000 : 0) + (it.fill ? 100000 : 0)));")
rep("          final opt = d.$5 ~/ 100;\n",
    "          final opt = (d.$5 ~/ 100) % 10;\n          final shB = (d.$5 ~/ 1000) % 100;\n          final fillB = (d.$5 ~/ 100000) % 10 == 1;\n")
rep("if (kind == 3) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 0.88);",
    "if (kind == 3) g.setTransparency(((argb >> 24) & 255) < 250 ? ((argb >> 24) & 255) / 255.0 : 1.0);")
rep("          if (kind == 0 && opt != 0 && n >= 2) {\n            for (final sg in _dashSegs(",
    """          if (kind == 0 && fillB && n > 2) {
            final fpts = <Offset>[for (var i = 0; i < n; i++) Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph)];
            final fst = g.save();
            g.setTransparency(0.25);
            g.drawPolygon(fpts, brush: sf.PdfSolidBrush(sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255)));
            g.restore(fst);
          }
          if (kind == 0 && opt != 0 && n >= 2) {
            for (final sg in _dashSegs(""")

# ---------- 5) lazer noktasi ve secim boyama ----------
rep("  final bool laser;\n  final double alpha;\n  _AuxPaint(this.box, this.lasso, [this.laser = false, this.alpha = 1.0]);",
    "  final bool laser;\n  final double alpha;\n  final List<double> guides;\n  _AuxPaint(this.box, this.lasso, [this.laser = false, this.alpha = 1.0, this.guides = const []]);")
rep("      canvas.drawRect(\n        r,\n        Paint()\n          ..style = PaintingStyle.stroke\n          ..strokeWidth = 1.6\n          ..color = const Color(0xFFB388FF),\n      );\n    }\n  }",
    """      canvas.drawRect(
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFFB388FF),
      );
      final hp = Paint()..color = Colors.white;
      final hs = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFB388FF);
      for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
        canvas.drawCircle(c, 7, hp);
        canvas.drawCircle(c, 7, hs);
      }
      final rh = Offset(r.center.dx, r.top - 26);
      canvas.drawLine(Offset(r.center.dx, r.top), rh, hs);
      canvas.drawCircle(rh, 8, hp);
      canvas.drawCircle(rh, 8, hs);
    }
    if (a.guides.length == 2) {
      final gp = Paint()
        ..strokeWidth = 1.2
        ..color = const Color(0xFFFF4081);
      if (a.guides[0] >= 0) {
        for (var y = 0.0; y < size.height; y += 12) {
          canvas.drawLine(Offset(a.guides[0] * size.width, y), Offset(a.guides[0] * size.width, y + 6), gp);
        }
      }
      if (a.guides[1] >= 0) {
        for (var x = 0.0; x < size.width; x += 12) {
          canvas.drawLine(Offset(x, a.guides[1] * size.height), Offset(x + 6, a.guides[1] * size.height), gp);
        }
      }
    }
  }""")

# ---------- 6) durum alanlari ----------
rep("  bool _shapeFix = false;\n  bool _ruler = false;\n",
    """  bool _shapeFix = false;
  bool _ruler = false;
  int _penSharp = 5;
  bool _holdShape = true;
  bool _shapeFill = false;
  bool _hlStraight = false;
  int _hlStab = 0;
  int _eraseKinds = 31; // 1 kalem, 2 fosforlu, 4 bant, 8 alt cizgi, 16 yazi/cikartma
  bool _lassoRect = false;
  int _selKinds = 3; // 1 cizgiler, 2 yazi/cikartma
  bool _laserDot = false;
  int _rulerAngle = -1;
  int _rulerUnit = 0;
  List<_Item> _clip = [];
  List<double> _guides = [];
  int _hMode = 0; // 1 boyutlandir, 2 dondur
  Offset _hLast = Offset.zero;
  Offset _hCenterPx = Offset.zero;
""")

# ---------- 7) secim boyama (dikdortgen + lazer nokta + kilavuz) ----------
rep("""          ? _AuxPaint(null, _lassoPath, true, _ptr == null ? _laserA : 1.0)
          : null;""",
    """          ? _AuxPaint(null, _laserDot ? [_lassoPath!.last, _lassoPath!.last + const Offset(0.0001, 0)] : _lassoPath, true, _ptr == null ? _laserA : 1.0)
          : null;""")
rep("    if (_lassoPath != null && _livePage == pn) return _AuxPaint(null, _lassoPath);",
    "    if (_lassoPath != null && _livePage == pn) return _AuxPaint(null, _lassoRect ? _rectPoly(_lassoPath!) : _lassoPath);")
rep("    if (_sel.isNotEmpty && _selPage == pn) return _AuxPaint(_selBox(), null);",
    "    if (_sel.isNotEmpty && _selPage == pn) return _AuxPaint(_selBox(), null, false, 1.0, _guides);")

# ---------- 8) secim: tutamac, kilavuz, dikdortgen, filtre ----------
rep("""    final box = (_sel.isNotEmpty && _selPage == pn) ? _selBox() : null;
    if (box != null && box.inflate(0.02).contains(n)) {""",
    """    final box = (_sel.isNotEmpty && _selPage == pn) ? _selBox() : null;
    if (box != null) {
      final hm = _handleAt(box, e.localPosition, size);
      if (hm != 0) {
        _hMode = hm;
        _hLast = e.localPosition;
        _hCenterPx = Offset(box.center.dx * size.width, box.center.dy * size.height);
        _selMoved = false;
        return;
      }
    }
    if (box != null && box.inflate(0.02).contains(n)) {""")
rep("""  void _auxMove(PointerMoveEvent e, Size size) {
    final drag = _selDrag;
    if (drag != null) {
      final d = Offset(
        (e.localPosition.dx - drag.dx) / size.width,
        (e.localPosition.dy - drag.dy) / size.height,
      );""",
    """  void _auxMove(PointerMoveEvent e, Size size) {
    if (_hMode != 0) {
      final hc = _hCenterPx;
      final ha = _hLast - hc;
      final hb = e.localPosition - hc;
      if (!_selMoved) {
        _pushHist();
        _selMoved = true;
      }
      if (_hMode == 1) {
        final fct = (hb.distance / math.max(ha.distance, 1.0)).clamp(0.5, 2.0).toDouble();
        _selOp(scale: fct, hist: false);
      } else {
        var da = hb.direction - ha.direction;
        while (da > math.pi) {
          da -= 2 * math.pi;
        }
        while (da < -math.pi) {
          da += 2 * math.pi;
        }
        _selOp(rot: da, hist: false);
      }
      _hLast = e.localPosition;
      return;
    }
    final drag = _selDrag;
    if (drag != null) {
      var d = Offset(
        (e.localPosition.dx - drag.dx) / size.width,
        (e.localPosition.dy - drag.dy) / size.height,
      );
      final gb = _selBox();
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
      }""")
rep("  void _auxUp() {\n    _sp.clear();\n", "  void _auxUp() {\n    _sp.clear();\n    _hMode = 0;\n    _guides = [];\n")
rep("      _selDrag = null;\n      _laserA = 1.0;\n      _laserT?.cancel();\n",
    "      _selDrag = null;\n      _laserA = 1.0;\n      _laserT?.cancel();\n      if (_laserDot) {\n        _lassoPath = null;\n        _tick.value++;\n        return;\n      }\n")
slice_rep("      if (lp.length > 4) {\n        final sz = _pageSz[_selPage] ?? const Size(595, 842);\n        final poly = lp.map(",
          "          _snack('Seçilen çizim yok. Çizimin çevresini tamamen saracak şekilde çiz (kaydedilmemiş çizimler seçilir).');\n        }\n      }\n",
          """      if (lp.length > 4) {
        _sel.addAll(_selectInPoly(_selPage, _lassoRect ? _rectPoly(lp) : lp));
        if (_sel.isEmpty) {
          _snack('Seçilen çizim yok. Çizimin çevresini tamamen saracak şekilde çiz (kaydedilmemiş çizimler seçilir).');
        }
      }
""")

# ---------- 9) yuzen cubuk ----------
rep("    const w = 176.0;\n", "    const w = 336.0;\n")
rep("            b(Icons.copy, 'Kopyala', _copySel),\n",
    "            b(Icons.content_cut, 'Kes', _cutSel),\n            b(Icons.copy, 'Kopyala', _copyClip),\n            b(Icons.control_point_duplicate, 'Çoğalt', _copySel),\n")
rep("            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),\n",
    "            b(Icons.flip_to_front, 'Öne getir', () => _zSel(true)),\n            b(Icons.flip_to_back, 'Arkaya gönder', () => _zSel(false)),\n            b(Icons.delete_outline, 'Sil', _delSel, c: Colors.redAccent),\n")

# ---------- 10) yardimci rows: lazer, secim ayarlari ----------
rep("""      children.add(const Padding(
        padding: EdgeInsets.only(top: 13),
        child: Text('Parmağınla sayfada işaret et; iz yumuşakça kaybolur.', style: TextStyle(fontSize: 12)),
      ));""",
    """      for (final m in const [(false, 'İz'), (true, 'Nokta')]) {
        children.add(Padding(
          padding: const EdgeInsets.only(right: 6),
          child: ChoiceChip(
            label: Text(m.$2, style: const TextStyle(fontSize: 12)),
            visualDensity: VisualDensity.compact,
            selected: _laserDot == m.$1,
            onSelected: (_) => setState(() => _laserDot = m.$1),
          ),
        ));
      }
      children.add(const Padding(
        padding: EdgeInsets.only(top: 13, left: 6),
        child: Text('Parmağınla sayfada işaret et.', style: TextStyle(fontSize: 12)),
      ));""")
rep("""        children.add(const Padding(
          padding: EdgeInsets.only(top: 13),
          child: Text('Çizimin çevresini çizerek seç (kaydedilmemiş çizimler).', style: TextStyle(fontSize: 12)),
        ));""",
    """        for (final m in const [(false, 'Serbest'), (true, 'Dikdörtgen')]) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(m.$2, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              selected: _lassoRect == m.$1,
              onSelected: (_) => setState(() => _lassoRect = m.$1),
            ),
          ));
        }
        for (final m in const [(1, 'Çizgiler'), (2, 'Yazı ve çıkartma')]) {
          children.add(Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              label: Text(m.$2, style: const TextStyle(fontSize: 12)),
              visualDensity: VisualDensity.compact,
              selected: (_selKinds & m.$1) != 0,
              onSelected: (v) => setState(() {
                final nk = v ? (_selKinds | m.$1) : (_selKinds & ~m.$1);
                _selKinds = nk == 0 ? m.$1 : nk;
              }),
            ),
          ));
        }
        if (_clip.isNotEmpty) children.add(chip('Yapıştır', _pasteClip, Icons.paste));""")

# ---------- 11) kalem cizimi: canli golge, bitis ----------
rep("..opt = (kind == 0 ? _lnStyle : (kind == 1 ? _hlTip : 0));",
    "..opt = (kind == 0 ? _lnStyle : (kind == 1 ? _hlTip : 0))..sh = (kind == 0 && _penType == 1 ? _penSharp : 5);")

hold_old = """          if (s.kind == 0 && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);
          }
"""
hold_new = """          if (s.kind == 3 && _tapeToggle(pn, s)) {
            _tick.value++;
            if (mounted) setState(() => _ver++);
            return;
          }
          if (s.kind == 1 && _hlStraight && s.pts.length > 1) {
            fin = _BStroke([s.pts.first, s.pts.last], s.color, s.widthFrac, 1)..opt = s.opt;
          }
          if (s.kind == 1 && identical(fin, s) && _hlStab > 0 && s.pts.length >= 5) {
            var hp = s.pts;
            for (var k = 0; k < _hlStab * 2; k++) {
              final sp = <Offset>[hp.first];
              for (var i = 1; i < hp.length - 1; i++) {
                sp.add((hp[i - 1] + hp[i] * 2.0 + hp[i + 1]) / 4.0);
              }
              sp.add(hp.last);
              hp = sp;
            }
            fin = _BStroke(hp, s.color, s.widthFrac, 1)..opt = s.opt;
          }
          if (s.kind == 0 && _holdShape && !_ruler && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550 && _isLoop(s.pts)) {
            final hit = _selectInPoly(pn, s.pts);
            if (hit.isNotEmpty) {
              setState(() {
                _aux = 1;
                _selPage = pn;
                _nav = false;
                _sel
                  ..clear()
                  ..addAll(hit);
              });
              HapticFeedback.mediumImpact();
              _tick.value++;
              return;
            }
          }
          if (s.kind == 0 && _holdShape && _holdP != null && e.timeStamp.inMilliseconds - _holdT >= 550) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0)..fill = _shapeFill && _closedPts(fx);
          }
"""
rep(hold_old, hold_new)
rep("""          if (_shapeFix && !_ruler && s.kind == 0) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0);
          }""",
    """          if (_shapeFix && !_ruler && s.kind == 0) {
            final fx = ShapeFix.fix(s.pts, _pageSz[pn] ?? const Size(595, 842));
            if (fx != null) fin = _BStroke(fx, s.color, s.widthFrac, 0)..fill = _shapeFill && _closedPts(fx);
          }""")
rep("fin = _BStroke([Offset(s.pts.first.dx, ay), Offset(s.pts.last.dx, ay)], s.color, s.widthFrac, 1);",
    "fin = _BStroke([Offset(s.pts.first.dx, ay), Offset(s.pts.last.dx, ay)], s.color, s.widthFrac, 1)..opt = s.opt;")
rep("            fin = _BStroke([s.pts.first, s.pts.last], s.color, s.widthFrac, 0);\n",
    "            final rEnd = _rulerEnd(pn, s.pts.first, s.pts.last);\n            fin = _BStroke([s.pts.first, rEnd], s.color, s.widthFrac, 0)..sh = s.sh;\n            _rulerMsg(pn, s.pts.first, rEnd);\n")

# ---------- 12) silgi: filtre + hassas ----------
rep("""      if (_eraseMode == 2 && !(it is _BStroke && it.kind == 1)) {
        out.add(it);
        continue;
      }""", """      if (!_eraseOk(it)) {
        out.add(it);
        continue;
      }""")
rep("        if (_eraseMode != 1 || it.kind == 2) {", "        if ((_eraseMode != 1 && _eraseMode != 3) || it.kind == 2) {")
rep("        final anyPt = it.pts.any((pt) => (_px(pt, size) - p).distance < rad);",
    "        final src = _eraseMode == 3 ? _densify(it.pts, size, rad / 3) : it.pts;\n        final anyPt = src.any((pt) => (_px(pt, size) - p).distance < rad);")
rep("        var run = <Offset>[];\n        for (final pt in it.pts) {", "        var run = <Offset>[];\n        for (final pt in src) {")

# ---------- 13) olaylar ----------
rep("        } else if (n.startsWith('SilgiMod:')) {\n          setState(() => _eraseMode = n.endsWith('2') ? 2 : (n.endsWith('1') ? 1 : 0));",
    """        } else if (n.startsWith('SilgiMod:')) {
          setState(() => _eraseMode = (int.tryParse(n.substring(9)) ?? 0).clamp(0, 3).toInt());
        } else if (n.startsWith('SilgiFiltre:')) {
          setState(() => _eraseKinds = (int.tryParse(n.substring(12)) ?? 31).clamp(1, 31).toInt());
        } else if (n.startsWith('Keskinlik:')) {
          setState(() => _penSharp = (int.tryParse(n.substring(10)) ?? 5).clamp(0, 10).toInt());
        } else if (n.startsWith('TutSekil:')) {
          setState(() => _holdShape = n.endsWith('1'));
        } else if (n.startsWith('SekilDolgu:')) {
          setState(() => _shapeFill = n.endsWith('1'));
        } else if (n.startsWith('DuzCizgiFos:')) {
          setState(() => _hlStraight = n.endsWith('1'));
        } else if (n.startsWith('FosSabit:')) {
          setState(() => _hlStab = (int.tryParse(n.substring(9)) ?? 0).clamp(0, 4).toInt());
        } else if (n.startsWith('CetvelAc:')) {
          setState(() => _ruler = n.endsWith('1'));
        } else if (n.startsWith('CetvelAci:')) {
          _rulerAngle = (int.tryParse(n.substring(10)) ?? -1).clamp(-1, 179).toInt();
        } else if (n.startsWith('CetvelBirim:')) {
          _rulerUnit = (int.tryParse(n.substring(12)) ?? 0).clamp(0, 1).toInt();""")
rep("      case 'Kaydır':\n        _toggleNav();\n        break;\n",
    """      case 'Kaydır':
        _toggleNav();
        break;
      case 'Bant':
        _setTool(_Tool.hl);
        setState(() => _tape = true);
        break;
      case 'Lazer':
        _setAux(3);
        break;
      case 'BantTemizle':
        _clearTape();
        break;
""")
rep("    final active = _aux == 1\n        ? 'Seçim'\n        : (_tool == _Tool.hl\n",
    "    final active = _aux == 3 ? 'Lazer' : (_tool == _Tool.hl && _tape) ? 'Bant' : _aux == 1\n        ? 'Seçim'\n        : (_tool == _Tool.hl\n")

# ---------- 14) yeni yardimci yontemler ----------
rep("  void _penEvent(String n) {\n", r"""  bool _eraseOk(_Item it) {
    if (it is _BStroke) {
      final bit = it.kind == 0 ? 1 : (it.kind == 1 ? 2 : (it.kind == 3 ? 4 : 8));
      return (_eraseKinds & bit) != 0;
    }
    return (_eraseKinds & 16) != 0;
  }

  List<Offset> _densify(List<Offset> pts, Size size, double step) {
    if (pts.length < 2 || step <= 0) return pts;
    final out = <Offset>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      final d = (_px(b, size) - _px(a, size)).distance;
      final k = (d / step).floor();
      for (var j = 1; j <= k; j++) {
        out.add(Offset.lerp(a, b, j / (k + 1))!);
      }
      out.add(b);
    }
    return out;
  }

  List<Offset> _rectPoly(List<Offset> lp) {
    var l = lp.first.dx, r = l, t = lp.first.dy, b = t;
    for (final p in lp) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      t = math.min(t, p.dy);
      b = math.max(b, p.dy);
    }
    return [Offset(l, t), Offset(r, t), Offset(r, b), Offset(l, b), Offset(l, t)];
  }

  Set<_Item> _selectInPoly(int pn, List<Offset> lp) {
    final out = <_Item>{};
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final poly = lp.map((p) => Offset(p.dx * sz.width, p.dy * sz.height)).toList();
    final list = _items[pn] ?? const <_Item>[];
    for (final it in list) {
      if (it is _BStroke) {
        if ((_selKinds & 1) == 0) continue;
        var inside = 0;
        for (final p in it.pts) {
          if (_inPoly(Offset(p.dx * sz.width, p.dy * sz.height), poly)) inside++;
        }
        if (inside > 0 && inside * 2 >= it.pts.length) out.add(it);
      } else if (it is _BText) {
        if ((_selKinds & 2) == 0) continue;
        final r = it.rect;
        for (final c in [r.center, r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
          if (_inPoly(Offset(c.dx * sz.width, c.dy * sz.height), poly)) {
            out.add(it);
            break;
          }
        }
      }
    }
    return out;
  }

  bool _isLoop(List<Offset> p) {
    if (p.length < 12) return false;
    var minX = p.first.dx, maxX = minX, minY = p.first.dy, maxY = minY;
    var path = 0.0;
    for (var i = 0; i < p.length; i++) {
      minX = math.min(minX, p[i].dx);
      maxX = math.max(maxX, p[i].dx);
      minY = math.min(minY, p[i].dy);
      maxY = math.max(maxY, p[i].dy);
      if (i > 0) path += (p[i] - p[i - 1]).distance;
    }
    final w = maxX - minX;
    final h = maxY - minY;
    final diag = math.sqrt(w * w + h * h);
    return diag > 0.05 && (p.first - p.last).distance < diag * 0.25 && path > diag * 2.0;
  }

  bool _closedPts(List<Offset> p) => p.length > 3 && (p.first - p.last).distance < 0.02;

  _BStroke _cp(_BStroke it) => _BStroke(it.pts, it.color, it.widthFrac, it.kind)
    ..pen = it.pen
    ..opt = it.opt
    ..sh = it.sh
    ..fill = it.fill
    ..rev = it.rev;

  // Bant: kisa dokunusla bandin alti acilir / kapanir.
  bool _tapeToggle(int pn, _BStroke s) {
    var l = s.pts.first.dx, r = l, t = s.pts.first.dy, b = t;
    for (final p in s.pts) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      t = math.min(t, p.dy);
      b = math.max(b, p.dy);
    }
    if (r - l > 0.015 || b - t > 0.015) return false;
    final list = _items[pn];
    if (list == null) return false;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final pp = Offset(s.pts.first.dx * sz.width, s.pts.first.dy * sz.height);
    for (var i = list.length - 1; i >= 0; i--) {
      final it = list[i];
      if (it is _BStroke && it.kind == 3 && _hit(it, pp, sz, math.max(it.widthFrac * sz.width / 2, 0.02 * sz.width))) {
        _pushHist();
        list[i] = _cp(it)..rev = !it.rev;
        return true;
      }
    }
    return false;
  }

  void _clearTape() {
    final pn = _page.value;
    final list = _items[pn];
    if (list == null || !list.any((it) => it is _BStroke && it.kind == 3)) {
      _snack('Bu sayfada bant yok.');
      return;
    }
    _pushHist();
    list.removeWhere((it) => it is _BStroke && it.kind == 3);
    setState(() => _ver++);
    _tick.value++;
  }

  Offset _rulerEnd(int pn, Offset a, Offset b) {
    if (_rulerAngle < 0) return b;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final v = Offset((b.dx - a.dx) * sz.width, (b.dy - a.dy) * sz.height);
    final ang = _rulerAngle * math.pi / 180.0;
    final dir = Offset(math.cos(ang), -math.sin(ang));
    final len = v.dx * dir.dx + v.dy * dir.dy;
    return Offset(a.dx + dir.dx * len / sz.width, a.dy + dir.dy * len / sz.height);
  }

  void _rulerMsg(int pn, Offset a, Offset b) {
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final pt = Offset((b.dx - a.dx) * sz.width, (b.dy - a.dy) * sz.height).distance;
    final txt = _rulerUnit == 0 ? '${(pt / 72 * 2.54).toStringAsFixed(1)} cm' : '${(pt / 72).toStringAsFixed(2)} inç';
    _snack('Uzunluk: $txt');
  }

  int _handleAt(Rect box, Offset p, Size size) {
    final r = Rect.fromLTRB(box.left * size.width, box.top * size.height, box.right * size.width, box.bottom * size.height).inflate(6);
    for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
      if ((c - p).distance < 24) return 1;
    }
    if ((Offset(r.center.dx, r.top - 26) - p).distance < 26) return 2;
    return 0;
  }

  void _copyClip() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _clip = [for (final it in list) if (_sel.contains(it)) it];
    HapticFeedback.selectionClick();
    _snack('Kopyalandı. Seçim aracında "Yapıştır" ile ekleyebilirsin.');
  }

  void _cutSel() {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _clip = [for (final it in list) if (_sel.contains(it)) it];
    _delSel();
    _snack('Kesildi. Seçim aracında "Yapıştır" ile ekleyebilirsin.');
  }

  void _pasteClip() {
    if (_clip.isEmpty) return;
    final pn = _page.value;
    _pushHist();
    final list = _items.putIfAbsent(pn, () => []);
    const d = Offset(0.03, 0.03);
    final add = <_Item>[];
    for (final it in _clip) {
      if (it is _BStroke) {
        add.add(_cp(it).._shiftSelf(d));
      } else if (it is _BText) {
        add.add(_BText(it.rect.shift(d), it.text, it.color, it.fs, it.cover, it.font));
      }
    }
    list.addAll(add);
    setState(() {
      _selPage = pn;
      _sel
        ..clear()
        ..addAll(add);
      _ver++;
    });
    _tick.value++;
  }

  void _zSel(bool front) {
    final list = _items[_selPage];
    if (list == null || _sel.isEmpty) return;
    _pushHist();
    final picked = [for (final it in list) if (_sel.contains(it)) it];
    final rest = [for (final it in list) if (!_sel.contains(it)) it];
    list
      ..clear()
      ..addAll(front ? [...rest, ...picked] : [...picked, ...rest]);
    setState(() => _ver++);
    _tick.value++;
  }

  void _penEvent(String n) {
""")
# _shiftSelf: _BStroke.pts final -> yeni yontem yerine kopya olustur
s = s.replace("add.add(_cp(it).._shiftSelf(d));", "add.add(_BStroke(it.pts.map((q) => q + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen..opt = it.opt..sh = it.sh..fill = it.fill..rev = it.rev);")

if not ok:
    print('HATA: dosya yazilmadi')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK')

