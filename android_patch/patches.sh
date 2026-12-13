#!/bin/bash
# Asama 4: Acrobat ana ekran listesi + sag alt artı (FAB) + GoodNotes kalem cubugu sirasi/acik renk + dosyalar izgara.
python3 - <<'PYEOF'
import os
H = os.environ.get('HH', 'build_proj/lib/home_hero.dart')
A = os.environ.get('AM', 'build_proj/lib/app_main.dart')
F = os.environ.get('FS', 'build_proj/lib/files_screen.dart')
T = os.environ.get('PT', 'build_proj/lib/pdf_pen_toolbar.dart')
for p in (H, A, F, T):
    if not os.path.exists(p):
        print('YOK', p)
        raise SystemExit
h = open(H, encoding='utf-8').read()
a = open(A, encoding='utf-8').read()
f = open(F, encoding='utf-8').read()
t = open(T, encoding='utf-8').read()
if '_sectionRecentOld' in h:
    print('ZATEN UYGULANMIS')
    raise SystemExit

HS = "  List<Widget> _sectionRecent() {\n"
HE = "  List<Widget> _sectionFav() {\n"
H_T = "Text('Sizin için araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: txt)),"
A_P = "              _plusButton(),\n"
A_B = "          bottomNavigationBar: _bottomBar(),\n"
F_1 = "  bool _grid = false;\n"
F_2 = "  static bool _sGrid = false;\n"
T_ITEMS = (
    "      (w) => _btn(w, Icons.border_color, 'Fosforlu', tint: const Color(0xFFFFD84D), panel: true),\n"
    "      (w) => _btn(w, Icons.auto_fix_normal_rounded, 'Silgi', panel: true),\n"
    "      (w) => _btn(w, null, 'Seçim'),\n"
    "      (w) => _btn(w, Icons.category_outlined, 'Şekiller'),\n"
    "      (w) => _btn(w, Icons.text_fields_rounded, 'Metin'),\n"
)
T_BAR = "        color: _bar,\n        borderRadius: BorderRadius.circular(30),\n        border: Border.all(color: const Color(0xFF2E3A66)),\n"
T_C = "final c = !enabled ? const Color(0xFF5A6384) : (on ? Colors.white : (tint ?? Colors.white));"
T_P1 = "{Color color = Colors.white}) {"
T_P2 = "        child: Icon(icon, size: 24, color: color),\n"
T_P3 = "        child: Icon(penIcons[selectedPen], size: 24, color: Colors.white),\n"

def once(s, k):
    return s.count(k) == 1

ok = (once(h, HS) and once(h, HE) and h.index(HS) < h.index(HE) and once(h, H_T)
      and once(a, A_P) and once(a, A_B) and once(f, F_1) and once(f, F_2)
      and all(once(t, k) for k in (T_ITEMS, T_BAR, T_C, T_P1, T_P2, T_P3)))
if not ok:
    print('BULUNAMADI')
    raise SystemExit

NEW = r'''  List<Widget> _sectionRecent() {
    final recents = _recent.length > 6 ? _recent.sublist(0, 6) : _recent;
    return [
      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
      const SizedBox(height: 6),
      if (recents.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context))),
        )
      else
        for (final r in recents)
          InkWell(
            onTap: () => _openRecent(r),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8))),
              child: Row(
                children: [
                  _leadThumb(r),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                        const SizedBox(height: 3),
                        Text(_recentDetails(r), style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
                    onSelected: (v) async {
                      await RecentStore.remove(r.path);
                      await _loadRecent();
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                  ),
                ],
              ),
            ),
          ),
    ];
  }

'''
i = h.index(HS)
j = h.index(HE)
h = h[:i] + NEW + h[j:]
h = h.replace(H_T, "Text('Araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: txt)),", 1)

a = a.replace(A_P, '', 1)
FAB = (
    "          floatingActionButton: _index <= 1\n"
    "              ? GestureDetector(\n"
    "                  onLongPress: _createImport,\n"
    "                  child: FloatingActionButton(\n"
    "                    onPressed: _create,\n"
    "                    backgroundColor: AppTheme.blue,\n"
    "                    foregroundColor: Colors.white,\n"
    "                    shape: const CircleBorder(),\n"
    "                    child: const Icon(Icons.add_rounded, size: 32),\n"
    "                  ),\n"
    "                )\n"
    "              : null,\n"
)
a = a.replace(A_B, FAB + A_B, 1)

f = f.replace(F_1, "  bool _grid = true;\n", 1).replace(F_2, "  static bool _sGrid = true;\n", 1)

NI = (
    "      (w) => _btn(w, Icons.auto_fix_normal_rounded, 'Silgi', panel: true),\n"
    "      (w) => _btn(w, Icons.border_color, 'Fosforlu', tint: const Color(0xFFFFD84D), panel: true),\n"
    "      (w) => _btn(w, Icons.category_outlined, 'Şekiller'),\n"
    "      (w) => _btn(w, Icons.text_fields_rounded, 'Metin'),\n"
    "      (w) => _btn(w, null, 'Seçim'),\n"
)
t = t.replace(T_ITEMS, NI, 1)
t = t.replace(T_BAR, "        color: AppTheme.card(context),\n        borderRadius: BorderRadius.circular(30),\n        border: Border.all(color: AppTheme.line(context)),\n", 1)
t = t.replace(T_C, "final c = !enabled ? const Color(0xFF9AA3BD) : (on ? Colors.white : (tint ?? AppTheme.text(context)));", 1)
t = t.replace(T_P1, "{Color? color}) {", 1)
t = t.replace(T_P2, "        child: Icon(icon, size: 24, color: color ?? AppTheme.text(context)),\n", 1)
t = t.replace(T_P3, "        child: Icon(penIcons[selectedPen], size: 24, color: on ? Colors.white : AppTheme.text(context)),\n", 1)

open(H, 'w', encoding='utf-8').write(h)
open(A, 'w', encoding='utf-8').write(a)
open(F, 'w', encoding='utf-8').write(f)
open(T, 'w', encoding='utf-8').write(t)
print('asama 4 uygulandi')
PYEOF
