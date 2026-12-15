#!/bin/bash
# Artı menüsü: Boş PDF, Dosya yükle kök menüde, tekrarlar kaldırıldı.
python3 - <<'PYEOF'
import re
f='build_proj/lib/create_hub.dart'
try:
    s=open(f,encoding='utf-8').read()
except Exception:
    print('BULUNAMADI create_hub dosyasi yok'); raise SystemExit
o=s
def rep(a,b):
    global s
    if s.count(a)!=1:
        print('BULUNAMADI',a[:60]); return False
    s=s.replace(a,b); return True
ok=True
ok&=rep("import 'recent_store.dart';\n","import 'recent_store.dart';\nimport 'package:syncfusion_flutter_pdf/pdf.dart' as sf;\n")
ok&=rep("              row('doc', 'Dosya aç', Icons.folder_open, sub: 'PDF, Word, Excel, Slayt, metin'),\n","")
ok&=rep("""              row('paper', 'Yeni defter', Icons.menu_book_outlined, sub: 'Ad, kapak ve kâğıt seç'),
              row('text', 'Hızlı not', Icons.text_snippet_outlined, sub: 'Yaz, PDF olarak kaydet'),
              row('camera', 'Belge tara', Icons.photo_camera_outlined, sub: 'Kamera ile çek, PDF yap'),
""","""              row('paper', 'Yeni defter', Icons.menu_book_outlined, sub: 'Boş sayfa veya şablonla başla'),
              row('blank', 'Boş PDF', Icons.insert_drive_file_outlined, sub: 'Boş A4 sayfa, hemen yaz ve çiz'),
              row('camera', 'Belge tara', Icons.photo_camera_outlined, sub: 'Kamerayla çek, PDF\\'e çevir'),
              row('doc', 'Dosya yükle', Icons.upload_file_outlined, sub: 'Cihazdan PDF, Word, Excel seç'),
              row('text', 'Hızlı not', Icons.text_snippet_outlined, sub: 'Düşünceyi kaybetmeden yakala'),
""")
ok&=rep("        case 'text':\n          await _text(context, '');\n","        case 'text':\n          await _text(context, '');\n        case 'blank':\n          await _blank(context);\n")
ok&=rep("  static Future<void> _openPdf(BuildContext context) async {\n","""  static Future<void> _blank(BuildContext context) async {
    final d = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name = 'Boş PDF ${d.day}.${d.month} ${two(d.hour)}.${two(d.minute)}.pdf';
    final doc = sf.PdfDocument();
    doc.pages.add();
    final raw = await doc.save();
    doc.dispose();
    final bytes = Uint8List.fromList(raw);
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: file)),
    );
  }

  static Future<void> _openPdf(BuildContext context) async {
""")
if s!=o and ok:
    open(f,'w',encoding='utf-8').write(s); print('create_hub OK')
else:
    print('create_hub DEGISMEDI (tamami uygulanmadi)')
PYEOF
