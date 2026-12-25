import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Yatay sayfalar dikeye cevrilip kesilmesin: yon, boyuttan once verilir.
sf.PdfPageOrientation pageOrientation(Size s) => s.width > s.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;

// Sayfayi boyutu, yonu ve dondurmesiyle yeni belgeye kopyalar.
void copyPage(sf.PdfDocument out, sf.PdfPage src) {
  final t = src.createTemplate();
  final sec = out.sections!.add();
  sec.pageSettings.orientation = pageOrientation(t.size);
  sec.pageSettings.size = t.size;
  sec.pageSettings.margins.all = 0;
  sec.pageSettings.rotate = src.rotation;
  sec.pages.add().graphics.drawPdfTemplate(t, Offset.zero);
}
