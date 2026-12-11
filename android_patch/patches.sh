#!/bin/bash
# Tek seferlik: Sayfa Ekle + Sadece kalemle ciz.
python3 - <<'PYEOF'
import os

def rep(path, old, new):
    p = 'build_proj/lib/' + path
    if not os.path.exists(p):
        print('YOK', path)
        return
    t = open(p, encoding='utf-8').read()
    if old not in t:
        print('BULUNAMADI', path, old[:60])
        return
    open(p, 'w', encoding='utf-8').write(t.replace(old, new, 1))

B = 'big_viewer.dart'
rep(B, "import 'pdf_pen_toolbar.dart';", "import 'pdf_pen_toolbar.dart';\nimport 'page_add.dart';")
rep(B, '  bool _tape = false;\n', '  bool _tape = false;\n  bool _stylusOnly = false;\n')
rep(B, "        ('delete', Icons.delete_outline_rounded, 'Bu Sayıfayı Sil', () => _menu('delete')),", """        ('addpage', Icons.note_add_outlined, 'Sayfa Ekle', () => _menu('addpage')),
        ('stylusonly', Icons.draw_outlined, _stylusOnly ? 'Parmakla da çiz' : 'Sadece kalemle çiz', () {
          setState(() => _stylusOnly = !_stylusOnly);
          _snack(_stylusOnly ? 'Sadece kalem çizer; parmak sayfayı kaydırır.' : 'Parmak da çizer.');
        }),
        ('delete', Icons.delete_outline_rounded, 'Bu Sayıfayı Sil', () => _menu('delete')),""")
rep(B, "    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {\n      // Ikinci parmak", "    if (_stylusOnly && e.kind == PointerDeviceKind.touch) return;\n    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {\n      // Ikinci parmak")
rep(B, "        case 'delete':\n          final out3 = await ProViewerOps.deletePage(base, pIdx, null);", """        case 'addpage':
          if (!mounted) return;
          final opt = await PageAdd.ask(context);
          if (opt == null) return;
          final out5 = await PageAdd.insert(base, opt.atEnd ? -1 : pIdx, opt.kind);
          if (!opt.atEnd) {
            for (final q in _postits.notes) {
              if (q.page > pIdx + 1) q.page++;
            }
            _postits.changed();
          }
          await _applyBytes(out5, 'Sayfa eklendi.');
        case 'delete':
          final out3 = await ProViewerOps.deletePage(base, pIdx, null);""")
PYEOF
