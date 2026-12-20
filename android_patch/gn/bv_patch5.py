import sys
bv = open(sys.argv[1], encoding='utf-8').read()
pm = open(sys.argv[3], encoding='utf-8').read()
ok = True


def rep(s, a, b, n=1):
    global ok
    c = s.count(a)
    if c != n:
        print('BULUNAMADI', c, a[:70].replace('\n', ' '))
        ok = False
        return s
    return s.replace(a, b)


bv = rep(bv, "  bool _zoomOn = false;\n", """  bool _zoomOn = false;
  bool _hideInk = false;
  bool _snapHl = true;
  final Set<_Item> _locked = Set<_Item>.identity();
""")
bv = rep(bv, "_BInkPainter(items, _ver)", "_BInkPainter(_hideInk ? const <_Item>[] : items, _hideInk ? -1 : _ver)", 2)
bv = rep(bv, "    bool hits(_Item it) {\n      if (it is! _BStroke) return false;\n", "    bool hits(_Item it) {\n      if (it is! _BStroke) return false;\n      if (_locked.contains(it)) return false;\n")
bv = rep(bv, "    for (final it in list) {\n      if (it is _BStroke) {\n        if ((_selKinds & 1) == 0) continue;\n", "    for (final it in list) {\n      if (_locked.contains(it)) continue;\n      if (it is _BStroke) {\n        if ((_selKinds & 1) == 0) continue;\n")
bv = rep(bv, "          if (_dropOnPostIt(pn, fin)) {\n", """          if (_snapHl && fin.kind == 1 && fin.pts.length > 1) {
            final snapped = await _snapHighlight(pn, fin);
            if (snapped != null && snapped.isNotEmpty) {
              _pushHist();
              _items.putIfAbsent(pn, () => []).addAll(snapped);
              _tick.value++;
              if (mounted) setState(() => _ver++);
              return;
            }
          }
          if (_dropOnPostIt(pn, fin)) {
""")
bv = rep(bv, "  bool _eraseOk(_Item it) {\n", """  // Fosforlu: sürükleme kelimelere yapışır (satır başına bir şerit). Metin yoksa serbest kalır.
  Future<List<_BStroke>?> _snapHighlight(int pn, _BStroke s) async {
    final words = await _wordsFor(pn);
    if (words.isEmpty) return null;
    final sz = _pageSz[pn] ?? const Size(595, 842);
    final dense = <Offset>[];
    for (var i = 0; i < s.pts.length - 1; i++) {
      final a = s.pts[i];
      final b = s.pts[i + 1];
      final n = math.max(1, ((b - a).distance / 0.004).ceil());
      for (var j = 0; j < n; j++) {
        dense.add(Offset.lerp(a, b, j / n)!);
      }
    }
    dense.add(s.pts.last);
    final hit = <_Wd>[];
    for (final w in words) {
      final my = math.min(0.006, (w.b - w.t) * 0.25);
      final r = Rect.fromLTRB(w.l - 0.004, w.t - my, w.r + 0.004, w.b + my);
      for (final p in dense) {
        if (r.contains(p)) {
          hit.add(w);
          break;
        }
      }
    }
    if (hit.isEmpty) return null;
    final byLine = <int, List<_Wd>>{};
    for (final w in hit) {
      byLine.putIfAbsent(w.line, () => []).add(w);
    }
    final out = <_BStroke>[];
    for (final ws in byLine.values) {
      var l = ws.first.l;
      var r = ws.first.r;
      var t = ws.first.t;
      var b = ws.first.b;
      for (final w in ws) {
        l = math.min(l, w.l);
        r = math.max(r, w.r);
        t = math.min(t, w.t);
        b = math.max(b, w.b);
      }
      final my = (t + b) / 2;
      final wf = ((b - t) * sz.height / sz.width) * 1.05;
      out.add(_BStroke([Offset(l, my), Offset(r, my)], s.color, wf, 1)..opt = 0);
    }
    return out;
  }

  // Vurgulanan metinleri Markdown olarak paylaşır (kaydedilmiş ve kaydedilmemiş vurgular).
  Future<void> _exportHighlights() async {
    try {
      Map<int, List<_Item>>? src;
      if (_items.values.any((l) => l.any((e) => e is _BStroke && e.kind == 1))) {
        src = _items;
      } else {
        src = await _inkSideLoad(widget.file.path);
      }
      if (src == null) {
        _snack('Dışa aktarılacak vurgu yok.');
        return;
      }
      final pages = src.keys.toList()..sort();
      final sb = StringBuffer('# ${widget.title}\\n\\n');
      var total = 0;
      for (final pn in pages) {
        final hls = (src[pn] ?? const <_Item>[]).whereType<_BStroke>().where((e) => e.kind == 1).toList();
        if (hls.isEmpty) continue;
        final words = await _wordsFor(pn);
        final sz = _pageSz[pn] ?? const Size(595, 842);
        final lines = <String>[];
        for (final h in hls) {
          var x0 = h.pts.first.dx;
          var x1 = x0;
          var y0 = h.pts.first.dy;
          var y1 = y0;
          for (final o in h.pts) {
            x0 = math.min(x0, o.dx);
            x1 = math.max(x1, o.dx);
            y0 = math.min(y0, o.dy);
            y1 = math.max(y1, o.dy);
          }
          final hy = h.widthFrac * sz.width / sz.height / 2;
          final box = Rect.fromLTRB(x0 - 0.002, y0 - hy, x1 + 0.002, y1 + hy);
          final ws = words.where((w) => box.contains(Offset((w.l + w.r) / 2, (w.t + w.b) / 2))).toList()
            ..sort((a, b) => a.line != b.line ? a.line.compareTo(b.line) : a.l.compareTo(b.l));
          final text = ws.map((w) => w.text).join(' ').trim();
          if (text.isNotEmpty && !lines.contains(text)) lines.add(text);
        }
        if (lines.isEmpty) continue;
        sb.write('## Sayfa $pn\\n\\n');
        for (final t in lines) {
          sb.write('- $t\\n');
          total++;
        }
        sb.write('\\n');
      }
      if (total == 0) {
        _snack('Vurgulanan metin bulunamadı (taramalı sayfalarda metin okunamaz).');
        return;
      }
      final stem = widget.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
      final f = File('${Directory.systemTemp.path}/Vurgular_$stem.md');
      await f.writeAsString(sb.toString());
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: 'Vurgular'));
    } catch (e) {
      _snack('Dışa aktarılamadı: $e');
    }
  }

  bool _eraseOk(_Item it) {
    if (_locked.contains(it)) return false;
""")
bv = rep(bv, "        ('delete', Icons.delete_outline_rounded, 'Bu Sayfayı Sil', () => _menu('delete')),\n", """        ('exporthl', Icons.format_quote_rounded, 'Vurguları dışa aktar (.md)', _exportHighlights),
        ('snaphl', Icons.text_fields_rounded, _snapHl ? 'Fosforlu kelimeye yapışmasın' : 'Fosforlu kelimeye yapışsın', () {
          setState(() => _snapHl = !_snapHl);
          _snack(_snapHl ? 'Fosforlu kelimelere yapışır.' : 'Fosforlu serbest çizer.');
        }),
        ('hideink', _hideInk ? Icons.visibility_outlined : Icons.visibility_off_outlined, _hideInk ? 'Çizimleri göster' : 'Çizimleri gizle', () {
          setState(() {
            _hideInk = !_hideInk;
            _nav = _hideInk && _tool != _Tool.off;
            _ver++;
          });
          _tick.value++;
          _snack(_hideInk ? 'Çizimler gizlendi (dosyaya dokunulmaz).' : 'Çizimler gösteriliyor.');
        }),
        ('inklock', _locked.isEmpty ? Icons.lock_outline_rounded : Icons.lock_open_rounded, _locked.isEmpty ? 'Mevcut çizimleri kilitle' : 'Çizim kilidini aç', () {
          if (_locked.isEmpty) {
            for (final l in _items.values) {
              _locked.addAll(l);
            }
            _snack(_locked.isEmpty ? 'Kilitlenecek çizim yok.' : 'Mevcut çizimler kilitlendi: silinmez, seçilip taşınmaz.');
          } else {
            _locked.clear();
            _snack('Kilit açıldı.');
          }
          setState(() {});
        }),
        ('delete', Icons.delete_outline_rounded, 'Bu Sayfayı Sil', () => _menu('delete')),
""")
bv = rep(bv, "['share', 'saveas', 'print'], Icons.ios_share_rounded)", "['share', 'saveas', 'print', 'exporthl'], Icons.ios_share_rounded)")
bv = rep(bv, "['zoomwin', 'stylusonly'], Icons.visibility_outlined)", "['zoomwin', 'stylusonly', 'snaphl', 'hideink', 'inklock'], Icons.visibility_outlined)")
pm = rep(pm, "  'kaydir', 'postit', 'laser', 'tape',\n};", "  'kaydir', 'postit', 'laser', 'tape',\n  'exporthl', 'snaphl', 'hideink', 'inklock',\n};")
if not ok:
    print('HATA')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(bv)
open(sys.argv[4], 'w', encoding='utf-8').write(pm)
print('OK')
