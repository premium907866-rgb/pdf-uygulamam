# Araclar ekrani yeni duzen: 8 grup. Hicbir arac silinmez; gruba girmeyen araclar 'Diger Araclar'da gorunur.
# Her kutu (_tile) tool_registry'ye kaydolur, yeni ekran oradan cizilir. Tolerant: tutmayan adim atlanir.
import os
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


IMP = "import 'tool_registry.dart';\n"

# 1) Diger dosyalardaki _tile'lara kayit satiri
for name in ('pro_tools.dart', 'pro_converters.dart', 'camscanner_tool.dart'):
    try:
        s = rd(name)
        if 'ToolRegistry.reg' in s:
            print(name, 'zaten kayitli')
            continue
        a = "  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {\n"
        assert s.count(a) == 1
        s = s.replace(a, a + "    ToolRegistry.reg(icon, label, color, onTap);\n")
        s = IMP + s
        wr(name, s)
        print(name, 'kayit eklendi')
    except Exception as e:
        print(name, 'atlandi:', e)

HUB = r'''  bool _hubTick = false;

  String _nk(String s) => s.replaceAll(RegExp(r'[^\wçğıöşüÇĞİÖŞÜ]'), '');

  Widget _hubTile(RegTool t, String label, bool pro) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: t.color.withValues(alpha: 0.15),
                  child: Icon(t.icon, color: t.color),
                ),
                if (pro)
                  Positioned(
                    right: -8,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'PRO',
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hub(BuildContext context) {
    if (!_hubTick) {
      _hubTick = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    final byKey = <String, RegTool>{};
    for (final t in ToolRegistry.items.values) {
      byKey[_nk(t.label)] = t;
    }
    final used = <String>{};
    final cs = Theme.of(context).colorScheme;
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    final descStyle = Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.6));
    final out = <Widget>[];

    Widget? grid(List<(String, String, bool)> defs) {
      final tiles = <Widget>[];
      for (final d in defs) {
        final t = byKey[d.$1];
        if (t == null) continue;
        used.add(d.$1);
        tiles.add(_hubTile(t, d.$2, d.$3));
      }
      if (tiles.isEmpty) return null;
      return GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 0.72,
        children: tiles,
      );
    }

    void group(String title, String desc, List<(String, List<(String, String, bool)>)> parts) {
      final body = <Widget>[];
      for (final p in parts) {
        final g = grid(p.$2);
        if (g == null) continue;
        if (p.$1.isNotEmpty) {
          body.add(Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: Text(p.$1, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          ));
        }
        body.add(g);
      }
      if (body.isEmpty) return;
      out.add(Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: titleStyle),
            Text(desc, style: descStyle),
          ],
        ),
      ));
      out.addAll(body);
    }

    group('1. PDF İşlemleri', 'PDF dosyalarını birleştirme, ayırma ve sayfalarını düzenleme', [
      ('', [
        ('PDFBirleştir', 'PDF Birleştir', false),
        ('PDFBöl', 'PDF Böl', false),
        ('Sayfalarıyönet', 'Sayfaları Yönet', false),
        ('Sıkıştır', 'PDF Sıkıştır', false),
        ('PDFDüzleştir', 'PDF Düzleştir', false),
        ('A4Standartlaştır', 'A4 Standartlaştır', false),
      ]),
    ]);
    group('2. PDF Düzenleyici', 'PDF içeriğine müdahale etme, yazı ve işaret ekleme', [
      ('', [
        ('MetniDüzelt', 'Metni Düzenle', false),
        ('Metinekle', 'Metin Ekle', false),
        ('Notekle', 'Not Ekle', false),
        ('BulDeğiştir', 'Bul ve Değiştir', true),
        ('FiligranEkle', 'Filigran Ekle', true),
        ('SayfaNoBates', 'Sayfa Numarası / Bates', true),
        ('İmzala', 'İmzala', false),
      ]),
    ]);
    group('3. PDF Dönüştürücü', "PDF'yi başka formatlara veya farklı dosyaları PDF'ye dönüştürme", [
      ("PDF'den diğer formatlara", [
        ('PDFdenWorde', "PDF'den Word'e", false),
        ('PDFExcelxlsx', "PDF'den Excel'e (.xlsx)", false),
        ('PDFExcelCSV', "PDF'den Excel / CSV'ye", false),
        ('PDFPowerPoint', "PDF'den PowerPoint'e", true),
        ('PDFMetin', "PDF'den Metne", true),
        ('PDFJPG', "PDF'den JPG'ye", true),
        ('PDFResimSayfalar', "PDF'den Resme (Sayfalar)", false),
      ]),
      ("Diğer formatlardan PDF'ye", [
        ('WordtenPDFe', "Word'den PDF'ye", false),
        ('ExcelCSVPDF', "Excel / CSV'den PDF'ye", true),
        ('PowerPointPDF', "PowerPoint'ten PDF'ye", true),
        ('HTMLMDPDF', "HTML / Markdown'dan PDF'ye", true),
        ('MetindenPDFye', "Metinden PDF'ye", false),
        ('ResimdenPDFye', "Resimden PDF'ye", false),
      ]),
      ('Özel dönüştürme', [
        ('PDFPDFA', "PDF'den PDF/A'ya", true),
        ('PDFyiuzunresmedönüştür', "PDF'yi Uzun Resme Dönüştür", false),
      ]),
    ]);
    group('4. Tarama ve Görüntüleme', 'Kamera, belge tarama ve PDF içerisindeki görseller', [
      ('', [
        ('HızlıTaraKamera', 'Hızlı Tara (Kamera)', false),
        ('AkıllıBelgeTarayıcı', 'Akıllı Belge Tarayıcı', false),
        ('PDFiçindekiResimleriÇıkar', 'PDF İçindeki Resimleri Çıkar', false),
      ]),
    ]);
    group('5. Güvenlik ve Gizlilik', 'PDF dosyalarını koruma ve erişim izinlerini yönetme', [
      ('', [
        ('PDFŞifrele', 'PDF Şifrele', false),
        ('PDFKilidiniAç', 'PDF Kilidini Aç', false),
        ('İzinKilidiYazdırmaKopyalama', 'İzin Kilidi (Yazdırma / Kopyalama)', true),
        ('GizlilikMetadata', 'Gizlilik / Metadata', false),
      ]),
    ]);
    group('6. Dosya Yönetimi', 'Dosyalarını ve klasörlerini düzenleme', [
      ('', [
        ('DosyaİçeAktar', 'Dosya İçe Aktar', false),
        ('Klasöroluştur', 'Klasör Oluştur', false),
        ('Geridönüşümkutusu', 'Geri Dönüşüm Kutusu', false),
      ]),
    ]);
    group('7. Yazdırma', 'PDF belgelerini fiziksel çıktıya hazırlama', [
      ('', [
        ('Yazdır', 'Yazdır', false),
      ]),
    ]);
    group('8. Gelişmiş Araçlar', 'Daha özel ve profesyonel işlemler', [
      ('', [
        ('ProSayfaStüdyosu', 'Pro Sayfa Stüdyosu', true),
      ]),
    ]);

    final rest = <(String, String, bool)>[];
    for (final e in byKey.entries) {
      if (!used.contains(e.key)) rest.add((e.key, e.value.label, false));
    }
    group('Diğer Araçlar', 'Başka gruba girmeyen araçlar', [('', rest)]);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: out,
    );
  }

'''

# 2) tools_screen.dart: hepsi birlikte uygulanir ya da hic
try:
    s = rd('tools_screen.dart')
    if 'ToolRegistry' in s:
        print('tools_screen zaten yamali')
    else:
        def one(old, new):
            global s
            assert s.count(old) == 1, old[:60]
            s = s.replace(old, new)

        one("  Widget _tile(_ToolItem t) {\n",
            "  Widget _tile(_ToolItem t) {\n    ToolRegistry.reg(t.icon, t.label, t.color, t.onTap);\n")
        one("  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      appBar: AppBar(title: const Text('Araçlar')),\n",
            HUB + "  @override\n  Widget build(BuildContext context) {\n    return Scaffold(\n      appBar: AppBar(title: const Text('Araçlar')),\n")
        one("          ListView(\n            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),\n            children: [\n",
            "          Offstage(\n            child: Column(\n            children: [\n")
        one("            ],\n          ),\n          if (_loading)\n            Container(color: Colors.black38,",
            "            ],\n            ),\n          ),\n          Builder(builder: _hub),\n          if (_loading)\n            Container(color: Colors.black38,")
        s = IMP + s
        wr('tools_screen.dart', s)
        print('tools_screen: yeni duzen uygulandi')
except Exception as e:
    print('tools_screen atlandi:', e)
