# Okuyucu: dokunarak cizim/not secip duzenleme + tam ekranda sayfa gostergesi.
# Tolerant: eksik adim varsa dosya degismez.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')

METHODS = '''  bool _selHit = false;
  int _selPtrs = 0;
  Offset? _selDown;
  int _selMs = 0;

  Rect _selRect(Rect r, Size s) => Rect.fromLTRB(
        r.left * s.width,
        r.top * s.height,
        r.right * s.width,
        r.bottom * s.height,
      );

  void _selectAt(int pn, Offset p, Size size) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return;
    final rad = 0.022 * size.width;
    for (var i = list.length - 1; i >= 0; i--) {
      final it = list[i];
      var hit = false;
      if (it is _BStroke) {
        hit = _hit(it, p, size, math.max(rad, it.widthFrac * size.width / 2));
      } else if (it is _BText) {
        hit = _selRect(it.rect, size).inflate(rad * 0.5).contains(p);
      } else if (it is _BRedact) {
        hit = _selRect(it.rect, size).contains(p);
      }
      if (hit) {
        _selHit = true;
        _editItem(pn, it);
        return;
      }
    }
  }

  Future<void> _editItem(int pn, _Item it) async {
    HapticFeedback.selectionClick();
    String label = 'Çizgi';
    if (it is _BText) {
      label = 'Not';
    } else if (it is _BRedact) {
      label = 'Karartma';
    } else if (it is _BStroke) {
      if (it.kind == 1) label = 'Vurgu';
      if (it.kind == 2) label = 'Alt çizgi';
    }
    final isText = it is _BText;
    final isRedact = it is _BRedact;
    final Object? act = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(ctx)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              if (!isRedact)
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final c in _palette)
                      GestureDetector(
                        onTap: () => Navigator.pop(ctx, c),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black12),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (isText)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(ctx, 'edit'),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Düzenle'),
                      ),
                    ),
                  if (isText) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.pop(ctx, 'del'),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Sil'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (act == null || !mounted) return;
    final list = _items[pn];
    if (list == null) return;
    final idx = list.indexOf(it);
    if (idx < 0) return;
    if (act == 'del') {
      _pushHist();
      setState(() {
        list.removeAt(idx);
        _ver++;
      });
      _tick.value++;
      return;
    }
    if (act == 'edit') {
      final cur = list[idx];
      if (cur is! _BText) return;
      final t = await _askText('Notu düzenle', 'Metin', initial: cur.text);
      if (t == null || t.trim().isEmpty || !mounted) return;
      final l2 = _items[pn];
      if (l2 == null) return;
      final i2 = l2.indexOf(cur);
      if (i2 < 0) return;
      final _Item nt = _BText(cur.rect, t.trim(), cur.color, cur.fs, cur.cover, cur.font);
      _pushHist();
      setState(() {
        l2[i2] = nt;
        _ver++;
      });
      _tick.value++;
      return;
    }
    if (act is Color) {
      final cur = list[idx];
      _Item? made;
      if (cur is _BStroke) {
        made = _BStroke(cur.pts, act.withValues(alpha: cur.color.a), cur.widthFrac, cur.kind);
      } else if (cur is _BText) {
        made = _BText(cur.rect, cur.text, act, cur.fs, cur.cover, cur.font);
      }
      if (made == null) return;
      final _Item nw = made;
      _pushHist();
      setState(() {
        list[idx] = nw;
        _ver++;
      });
      _tick.value++;
    }
  }

'''

PILL = '''            Positioned(
              left: 0,
              right: 0,
              bottom: 18 + MediaQuery.of(context).padding.bottom,
              child: IgnorePointer(
                child: Center(
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _scrolling,
                    builder: (c, sc, _) => AnimatedOpacity(
                      opacity: (sc && _fs) ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _page,
                        builder: (c2, p, _) => ValueListenableBuilder<int>(
                          valueListenable: _total,
                          builder: (c3, t, _) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.62),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              t > 0 ? '$p / $t' : '$p',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
'''

OVL_ANCHOR = '  List<Widget> _pageOverlays(BuildContext context, Rect pageRect, PdfPage page) {'
OLD_IGN = '            if (!_drawing) return IgnorePointer(child: ink);'
NEW_IGN = '''            if (!_drawing) {
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  _selPtrs++;
                  _selDown = _selPtrs == 1 ? e.localPosition : null;
                  _selMs = e.timeStamp.inMilliseconds;
                },
                onPointerUp: (e) {
                  final d = _selDown;
                  _selPtrs = _selPtrs > 0 ? _selPtrs - 1 : 0;
                  if (d != null &&
                      (e.localPosition - d).distance < 10 &&
                      e.timeStamp.inMilliseconds - _selMs < 250) {
                    _selectAt(pn, e.localPosition, size);
                  }
                  _selDown = null;
                },
                onPointerCancel: (_) {
                  _selPtrs = 0;
                  _selDown = null;
                },
                child: IgnorePointer(child: ink),
              );
            }'''
OLD_UP = '                  _pointers = _pointers > 0 ? _pointers - 1 : 0;\n                  if (!_drawing &&\n'
NEW_UP = '                  _pointers = _pointers > 0 ? _pointers - 1 : 0;\n                  final selHit = _selHit;\n                  _selHit = false;\n                  if (!_drawing &&\n                      !selHit &&\n'
OLD_BUSY = '            if (_busy)\n              Positioned.fill('

try:
    s = open(P, encoding='utf-8').read()
    steps = [
        (OVL_ANCHOR, METHODS + OVL_ANCHOR),
        (OLD_IGN, NEW_IGN),
        (OLD_UP, NEW_UP),
        (OLD_BUSY, PILL + OLD_BUSY),
    ]
    ok = True
    for old, new in steps:
        if s.count(old) != 1:
            print('secim: bulunamadi ->', old[:60].replace('\n', ' '))
            ok = False
            break
        s = s.replace(old, new)
    if ok:
        open(P, 'w', encoding='utf-8').write(s)
        print('secim: tamam')
    else:
        print('secim: eksik adim, dosya degismedi')
except Exception as e:
    print('secim atlandi:', e)
