part of 'word_view.dart';

// Arama ve belgede gezinme.

extension _WordFind on _WordViewScreenState {
  void _toggleFind() {
    setState(() {
      _finding = !_finding;
      if (!_finding) {
        _q = '';
        _matches.clear();
        _pm.clear();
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
              IconButton(icon: const Icon(Icons.close_rounded), onPressed: _toggleFind),
            ],
          ),
        ],
      ),
    );
  }
}
