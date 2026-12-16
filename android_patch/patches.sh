#!/bin/bash
# Duzeltme: el simgesi gercek Kaydir moduna baglandi, Ayarlar'a profil + Premium, tasarimin notr (siyah/gri/beyaz) temasi.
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

# ---- 1) El simgesi = Kaydir modu (kaydir + yakinlastir) ----
old_hand = """          if (tool == 'Kalem' || tool == 'Fosforlu')
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final nv = !widget.stylusOnly;
                _sty = nv;
                widget.onToolChanged?.call('SadeceKalem:${nv ? 1 : 0}');
                _persist();
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(nv ? 'Parmakla kaydır, kalemle çiz.' : 'Parmak da çizer.'), duration: const Duration(seconds: 1)));
              },
              child: SizedBox(width: 34, height: 30, child: Icon(Icons.pan_tool_alt_outlined, size: 20, color: widget.stylusOnly ? accent : AppTheme.text(context))),
            ),
"""
new_hand = """          if (tool == 'Kalem' || tool == 'Fosforlu' || tool == 'Silgi')
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onToolChanged?.call('Kaydır'),
              child: SizedBox(width: 34, height: 30, child: Icon(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, size: 20, color: widget.navOn ? accent : AppTheme.text(context))),
            ),
"""
patch('build_proj/lib/pdf_pen_toolbar.dart',[
 (old_hand,new_hand),
 ("  final bool stylusOnly;\n  final int eraseMode;","  final bool stylusOnly;\n  final bool navOn;\n  final int eraseMode;"),
 ("    this.stylusOnly = false,\n    this.eraseMode = 0,\n","    this.stylusOnly = false,\n    this.navOn = false,\n    this.eraseMode = 0,\n"),
],'pen toolbar')

patch('build_proj/lib/big_viewer.dart',[
 ("            stylusOnly: _stylusOnly,\n            eraseMode: _eraseMode,\n","            stylusOnly: _stylusOnly,\n            navOn: _nav,\n            eraseMode: _eraseMode,\n"),
 ("      case 'Diğer':\n        _penMore();\n","      case 'Kaydır':\n        _toggleNav();\n        break;\n      case 'Diğer':\n        _penMore();\n"),
],'big_viewer')

# ---- 2) Ayarlar: profil karti + Premium rozeti + Premium sayfasi ----
prem = """  Widget _profileCard() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line(context)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppTheme.text(context), shape: BoxShape.circle),
            child: Text('P', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.bg(context))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => _snack('Giriş yakında eklenecek.'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Misafir Kullanıcı', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                  const SizedBox(height: 2),
                  Text('Giriş yap — cihazlar arası senkron', style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _premSheet,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: const Color(0xFF101012), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFF3A3A40))),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.workspace_premium_rounded, size: 17, color: Color(0xFFFFC94A)),
                  SizedBox(width: 5),
                  Text('PREMIUM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Color(0xFFF5F5F7))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _premSheet() {
    var plan = 0;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget feat(String t) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(Icons.check_rounded, size: 19, color: AppTheme.accent(ctx)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t, style: TextStyle(fontSize: 13.5, color: AppTheme.text(ctx)))),
                  ],
                ),
              );
          Widget planRow(int i, String name, String sub, String price) => GestureDetector(
                onTap: () => set(() => plan = i),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.fill(ctx),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: plan == i ? AppTheme.accent(ctx) : Colors.transparent, width: 1.6),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                            Text(sub, style: TextStyle(fontSize: 12, color: AppTheme.sub(ctx))),
                          ],
                        ),
                      ),
                      Text(price, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                    ],
                  ),
                ),
              );
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Premium', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  const SizedBox(height: 6),
                  Text('Tüm araçlar sınırsız, filigransız ve reklamsız.', style: TextStyle(fontSize: 13, color: AppTheme.sub(ctx))),
                  const SizedBox(height: 10),
                  feat('Sınırsız PDF birleştirme, bölme ve sıkıştırma'),
                  feat('Tara ve metin tanıma (OCR) ile aranabilir PDF'),
                  feat('Filigran, karartma ve gelişmiş dışa aktarma'),
                  feat('Bulut yedekleme ve cihazlar arası senkron'),
                  const SizedBox(height: 14),
                  planRow(0, 'Yıllık', 'En avantajlı · ayda ₺83,25', '₺999,99'),
                  planRow(1, 'Aylık', 'İstediğinde iptal et', '₺149,99'),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _snack('Premium satın alma yakında.');
                      },
                      child: const Text('Premium\\'a Yükselt'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(child: Text('Satın alma uygulama mağazası üzerinden yapılır. İstediğin zaman iptal edebilirsin.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.sub(ctx)))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _head(String t) => Padding("""
patch('build_proj/lib/settings_page.dart',[
 ("  Widget _head(String t) => Padding(",prem),
 ("          if (q.isEmpty || _lc('tema açık koyu sistem görünüm').contains(q)) ...[\n","          if (q.isEmpty) _profileCard(),\n          if (q.isEmpty || _lc('tema açık koyu sistem görünüm').contains(q)) ...[\n"),
],'settings')

# ---- 3) Tema: tasarimin notr paleti (siyah / gri / beyaz) ----
patch('build_proj/lib/app_theme.dart',[
 ("    bg: Color(0xFFFFFFFF),\n    card: Color(0xFFFFFFFF),\n    fill: Color(0xFFF3F5F9),\n    line: Color(0xFFE9EDF4),","    bg: Color(0xFFF5F5F7),\n    card: Color(0xFFFFFFFF),\n    fill: Color(0xFFECECF0),\n    line: Color(0xFFE2E2E6),"),
 ("    text: navy,\n    text2: Color(0xFF3A4668),\n    sub: Color(0xFF69768E),","    text: Color(0xFF1D1D1F),\n    text2: Color(0xFF3A3A3F),\n    sub: Color(0xFF6E6E73),"),
 ("    segment: Color(0xFF1B3A8C),","    segment: Color(0xFF1D1D1F),"),
 ("    bg: Color(0xFF131722),\n    card: Color(0xFF1B2130),\n    fill: Color(0xFF202737),\n    line: Color(0xFF2B3344),","    bg: Color(0xFF000000),\n    card: Color(0xFF101012),\n    fill: Color(0xFF1C1C1F),\n    line: Color(0xFF232326),"),
 ("    text: Color(0xFFF2F5FF),\n    text2: Color(0xFFD6DCEC),\n    sub: Color(0xFFA3AEC4),","    text: Color(0xFFF5F5F7),\n    text2: Color(0xFFD2D2D8),\n    sub: Color(0xFF98989F),"),
 ("    segment: Color(0xFF90AFFF),","    segment: Color(0xFFF5F5F7),"),
 ("dark ? const [Color(0xFF131722), Color(0xFF131722)] : const [Color(0xFFFFFFFF), Color(0xFFFFFFFF)]","dark ? const [Color(0xFF000000), Color(0xFF000000)] : const [Color(0xFFF5F5F7), Color(0xFFF5F5F7)]"),
],'app_theme')
PYEOF
