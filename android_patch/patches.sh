#!/bin/bash
python3 - <<'PYEOF'
L='build_proj/lib/'
def apply(fn, edits):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

apply('page_add.dart',[
("  // Hizli not: ad, sablon sormadan cizgili bos defter.",
 """  // Sablonu mevcut sayfaya / tum sayfalara uygular (atEnd = tum sayfalar).
  static Future<PageAddOpt?> askApply(BuildContext context) {
    var kind = 1;
    var all = false;
    return showModalBottomSheet<PageAddOpt>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şablonu Uygula', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 1; i < kinds.length; i++)
                      ChoiceChip(label: Text(kinds[i]), selected: kind == i, onSelected: (_) => set(() => kind = i)),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(label: const Text('Bu sayfaya'), selected: !all, onSelected: (_) => set(() => all = false)),
                    ChoiceChip(label: const Text('Tüm sayfalara'), selected: all, onSelected: (_) => set(() => all = true)),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                  onPressed: () => Navigator.pop(ctx, PageAddOpt(kind, all)),
                  icon: const Icon(Icons.grid_on_rounded),
                  label: const Text('Uygula'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<Uint8List> applyTemplate(Uint8List bytes, int idx, bool all, int kind) {
    return Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        doc.fileStructure.incrementalUpdate = false;
        final n = doc.pages.count;
        for (var i = 0; i < n; i++) {
          if (!all && i != idx) continue;
          final size = doc.pages[i].size;
          _paper(doc.pages[i], size.width, size.height, kind);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  // Hizli not: ad, sablon sormadan cizgili bos defter."""),
])

apply('big_viewer.dart',[
("        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),\n",
 "        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),\n        ('tpl', Icons.grid_on_rounded, 'Şablonu Uygula', () => _menu('tpl')),\n"),
("['studio', 'addpage', 'crop'","['studio', 'addpage', 'tpl', 'crop'"),
("        case 'delete':\n          final out3 = await ProViewerOps.deletePage(base, pIdx, null);",
 """        case 'tpl':
          if (!mounted) return;
          final tp = await PageAdd.askApply(context);
          if (tp == null) return;
          final outT = await PageAdd.applyTemplate(base, pIdx, tp.atEnd, tp.kind);
          await _applyBytes(outT, tp.atEnd ? 'Şablon tüm sayfalara uygulandı.' : 'Şablon bu sayfaya uygulandı.');
        case 'delete':
          final out3 = await ProViewerOps.deletePage(base, pIdx, null);"""),
])
PYEOF
echo yama tamam
