#!/bin/bash
# Tekrarlari kaldir: Isaretleme Araclari sayfasi sadece cizim araclari, 3 nokta menusunden Araclar'da olan islemler, Ana Sayfa ayar simgesi, Ayrintilar'daki Kucult.
python3 - <<'PYEOF'
def patch(path, edits, label):
    try:
        s=open(path,encoding='utf-8').read()
    except Exception:
        print('BULUNAMADI dosya yok',path); return
    o=s; ok=True
    for a,b in edits:
        if s.count(a)!=1:
            print('BULUNAMADI',label,a[:70].replace('\n','|')); ok=False; continue
        s=s.replace(a,b)
    if ok and s!=o:
        open(path,'w',encoding='utf-8').write(s); print(label,'OK')
    else:
        print(label,'DEGISMEDI')

patch('build_proj/lib/pen_more_sheet.dart',[
 ("  'compress', 'word', 'print', 'saveas', 'share', 'addpage', 'pdfinfo', 'toimg', 'zoomwin', 'newtab',\n};",
  "  'compress', 'word', 'print', 'saveas', 'share', 'addpage', 'pdfinfo', 'toimg', 'zoomwin', 'newtab',\n  'tpl', 'stylusonly', 'flatten', 'watermark', 'split', 'exttext', 'clearpage',\n};"),
],'pen_more_sheet')

patch('build_proj/lib/big_viewer.dart',[
 ("['share', 'saveas', 'print', 'word', 'toimg', 'compress']","['share', 'saveas', 'print']"),
 ("['form', 'fixtext', 'redact', 'editink', 'flatten', 'watermark', 'exttext', 'pdfinfo']","['form', 'exttext', 'pdfinfo']"),
],'big_viewer')

patch('build_proj/lib/home_hero.dart',[
 ("""              IconButton(
                tooltip: 'Ayarlar',
                icon: Icon(Icons.account_circle_outlined, color: txt, size: 30),
                onPressed: _openSettings,
              ),
""",""),
],'home_hero')

patch('build_proj/lib/pdf_pen_toolbar.dart',[
 ("        _toggle(Icons.minimize_rounded, 'Küçült', false, () {\n          setState(() {\n            collapsed = true;\n            settingsOpen = false;\n          });\n        }),\n        const SizedBox(width: 8),\n",""),
],'pen toolbar')
PYEOF
