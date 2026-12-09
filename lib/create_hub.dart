import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'img_pdf.dart';
import 'main.dart' show PdfService;
import 'new_docs_ui.dart';
import 'open_handler.dart';
import 'doc_pro.dart';
import 'slide_editor.dart';
import 'doc_editor.dart';
import 'ocr_tool.dart';
import 'paper_tool.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';

// Ortadaki + dugmesi: PDF olustur (bos defter, kamera, galeri, dosya, metin, pano), Word/Excel olustur ve ac/ice aktar.
class CreateHub {
  static Future<void> show(BuildContext context) async {
    final items = <(String, String, IconData)>[
      ('paper', 'Boş Defter', Icons.menu_book_outlined),
      ('camera', 'Kamera', Icons.photo_camera_outlined),
      ('gallery', 'Galeri', Icons.photo_library_outlined),
      ('files', 'Dosyadan Resim', Icons.image_outlined),
      ('text', 'Metin', Icons.text_snippet_outlined),
      ('clip', 'Panodan', Icons.content_paste),
      ('newword', 'Yeni Word', Icons.description),
      ('newxlsx', 'Yeni Excel', Icons.grid_on),
      ('open', 'PDF Aç', Icons.folder_open),
      ('slides', 'Slayt Oluştur', Icons.slideshow),
      ('wdoc', 'Belge Yaz', Icons.article_outlined),
      ('drafts', 'Taslaklarım', Icons.folder_special_outlined),
      ('doc', 'Belge Aç', Icons.description_outlined),
      ('ocr', 'Metin Tara (OCR)', Icons.document_scanner_outlined),
    ];
    final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF16181F),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Oluştur', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.88,
                  children: [
                    for (final it in items)
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.pop(ctx, it.$1),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: it.$1 == 'open' || it.$1 == 'doc' ? 0.04 : 0.08),
                            border: Border.all(color: Theme.of(ctx).colorScheme.onSurface.withValues(alpha: 0.12)),
                          ),
                          padding: const EdgeInsets.all(6),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(it.$3, size: 26, color: Theme.of(ctx).colorScheme.primary),
                              const SizedBox(height: 6),
                              Text(it.$2, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    try {
      switch (choice) {
        case 'paper':
          await PaperTool.run(context);
        case 'camera':
          await _camera(context);
        case 'gallery':
          await _gallery(context);
        case 'files':
          await _fileImages(context);
        case 'text':
          await _text(context, '');
        case 'clip':
          final d = await Clipboard.getData('text/plain');
          final t = d?.text ?? '';
          if (t.trim().isEmpty) {
            if (context.mounted) _msg(context, 'Panoda metin yok.');
          } else if (context.mounted) {
            await _text(context, t);
          }
        case 'newword':
          await NewDocs.create(context, word: true);
        case 'newxlsx':
          await NewDocs.create(context, word: false);
        case 'open':
          await _openPdf(context);
        case 'slides':
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const SlideEditorScreen()));
        case 'drafts':
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const DraftsScreen()));
        case 'wdoc':
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const DocProScreen()));
        case 'doc':
          await _openDoc(context);
        case 'ocr':
          await OcrTool.pick(context);
      }
    } catch (e) {
      if (context.mounted) _msg(context, 'İşlem tamamlanamadı: $e');
    }
  }

  static void _msg(BuildContext c, String t) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));
  }

  static Future<void> _finishImages(BuildContext context, List<Uint8List> list) async {
    if (list.isEmpty || !context.mounted) return;
    final bytes = await ImgPdf.edit(context, list);
    if (bytes == null || !context.mounted) return;
    final name = 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: file)),
    );
  }

  static Future<void> _camera(BuildContext context) async {
    final list = <Uint8List>[];
    while (true) {
      final p = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 92);
      if (p == null) break;
      list.add(await p.readAsBytes());
      if (!context.mounted) return;
      final more = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${list.length} sayfa eklendi'),
          content: const Text('Bir sayfa daha çekmek ister misiniz?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bitir')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bir tane daha')),
          ],
        ),
      );
      if (more != true) break;
    }
    if (context.mounted) await _finishImages(context, list);
  }

  static Future<void> _gallery(BuildContext context) async {
    final images = await ImagePicker().pickMultiImage(imageQuality: 92);
    final list = <Uint8List>[];
    for (final x in images) {
      list.add(await x.readAsBytes());
    }
    if (context.mounted) await _finishImages(context, list);
  }

  static Future<void> _fileImages(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    final list = <Uint8List>[];
    for (final f in files) {
      list.add(await f.readAsBytes());
    }
    if (context.mounted) await _finishImages(context, list);
  }

  static Future<void> _text(BuildContext context, String initial) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Metinden PDF'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Başlık')),
              const SizedBox(height: 12),
              TextField(controller: bodyCtrl, maxLines: 8, decoration: const InputDecoration(labelText: 'İçerik')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(
            onPressed: () {
              if (bodyCtrl.text.trim().isEmpty && titleCtrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Oluştur'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final bytes = await PdfService.createPdfFromText(title: titleCtrl.text, body: bodyCtrl.text);
    final name = titleCtrl.text.trim().isNotEmpty ? '${titleCtrl.text.trim()}.pdf' : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: file)),
    );
  }

  static Future<void> _openPdf(BuildContext context) async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null || !context.mounted) return;
    final path = picked.path;
    File f;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      f = await RecentStore.adopt(File(path), picked.name);
    } else {
      f = await RecentStore.materialize(picked, (_) {});
    }
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: picked.name, displayFile: f)),
    );
  }

  static Future<void> _openDoc(BuildContext context) async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'docx', 'xlsx', 'pptx', 'txt']);
    if (picked == null || !context.mounted) return;
    final path = picked.path;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      await OpenHandler.open(context, path, picked.name);
    } else {
      final bytes = await picked.readAsBytes();
      if (!context.mounted) return;
      await OpenHandler.openBytes(context, bytes, picked.name);
    }
  }
}
