import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'main.dart' show PdfService;
import 'pdf_to_word.dart';
import 'pro_viewer_ops.dart';
import 'tools_screen.dart' show LibraryService;

// Toplu işlemler: birden çok PDF'i tek seferde sıkıştırır veya Word / metne dönüştürür.
class BatchTool {
  static String _stem(String n) {
    final dot = n.lastIndexOf('.');
    return dot > 0 ? n.substring(0, dot) : n;
  }

  static String _mb(int b) => '${(b / 1048576).toStringAsFixed(2)} MB';

  static Future<void> compress(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (files.isEmpty || !context.mounted) return;
    final prog = ValueNotifier<String>('Hazırlanıyor...');
    _progress(context, prog);
    final lines = <String>[];
    var saved = 0;
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final name = f.name as String;
      prog.value = '${i + 1} / ${files.length}\n$name';
      try {
        final bytes = await f.readAsBytes();
        final out = await ProViewerOps.compress(bytes, null);
        if (out.length < bytes.length) {
          await PdfService.saveBytesToLibrary(out, 'Sikistirilmis_$name');
          lines.add('$name: ${_mb(bytes.length)} → ${_mb(out.length)}');
          saved++;
        } else {
          lines.add('$name: zaten küçük, değişmedi');
        }
      } catch (e) {
        lines.add('$name: hata ($e)');
      }
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    prog.dispose();
    if (!context.mounted) return;
    await _summary(context, 'Toplu sıkıştırma', '$saved dosya sıkıştırıldı ve kütüphaneye kaydedildi.', lines);
  }

  static Future<void> convert(BuildContext context) async {
    final fmt = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(padding: EdgeInsets.all(16), child: Align(alignment: Alignment.centerLeft, child: Text('Hangi biçime dönüştürülsün?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)))),
            ListTile(leading: const Icon(Icons.description_outlined), title: const Text('Word (.docx)'), onTap: () => Navigator.pop(ctx, 'docx')),
            ListTile(leading: const Icon(Icons.text_snippet_outlined), title: const Text('Metin (.txt)'), onTap: () => Navigator.pop(ctx, 'txt')),
          ],
        ),
      ),
    );
    if (fmt == null || !context.mounted) return;
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (files.isEmpty || !context.mounted) return;
    final prog = ValueNotifier<String>('Hazırlanıyor...');
    _progress(context, prog);
    final lines = <String>[];
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/toplu_donusum');
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    await dir.create(recursive: true);
    final outFiles = <XFile>[];
    for (var i = 0; i < files.length; i++) {
      final f = files[i];
      final name = f.name as String;
      prog.value = '${i + 1} / ${files.length}\n$name';
      try {
        final bytes = await f.readAsBytes();
        final stem = _stem(name);
        if (fmt == 'docx') {
          final out = await PdfToWord.convertBytes(bytes);
          if (out == null) {
            lines.add('$name: dönüştürülemedi');
            continue;
          }
          final file = File(await LibraryService.uniquePath(dir, '$stem.docx'));
          await file.writeAsBytes(out, flush: true);
          outFiles.add(XFile(file.path));
        } else {
          final text = await ProViewerOps.extractText(bytes, null);
          if (text.trim().isEmpty) {
            lines.add('$name: metin bulunamadı');
            continue;
          }
          final file = File(await LibraryService.uniquePath(dir, '$stem.txt'));
          await file.writeAsString(text, flush: true);
          outFiles.add(XFile(file.path));
        }
        lines.add('$name: tamam');
      } catch (e) {
        lines.add('$name: hata ($e)');
      }
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    prog.dispose();
    if (!context.mounted) return;
    await _summary(context, 'Toplu dönüştürme', '${outFiles.length} / ${files.length} dosya dönüştürüldü.', lines);
    if (outFiles.isNotEmpty) {
      await SharePlus.instance.share(ShareParams(files: outFiles, subject: 'Dönüştürülen dosyalar'));
    }
  }

  static void _progress(BuildContext context, ValueNotifier<String> prog) {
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
                  valueListenable: prog,
                  builder: (_, v, __) => Text(v, maxLines: 3, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _summary(BuildContext context, String title, String head, List<String> lines) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(head, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(l, style: const TextStyle(fontSize: 12))),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }
}
