import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'tool_registry.dart';

class _Cat {
  final String id;
  final String title;
  final IconData icon;
  final Color color;
  const _Cat(this.id, this.title, this.icon, this.color);
}

// Araçlar işe göre gruplanır (iLovePDF + PDF Expert düzeni).
const List<_Cat> _cats = [
  _Cat('edit', 'Düzenle', Icons.edit_note_rounded, AppTheme.blue),
  _Cat('conv', 'Dönüştür', Icons.swap_horiz_rounded, AppTheme.purple),
  _Cat('small', 'Küçült', Icons.compress_rounded, Color(0xFF1E8E4E)),
  _Cat('sec', 'Güvenlik', Icons.lock_rounded, Color(0xFFE0652B)),
  _Cat('sign', 'İmza ve Form', Icons.draw_rounded, AppTheme.red),
  _Cat('scan', 'Tara', Icons.document_scanner_rounded, Color(0xFF1E8E4E)),
  _Cat('file', 'Dosya', Icons.folder_rounded, AppTheme.amber),
  _Cat('other', 'Diğer', Icons.apps_rounded, AppTheme.blue),
];

String _lc(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

String _catOf(String label) {
  final l = _lc(label);
  bool any(List<String> k) => k.any((e) => l.contains(e));
  if (any(['imza', 'form doldur'])) return 'sign';
  if (any(['tara', 'tarayıcı', 'kamera', 'ocr', 'resimleri çıkar'])) return 'scan';
  if (any(['şifre', 'kilit', 'izin', 'gizlilik', 'metadata'])) return 'sec';
  if (any(['sıkıştır', 'küçült'])) return 'small';
  if (any(['içe aktar', 'klasör', 'geri dönüşüm', 'yazdır', 'dosya'])) return 'file';
  if (any([
    "pdf'den", "pdf'ye", "pdf'e", 'pdf/a', 'uzun resim', 'word', 'excel',
    'powerpoint', 'html', 'csv', 'metne', 'metinden', 'resimden', 'jpg', 'resme',
  ])) {
    return 'conv';
  }
  if (any([
    'birleştir', 'böl', 'sayfa', 'stüdyo', 'a4', 'karşılaştır', 'düzen', 'düzelt',
    'ekle', 'not', 'bul', 'filigran', 'numara', 'defter', 'vurgu', 'düzleştir', 'metin',
  ])) {
    return 'edit';
  }
  return 'other';
}

// Araçlar ekranı: başlık, arama, işe göre gruplanmış yuvarlak köşeli düğmeler.
// Araçlar ToolRegistry'den okunur.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';
  bool _searching = false;
  String _sel = 'all';
  List<String> _recent = [];

  Future<File> _rf() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/tools_recent.json');
  }

  Future<void> _loadRecent() async {
    try {
      final f = await _rf();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is List && mounted) setState(() => _recent = j.whereType<String>().toList());
    } catch (_) {}
  }

  void _open(RegTool t) {
    final l = [t.label, ..._recent.where((e) => e != t.label)].take(4).toList();
    setState(() => _recent = l);
    _rf().then((f) => f.writeAsString(jsonEncode(l))).catchError((_) => File(''));
    t.onTap();
  }

  @override
  void initState() {
    super.initState();
    _loadRecent();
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

  Widget _tile(_Cat c, RegTool t) {
    return Material(
      color: AppTheme.card(context),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(t),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.line(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(14)),
                child: Icon(t.icon, color: c.color, size: 25),
              ),
              const Spacer(),
              Text(
                t.label,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.2, color: AppTheme.text(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _group(_Cat c, List<RegTool> tools) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 22, bottom: 10),
          child: Row(
            children: [
              Icon(c.icon, color: c.color, size: 22),
              const SizedBox(width: 8),
              Text(c.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.35,
          children: [for (final t in tools) _tile(c, t)],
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
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Araçlar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: AppTheme.text(context))),
            ),
            IconButton(
              icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded, color: AppTheme.text(context)),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _q = '';
              }),
            ),
          ],
        ),
        if (_searching) ...[
          const SizedBox(height: 6),
          TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
              hintText: 'Araç ara...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
        ],
        if (q.isEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final e in <MapEntry<String, String>>[const MapEntry('all', 'Tümü'), for (final c in _cats) MapEntry(c.id, c.title)])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value, style: TextStyle(fontWeight: FontWeight.w700, color: _sel == e.key ? Colors.white : AppTheme.text(context))),
                      selected: _sel == e.key,
                      showCheckmark: false,
                      selectedColor: AppTheme.accent(context),
                      backgroundColor: AppTheme.fill(context),
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      onSelected: (_) => setState(() => _sel = e.key),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (q.isEmpty && _sel == 'all')
          for (final t in all.where((e) => _lc(e.label) == 'pdf birleştir').take(1))
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Material(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _open(t),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: AppTheme.line(context))),
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(color: AppTheme.accent(context).withValues(alpha: 0.13), borderRadius: BorderRadius.circular(18)),
                          child: Icon(t.icon, color: AppTheme.accent(context), size: 30),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.label, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                              const SizedBox(height: 2),
                              Text('Birden çok PDF\'yi tek dosyada topla', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        if (q.isEmpty && _sel == 'all' && _recent.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 10),
            child: Row(
              children: [
                Icon(Icons.history_rounded, color: AppTheme.sub(context), size: 22),
                const SizedBox(width: 8),
                Text('Son kullanılanlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              ],
            ),
          ),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.82,
            children: [
              for (final l in _recent)
                for (final t in all.where((e) => e.label == l).take(1))
                  _tile(_cats.firstWhere((c) => c.id == _catOf(t.label)), t),
            ],
          ),
        ],
        if (byCat.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))),
          )
        else
          for (final c in _cats)
            if ((byCat[c.id] ?? const []).isNotEmpty && (_sel == 'all' || _sel == c.id || q.isNotEmpty)) _group(c, byCat[c.id]!),
      ],
    );
  }
}
