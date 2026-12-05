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
      sfpdf.PdfSection? section;
      try {
        for (final pdfBytes in pdfBytesList) {
          final loaded = sfpdf.PdfDocument(inputBytes: pdfBytes);
          try {
            for (int i = 0; i < loaded.pages.count; i++) {
              final sp = loaded.pages[i];
              final template = sp.createTemplate();
              if (section == null || section.pageSettings.size != template.size) {
                section = newDoc.sections!.add();
                section.pageSettings.size = template.size;
                section.pageSettings.margins.all = 0;
              }
              final dp = section.pages.add();
              dp.graphics.drawPdfTemplate(template, Offset.zero);
              dp.rotation = sp.rotation;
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
        sfpdf.PdfSection? section;
        for (int i = from; i <= to; i++) {
          final sp = source.pages[i];
          final template = sp.createTemplate();
          if (section == null || section.pageSettings.size != template.size) {
            section = outDoc.sections!.add();
            section.pageSettings.size = template.size;
            section.pageSettings.margins.all = 0;
          }
          final dp = section.pages.add();
          dp.graphics.drawPdfTemplate(template, Offset.zero);
          dp.rotation = sp.rotation;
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
        doc.fileStructure.incrementalUpdate = false;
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
          final sz = page.getClientSize();
          final g = page.graphics;
          final st = g.save();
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

  static Future<Uint8List> protect(
    Uint8List bytes,
    String newPass,
    String? curPass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, curPass);
      try {
        doc.security.userPassword = newPass;
        doc.security.ownerPassword = newPass;
        doc.security.algorithm = sfpdf.PdfEncryptionAlgorithm.aesx256Bit;
        doc.security.permissions.addAll([
          sfpdf.PdfPermissionsFlags.print,
          sfpdf.PdfPermissionsFlags.copyContent,
        ]);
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

  static Future<Uint8List> addImage(
    Uint8List bytes,
    int pageIndex,
    double x,
    double y,
    Uint8List imgBytes,
    double w,
    double h,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        final page = doc.pages[pageIndex];
        final bmp = sfpdf.PdfBitmap(imgBytes);
        final ratio = bmp.width / bmp.height;
        final drawW = w.clamp(24.0, page.size.width - 16);
        final drawH =
            (h > 0 ? h : drawW / ratio).clamp(24.0, page.size.height - 16);
        final dx = (x - drawW / 2).clamp(0.0, page.size.width - drawW);
        final dy = (y - drawH / 2).clamp(0.0, page.size.height - drawH);
        page.graphics.drawImage(bmp, Rect.fromLTWH(dx, dy, drawW, drawH));
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> addStamp(
    Uint8List bytes,
    int pageIndex,
    double x,
    double y,
    String label,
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
        final font = _isoFont(fontBytes, 13, style: sfpdf.PdfFontStyle.bold);
        final safe = _isoSafeText(label, hasUni);
        const w = 136.0;
        const h = 42.0;
        final dx = (x - w / 2).clamp(8.0, page.size.width - w - 8);
        final dy = (y - h / 2).clamp(8.0, page.size.height - h - 8);
        final rect = Rect.fromLTWH(dx, dy, w, h);
        final pen = sfpdf.PdfPen(sfpdf.PdfColor(r, g, b), width: 2.2);
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(r, g, b));
        final gr = page.graphics;
        final st = gr.save();
        gr.setTransparency(0.88);
        gr.drawRectangle(pen: pen, bounds: rect);
        gr.drawString(
          safe,
          font,
          brush: brush,
          bounds: rect,
          format: sfpdf.PdfStringFormat(
            alignment: sfpdf.PdfTextAlignment.center,
            lineAlignment: sfpdf.PdfVerticalAlignment.middle,
          ),
        );
        gr.restore(st);
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> drawRedactBox(
    Uint8List bytes,
    int pageIndex,
    double x,
    double y,
    double w,
    double h,
    String? pass,
  ) {
    return Isolate.run(() async {
      final doc = _openIsolateDoc(bytes, pass);
      try {
        final page = doc.pages[pageIndex];
        final bw = w.clamp(24.0, page.size.width - 16);
        final bh = h.clamp(14.0, page.size.height - 16);
        final dx = (x - bw / 2).clamp(4.0, page.size.width - bw - 4);
        final dy = (y - bh / 2).clamp(4.0, page.size.height - bh - 4);
        page.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.black,
          bounds: Rect.fromLTWH(dx, dy, bw, bh),
        );
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  static Future<Uint8List> replacePageWithPng(
    Uint8List bytes,
    int pageIndex,
    Uint8List pagePng,
    String? pass,
  ) {
    return Isolate.run(() async {
      final src = _openIsolateDoc(bytes, pass);
      final out = sfpdf.PdfDocument();
      try {
        for (int i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final sec = out.sections!.add();
          sec.pageSettings.size = tpl.size;
          sec.pageSettings.margins.all = 0;
          final dp = sec.pages.add();
          if (i == pageIndex) {
            final bmp = sfpdf.PdfBitmap(pagePng);
            dp.graphics.drawImage(
              bmp,
              Rect.fromLTWH(0, 0, tpl.size.width, tpl.size.height),
            );
          } else {
            dp.graphics.drawPdfTemplate(tpl, Offset.zero);
          }
          dp.rotation = sp.rotation;
        }
        return Uint8List.fromList(await out.save());
      } finally {
        src.dispose();
        out.dispose();
      }
    });
  }
}

// ==================== DIYALOG YARDIMCILARI ====================

class ProViewerDialogs {
  static Future<String?> askText(
    BuildContext context, {
    required String title,
    required String hint,
    bool obscure = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: obscure,
          keyboardType: keyboardType,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  static Future<({String text, double fontSize, Color color})?> askAddText(
    BuildContext context,
  ) {
    final ctrl = TextEditingController();
    double fontSize = 16;
    Color selectedColor = Colors.black;
    return showDialog<({String text, double fontSize, Color color})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Sayfaya Metin Ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                maxLines: 3,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Eklenecek metni yazın...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Boyut: '),
                  Expanded(
                    child: Slider(
                      min: 10,
                      max: 36,
                      divisions: 13,
                      value: fontSize,
                      label: fontSize.round().toString(),
                      onChanged: (v) => setLocal(() => fontSize = v),
                    ),
                  ),
                  Text('${fontSize.round()}'),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final c in [
                    Colors.black,
                    Colors.blue.shade800,
                    Colors.red.shade700,
                    Colors.green.shade800,
                  ])
                    ChoiceChip(
                      label: const Text(''),
                      avatar: CircleAvatar(backgroundColor: c),
                      selected: selectedColor == c,
                      onSelected: (_) => setLocal(() => selectedColor = c),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, (
                  text: ctrl.text,
                  fontSize: fontSize,
                  color: selectedColor,
                ));
              },
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
  }

  static Future<(int, int)?> askPageRange(BuildContext context, int maxPage) {
    final startCtrl = TextEditingController(text: '1');
    final endCtrl = TextEditingController(text: '$maxPage');
    return showDialog<(int, int)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sayfa Aralığı Böl (1 - $maxPage)'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: startCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Başlangıç',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: endCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Bitiş',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () {
              final s = int.tryParse(startCtrl.text) ?? 1;
              final e = int.tryParse(endCtrl.text) ?? maxPage;
              if (s < 1 || e < s || e > maxPage) return;
              Navigator.pop(ctx, (s, e));
            },
            child: const Text('Ayır'),
          ),
        ],
      ),
    );
  }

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

  static Future<({String label, int r, int g, int b})?> pickStamp(
    BuildContext context,
  ) async {
    const stamps = [
      (label: 'ONAYLANDI', r: 46, g: 125, b: 50, color: Colors.green),
      (label: 'GİZLİ', r: 198, g: 40, b: 40, color: Colors.red),
      (label: 'TASLAK', r: 239, g: 108, b: 0, color: Colors.orange),
      (label: 'ACİL', r: 183, g: 28, b: 28, color: Colors.redAccent),
      (label: 'İNCELENDİ', r: 21, g: 101, b: 192, color: Colors.blue),
    ];
    bool addDate = true;
    int selected = 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Damga Seç'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(stamps.length, (i) {
                  final s = stamps[i];
                  return ChoiceChip(
                    label: Text(s.label),
                    selected: selected == i,
                    selectedColor: s.color.withValues(alpha: 0.2),
                    onSelected: (_) => setS(() => selected = i),
                  );
                }),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bugünün tarihini ekle'),
                value: addDate,
                onChanged: (v) => setS(() => addDate = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yerleştir'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    final st = stamps[selected];
    final now = DateTime.now();
    final dateStr =
        '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
    return (
      label: addDate ? '${st.label}\n$dateStr' : st.label,
      r: st.r,
      g: st.g,
      b: st.b,
    );
  }

  static Future<({Uint8List bytes, double width})?> pickImageToPlace(
    BuildContext context,
  ) async {
    final img = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 92,
    );
    if (img == null) return null;
    final bytes = await img.readAsBytes();
    if (!context.mounted) return null;
    double sizeW = 170;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Resim Boyutu'),
          content: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Küçük'),
                selected: sizeW == 110,
                onSelected: (_) => setS(() => sizeW = 110),
              ),
              ChoiceChip(
                label: const Text('Orta'),
                selected: sizeW == 170,
                onSelected: (_) => setS(() => sizeW = 170),
              ),
              ChoiceChip(
                label: const Text('Büyük'),
                selected: sizeW == 260,
                onSelected: (_) => setS(() => sizeW = 260),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Konum Seç'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    return (bytes: bytes, width: sizeW);
  }

  static Future<({double w, double h, bool destroyText})?> pickRedactOptions(
    BuildContext context,
  ) async {
    double w = 150;
    double h = 28;
    bool destroyText = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Sansür / Karartma'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Kutu Boyutu'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Küçük'),
                    selected: w == 95,
                    onSelected: (_) => setS(() {
                      w = 95;
                      h = 22;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Orta'),
                    selected: w == 150,
                    onSelected: (_) => setS(() {
                      w = 150;
                      h = 28;
                    }),
                  ),
                  ChoiceChip(
                    label: const Text('Geniş'),
                    selected: w == 240,
                    onSelected: (_) => setS(() {
                      w = 240;
                      h = 44;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tam kalıcı sansür'),
                subtitle: const Text(
                  'Alttaki yazının sonradan kopyalanmasını da engeller',
                ),
                value: destroyText,
                onChanged: (v) => setS(() => destroyText = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Karartılacak Yere Dokun'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    return (w: w, h: h, destroyText: destroyText);
  }
}
