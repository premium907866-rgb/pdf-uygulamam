import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'app_theme.dart';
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
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Ortadaki + dugmesi: PDF olustur (bos defter, kamera, galeri, dosya, metin, pano), Word/Excel olustur ve ac/ice aktar.
class CreateHub {
  // Ana sayfadaki "Hızlı Not" ve "Tara" kısayolları için.
  static Future<void> quickNote(BuildContext context) => _text(context, '');
  static Future<void> scan(BuildContext context) => _camera(context);

  static Future<void> show(BuildContext context, {String initial = 'root'}) async {
    var level = initial;
    final choice = await showModalBottomSheet<String>(
      sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget row(String key, String title, IconData ic, {String? sub, bool next = false}) => ListTile(
                minVerticalPadding: 0,
                contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
                leading: Icon(ic, color: AppTheme.accent(ctx)),
                title: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.text(ctx))),
                subtitle: sub == null ? null : Text(sub, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
                trailing: next ? Icon(Icons.chevron_right_rounded, color: AppTheme.sub(ctx)) : null,
                onTap: () {
                  if (key == '_import' || key == '_new') {
                    set(() => level = key);
                  } else if (key == '_back') {
                    set(() => level = 'root');
                  } else {
                    Navigator.pop(ctx, key);
                  }
                },
              );
          final title = level == '_import' ? 'İçe aktar' : (level == '_new' ? 'Yeni belge' : 'Oluştur');
          final List<Widget> rows;
          if (level == '_import') {
            rows = [
              row('_back', 'Geri', Icons.arrow_back_rounded),
              row('gallery', 'Fotoğraflardan PDF', Icons.photo_library_outlined, sub: 'Galeriden resim seç'),
              row('files', 'Dosyalardan resimle PDF', Icons.image_outlined, sub: 'Dosya yöneticisinden resim seç'),
              row('clip', 'Panodan', Icons.content_paste, sub: 'Kopyalanan metinden PDF'),
              row('ocr', 'Metin tara (OCR)', Icons.document_scanner_outlined, sub: 'Resimdeki yazıyı metne çevir'),
            ];
          } else if (level == '_new') {
            rows = [
              row('_back', 'Geri', Icons.arrow_back_rounded),
              row('newword', 'Word belgesi', Icons.description),
              row('newxlsx', 'Excel tablosu', Icons.grid_on),
              row('slides', 'Slayt sunusu', Icons.slideshow),
              row('wdoc', 'Belge yaz', Icons.article_outlined, sub: 'Biçimli yazı belgesi'),
            ];
          } else {
            rows = [
              row('paper', 'Yeni defter', Icons.menu_book_outlined, sub: 'Boş sayfa veya şablonla başla'),
              row('blank', 'Boş PDF', Icons.insert_drive_file_outlined, sub: 'Boş A4 sayfa, hemen yaz ve çiz'),
              row('camera', 'Belge tara', Icons.photo_camera_outlined, sub: 'Kamerayla çek, PDF\'e çevir'),
              row('doc', 'Dosya yükle', Icons.upload_file_outlined, sub: 'Cihazdan PDF, Word, Excel seç'),
              row('text', 'Hızlı not', Icons.text_snippet_outlined, sub: 'Düşünceyi kaybetmeden yakala'),
              row('_import', 'İçe aktar', Icons.file_download_outlined, sub: 'Dosyalar, fotoğraflar, pano', next: true),
              const Divider(height: 8),
              row('_new', 'Yeni belge', Icons.note_add_outlined, sub: 'Word, Excel, Slayt, Belge yaz', next: true),
              row('drafts', 'Taslaklarım', Icons.folder_special_outlined),
            ];
          }
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Text(title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  ),
                  ...rows,
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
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
        case 'blank':
          await _blank(context);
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
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, content: Text(t)));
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

  static Future<void> _blank(BuildContext context) async {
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
