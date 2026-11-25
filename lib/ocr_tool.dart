import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

// Taranmis (resim) PDF'i aranabilir yapar: sayfa gorunumu aynen kalir, uzerine gorunmez metin eklenir.
// Cihaz icinde calisir, internet gerekmez.
class OcrTool {
  static Future<void> pick(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    await run(context, bytes, picked.name);
  }

  static Future<void> run(
    BuildContext context,
    Uint8List bytes,
    String name,
  ) async {
    final progress = ValueNotifier<String>('Hazırlanıyor…');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(
                child: ValueListenableBuilder<String>(
                  valueListenable: progress,
                  builder: (_, v, __) => Text(v),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    Uint8List? out;
    var words = 0;
    String? err;
    try {
      final r = await _ocr(bytes, (t) => progress.value = t);
      out = r.$1;
      words = r.$2;
    } catch (e) {
      err = '$e';
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    progress.dispose();
    if (!context.mounted) return;
    final sm = ScaffoldMessenger.of(context);
    if (err != null) {
      sm.showSnackBar(SnackBar(content: Text('OCR hatası: $err')));
      return;
    }
    if (out == null || words == 0) {
      sm.showSnackBar(
        const SnackBar(content: Text('Sayfalarda okunabilir yazı bulunamadı.')),
      );
      return;
    }
    var stem = name;
    if (stem.toLowerCase().endsWith('.pdf')) {
      stem = stem.substring(0, stem.length - 4);
    }
    final outName = 'OCR_$stem.pdf';
    final file = await PdfService.saveBytesToLibrary(out, outName);
    if (!context.mounted) return;
    sm.showSnackBar(
      SnackBar(content: Text('$words kelime okundu. Artık içinde arama yapabilirsin.')),
    );
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: out,
          title: outName,
          sourceFile: file,
          displayFile: file,
        ),
      ),
    );
  }

  static Future<(Uint8List, int)> _ocr(
    Uint8List bytes,
    void Function(String) say,
  ) async {
    Uint8List? fontBytes;
    try {
      final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      fontBytes = d.buffer.asUint8List();
    } catch (_) {}
    final src = sf.PdfDocument(inputBytes: bytes);
    final out = sf.PdfDocument();
    final rec = TextRecognizer(script: TextRecognitionScript.latin);
    final tmp = await getTemporaryDirectory();
    final sf.PdfFont font = (fontBytes != null && fontBytes.isNotEmpty)
        ? sf.PdfTrueTypeFont(fontBytes, 10)
        : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 10);
    final brush = sf.PdfSolidBrush(sf.PdfColor(0, 0, 0));
    final total = src.pages.count;
    var words = 0;
    try {
      for (var i = 0; i < total; i++) {
        say('Sayfa ${i + 1} / $total okunuyor…');
        final sp = src.pages[i];
        final tpl = sp.createTemplate();
        final sec = out.sections!.add();
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        final dp = sec.pages.add();
        dp.graphics.drawPdfTemplate(tpl, Offset.zero);
        if (sp.rotation != sf.PdfPageRotateAngle.rotateAngle0) {
          dp.rotation = sp.rotation;
          continue;
        }
        Uint8List? png;
        var iw = 0;
        var ih = 0;
        await for (final r in Printing.raster(bytes, pages: [i], dpi: 200)) {
          png = await r.toPng();
          iw = r.width;
          ih = r.height;
          break;
        }
        if (png == null || iw == 0 || ih == 0) continue;
        final f = File('${tmp.path}/ocr_$i.png');
        await f.writeAsBytes(png, flush: true);
        final rt = await rec.processImage(InputImage.fromFilePath(f.path));
        try {
          await f.delete();
        } catch (_) {}
        final kx = tpl.size.width / iw;
        final ky = tpl.size.height / ih;
        final g = dp.graphics;
        for (final b in rt.blocks) {
          for (final l in b.lines) {
            for (final e in l.elements) {
              final t = e.text;
              if (t.trim().isEmpty) continue;
              final r = e.boundingBox;
              final w = r.width * kx;
              final h = r.height * ky;
              if (w < 1 || h < 1) continue;
              try {
                final tw = font.measureString(t).width;
                if (tw <= 0) continue;
                final sx = w / tw;
                final sy = h / font.height;
                final st = g.save();
                g.setTransparency(0.01);
                g.translateTransform(r.left * kx, r.top * ky);
                g.scaleTransform(sx, sy);
                g.drawString(t, font, brush: brush, bounds: const Rect.fromLTWH(0, 0, 0, 0));
                g.restore(st);
                words++;
              } catch (_) {}
            }
          }
        }
      }
      final res = Uint8List.fromList(await out.save());
      return (res, words);
    } finally {
      await rec.close();
      src.dispose();
      out.dispose();
    }
  }
}
