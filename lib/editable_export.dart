// Cizimleri PDF'e "murekkep" isareti olarak yazar: baska PDF uygulamalarinda
// secilebilir, tasinabilir ve silinebilir kalir.
import 'dart:ffi' as ffi;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart' as pd;
import 'package:pdfrx/pdfrx.dart';

class EditStroke {
  final int page; // 1'den baslar
  final List<List<Offset>> lines; // gorunen sayfaya gore 0..1
  final int argb;
  final double widthFrac; // sayfa genisligine oran
  final int alpha; // 0..255
  EditStroke(this.page, this.lines, this.argb, this.widthFrac, this.alpha);
}

const int _big = 100000;

Future<Uint8List> writeInkAnnots(Uint8List base, List<EditStroke> strokes) async {
  final doc = await PdfDocument.openData(base, sourceName: 'ink-export-${DateTime.now().microsecondsSinceEpoch}');
  try {
    await doc.useNativeDocumentHandle((handle) {
      final api = pd.getPdfium(modulePath: Pdfrx.pdfiumModulePath);
      final d = pd.FPDF_DOCUMENT.fromAddress(handle);
      final byPage = <int, List<EditStroke>>{};
      for (final s in strokes) {
        byPage.putIfAbsent(s.page, () => []).add(s);
      }
      using((arena) {
        final px = arena<ffi.Double>();
        final py = arena<ffi.Double>();
        final rect = arena<pd.FS_RECTF>();
        for (final e in byPage.entries) {
          final page = api.FPDF_LoadPage(d, e.key - 1);
          if (page == ffi.nullptr) continue;
          try {
            final pw = api.FPDF_GetPageWidthF(page);
            for (final s in e.value) {
              final annot = api.FPDFPage_CreateAnnot(page, pd.FPDF_ANNOT_INK);
              if (annot == ffi.nullptr) continue;
              final w = s.widthFrac * pw;
              var minX = double.infinity, minY = double.infinity;
              var maxX = -double.infinity, maxY = -double.infinity;
              final converted = <List<Offset>>[];
              for (final line in s.lines) {
                final out = <Offset>[];
                for (final o in line) {
                  api.FPDF_DeviceToPage(page, 0, 0, _big, _big, 0, (o.dx * _big).round(), (o.dy * _big).round(), px, py);
                  final x = px.value, y = py.value;
                  if (x < minX) minX = x;
                  if (x > maxX) maxX = x;
                  if (y < minY) minY = y;
                  if (y > maxY) maxY = y;
                  out.add(Offset(x, y));
                }
                if (out.length == 1) out.add(out.first.translate(0.1, 0));
                if (out.isNotEmpty) converted.add(out);
              }
              if (converted.isNotEmpty) {
                api.FPDFAnnot_SetColor(annot, pd.FPDFANNOT_COLORTYPE.FPDFANNOT_COLORTYPE_Color,
                    (s.argb >> 16) & 255, (s.argb >> 8) & 255, s.argb & 255, s.alpha);
                api.FPDFAnnot_SetBorder(annot, 0, 0, w);
                rect.ref
                  ..left = minX - w
                  ..bottom = minY - w
                  ..right = maxX + w
                  ..top = maxY + w;
                api.FPDFAnnot_SetRect(annot, rect);
                api.FPDFAnnot_SetFlags(annot, pd.FPDF_ANNOT_FLAG_PRINT);
                for (final line in converted) {
                  final buf = arena<pd.FS_POINTF>(line.length);
                  for (var i = 0; i < line.length; i++) {
                    (buf + i).ref
                      ..x = line[i].dx
                      ..y = line[i].dy;
                  }
                  api.FPDFAnnot_AddInkStroke(annot, buf, line.length);
                }
              }
              api.FPDFPage_CloseAnnot(annot);
            }
            // Gorunumlerin uretilip dosyaya yazilmasi icin sayfa bir kez cizilir.
            final bmp = api.FPDFBitmap_Create(8, 8, 0);
            if (bmp != ffi.nullptr) {
              api.FPDF_RenderPageBitmap(bmp, page, 0, 0, 8, 8, 0, pd.FPDF_ANNOT);
              api.FPDFBitmap_Destroy(bmp);
            }
          } finally {
            api.FPDF_ClosePage(page);
          }
        }
      });
    });
    return await doc.encodePdf();
  } finally {
    await doc.dispose();
  }
}
