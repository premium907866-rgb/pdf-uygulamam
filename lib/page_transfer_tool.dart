import 'tool_jobs.dart' show nativeArrange;
import 'page_copy.dart';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

// Seçilen sayfaları başka bir PDF'e kopyalar veya taşır. Orijinal dosyalara dokunmaz,
// sonuçlar yeni dosya olarak kütüphaneye kaydedilir.
class PageTransferTool {
  static List<int>? _parse(String text, int max) {
    final out = <int>[];
    for (final part in text.split(',')) {
      final p = part.trim();
      if (p.isEmpty) continue;
      final m = RegExp(r'^(\d+)\s*-\s*(\d+)$').firstMatch(p);
      if (m != null) {
        final a = int.parse(m.group(1)!);
        final b = int.parse(m.group(2)!);
        if (a < 1 || b > max || a > b) return null;
        for (var i = a; i <= b; i++) {
          if (!out.contains(i - 1)) out.add(i - 1);
        }
      } else {
        final n = int.tryParse(p);
        if (n == null || n < 1 || n > max) return null;
        if (!out.contains(n - 1)) out.add(n - 1);
      }
    }
    return out.isEmpty ? null : out;
  }

  // Once notlari koruyan yontem denenir; olmazsa sayfalar cizilerek kopyalanir.
  static Future<List<Uint8List?>> _work(Uint8List src, Uint8List dst, List<int> pages, bool move, bool atStart) async {
    final target = await nativeArrange([dst, src], (counts) {
      final old = [for (var p = 0; p < counts[0]; p++) (0, p)];
      final added = [for (final p in pages) (1, p)];
      return atStart ? [...added, ...old] : [...old, ...added];
    });
    if (target != null) {
      if (!move) return <Uint8List?>[target, null];
      final rest = await nativeArrange([src], (counts) => [
            for (var p = 0; p < counts[0]; p++)
              if (!pages.contains(p)) (0, p),
          ]);
      if (rest != null) return <Uint8List?>[target, rest];
    }
    return _drawPages(src, dst, pages, move, atStart);
  }

  static Future<List<Uint8List?>> _drawPages(Uint8List src, Uint8List dst, List<int> pages, bool move, bool atStart) {
    return Isolate.run<List<Uint8List?>>(() async {
      final s = sfpdf.PdfDocument(inputBytes: src);
      final t = sfpdf.PdfDocument(inputBytes: dst);
      try {
        var at = atStart ? 0 : t.pages.count;
        for (final p in pages) {
          final tpl = s.pages[p].createTemplate();
          final np = t.pages.insert(at, tpl.size, sfpdf.PdfMargins()..all = 0, s.pages[p].rotation, pageOrientation(tpl.size));
          np.graphics.drawPdfTemplate(tpl, Offset.zero, tpl.size);
          at++;
        }
        Uint8List? rest;
        if (move) {
          final desc = [...pages]..sort((a, b) => b.compareTo(a));
          for (final p in desc) {
            s.pages.removeAt(p);
          }
          rest = Uint8List.fromList(await s.save());
        }
        return <Uint8List?>[Uint8List.fromList(await t.save()), rest];
      } finally {
        s.dispose();
        t.dispose();
      }
    });
  }

  static void _msg(BuildContext c, String t) {
    if (!c.mounted) return;
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
  }

  static Future<void> run(BuildContext context) async {
    final sp = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (sp == null || !context.mounted) return;
    final srcBytes = await sp.readAsBytes();
    final srcName = sp.name as String;
    int count;
    try {
      final d = sfpdf.PdfDocument(inputBytes: srcBytes);
      count = d.pages.count;
      d.dispose();
    } catch (e) {
      _msg(context, 'PDF açılamadı: $e');
      return;
    }
    if (!context.mounted) return;

    final pagesCtrl = TextEditingController();
    var move = false;
    var atStart = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Sayfaları başka PDF\'e aktar'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$srcName ($count sayfa)', style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 10),
                TextField(
                  controller: pagesCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Sayfalar (örnek: 1-3, 5)', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Kopyala')),
                    ButtonSegment(value: true, label: Text('Taşı')),
                  ],
                  selected: {move},
                  onSelectionChanged: (s) => setS(() => move = s.first),
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Sonuna')),
                    ButtonSegment(value: true, label: Text('Başına')),
                  ],
                  selected: {atStart},
                  onSelectionChanged: (s) => setS(() => atStart = s.first),
                ),
                const SizedBox(height: 8),
                const Text('Sonra sayfaların ekleneceği PDF\'i seçeceksin.', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Devam')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final pages = _parse(pagesCtrl.text, count);
    if (pages == null) {
      _msg(context, 'Sayfa aralığı geçersiz.');
      return;
    }
    if (move && pages.length >= count) {
      _msg(context, 'Taşırken kaynakta en az bir sayfa kalmalı.');
      return;
    }
    final tp = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (tp == null || !context.mounted) return;
    final dstBytes = await tp.readAsBytes();
    final dstName = tp.name as String;
    if (!context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(children: [CircularProgressIndicator(), SizedBox(width: 16), Expanded(child: Text('Sayfalar aktarılıyor...'))]),
        ),
      ),
    );
    List<Uint8List?>? res;
    String? err;
    try {
      res = await _work(srcBytes, dstBytes, pages, move, atStart);
    } catch (e) {
      err = '$e';
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (!context.mounted) return;
    if (res == null || res[0] == null) {
      _msg(context, 'Aktarılamadı: ${err ?? ''}');
      return;
    }
    final outName = 'Eklenmis_$dstName';
    final file = await PdfService.saveBytesToLibrary(res[0]!, outName);
    if (res[1] != null) {
      await PdfService.saveBytesToLibrary(res[1]!, 'Kalan_$srcName');
    }
    if (!context.mounted) return;
    _msg(context, move ? '${pages.length} sayfa taşındı. Kaynak "Kalan_$srcName" olarak kaydedildi.' : '${pages.length} sayfa kopyalandı.');
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(initialBytes: res![0]!, title: outName, sourceFile: file, displayFile: file),
      ),
    );
  }
}
