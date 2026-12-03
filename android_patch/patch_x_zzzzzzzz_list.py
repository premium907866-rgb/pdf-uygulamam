# Okuma ekrani: Cizim Listesi (sayfaya gore, renge gore suzme, dokununca sayfaya git). Tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'big_viewer.dart')
try:
    s = open(P, encoding='utf-8').read()
    oks = []

    def rep(old, new, label):
        global s
        if s.count(old) != 1:
            print('liste: bulunamadi ->', label)
            oks.append(False)
            return
        s = s.replace(old, new)
        oks.append(True)

    rep("                  _mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n",
        "                  _mi('jump', Icons.pin_outlined, 'Sayfaya Git'),\n"
        "                  _mi('notes', Icons.format_list_bulleted_rounded, 'Çizim Listesi'),\n", 'menu')
    rep("    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n",
        "    if (v == 'jump') {\n      await _jumpDialog();\n      return;\n    }\n    if (v == 'notes') {\n      _notesSheet();\n      return;\n    }\n", 'islem')

    fn = '''  void _notesSheet() {
    final pages = _items.keys
        .where((k) => (_items[k] ?? []).any((e) => e is _BStroke))
        .toList()
      ..sort();
    final colors = <int>{};
    for (final k in pages) {
      for (final it in _items[k]!) {
        if (it is _BStroke) colors.add(it.color.toARGB32());
      }
    }
    int? sel;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final rows = <Widget>[];
          int idx = 0;
          for (final k in pages) {
            final strokes = _items[k]!
                .whereType<_BStroke>()
                .where((e) => sel == null || e.color.toARGB32() == sel)
                .toList();
            if (strokes.isEmpty) continue;
            final dots = <int>{for (final e in strokes) e.color.toARGB32()}.take(4).toList();
            final ms = 260 + (idx < 6 ? idx : 6) * 60;
            rows.add(
              TweenAnimationBuilder<double>(
                key: ValueKey('$k-$sel'),
                tween: Tween<double>(begin: 0, end: 1),
                duration: Duration(milliseconds: ms),
                curve: Curves.easeOutCubic,
                builder: (c, v, ch) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset(0, 16 * (1 - v)), child: ch),
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  leading: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppTheme.accentSoft(context),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text('$k',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accent(context),
                        )),
                  ),
                  title: Text('Sayfa $k'),
                  subtitle: Text('${strokes.length} çizim'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final c in dots)
                        Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.only(left: 4),
                          decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle),
                        ),
                    ],
                  ),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.pop(ctx);
                    _go(k);
                  },
                ),
              ),
            );
            idx++;
          }
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Çizim Listesi',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('Henüz kaydedilmemiş çizimler',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 10),
                  if (pages.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: Text('Henüz çizim yok.')),
                    )
                  else ...[
                    SizedBox(
                      height: 40,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          GestureDetector(
                            onTap: () => setS(() => sel = null),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: sel == null
                                    ? AppTheme.accentSoft(context)
                                    : Colors.transparent,
                              ),
                              child: Text('Tümü',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: sel == null
                                        ? AppTheme.accent(context)
                                        : AppTheme.sub(context),
                                  )),
                            ),
                          ),
                          for (final c in colors)
                            GestureDetector(
                              onTap: () => setS(() => sel = c),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                margin: const EdgeInsets.only(right: 8),
                                width: sel == c ? 38 : 30,
                                height: sel == c ? 38 : 30,
                                decoration: BoxDecoration(
                                  color: Color(c),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: sel == c
                                        ? AppTheme.text(context)
                                        : AppTheme.line(context),
                                    width: sel == c ? 3 : 1,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Flexible(
                      child: ListView(shrinkWrap: true, children: rows),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

'''
    rep('  Future<void> _go(int n) async {', fn + '  Future<void> _go(int n) async {', 'govde')

    if all(oks) and len(oks) == 3:
        open(P, 'w', encoding='utf-8').write(s)
        print('liste: tamam')
    else:
        print('liste: eksik adim, dosya degismedi')
except Exception as e:
    print('liste atlandi:', e)
