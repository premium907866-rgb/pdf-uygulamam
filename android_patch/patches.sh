#!/bin/bash
# Tek seferlik: goruntuleyici ust cubuguna uc nokta menusu.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/big_viewer.dart'
if not os.path.exists(p):
    print('YOK')
else:
    t = open(p, encoding='utf-8').read()
    H = '  Widget _header(BuildContext context) {'
    S = '              const SizedBox.shrink(),\n              const SizedBox(width: 2),'
    if '_docMenu' in t or H not in t or t.count(S) != 1:
        print('ATLANDI/BULUNAMADI', t.count(S))
    else:
        code = '''  void _docMenu() {
    final all = <String, (String, IconData, String, VoidCallback)>{
      for (final a in _penActs()) a.$1: a,
    };
    const groups = <(String, List<String>)>[
      ('Belge', ['search', 'jump', 'marks', 'notes', 'form', 'editink']),
      ('Sayfa', ['addpage', 'studio', 'crop', 'imgplace', 'rotate', 'delete']),
      ('Çıktı', ['share', 'print', 'saveas', 'word', 'compress']),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                for (final g in groups) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 8),
                    child: Text(g.$1, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.sub(ctx))),
                  ),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.88,
                    children: [
                      for (final k in g.$2)
                        if (all[k] != null)
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              Navigator.pop(ctx);
                              all[k]!.$4();
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: AppTheme.fill(ctx),
                                border: Border.all(color: AppTheme.line(ctx)),
                              ),
                              padding: const EdgeInsets.all(6),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(all[k]!.$2, size: 26, color: AppTheme.accent(ctx)),
                                  const SizedBox(height: 6),
                                  Text(all[k]!.$3, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.text(ctx))),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

'''
        t = t.replace(H, code + H, 1)
        t = t.replace(S, "              _hb(Icons.more_vert_rounded, 'Diğer', _docMenu),\n" + S, 1)
        open(p, 'w', encoding='utf-8').write(t)
        print('uc nokta menusu eklendi')
PYEOF
