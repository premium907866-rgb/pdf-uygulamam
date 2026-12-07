import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'tool_registry.dart';

class _Cat {
  final String id;
  final String title;
  const _Cat(this.id, this.title);
}

const List<_Cat> _cats = [
  _Cat('edit', 'Düzenleme Araçları'),
  _Cat('org', 'Sayfa İşlemleri'),
  _Cat('conv', 'Dönüştürme Araçları'),
  _Cat('scan', 'Tarama Araçları'),
  _Cat('sec', 'Güvenlik Araçları'),
  _Cat('file', 'Dosya Araçları'),
  _Cat('other', 'Diğer Araçlar'),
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

// Araçlar ekranı: başlık, arama, gruplu satır kartları. Araçlar ToolRegistry'den okunur.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';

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

  Widget _row(RegTool t, bool last) {
    return InkWell(
      onTap: t.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
        ),
        child: Row(
          children: [
            SizedBox(width: 34, child: Icon(t.icon, color: t.color, size: 27)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                t.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: AppTheme.text(context)),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.text(context), size: 24),
          ],
        ),
      ),
    );
  }

  Widget _group(_Cat c, List<RegTool> tools) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 0, 10),
          child: Text(c.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.line(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [for (var i = 0; i < tools.length; i++) _row(tools[i], i == tools.length - 1)],
          ),
        ),
      ],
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Text('Araçlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
        const SizedBox(height: 18),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: 'Araç ara...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: const Color(0xFFE9EBEF),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
          ),
        ),
        if (byCat.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))),
          )
        else
          for (final c in _cats)
            if ((byCat[c.id] ?? const []).isNotEmpty) _group(c, byCat[c.id]!),
      ],
    );
  }
}
