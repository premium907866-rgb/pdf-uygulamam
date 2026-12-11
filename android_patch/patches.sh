#!/bin/bash
# Tek seferlik: Olustur menusu sadelestirilir.
python3 - <<'PYEOF'
import os
p = 'build_proj/lib/create_hub.dart'
if os.path.exists(p):
    t = open(p, encoding='utf-8').read()
    a = t.index('    final items = <(String, String, IconData)>[')
    b = t.index('    if (choice == null || !context.mounted) return;')
    new = '''    const primary = <(String, String, IconData)>[
      ('paper', 'Defter', Icons.menu_book_outlined),
      ('camera', 'Tara', Icons.photo_camera_outlined),
      ('gallery', 'Galeriden PDF', Icons.photo_library_outlined),
      ('text', 'Metin / Not', Icons.text_snippet_outlined),
      ('newword', 'Word', Icons.description),
      ('newxlsx', 'Excel', Icons.grid_on),
      ('slides', 'Slayt', Icons.slideshow),
      ('doc', 'Dosya Aç', Icons.folder_open),
    ];
    const more = <(String, String, IconData)>[
      ('files', 'Dosyadan Resim', Icons.image_outlined),
      ('clip', 'Panodan', Icons.content_paste),
      ('wdoc', 'Belge Yaz', Icons.article_outlined),
      ('drafts', 'Taslaklarım', Icons.folder_special_outlined),
      ('ocr', 'Metin Tara (OCR)', Icons.document_scanner_outlined),
    ];
    var showMore = false;
    final choice = await showModalBottomSheet<String>(
      sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget grid(List<(String, String, IconData)> l) => GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.88,
                children: [
                  for (final it in l)
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => Navigator.pop(ctx, it.$1),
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
                            Icon(it.$3, size: 26, color: AppTheme.accent(ctx)),
                            const SizedBox(height: 6),
                            Text(it.$2, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: AppTheme.text(ctx))),
                          ],
                        ),
                      ),
                    ),
                ],
              );
          return SafeArea(
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Oluştur', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                    const SizedBox(height: 12),
                    grid(primary),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => set(() => showMore = !showMore),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Text('Daha fazla', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.accent(ctx))),
                            Icon(showMore ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.accent(ctx)),
                          ],
                        ),
                      ),
                    ),
                    if (showMore) grid(more),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
'''
    open(p, 'w', encoding='utf-8').write(t[:a] + new + t[b:])
    print('create_hub yamandi')
PYEOF
