import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'quick_store.dart';
import 'tool_registry.dart';

class _Cat {
  final String id;
  final String title;
  final IconData icon;
  final Color color;
  const _Cat(this.id, this.title, this.icon, this.color);
}

const List<_Cat> _cats = [
  _Cat('edit', 'Düzenleme Araçları', Icons.edit_note_rounded, AppTheme.blue),
  _Cat('org', 'PDF Araçları', Icons.picture_as_pdf_rounded, AppTheme.red),
  _Cat('conv', 'Dönüştürme Araçları', Icons.swap_horiz_rounded, AppTheme.purple),
  _Cat('scan', 'Tarama Araçları', Icons.document_scanner_rounded, Color(0xFF1E8E4E)),
  _Cat('sec', 'Güvenlik Araçları', Icons.lock_rounded, Color(0xFFE0652B)),
  _Cat('file', 'Dosya Araçları', Icons.folder_rounded, AppTheme.amber),
  _Cat('other', 'Diğer Araçlar', Icons.apps_rounded, AppTheme.blue),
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

const List<String> _quickDefault = ['Not ekle', 'PDF Birleştir', 'Hızlı Tara (Kamera)', "Resimden PDF'ye"];
const List<String> _tabs = ['Tümü', 'PDF', 'Not', 'Düzenleme'];

// Araçlar ekranı (Paperline): başlık, arama, sekmeler, hızlı işlemler, gruplu kartlar.
// Araçlar ToolRegistry'den okunur.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';
  bool _searching = false;
  int _tab = 0;
  List<String> _qids = List<String>.of(_quickDefault);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() {});
    });
    _loadQuick();
  }

  Future<void> _loadQuick() async {
    final s = await QuickStore.load('tools');
    if (s != null && s.length == 4 && mounted) setState(() => _qids = s);
  }

  Future<void> _editQuick(int i) async {
    final all = _all()..sort((a, b) => _lc(a.label).compareTo(_lc(b.label)));
    final opts = <QuickOption>[for (final t in all) (t.label, t.icon, t.label)];
    final pick = await pickQuick(context, opts, _qids[i]);
    if (pick == null || !mounted) return;
    final next = List<String>.of(_qids);
    final dup = next.indexOf(pick);
    if (dup >= 0) next[dup] = next[i];
    next[i] = pick;
    setState(() => _qids = next);
    await QuickStore.save('tools', next);
  }

  List<RegTool> _all() {
    final seen = <String>{};
    final out = <RegTool>[];
    for (final t in ToolRegistry.items.values) {
      if (seen.add(_lc(t.label))) out.add(t);
    }
    return out;
  }

  bool _inTab(RegTool t) {
    final cat = _catOf(t.label);
    final l = _lc(t.label);
    switch (_tab) {
      case 1:
        return cat != 'edit';
      case 2:
        return l.contains('not') || l.contains('defter') || l.contains('vurgu');
      case 3:
        return cat == 'edit';
      default:
        return true;
    }
  }

  Widget _segments() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _tab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: _tab == i ? AppTheme.segment(context) : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _tabs[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _tab == i ? AppTheme.onAccent(context) : AppTheme.text(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quickPanel() {
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Hızlı İşlemler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              const SizedBox(width: 8),
              Expanded(
                child: Text('değiştirmek için basılı tut', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < _qids.length; i++) _quickTile(i),
            ],
          ),
        ],
      ),
    );
  }

  Widget _quickTile(int i) {
    final t = ToolRegistry.items[_qids[i]];
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: t?.onTap,
        onLongPress: () => _editQuick(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
          child: Column(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(color: AppTheme.card(context), borderRadius: BorderRadius.circular(16)),
                child: Icon(t?.icon ?? Icons.apps_rounded, color: AppTheme.accent(context), size: 25),
              ),
              const SizedBox(height: 7),
              Text(
                t?.label ?? _qids[i],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, height: 1.2, color: AppTheme.text(context)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(_Cat c, RegTool t, bool last) {
    return InkWell(
      onTap: t.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: c.color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(13)),
              child: Icon(t.icon, color: c.color, size: 23),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                t.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context), size: 24),
          ],
        ),
      ),
    );
  }

  Widget _group(_Cat c, List<RegTool> tools) {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.line(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Icon(c.icon, color: c.color, size: 24),
                const SizedBox(width: 10),
                Text(c.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              ],
            ),
          ),
          for (var i = 0; i < tools.length; i++) _row(c, tools[i], i == tools.length - 1),
        ],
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
      if (!_inTab(t)) continue;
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
        const SizedBox(height: 12),
        _segments(),
        if (_tab == 0 && q.isEmpty && all.isNotEmpty) _quickPanel(),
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
