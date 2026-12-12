#!/bin/bash
# Tek seferlik: Olustur menusu 4 baslangic + Ice aktar / Yeni belge alt akislari.
python3 - <<'PYEOF'
import os
F = os.environ.get('CH', 'build_proj/lib/create_hub.dart')
if not os.path.exists(F):
    print('YOK')
    raise SystemExit
t = open(F, encoding='utf-8').read()
if "'_import'" in t:
    print('ZATEN UYGULANMIS')
    raise SystemExit
S = "    const primary = <(String, String, IconData)>[\n"
E = "    if (choice == null || !context.mounted) return;\n"
if t.count(S) != 1 or t.count(E) != 1 or t.index(S) > t.index(E):
    print('BULUNAMADI')
    raise SystemExit
NEW = r'''    var level = 'root';
    final choice = await showModalBottomSheet<String>(
      sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget row(String key, String title, IconData ic, {String? sub, bool next = false}) => ListTile(
                minVerticalPadding: 0,
                contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
                leading: Icon(ic, color: AppTheme.accent(ctx)),
                title: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.text(ctx))),
                subtitle: sub == null ? null : Text(sub, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
                trailing: next ? Icon(Icons.chevron_right_rounded, color: AppTheme.sub(ctx)) : null,
                onTap: () {
                  if (key == '_import' || key == '_new') {
                    set(() => level = key);
                  } else if (key == '_back') {
                    set(() => level = 'root');
                  } else {
                    Navigator.pop(ctx, key);
                  }
                },
              );
          final title = level == '_import' ? 'İçe aktar' : (level == '_new' ? 'Yeni belge' : 'Oluştur');
          final List<Widget> rows;
          if (level == '_import') {
            rows = [
              row('_back', 'Geri', Icons.arrow_back_rounded),
              row('doc', 'Dosya aç', Icons.folder_open, sub: 'PDF, Word, Excel, Slayt, metin'),
              row('gallery', 'Fotoğraflardan PDF', Icons.photo_library_outlined, sub: 'Galeriden resim seç'),
              row('files', 'Dosyalardan resimle PDF', Icons.image_outlined, sub: 'Dosya yöneticisinden resim seç'),
              row('clip', 'Panodan', Icons.content_paste, sub: 'Kopyalanan metinden PDF'),
              row('ocr', 'Metin tara (OCR)', Icons.document_scanner_outlined, sub: 'Resimdeki yazıyı metne çevir'),
            ];
          } else if (level == '_new') {
            rows = [
              row('_back', 'Geri', Icons.arrow_back_rounded),
              row('newword', 'Word belgesi', Icons.description),
              row('newxlsx', 'Excel tablosu', Icons.grid_on),
              row('slides', 'Slayt sunusu', Icons.slideshow),
              row('wdoc', 'Belge yaz', Icons.article_outlined, sub: 'Biçimli yazı belgesi'),
            ];
          } else {
            rows = [
              row('paper', 'Yeni defter', Icons.menu_book_outlined, sub: 'Ad, kapak ve kâğıt seç'),
              row('text', 'Hızlı not', Icons.text_snippet_outlined, sub: 'Yaz, PDF olarak kaydet'),
              row('camera', 'Belge tara', Icons.photo_camera_outlined, sub: 'Kamera ile çek, PDF yap'),
              row('_import', 'İçe aktar', Icons.file_download_outlined, sub: 'Dosyalar, fotoğraflar, pano', next: true),
              const Divider(height: 8),
              row('_new', 'Yeni belge', Icons.note_add_outlined, sub: 'Word, Excel, Slayt, Belge yaz', next: true),
              row('drafts', 'Taslaklarım', Icons.folder_special_outlined),
            ];
          }
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  ),
                  ...rows,
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
'''
i = t.index(S)
j = t.index(E)
t = t[:i] + NEW + t[j:]
open(F, 'w', encoding='utf-8').write(t)
print('olustur menusu yenilendi')
PYEOF
