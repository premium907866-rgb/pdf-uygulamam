import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'design.dart';
import 'tool_registry.dart';

class _Item {
  final String title;
  final IconData icon;
  // ToolRegistry etiketleri; birden fazlaysa dokununca secim acilir.
  final List<String> labels;
  const _Item(this.title, this.icon, this.labels);
}

class _Sec {
  final String id;
  final String title;
  final String sub;
  final Color color;
  final List<_Item> items;
  const _Sec(this.id, this.title, this.color, this.items, {this.sub = ''});
}

const Color _blue = AppTheme.blue;
const Color _violet = Color(0xFF7A55D0);
const Color _orange = Color(0xFFC9661C);
const Color _green = Color(0xFF1E8E4E);
const Color _red = Color(0xFFD0453C);
const Color _grey = Color(0xFF737A88);

const List<_Sec> _secs = [
  _Sec('top', 'Sık kullanılan', _blue, [
    _Item('Sıkıştır', Icons.compress_rounded, ['Sıkıştır']),
    _Item('İmzala', Icons.draw_outlined, ['İmzala']),
    _Item('Form doldur', Icons.edit_document, ['Form Doldur']),
    _Item('Birleştir', Icons.call_merge_rounded, ['PDF Birleştir']),
  ]),
  _Sec('conv', 'Dönüştür', _violet, sub: "PDF'den", [
    _Item('Word', Icons.article_outlined, ["PDF'den Word'e"]),
    _Item('Excel', Icons.table_view_outlined, ['PDF → Excel (.xlsx)', 'PDF → Excel/CSV']),
    _Item('PowerPoint', Icons.slideshow_outlined, ['PDF → PowerPoint']),
    _Item('Resim / JPG', Icons.image_outlined, ['PDF → JPG', 'PDF → Resim (Sayfalar)']),
    _Item('Metin', Icons.text_snippet_outlined, ['PDF → Metin']),
    _Item('Uzun resim', Icons.view_day_outlined, ["PDF'yi uzun resme dönüştür"]),
    _Item('PDF/A', Icons.verified_outlined, ['PDF → PDF/A']),
  ]),
  _Sec('conv', '', _violet, sub: "PDF'ye", [
    _Item('Word', Icons.description_outlined, ["Word'ten PDF'e"]),
    _Item('Excel / CSV', Icons.table_chart_outlined, ['Excel/CSV → PDF']),
    _Item('PowerPoint', Icons.co_present_outlined, ['PowerPoint → PDF']),
    _Item('Resim', Icons.photo_library_outlined, ["Resimden PDF'ye"]),
    _Item('Metin', Icons.text_fields_rounded, ["Metinden PDF'ye"]),
    _Item('HTML / MD', Icons.code_rounded, ['HTML/MD → PDF']),
    _Item('Web sayfası', Icons.language_rounded, ['Web Sayfasından PDF']),
    _Item('Toplu dönüştür', Icons.dynamic_feed_rounded, ['Toplu Dönüştür']),
  ]),
  _Sec('edit', 'Düzenle', _orange, [
    _Item('Metni düzenle', Icons.edit_note_rounded, ['Metni Düzelt']),
    _Item('Metin ekle', Icons.title_rounded, ['Metin ekle']),
    _Item('Not ekle', Icons.sticky_note_2_outlined, ['Not ekle']),
    _Item('Vurgu ve notlar', Icons.border_color_outlined, ['Vurgu ve Notlar']),
    _Item('Bul ve değiştir', Icons.find_replace_rounded, ['Bul & Değiştir']),
    _Item('Filigran', Icons.branding_watermark_outlined, ['Filigran Ekle']),
    _Item('Sayfa numarası', Icons.format_list_numbered_rounded, ['Gelişmiş Sayfa Numarası', 'Sayfa No / Bates']),
    _Item('Düzleştir', Icons.layers_clear_outlined, ['PDF Düzleştir']),
    _Item('Üst / alt bilgi', Icons.vertical_split_outlined, ['Üst / Alt Bilgi']),
    _Item('Form alanı ekle', Icons.dynamic_form_outlined, ['Form Alanı Ekle']),
    _Item('Bozuk PDF onar', Icons.healing_outlined, ['Bozuk PDF Onar']),
  ]),
  _Sec('page', 'Sayfalar', _blue, [
    _Item('Böl', Icons.call_split_rounded, ['PDF Böl']),
    _Item('Sayfa stüdyosu', Icons.grid_view_rounded, ['Pro Sayfa Stüdyosu']),
    _Item('Sayfa taşı', Icons.drive_file_move_outlined, ["Sayfaları Başka PDF'e Kopyala / Taşı"]),
    _Item('Karşılaştır', Icons.compare_rounded, ['PDF Karşılaştır']),
    _Item('A4 yap', Icons.crop_free_rounded, ['A4 Standartlaştır']),
    _Item('Toplu sıkıştır', Icons.compress_rounded, ['Toplu Sıkıştır']),
  ]),
  _Sec('scan', 'Tara', _green, [
    _Item('Hızlı tara', Icons.photo_camera_outlined, ['Hızlı Tara (Kamera)']),
    _Item('Akıllı tarayıcı', Icons.document_scanner_outlined, ['Akıllı Belge Tarayıcı']),
    _Item('OCR metin tanıma', Icons.manage_search_rounded, ['OCR (Metin Tanıma)']),
    _Item('Resimleri çıkar', Icons.collections_outlined, ['PDF içindeki Resimleri Çıkar']),
  ]),
  _Sec('sec', 'Güvenlik', _red, [
    _Item('Şifrele', Icons.lock_outline_rounded, ['PDF Şifrele']),
    _Item('Kilidi aç', Icons.lock_open_rounded, ['PDF Kilidini Aç']),
    _Item('İzin kilidi', Icons.enhanced_encryption_outlined, ['İzin Kilidi (Yazdırma/Kopyalama)']),
    _Item('Gizlilik', Icons.shield_outlined, ['Gizlilik / Metadata']),
  ]),
  _Sec('other', 'Diğer', _grey, [
    _Item('Yazdır', Icons.print_outlined, ['Yazdır']),
    _Item('Geri dönüşüm', Icons.delete_outline_rounded, ['Geri dönüşüm kutusu']),
  ]),
];

const List<(String, String)> _chips = [
  ('all', 'Tümü'), ('conv', 'Dönüştür'), ('edit', 'Düzenle'), ('page', 'Sayfalar'), ('scan', 'Tara'), ('sec', 'Güvenlik'),
];

// Artilar menusunde / Dosyalar ekraninda zaten bulunanlar burada tekrar gosterilmez.
const Set<String> _hidden = {'Dosya İçe Aktar', 'Klasör oluştur', 'Boş Defter'};

String _lc(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

// Araçlar ekranı: arama, kategori düğmeleri, 4'lü küçük simgeler.
class ToolsHubView extends StatefulWidget {
  const ToolsHubView({super.key});

  @override
  State<ToolsHubView> createState() => _ToolsHubViewState();
}

class _ToolsHubViewState extends State<ToolsHubView> {
  String _q = '';
  String _sel = 'all';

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

  Future<void> _tap(_Item item, List<RegTool> tools) async {
    if (tools.length == 1) {
      tools.first.onTap();
      return;
    }
    final pick = await showModalBottomSheet<RegTool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (final t in tools) ListTile(leading: Icon(t.icon), title: Text(t.label), onTap: () => Navigator.pop(ctx, t)),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pick != null) pick.onTap();
  }

  Widget _tile(IconData icon, String title, Color color, VoidCallback onTap) {
    final dark = AppTheme.isDark(context);
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: color.withValues(alpha: dark ? 0.24 : 0.11), borderRadius: BorderRadius.circular(15)),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(height: 7),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, height: 1.25, color: AppTheme.text(context)),
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Widget> tiles) => GridView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 14, crossAxisSpacing: 6, mainAxisExtent: 96),
        children: tiles,
      );

  @override
  Widget build(BuildContext context) {
    final q = _lc(_q.trim());
    final reg = ToolRegistry.items;
    final used = <String>{..._hidden};
    for (final s in _secs) {
      for (final i in s.items) {
        used.addAll(i.labels);
      }
    }
    final body = <Widget>[];
    var lastTitle = '';
    for (final s in _secs) {
      if (_sel != 'all' && _sel != s.id && q.isEmpty) continue;
      final tiles = <Widget>[];
      for (final i in s.items) {
        final tools = [for (final l in i.labels) if (reg[l] != null) reg[l]!];
        if (tools.isEmpty) continue;
        if (q.isNotEmpty && !_lc('${i.title} ${i.labels.join(' ')}').contains(q)) continue;
        tiles.add(_tile(i.icon, i.title, s.color, () => _tap(i, tools)));
      }
      if (tiles.isEmpty) continue;
      final title = s.title.isEmpty ? 'Dönüştür' : s.title;
      if (title != lastTitle) {
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 12),
          child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        ));
        lastTitle = title;
      } else {
        body.add(const SizedBox(height: 8));
      }
      if (s.sub.isNotEmpty) {
        body.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(s.sub, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
        ));
      }
      body.add(_grid(tiles));
    }
    // Listede olmayan (sonradan eklenen) araclar kaybolmasin.
    if (_sel == 'all' || q.isNotEmpty) {
      final extra = [
        for (final t in reg.values)
          if (!used.contains(t.label) && (q.isEmpty || _lc(t.label).contains(q))) _tile(t.icon, t.label, _grey, t.onTap),
      ];
      if (extra.isNotEmpty) {
        body.add(const SizedBox(height: 14));
        body.add(_grid(extra));
      }
    }
    return ColoredBox(
      color: Ds.surface(context),
      child: Column(
        children: [
          DsHeader(
            children: [
              const DsTitle('Araçlar'),
              const SizedBox(height: 10),
              DsSearch(hint: 'Araç ara', onChanged: (v) => setState(() => _q = v)),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final c in _chips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c.$2, style: TextStyle(fontWeight: FontWeight.w700, color: _sel == c.$1 ? Colors.white : AppTheme.text(context))),
                          selected: _sel == c.$1,
                          showCheckmark: false,
                          selectedColor: AppTheme.accent(context),
                          backgroundColor: Ds.field(context),
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          onSelected: (_) => setState(() => _sel = c.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
              children: body.isEmpty
                  ? [Padding(padding: const EdgeInsets.only(top: 40), child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))))]
                  : body,
            ),
          ),
        ],
      ),
    );
  }
}
