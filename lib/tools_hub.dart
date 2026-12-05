import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'tool_registry.dart';
import 'ui_kit.dart';

class _Cat {
  final String id;
  final String title;
  final String desc;
  final IconData icon;
  final Color color;
  const _Cat(this.id, this.title, this.desc, this.icon, this.color);
}

const List<_Cat> _cats = [
  _Cat('edit', 'Düzenleme', 'PDF dosyalarınızı düzenleyin', Icons.edit_rounded, Color(0xFF6D4AFF)),
  _Cat('org', 'Sayfa İşlemleri', 'Sayfalarınızı yönetin', Icons.auto_awesome_motion_rounded, Color(0xFF2F6FE6)),
  _Cat('conv', 'Dönüştür & Dışa Aktar', 'PDF\'inizi farklı biçimlere çevirin', Icons.ios_share_rounded, Color(0xFFEF5DA8)),
  _Cat('scan', 'Tara', 'Kamerayla belge tarayın', Icons.document_scanner_outlined, Color(0xFF22A06B)),
  _Cat('sec', 'Güvenlik', 'Dosyalarınızı koruyun', Icons.shield_outlined, Color(0xFF1A8FD1)),
  _Cat('file', 'Dosyalar', 'Dosyalarınızı yönetin', Icons.folder_outlined, Color(0xFFF08A24)),
  _Cat('other', 'Diğer', 'Ek araçlar', Icons.more_horiz_rounded, Color(0xFFF5B301)),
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

// Araç Merkezi: üst kart, arama, gruplu kartlar (her grupta araç düğmeleri). Araçlar ToolRegistry'den okunur.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';
  final Set<String> _open = {};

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

  Widget _toolBtn(RegTool t) {
    final dark = AppTheme.isDark(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: t.onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: dark ? const Color(0xFF221E48) : const Color(0xFFF8F6FF),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(t.icon, color: t.color, size: 25),
            const SizedBox(height: 6),
            Text(
              t.label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, height: 1.15, fontWeight: FontWeight.w700, color: AppTheme.text2(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(_Cat c, List<RegTool> tools, bool searching) {
    final expanded = searching || _open.contains(c.id);
    final shown = expanded ? tools : tools.take(4).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        radius: 24,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: tools.length > 4
                  ? () => setState(() {
                        if (!_open.add(c.id)) _open.remove(c.id);
                      })
                  : null,
              child: Row(
                children: [
                  TintIcon(c.icon, c.color, size: 44, iconSize: 22, radius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(c.title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                        Text(c.desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
                      ],
                    ),
                  ),
                  if (tools.length > 4)
                    Text(expanded ? 'Daralt' : '${tools.length} araç', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),
                  if (tools.length > 4)
                    Icon(expanded ? Icons.expand_less_rounded : Icons.chevron_right_rounded, color: AppTheme.accent(context)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: GridView.count(
                crossAxisCount: 4,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.82,
                children: [for (final t in shown) _toolBtn(t)],
              ),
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
      if (q.isNotEmpty && !_lc(t.label).contains(q)) continue;
      byCat.putIfAbsent(_catOf(t.label), () => []).add(t);
    }
    final dark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Text('Araç Merkezi', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        const SizedBox(height: 12),
        SoftCard(
          radius: 26,
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: dark
                ? const [Color(0xFF2A2366), Color(0xFF3A2F85)]
                : const [Color(0xFFE3DBFF), Color(0xFFF3EFFF)],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tüm araçlar\ntek bir yerde', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.15, color: AppTheme.text(context))),
                    const SizedBox(height: 6),
                    Text('PDF işlemlerinizi kolayca yönetin', style: TextStyle(fontSize: 12.5, color: AppTheme.text2(context))),
                  ],
                ),
              ),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: dark ? const Color(0xFF1A1733) : Colors.white,
                  boxShadow: const [AppTheme.shadow],
                ),
                child: Icon(Icons.edit_document, size: 34, color: accent),
              ),
            ],
          ),
        ),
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
        const SizedBox(height: 14),
        if (byCat.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))),
          )
        else
          for (final c in _cats)
            if ((byCat[c.id] ?? const []).isNotEmpty) _group(c, byCat[c.id]!, q.isNotEmpty),
      ],
    );
  }
}
