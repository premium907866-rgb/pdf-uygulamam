part of 'word_view.dart';

// Arama, degistirme ve belgede gezinme.

extension _WordFind on _WordViewScreenState {
  void _toggleFind() {
    setState(() {
      _finding = !_finding;
      if (!_finding) {
        _q = '';
        _matches.clear();
        _pm.clear();
        _replOn = false;
      }
    });
  }

  void _collect(_Block b, int top) {
    if (b is _Para) {
      final t = _fold(b.text);
      var k = t.indexOf(_q);
      while (k >= 0) {
        _matches.add(_M(b, k, top));
        (_pm[b] ??= <int>[]).add(k);
        k = t.indexOf(_q, k + _q.length);
      }
      for (final e in b.extra) {
        _collect(e, top);
      }
    } else if (b is _Tbl) {
      for (final r in b.rows) {
        for (final cl in r.cells) {
          for (final x in cl.blocks) {
            _collect(x, top);
          }
        }
      }
    }
  }

  void _doFind(String v) {
    _matches.clear();
    _pm.clear();
    _cur = 0;
    _q = _fold(v);
    final doc = _doc;
    if (doc != null && _q.isNotEmpty) {
      for (var i = 0; i < doc.blocks.length; i++) {
        _collect(doc.blocks[i], i);
      }
    }
    setState(() {});
    if (_matches.isNotEmpty) _goto(0);
  }

  void _goto(int i) {
    if (_matches.isEmpty) return;
    final n = _matches.length;
    _cur = ((i % n) + n) % n;
    final m = _matches[_cur];
    _jump(m.top, m.p);
  }

  void _jump(int top, _Para target) {
    final doc = _doc;
    if (doc == null) return;
    setState(() => _keyPara = target);
    if (_sc.hasClients) {
      var est = 0.0;
      for (var k = 0; k < top && k < doc.blocks.length; k++) {
        est += _estH(doc.blocks[k], _lastW, _lastPx);
      }
      final mx = _sc.position.maxScrollExtent;
      _sc.jumpTo((est - 80).clamp(0.0, mx).toDouble());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _matchKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.3);
    });
  }

  void _replaceCur() {
    if (_matches.isEmpty) return;
    final old = _cur;
    final m = _matches[_cur];
    final p = m.p;
    if (!_canEdit(p)) {
      _snack('Bu paragraf değiştirilemez (resim veya izlenen değişiklik içeriyor).');
      return;
    }
    final t = p.text;
    final nt = t.substring(0, m.start) + _replC.text + t.substring(m.start + _q.length);
    final before = _buildBytes();
    final wasDirty = _dirty;
    final rev = _rev;
    _setText(p, nt);
    _finishChange(before, wasDirty, rev);
    if (_matches.isNotEmpty) _goto(math.min(old, _matches.length - 1));
  }

  void _replaceAll() {
    if (_matches.isEmpty) return;
    final ps = <_Para>[];
    for (final m in _matches) {
      if (!ps.contains(m.p)) ps.add(m.p);
    }
    var done = 0;
    var skipped = 0;
    final before = _buildBytes();
    final wasDirty = _dirty;
    final rev = _rev;
    for (final p in ps) {
      final starts = _pm[p];
      if (starts == null) continue;
      if (!_canEdit(p)) {
        skipped++;
        continue;
      }
      var t = p.text;
      for (final st in starts.reversed) {
        t = t.substring(0, st) + _replC.text + t.substring(st + _q.length);
        done++;
      }
      _setText(p, t);
    }
    _finishChange(before, wasDirty, rev);
    _snack(skipped == 0 ? '$done değişiklik yapıldı.' : '$done değişiklik yapıldı, $skipped paragraf atlandı.');
  }

  Widget _findBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(bottom: BorderSide(color: AppTheme.line(context))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _findC,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Belgede ara',
                    isDense: true,
                    border: InputBorder.none,
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                  onChanged: _doFind,
                  onSubmitted: (_) => _goto(_cur + 1),
                ),
              ),
              Text(_matches.isEmpty ? '0/0' : '${_cur + 1}/${_matches.length}', style: TextStyle(color: AppTheme.sub(context))),
              IconButton(icon: const Icon(Icons.keyboard_arrow_up_rounded), onPressed: () => _goto(_cur - 1)),
              IconButton(icon: const Icon(Icons.keyboard_arrow_down_rounded), onPressed: () => _goto(_cur + 1)),
              IconButton(
                icon: Icon(Icons.find_replace_rounded, color: _replOn ? AppTheme.accent(context) : null),
                tooltip: 'Değiştir',
                onPressed: () => setState(() => _replOn = !_replOn),
              ),
              IconButton(icon: const Icon(Icons.close_rounded), onPressed: _toggleFind),
            ],
          ),
          if (_replOn)
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _replC,
                    decoration: const InputDecoration(
                      hintText: 'Şuyla değiştir',
                      isDense: true,
                      border: InputBorder.none,
                      prefixIcon: Icon(Icons.edit_outlined),
                    ),
                  ),
                ),
                TextButton(onPressed: _replaceCur, child: const Text('Değiştir')),
                TextButton(onPressed: _replaceAll, child: const Text('Tümü')),
              ],
            ),
        ],
      ),
    );
  }
}
