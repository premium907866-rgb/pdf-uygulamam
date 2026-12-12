#!/bin/bash
# Tek seferlik: PDF belge menusu etiketli, gruplu satirlara cevrilir.
python3 - <<'PYEOF'
import os
B = os.environ.get('BV', 'build_proj/lib/big_viewer.dart')
if not os.path.exists(B):
    print('YOK')
    raise SystemExit
t = open(B, encoding='utf-8').read()
if "('Belgede', ['search'" in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
S = "  void _docMenu() {\n"
E = "  Widget _header(BuildContext context) {\n"
if t.count(S) != 1 or t.count(E) != 1 or t.index(S) > t.index(E):
    print('BULUNAMADI')
    raise SystemExit
NEW = r'''  void _docMenu() {
    final all = <String, (String, IconData, String, VoidCallback)>{
      for (final a in _penActs()) a.$1: a,
    };
    const groups = <(String, List<String>, bool)>[
      ('Belgede', ['search', 'jump', 'marks', 'notes', 'newtab'], false),
      ('Sayfaları düzenle', ['studio', 'addpage', 'crop', 'rotate', 'delete'], false),
      ('Dışa aktar ve paylaş', ['share', 'saveas', 'print', 'word', 'toimg', 'compress'], false),
      ('Gelişmiş', ['form', 'imgplace', 'fixtext', 'redact', 'editink', 'pdfinfo'], true),
      ('Görünüm ve tercihler', ['zoomwin', 'stylusonly'], true),
    ];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        Widget row(String k) {
          final a = all[k]!;
          final danger = k == 'delete';
          return ListTile(
            minVerticalPadding: 0,
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: Icon(a.$2, color: danger ? Colors.red : AppTheme.accent(ctx)),
            title: Text(a.$3, style: TextStyle(fontSize: 15, color: danger ? Colors.red : AppTheme.text(ctx))),
            onTap: () {
              Navigator.pop(ctx);
              a.$4();
            },
          );
        }

        final kids = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
            child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
          ),
        ];
        for (final g in groups) {
          final ks = g.$2.where((k) => all[k] != null).toList();
          if (ks.isEmpty) continue;
          if (g.$3) {
            kids.add(
              ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 24),
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(g.$1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.sub(ctx))),
                children: [for (final k in ks) row(k)],
              ),
            );
          } else {
            kids.add(
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 14, 24, 2),
                child: Text(g.$1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.sub(ctx))),
              ),
            );
            for (final k in ks) {
              kids.add(row(k));
            }
          }
        }
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: kids,
            ),
          ),
        );
      },
    );
  }

'''
i = t.index(S)
j = t.index(E)
t = t[:i] + NEW + t[j:]
open(B, 'w', encoding='utf-8').write(t)
print('belge menusu yenilendi')
PYEOF
