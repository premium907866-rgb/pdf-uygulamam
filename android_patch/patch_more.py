import os
import sys

L = sys.argv[1]

# 1) Ses dugmesini kaldir
P = os.path.join(L, 'pdf_pen_toolbar.dart')
try:
    s = open(P, encoding='utf-8').read()
    ln = "            _toolButton(Icons.mic_none_rounded, 'Ses'),\n"
    if s.count(ln) == 1:
        open(P, 'w', encoding='utf-8').write(s.replace(ln, ''))
        print('ses: kaldirildi')
    else:
        print('ses: isaret yok')
except Exception as e:
    print('ses: atlandi', e)

# 2) Diger menusu: uygulamadaki tum ozellikler
P = os.path.join(L, 'big_viewer.dart')
NEW = r"""  void _penMore() {
    Widget item(IconData icon, String t, VoidCallback f, {Color? color}) => ListTile(
          dense: true,
          leading: Icon(icon, color: color),
          title: Text(t, style: TextStyle(color: color)),
          trailing: const Icon(Icons.chevron_right_rounded, size: 20),
          onTap: f,
        );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        void run(String key) {
          Navigator.pop(ctx);
          _menu(key);
        }

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
            child: ListView(
              shrinkWrap: true,
              children: [
                item(_nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, _nav ? 'Çizime dön' : 'Kaydır', () {
                  Navigator.pop(ctx);
                  _toggleNav();
                }),
                item(Icons.sticky_note_2_outlined, 'Post-it Ekle', () {
                  Navigator.pop(ctx);
                  showModalBottomSheet<void>(
                    context: context,
                    builder: (c2) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < kPaper.length; i++)
                            ListTile(
                              leading: CircleAvatar(radius: 10, backgroundColor: kPaper[i]),
                              title: Text(kPaperNames[i]),
                              onTap: () {
                                Navigator.pop(c2);
                                _addPostIt(i);
                              },
                            ),
                        ],
                      ),
                    ),
                  );
                }),
                item(Icons.layers_outlined, 'Post-itleri sayfaya işle', () => run('stickyburn')),
                item(Icons.looks_one_outlined, 'Sayfaya Git', () => run('jump')),
                item(Icons.content_cut, 'Parça Kes (deftere ekle)', () => run('clip')),
                item(Icons.bookmark_border_rounded, 'İçindekiler / Yer İmleri', () => run('marks')),
                item(Icons.comment_outlined, 'Vurgu ve Notlar', () => run('notes')),
                item(Icons.edit_note_rounded, 'Çizimleri Düzenle', () => run('editink')),
                item(Icons.assignment_outlined, 'Formu Doldur', () => run('form')),
                const Divider(height: 1),
                item(Icons.dashboard_outlined, 'Sayfa Stüdyosu', () => run('studio')),
                item(Icons.crop_rounded, 'Sayfaları Kırp', () => run('crop')),
                item(Icons.add_photo_alternate_outlined, 'Resim Ekle / Değiştir', () => run('imgplace')),
                item(Icons.rotate_right_rounded, 'Bu Sayfayı Döndür', () => run('rotate')),
                item(Icons.delete_outline_rounded, 'Bu Sayfayı Sil', () => run('delete'), color: Colors.red),
                const Divider(height: 1),
                item(Icons.compress_rounded, 'Sıkıştır', () => run('compress')),
                item(Icons.description_outlined, 'Word\'e Dönüştür (.docx)', () => run('word')),
                item(Icons.print_outlined, 'Yazdır', () => run('print')),
                item(Icons.save_alt_rounded, 'Cihaza Farklı Kaydet', () => run('saveas')),
                item(Icons.share_outlined, 'Paylaş', () => run('share')),
                const Divider(height: 1),
                item(Icons.close, 'Çizimi kapat', () {
                  Navigator.pop(ctx);
                  _setTool(_Tool.off);
                }),
              ],
            ),
          ),
        );
      },
    );
  }

"""
try:
    s = open(P, encoding='utf-8').read()
    a = s.find('  void _penMore() {')
    z = s.find('  void _penEvent(String n) {')
    if s.count('  void _penMore() {') == 1 and 0 <= a < z:
        open(P, 'w', encoding='utf-8').write(s[:a] + NEW + s[z:])
        print('diger: tamam')
    else:
        print('diger: isaret yok')
except Exception as e:
    print('diger: atlandi', e)
