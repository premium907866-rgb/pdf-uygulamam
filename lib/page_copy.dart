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

// Dondurulmus (/Rotate) yuklu sayfada cizim koordinatlarini ekranda gorunen
// yone cevirir. Cagiran g.save/g.restore ile sarmalamali. Gorunen boyutu dondurur.
Size uprightGraphics(sf.PdfGraphics g, Size s, int quarter) {
  switch (quarter % 4) {
    case 1:
      g.translateTransform(0, s.height);
      g.rotateTransform(-90);
      return Size(s.height, s.width);
    case 2:
      g.translateTransform(s.width, s.height);
      g.rotateTransform(-180);
      return s;
    case 3:
      g.translateTransform(s.width, 0);
      g.rotateTransform(-270);
      return Size(s.height, s.width);
  }
  return s;
}
