import sys
# kullanim: ts_patch.py tools_screen.dart out
s = open(sys.argv[1], encoding='utf-8').read()
ok = True


def rep(a, b):
    global s, ok
    c = s.count(a)
    if c != 1:
        print('BULUNAMADI', c, a[:70])
        ok = False
        return
    s = s.replace(a, b)


rep("import 'compare_tool.dart';\n", "import 'compare_tool.dart';\nimport 'link_tool.dart';\nimport 'page_transfer_tool.dart';\nimport 'batch_tool.dart';\n")
rep("    final byKey = <String, RegTool>{};\n", """    ToolRegistry.reg(Icons.add_link_rounded, 'Bağlantı Ekle / Düzenle', Colors.blue, () => LinkTool.run(context));
    ToolRegistry.reg(Icons.drive_file_move_outlined, 'Sayfaları Başka PDF\\'e Kopyala / Taşı', Colors.deepPurple, () => PageTransferTool.run(context));
    ToolRegistry.reg(Icons.compress, 'Toplu Sıkıştır', Colors.orange, () => BatchTool.compress(context));
    ToolRegistry.reg(Icons.dynamic_feed_rounded, 'Toplu Dönüştür', Colors.teal, () => BatchTool.convert(context));
    final byKey = <String, RegTool>{};
""")
rep("        ('Sıkıştır', 'PDF Sıkıştır', false),\n", "        ('Sıkıştır', 'PDF Sıkıştır', false),\n        ('TopluSıkıştır', 'Toplu Sıkıştır', false),\n        ('SayfalarıBaşkaPDFeKopyalaTaşı', 'Sayfaları Başka PDF\\'e Kopyala / Taşı', false),\n")
rep("        ('BulDeğiştir', 'Bul ve Değiştir', true),\n", "        ('BulDeğiştir', 'Bul ve Değiştir', true),\n        ('BağlantıEkleDüzenle', 'Bağlantı Ekle / Düzenle', false),\n")
rep("        ('PDFPDFA', \"PDF'den PDF/A'ya\", true),\n", "        ('PDFPDFA', \"PDF'den PDF/A'ya\", true),\n        ('TopluDönüştür', 'Toplu Dönüştür', false),\n")
if not ok:
    print('HATA')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK')
