import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'app_theme.dart';
import 'design.dart';
import 'img_pdf.dart';
import 'main.dart' show PdfService;
import 'open_handler.dart';
import 'ocr_tool.dart';
import 'paper_tool.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Ortadaki + dugmesi: PDF olustur (bos defter, kamera, galeri, dosya, metin, pano) ve dosya ice aktar.
class CreateHub {

  static Future<void> show(BuildContext context, {String initial = 'root'}) async {
    var level = initial;
    final choice = await showModalBottomSheet<String>(
      sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void pick(String key) {
            if (key == '_import') {
              set(() => level = key);
            } else {
              Navigator.pop(ctx, key);
            }
          }

          Widget row(String key, String title, String sub, IconData ic, {bool next = false}) => ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                leading: Icon(ic, color: AppTheme.text(ctx)),
                title: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                subtitle: Text(sub, style: TextStyle(fontSize: 12, color: AppTheme.sub(ctx))),
                trailing: next ? Icon(Icons.chevron_right_rounded, color: AppTheme.sub(ctx)) : null,
                onTap: () => pick(key),
              );
          Widget group(List<Widget> rows) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Ds.panel(ctx),
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < rows.length; i++) ...[
                        if (i > 0) Divider(height: 1, indent: 56, endIndent: 14, color: Ds.hair(ctx)),
                        rows[i],
                      ],
                    ],
                  ),
                ),
              );
          Widget big(String key, String title, IconData ic, Color c) => Expanded(
                child: Material(
                  color: c.withValues(alpha: AppTheme.isDark(ctx) ? 0.24 : 0.11),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => pick(key),
                    child: SizedBox(
                      height: 96,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(ic, color: c, size: 30),
                          const SizedBox(height: 8),
                          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                        ],
                      ),
                    ),
                  ),
                ),
              );
          final imp = level == '_import';
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(imp ? 4 : 16, 12, 16, 10),
                    child: Row(
                      children: [
                        if (imp) IconButton(tooltip: 'Geri', icon: const Icon(Icons.arrow_back_rounded), onPressed: () => set(() => level = 'root')),
                        Text(imp ? 'İçe aktar' : 'Oluştur', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                      ],
                    ),
                  ),
                  if (imp)
                    group([
                      row('gallery', 'Fotoğraflardan PDF', 'Galeriden resim seç', Icons.photo_library_outlined),
                      row('files', 'Dosyalardan resimle PDF', 'Dosya yöneticisinden resim seç', Icons.image_outlined),
                      row('clip', 'Panodan', 'Kopyalanan metinden PDF', Icons.content_paste),
                      row('ocr', 'Metin tara (OCR)', 'Resimdeki yazıyı metne çevir', Icons.document_scanner_outlined),
                    ])
                  else ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          big('paper', 'Yeni defter', Icons.menu_book_outlined, AppTheme.blue),
                          const SizedBox(width: 10),
                          big('camera', 'Belge tara', Icons.photo_camera_outlined, const Color(0xFF1E8E4E)),
                          const SizedBox(width: 10),
                          big('doc', 'Dosya yükle', Icons.upload_file_outlined, const Color(0xFF7A55D0)),
                        ],
                      ),
                    ),
                    group([
                      row('text', 'Hızlı not', 'Düşünceyi kaybetmeden yakala', Icons.sticky_note_2_outlined),
                      row('blank', 'Boş PDF', 'Boş A4 sayfa, hemen yaz ve çiz', Icons.insert_drive_file_outlined),
                      row('_import', 'İçe aktar', 'Fotoğraflar, dosyalar, pano', Icons.file_download_outlined, next: true),
                    ]),
                  ],
                  const SizedBox(height: 16),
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
          await _text(context, '', square: true);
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
        case 'open':
          await _openPdf(context);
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
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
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

  /// Ana ekran aracindan acilan hizli not.
  static Future<void> quickNote(BuildContext context) => _text(context, '', square: true);

  static Future<void> _text(BuildContext context, String initial, {bool square = false}) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: !square,
      builder: (ctx) => square ? _noteCard(ctx, bodyCtrl) : AlertDialog(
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
    final bytes = await PdfService.createPdfFromText(title: titleCtrl.text, body: bodyCtrl.text, square: square);
    final name = titleCtrl.text.trim().isNotEmpty ? '${titleCtrl.text.trim()}.pdf' : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: file)),
    );
  }

  static Widget _noteCard(BuildContext ctx, TextEditingController ctrl) {
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: AspectRatio(
        aspectRatio: 1,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(tooltip: 'Kapat', icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx, false)),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Kaydet',
                    icon: const Icon(Icons.check),
                    onPressed: () {
                      if (ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, true);
                    },
                  ),
                ],
              ),
              Expanded(
                child: TextField(
                  controller: ctrl,
                  autofocus: true,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Not yaz…',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.all(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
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

  // Yuklenen dosya once Dosyalar'a gider; acilinca son kullanilanlarda gorunur.
  static Future<void> _openPdf(BuildContext context) async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return;
    final f = await RecentStore.importToLibrary(picked);
    if (context.mounted) _msg(context, 'Dosyalar\'a eklendi: ${f.path.split('/').last}');
  }

  static Future<void> _openDoc(BuildContext context) async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'docx', 'xlsx', 'pptx', 'txt']);
    if (picked == null) return;
    final f = await RecentStore.importToLibrary(picked);
    if (context.mounted) _msg(context, 'Dosyalar\'a eklendi: ${f.path.split('/').last}');
  }
}
