import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'tool_registry.dart';
import 'ui_kit.dart';

class _Cat {
  final String id;
  final String title;
  final String desc;
  final IconData icon;
  const _Cat(this.id, this.title, this.desc, this.icon);
}

const List<_Cat> _cats = [
  _Cat('edit', 'Düzenle', 'Yazı, not ve işaret ekle', Icons.edit_note_rounded),
  _Cat('org', 'Sayfalar', 'Birleştir, ayır, sıkıştır, düzenle', Icons.auto_awesome_motion_rounded),
  _Cat('conv', 'Dönüştür', 'Dosyayı başka biçime çevir', Icons.swap_horiz_rounded),
  _Cat('scan', 'Tara', 'Kamerayla belge tara', Icons.document_scanner_outlined),
  _Cat('sec', 'Güvenlik', 'Şifrele ve koru', Icons.shield_outlined),
  _Cat('file', 'Dosyalar', 'Dosyalarını yönet', Icons.folder_outlined),
  _Cat('other', 'Diğer', 'Ek araçlar', Icons.more_horiz_rounded),
];

String _lc(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

String _catOf(String label) {
  final l = _lc(label);
  bool any(List<String> k) => k.any((e) => l.contains(e));
  if (any(['tara', 'tarayıcı', 'kamera', 'ocr', 'resimleri çıkar'])) return 'scan';
  if (any(['şifre', 'kilit', 'izin', 'gizlilik', 'metadata'])) return 'sec';
  if (any(['içe aktar', 'klasör', 'geri dönüşüm', 'yazdır', 'dosya'])) return 'file';
  if (any([
    "pdf'den", "pdf'ye", "pdf'e", 'pdf/a', 'uzun resim', 'word', 'excel',
    'powerpoint', 'html', 'csv', 'metne', 'metinden', 'resimden', 'jpg', 'resme',
  ])) {
    return 'conv';
  }
  if (any(['birleştir', 'böl', 'sayfaları', 'stüdyo', 'a4', 'sıkıştır', 'karşılaştır'])) return 'org';
  if (any([
    'düzen', 'düzelt', 'ekle', 'not', 'bul', 'filigran', 'numara', 'imza',
    'form', 'defter', 'vurgu', 'düzleştir', 'metin',
  ])) {
    return 'edit';
  }
  return 'other';
}

// Arac Merkezi: ust kart + arama + kategori sekmeleri + net arac kartlari. Araclar ToolRegistry'den okunur.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';
  String _cat = 'all';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() {});
    });
  }

  List<RegTool> _all() {
    final seen = <String>{};
    final out = <RegTool>[];
    for (final t in ToolRegistry.items.values) {
      if (seen.add(_lc(t.label))) out.add(t);
    }
    return out;
  }

  Widget _toolCard(RegTool t) {
    final c = _cats.firstWhere((e) => e.id == _catOf(t.label));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        radius: 22,
        padding: const EdgeInsets.all(13),
        onTap: t.onTap,
        child: Row(
          children: [
            TintIcon(t.icon, t.color, size: 54, iconSize: 26, radius: 17),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                  const SizedBox(height: 2),
                  Text(c.desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                  const SizedBox(height: 5),
                  Text(c.title.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: AppTheme.sub(context).withValues(alpha: 0.8))),
                ],
              ),
            ),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.accentSoft(context)),
              child: Icon(Icons.chevron_right_rounded, color: AppTheme.accent(context), size: 20),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all();
    final q = _lc(_q.trim());
    final byCat = <String, List<RegTool>>{};
    for (final t in all) {
      byCat.putIfAbsent(_catOf(t.label), () => []).add(t);
    }
    final dark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    List<RegTool> shown = all;
    if (_cat != 'all') shown = byCat[_cat] ?? const [];
    if (q.isNotEmpty) shown = shown.where((t) => _lc(t.label).contains(q)).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        SoftCard(
          radius: 28,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF221E48), Color(0xFF2E2766), Color(0xFF3A2F85)]
                : const [Colors.white, Color(0xFFEFEAFF), Color(0xFFDCD2FF)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ARAÇ MERKEZİ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: accent)),
              const SizedBox(height: 8),
              Text('Tüm güçlü araçlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.1, color: AppTheme.text(context))),
              Stack(children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Text('tek yerde', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.15, color: accent)),
                ),
                Positioned(left: 0, bottom: 0, width: 110, child: SketchUnderline(accent)),
              ]),
              const SizedBox(height: 8),
              Text('Düzenle, not al, koru, dışa aktar. Bir araca dokun, hemen kullan.', style: TextStyle(fontSize: 13.5, color: AppTheme.text2(context))),
              const SizedBox(height: 14),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: const InputDecoration(
                  hintText: 'Araçlarda ara…',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              PillChip('Tümü', _cat == 'all', () => setState(() => _cat = 'all'), icon: Icons.grid_view_rounded),
              for (final c in _cats)
                if ((byCat[c.id] ?? const []).isNotEmpty) PillChip(c.title, _cat == c.id, () => setState(() => _cat = c.id)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))),
          )
        else
          for (final t in shown) _toolCard(t),
      ],
    );
  }
}
