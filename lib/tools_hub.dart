import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'tool_registry.dart';

class _Cat {
  final String id;
  final String title;
  final IconData icon;
  const _Cat(this.id, this.title, this.icon);
}

const List<_Cat> _cats = [
  _Cat('edit', 'Düzenle', Icons.edit_note_rounded),
  _Cat('org', 'Sayfalar', Icons.auto_awesome_motion_rounded),
  _Cat('conv', 'Dönüştür', Icons.swap_horiz_rounded),
  _Cat('scan', 'Tara', Icons.document_scanner_outlined),
  _Cat('sec', 'Güvenlik', Icons.shield_outlined),
  _Cat('file', 'Dosyalar', Icons.folder_outlined),
  _Cat('other', 'Diğer', Icons.more_horiz_rounded),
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
  if (any([
    'birleştir', 'böl', 'sayfaları', 'stüdyo', 'a4', 'sıkıştır', 'karşılaştır',
  ])) {
    return 'org';
  }
  if (any([
    'düzen', 'düzelt', 'ekle', 'not', 'bul', 'filigran', 'numara', 'imza',
    'form', 'defter', 'vurgu', 'düzleştir', 'metin',
  ])) {
    return 'edit';
  }
  return 'other';
}

// Araclar ekrani: arama + kategori sekmeleri + net kartlar. Araclar ToolRegistry'den okunur.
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

  Widget _card(RegTool t) {
    final dark = AppTheme.isDark(context);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: t.onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: AppTheme.card(context),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: t.color.withValues(alpha: dark ? 0.22 : 0.13),
              ),
              child: Icon(t.icon, color: t.color, size: 27),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(
                t.label,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.text(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(List<RegTool> items) {
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.92,
      children: [for (final t in items) _card(t)],
    );
  }

  Widget _chip(String id, String label, IconData? icon) {
    final on = _cat == id;
    final accent = AppTheme.accent(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _cat = id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: on ? accent : AppTheme.card(context),
            border: Border.all(color: on ? accent : AppTheme.line(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: on ? AppTheme.onAccent(context) : AppTheme.sub(context)),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: on ? AppTheme.onAccent(context) : AppTheme.text(context),
                ),
              ),
            ],
          ),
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
    final children = <Widget>[
      TextField(
        onChanged: (v) => setState(() => _q = v),
        decoration: InputDecoration(
          hintText: 'Araç ara...  (örn. birleştir, word, şifre)',
          prefixIcon: const Icon(Icons.search_rounded),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
        ),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 40,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _chip('all', 'Tümü', null),
            for (final c in _cats)
              if ((byCat[c.id] ?? const []).isNotEmpty) _chip(c.id, c.title, c.icon),
          ],
        ),
      ),
      const SizedBox(height: 14),
    ];

    if (q.isNotEmpty) {
      final res = all.where((t) => _lc(t.label).contains(q)).toList();
      if (res.isEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Center(
            child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context))),
          ),
        ));
      } else {
        children.add(_grid(res));
      }
    } else if (_cat != 'all') {
      children.add(_grid(byCat[_cat] ?? const []));
    } else {
      for (final c in _cats) {
        final list = byCat[c.id] ?? const <RegTool>[];
        if (list.isEmpty) continue;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 10),
          child: Row(
            children: [
              Icon(c.icon, size: 20, color: AppTheme.accent(context)),
              const SizedBox(width: 8),
              Text(
                c.title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.text(context),
                ),
              ),
              const SizedBox(width: 8),
              Text('${list.length}', style: TextStyle(color: AppTheme.sub(context))),
            ],
          ),
        ));
        children.add(_grid(list));
        children.add(const SizedBox(height: 14));
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: children,
    );
  }
}
