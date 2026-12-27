import 'page_copy.dart';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'main.dart' show SignaturePadDialog;

// ==================== ARKA PLAN (ISOLATE) PDF ISLEMLERI ====================

sfpdf.PdfDocument _openIsolateDoc(Uint8List bytes, String? password) {
  final hasPass = password != null && password.isNotEmpty;
  return sfpdf.PdfDocument(
    inputBytes: bytes,
    password: hasPass ? password : null,
  );
}

sfpdf.PdfFont _isoFont(
  Uint8List? fontBytes,
  double size, {
  sfpdf.PdfFontStyle? style,
}) {
  if (fontBytes != null && fontBytes.isNotEmpty) {
    return sfpdf.PdfTrueTypeFont(fontBytes, size, style: style);
  }
  return sfpdf.PdfStandardFont(
    sfpdf.PdfFontFamily.helvetica,
    size,
    style: style,
  );
}

String _isoSafeText(String text, bool unicode) {
  if (unicode) return text;
  const map = {
    'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G',
    'ı': 'i', 'İ': 'I', 'ö': 'o', 'Ö': 'O',
    'ü': 'u', 'Ü': 'U', 'ç': 'c', 'Ç': 'C',
  };
  final sb = StringBuffer();
  for (final r in text.runes) {
    final ch = String.fromCharCode(r);
    if (map.containsKey(ch)) {
      sb.write(map[ch]);
    } else if ((r >= 32 && r <= 255) || r == 10 || r == 13) {
      sb.write(ch);
    } else {
      sb.write(' ');
    }
  }
  return sb.toString();
}

class ProViewerOps {
  static Future<Uint8List> compress(Uint8List bytes, String? pass) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        doc.compressionLevel = sfpdf.PdfCompressionLevel.best;
        doc.fileStructure.incrementalUpdate = false;
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> merge(List<Uint8List> pdfBytesList) {
    return Isolate.run(() async {
      final newDoc = sfpdf.PdfDocument();
      try {
        for (final pdfBytes in pdfBytesList) {
          final loaded = sfpdf.PdfDocument(inputBytes: pdfBytes);
          try {
            for (int i = 0; i < loaded.pages.count; i++) {
              copyPage(newDoc, loaded.pages[i]);
            }
          } finally {
            loaded.dispose();
          }
        }
        return Uint8List.fromList(await newDoc.save());
      } finally {
        newDoc.dispose();
      }
    });
  }

  static Future<String> extractText(Uint8List bytes, String? pass) {
    return Isolate.run(() {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        return sfpdf.PdfTextExtractor(doc).extractText();
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> split(
    Uint8List bytes,
    int startPage,
    int endPage,
    String? pass,
  ) {
    return Isolate.run(() async {
      final source = _openIsolateDoc(bytes, pass);
      final outDoc = sfpdf.PdfDocument();
      try {
        final total = source.pages.count;
        final from = startPage.clamp(1, total) - 1;
        final to = endPage.clamp(startPage, total) - 1;
        for (int i = from; i <= to; i++) {
          copyPage(outDoc, source.pages[i]);
        }
        return Uint8List.fromList(await outDoc.save());
      } finally {
        source.dispose();
        outDoc.dispose();
      }
    });
  }

  static Future<Uint8List> rotatePage(
    Uint8List bytes,
    int pageIndex,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        if (pageIndex >= 0 && pageIndex < doc.pages.count) {
          final page = doc.pages[pageIndex];
          page.rotation = sfpdf.PdfPageRotateAngle
              .values[(page.rotation.index + 1) % 4];
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> deletePage(
    Uint8List bytes,
    int pageIndex,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        if (doc.pages.count <= 1) {
          throw Exception('Tek sayfalik PDF belgesinin son sayfasi silinemez.');
        }
        doc.pages.removeAt(pageIndex);
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> watermark(
    Uint8List bytes,
    String text,
    Uint8List? fontBytes,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        final hasUni = fontBytes != null && fontBytes.isNotEmpty;
        final font = _isoFont(fontBytes, 42, style: sfpdf.PdfFontStyle.bold);
        final safe = _isoSafeText(text, hasUni);
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(211, 47, 47));
        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          final st = g.save();
          final sz = uprightGraphics(g, page.getClientSize(), page.rotation.index);
          g.setTransparency(0.25);
          g.translateTransform(sz.width / 2, sz.height / 2);
          g.rotateTransform(-45);
          g.drawString(
            safe,
            font,
            brush: brush,
            bounds: Rect.fromLTWH(-sz.width / 2, -35, sz.width, 70),
            format: sfpdf.PdfStringFormat(
              alignment: sfpdf.PdfTextAlignment.center,
              lineAlignment: sfpdf.PdfVerticalAlignment.middle,
            ),
          );
          g.restore(st);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> flatten(Uint8List bytes, String? pass) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        try {
          doc.form.flattenAllFields();
        } catch (_) {}
        for (int i = 0; i < doc.pages.count; i++) {
          try {
            doc.pages[i].annotations.flattenAllAnnotations();
          } catch (_) {}
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> removePassword(Uint8List bytes, String curPass) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, curPass);
      try {
        doc.security.userPassword = '';
        doc.security.ownerPassword = '';
        doc.security.permissions.clear();
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> addText(
    Uint8List bytes,
    int pageIndex,
    double x,
    double y,
    String text,
    double fontSize,
    int r,
    int g,
    int b,
    Uint8List? fontBytes,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        final page = doc.pages[pageIndex];
        final hasUni = fontBytes != null && fontBytes.isNotEmpty;
        final font = _isoFont(fontBytes, fontSize);
        final safe = _isoSafeText(text, hasUni);
        final availW = (page.size.width - x - 12).clamp(80.0, 500.0);
        page.graphics.drawString(
          safe,
          font,
          brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(r, g, b)),
          bounds: Rect.fromLTWH(
            x.clamp(8.0, page.size.width - 80),
            y.clamp(8.0, page.size.height - 24),
            availW,
            200,
          ),
        );
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

}

// ==================== DIYALOG YARDIMCILARI ====================

class ProViewerDialogs {

  static Future<Uint8List?> openSignatureVault(
    BuildContext context,
    void Function(String) snack,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final sigFile = File('${dir.path}/saved_signature.png');
    if (await sigFile.exists() && context.mounted) {
      final savedBytes = await sigFile.readAsBytes();
      if (!context.mounted) return null;
      final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 12, bottom: 6),
                child: Text(
                  'İmza Kasası',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                padding: const EdgeInsets.all(8),
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Image.memory(savedBytes, fit: BoxFit.contain),
              ),
              ListTile(
                leading: const Icon(Icons.check_circle_outline, color: Colors.green),
                title: const Text('Kayıtlı İmzamı Kullan'),
                onTap: () => Navigator.pop(ctx, 'use'),
              ),
              ListTile(
                leading: const Icon(Icons.draw_outlined),
                title: const Text('Yeni İmza Çiz (Kasayı Güncelle)'),
                onTap: () => Navigator.pop(ctx, 'new'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Kayıtlı İmzayı Sil'),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
            ],
          ),
        ),
      );
      if (choice == 'use') return savedBytes;
      if (choice == 'delete') {
        if (await sigFile.exists()) await sigFile.delete();
        snack('Kayıtlı imza silindi.');
        return null;
      }
      if (choice != 'new') return null;
    }

    if (!context.mounted) return null;
    final sigBytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) => const SignaturePadDialog(),
    );
    if (sigBytes != null) {
      await sigFile.writeAsBytes(sigBytes, flush: true);
    }
    return sigBytes;
  }

}
