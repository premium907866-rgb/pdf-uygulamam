import 'dart:math' as math;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'tool_jobs.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'app_theme.dart';
import 'tools_hub.dart';
import 'tool_registry.dart';
import 'ocr_tool.dart';
import 'paper_tool.dart';
import 'notes_list.dart';
import 'page_numbers.dart';
import 'compare_tool.dart';
import 'page_transfer_tool.dart';
import 'batch_tool.dart';
import 'viewer_extras.dart';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'camscanner_tool.dart';
import 'docx_utils.dart';
import 'word_view.dart' show docxToPdf;
import 'main.dart' show PdfService;
import 'pro_converters.dart';
import 'pdf_to_word.dart';
import 'pro_tools.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'tool_studio.dart';
import 'trash_view.dart';
import 'extra_tools.dart';
export 'trash_view.dart' show TrashScreen;

// ==================== KÜTÜPHANE / ÇÖP KUTUSU YARDIMCILARI ====================

class LibraryService {
  static String baseName(String path) {
    final norm = path.replaceAll('\\', '/');
    return norm.substring(norm.lastIndexOf('/') + 1);
  }

  static Future<Directory> trashDir() async {
    final root = await PdfService.getSavedPdfsDir();
    final d = Directory('${root.path}/.trash');
    if (!await d.exists()) {
      await d.create(recursive: true);
    }
    return d;
  }

  static Future<String> uniquePath(Directory dir, String name) async {
    var candidate = '${dir.path}/$name';
    if (!await File(candidate).exists() && !await Directory(candidate).exists()) {
      return candidate;
    }
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    int i = 2;
    while (true) {
      candidate = '${dir.path}/${stem}_$i$ext';
      if (!await File(candidate).exists() && !await Directory(candidate).exists()) {
        return candidate;
      }
      i++;
    }
  }

  static Future<Directory> createFolder(Directory parent, String rawName) async {
    var clean = rawName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    clean = clean.replaceAll(RegExp(r'^\.+'), '');
    if (clean.isEmpty) clean = 'Klasor';
    final path = await uniquePath(parent, clean);
    return Directory(path).create(recursive: true);
  }
}

class TrashService {
  static Future<void> moveToTrash(File file) async {
    if (!await file.exists()) return;
    final trash = await LibraryService.trashDir();
    final name = '${DateTime.now().millisecondsSinceEpoch}__${LibraryService.baseName(file.path)}';
    final target = await LibraryService.uniquePath(trash, name);
    try {
      await file.rename(target);
    } catch (_) {
      await file.copy(target);
      await file.delete();
    }
  }

  static String displayName(String path) {
    final b = LibraryService.baseName(path);
    final i = b.indexOf('__');
    return i >= 0 ? b.substring(i + 2) : b;
  }
}

// ==================== ORTAK DİYALOGLAR ====================

Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  bool obscure = false,
  String okText = 'Tamam',
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        obscureText: obscure,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(okText)),
      ],
    ),
  );
}

// ==================== ARAÇLAR EKRANI ====================

class _ToolItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ToolItem(this.icon, this.label, this.color, this.onTap);
}

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _loading = false;

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(text)));
  }

  Future<T?> _busy<T>(Future<T> Function() job) async {
    if (mounted) setState(() => _loading = true);
    try {
      return await job();
    } catch (e) {
      _msg('Hata: $e');
      return null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _stripExt(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  Future<({String name, Uint8List bytes})?> _pickPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (name: picked.name as String, bytes: bytes);
  }

  Future<void> _openViewer(Uint8List bytes, String title, {File? sourceFile}) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: bytes,
          title: title,
          sourceFile: sourceFile,
          displayFile: sourceFile,
        ),
      ),
    );
  }

  Future<void> _saveAndOpen(Uint8List bytes, String name) async {
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    await _openViewer(bytes, name, sourceFile: file);
  }

  Future<void> _deliver(Uint8List bytes, String fileName) async {
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Cihaza kaydet'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Paylaş'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
          ],
        ),
      ),
    );
    if (choice == null) return;

    if (choice == 'save') {
      final saved = await FilePicker.saveFile(
        dialogTitle: 'Dosyayı Kaydet',
        fileName: fileName,
        bytes: bytes,
      );
      _msg(saved != null ? 'Dosya kaydedildi.' : 'Kaydetme iptal edildi.');
    } else {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/$fileName');
      await f.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(f.path)], subject: fileName),
      );
    }
  }

  Future<List<Uint8List>> _rasterPages(Uint8List bytes, double dpi) async {
    final out = <Uint8List>[];
    await for (final page in Printing.raster(bytes, dpi: dpi)) {
      out.add(await page.toPng());
    }
    return out;
  }

  // ---------- DÖNÜŞTÜR ----------

  Future<void> _imagesToPdf() async {
    final images = await _imagePicker.pickMultiImage(imageQuality: 92);
    if (images.isEmpty) return;
    final pdf = await _busy(() async {
      final list = <Uint8List>[];
      for (final img in images) {
        list.add(await img.readAsBytes());
      }
      return PdfService.imagesToPdf(list);
    });
    if (pdf == null) return;
    await _saveAndOpen(pdf, 'Resim_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  Future<void> _scanToPdf() async {
    final pages = <Uint8List>[];
    while (true) {
      final photo = await _imagePicker.pickImage(source: ImageSource.camera, imageQuality: 92);
      if (photo == null) break;
      pages.add(await photo.readAsBytes());
      if (!mounted) return;
      final more = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${pages.length}. sayfa eklendi'),
          content: const Text('Başka bir sayfa eklemek ister misiniz?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Bitir')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sayfa Ekle')),
          ],
        ),
      );
      if (more != true) break;
    }
    if (pages.isEmpty) return;
    final pdf = await _busy(() => PdfService.imagesToPdf(pages));
    if (pdf == null) return;
    await _saveAndOpen(pdf, 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf');
  }

  Future<void> _wordToPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['docx']);
    if (picked == null) return;
    final name = picked.name as String;
    final pdf = await _busy(() async {
      final bytes = await picked.readAsBytes();
      if (!mounted) throw 'İptal edildi.';
      return docxToPdf(context, bytes);
    });
    if (pdf == null) return;
    await _saveAndOpen(pdf, '${_stripExt(name)}.pdf');
  }

  Future<void> _pdfToWord() async {
    final p = await _pickPdf();
    if (p == null) return;
    final docx = await _busy(() async {
      final out = await PdfToWord.convertBytes(p.bytes);
      if (out == null) throw 'PDF içinde metin bulunamadı (taranmış olabilir).';
      return out;
    });
    if (docx == null) return;
    await _deliver(docx, '${_stripExt(p.name)}.docx');
  }

  Future<void> _textToPdf() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Metinden PDF Oluştur'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Başlık', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: bodyCtrl, maxLines: 7, decoration: const InputDecoration(labelText: 'İçerik', border: OutlineInputBorder())),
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
    if (ok != true) return;
    final bytes = await _busy(() => PdfService.createPdfFromText(title: titleCtrl.text, body: bodyCtrl.text));
    if (bytes == null) return;
    final fileName = titleCtrl.text.trim().isNotEmpty ? '${titleCtrl.text.trim()}.pdf' : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
    await _saveAndOpen(bytes, fileName);
  }

  Future<void> _pdfToImages() async {
    final p = await _pickPdf();
    if (p == null) return;
    final stem = _stripExt(p.name);
    final files = await _busy(() => rasterToFiles(p.bytes, dpi: 150, folder: 'pdf_sayfa', stem: stem));
    if (files == null) return;
    await SharePlus.instance.share(ShareParams(files: files, subject: '$stem (${files.length} resim)'));
  }

  Future<Uint8List> _stitchVertical(List<Uint8List> pngs) async {
    final images = <ui.Image>[];
    for (final png in pngs) {
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      images.add(frame.image);
    }
    int width = 0;
    int height = 0;
    for (final im in images) {
      if (im.width > width) width = im.width;
      height += im.height;
    }
    const maxHeight = 16000;
    final scale = height > maxHeight ? maxHeight / height : 1.0;
    final outW = (width * scale).round();
    final outH = (height * scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()), Paint()..color = const Color(0xFFFFFFFF));
    double y = 0;
    for (final im in images) {
      final dw = im.width * scale;
      final dh = im.height * scale;
      final dx = (outW - dw) / 2;
      canvas.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), Rect.fromLTWH(dx, y, dw, dh), Paint()..filterQuality = FilterQuality.high);
      y += dh;
    }
    final picture = recorder.endRecording();
    final result = await picture.toImage(outW, outH);
    final data = await result.toByteData(format: ui.ImageByteFormat.png);
    for (final im in images) { im.dispose(); }
    result.dispose();
    return data!.buffer.asUint8List();
  }

  Future<void> _pdfToLongImage() async {
    final p = await _pickPdf();
    if (p == null) return;
    final png = await _busy(() async {
      // Resim yuksekligi sinirli: cozunurluk bastan buna gore secilir,
      // boylece cok sayfali belgede bellek tasmaz.
      rx.pdfrxFlutterInitialize();
      final doc = await rx.PdfDocument.openData(p.bytes, sourceName: 'uzun-${DateTime.now().microsecondsSinceEpoch}');
      var total = 0.0;
      for (final page in doc.pages) {
        total += page.height;
      }
      final count = doc.pages.length;
      await doc.dispose();
      final dpi = total <= 0 ? 110.0 : math.min(110.0, 16000 * 72 / total);
      if (dpi < 30) throw '$count sayfa tek resim için çok fazla. Önce PDF Böl ile küçültün.';
      final pages = await _rasterPages(p.bytes, dpi);
      if (pages.isEmpty) throw 'Sayfalar okunamadı.';
      return _stitchVertical(pages);
    });
    if (png == null) return;
    await _deliver(png, '${_stripExt(p.name)}_uzun.png');
  }

  // ---------- DÜZENLE ----------

  // Secilen PDF Dosyalar'a kopyalanir ve yeni okuyucuda ilgili aracla acilir.
  Future<void> _openForEdit(String action) async {
    final p = await _pickPdf();
    if (p == null) return;
    final file = await _libraryCopy(p.bytes, p.name);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BigPdfViewerScreen(file: file, title: file.path.split('/').last, startAction: action),
      ),
    );
  }

  // Ayni adda farkli bir belge varsa uzerine yazmaz.
  Future<File> _libraryCopy(Uint8List bytes, String name) async {
    final dir = await PdfService.getSavedPdfsDir();
    final stem = _stripExt(name);
    var candidate = '$stem.pdf';
    for (var i = 2; await File('${dir.path}/$candidate').exists(); i++) {
      final old = File('${dir.path}/$candidate');
      if (await old.length() == bytes.length && listEquals(await old.readAsBytes(), bytes)) return old;
      candidate = '$stem ($i).pdf';
    }
    return PdfService.saveBytesToLibrary(bytes, candidate);
  }

  // ---------- YÖNET ----------

  Future<void> _importFiles() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (files.isEmpty) return;
    final count = await _busy(() async {
      int n = 0;
      for (final f in files) {
        final bytes = await f.readAsBytes();
        await PdfService.saveBytesToLibrary(bytes, f.name as String);
        n++;
      }
      return n;
    });
    if (count != null) _msg('$count PDF kütüphaneye aktarıldı.');
  }

  Future<void> _createFolder() async {
    final name = await _askText(context, title: 'Klasör Oluştur', label: 'Klasör adı', okText: 'Oluştur');
    if (name == null || name.trim().isEmpty) return;
    final root = await PdfService.getSavedPdfsDir();
    await LibraryService.createFolder(root, name);
    _msg('Klasör oluşturuldu.');
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const StudioFilesScreen()));
  }

  Future<void> _openTrash() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const StudioTrashScreen()));
  }

  Future<void> _printPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    try {
      await PdfService.printPdf(p.bytes, p.name);
    } catch (e) {
      _msg('Yazdırma hatası: $e');
    }
  }

  // ---------- DİĞER ----------

  Future<void> _mergePdfs() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const MergeStudioScreen()));
  }

  Future<void> _splitPdf() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SplitStudioScreen()));
  }

  Future<void> _compressPdf() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const CompressStudioScreen()));
  }

  Future<void> _lockPdf() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const LockStudioScreen()));
  }

  Future<void> _unlockPdf() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const LockStudioScreen(unlock: true)));
  }

  Widget _tile(_ToolItem t) {
    ToolRegistry.reg(t.icon, t.label, t.color, t.onTap);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            CircleAvatar(radius: 26, backgroundColor: t.color.withValues(alpha: 0.15), child: Icon(t.icon, color: t.color)),
            const SizedBox(height: 6),
            Text(t.label, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<_ToolItem> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.72,
          children: items.map(_tile).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    ToolRegistry.reg(Icons.edit_document, 'Form Doldur', Colors.indigo, () => ViewerExtras.fillFormPick(context));
    ToolRegistry.reg(Icons.format_list_numbered, 'Gelişmiş Sayfa Numarası', Colors.deepPurple, () => PageNumberTool.run(context));
    ToolRegistry.reg(Icons.compare, 'PDF Karşılaştır', Colors.teal, () => CompareTool.run(context));
    ToolRegistry.reg(Icons.sticky_note_2_outlined, 'Vurgu ve Notlar', Colors.amber.shade800, () => NotesList.pick(context));
    ToolRegistry.reg(Icons.note_add_outlined, 'Boş Defter', Colors.indigo, () => PaperTool.run(context));
    ToolRegistry.reg(Icons.manage_search, 'OCR (Metin Tanıma)', Colors.teal, () => OcrTool.pick(context));
    ToolRegistry.reg(Icons.drive_file_move_outlined, 'Sayfaları Başka PDF\'e Kopyala / Taşı', Colors.deepPurple, () => PageTransferTool.run(context));
    ToolRegistry.reg(Icons.compress, 'Toplu Sıkıştır', Colors.orange, () => BatchTool.compress(context));
    ToolRegistry.reg(Icons.dynamic_feed_rounded, 'Toplu Dönüştür', Colors.teal, () => BatchTool.convert(context));
    ToolRegistry.reg(Icons.healing_outlined, 'Bozuk PDF Onar', Colors.green, () => ExtraTools.repair(context));
    ToolRegistry.reg(Icons.vertical_split_outlined, 'Üst / Alt Bilgi', Colors.blueGrey, () => ExtraTools.headerFooter(context));
    ToolRegistry.reg(Icons.dynamic_form_outlined, 'Form Alanı Ekle', Colors.indigo, () => ExtraTools.formFields(context));
    ToolRegistry.reg(Icons.language, 'Web Sayfasından PDF', Colors.blue, () => ExtraTools.webToPdf(context));
    return Scaffold(
      body: Stack(
        children: [
          Offstage(
            child: Column(
            children: [
              _section('Temel Araçlar', [
                _ToolItem(Icons.call_merge, 'PDF Birleştir', Colors.amber.shade800, _mergePdfs),
                _ToolItem(Icons.compress, 'Sıkıştır', Colors.orange, _compressPdf),
                _ToolItem(Icons.article_outlined, 'PDF\'den Word\'e', Colors.red, _pdfToWord),
                _ToolItem(Icons.draw_outlined, 'İmzala', Colors.deepPurple, () => _openForEdit('sign')),
              ]),
              _section('Dönüştür', [
                _ToolItem(Icons.image_outlined, 'Resimden PDF\'ye', Colors.blue, _imagesToPdf),
                _ToolItem(Icons.document_scanner_outlined, 'Hızlı Tara (Kamera)', Colors.green, _scanToPdf),
                _ToolItem(Icons.description_outlined, 'Word\'ten PDF\'e', Colors.lightBlue, _wordToPdf),
                _ToolItem(Icons.text_snippet_outlined, 'Metinden PDF\'ye', Colors.amber.shade800, _textToPdf),
                _ToolItem(Icons.photo_library_outlined, 'PDF → Resim (Sayfalar)', Colors.deepOrange, _pdfToImages),
                _ToolItem(Icons.view_day_outlined, 'PDF\'yi uzun resme dönüştür', Colors.indigo, _pdfToLongImage),
              ]),
              _section('Düzenle', [
                _ToolItem(Icons.edit_note, 'Metni Düzelt', Colors.cyan, () => _openForEdit('fix')),
                _ToolItem(Icons.text_fields, 'Metin ekle', Colors.blueAccent, () => _openForEdit('text')),
                _ToolItem(Icons.sticky_note_2_outlined, 'Not ekle', Colors.deepOrangeAccent, () => _openForEdit('postit')),
              ]),
              _section('Yönet', [
                _ToolItem(Icons.file_download_outlined, 'Dosya İçe Aktar', Colors.blue, _importFiles),
                _ToolItem(Icons.create_new_folder_outlined, 'Klasör oluştur', Colors.indigoAccent, _createFolder),
                _ToolItem(Icons.delete_outline, 'Geri dönüşüm kutusu', Colors.teal, _openTrash),
                _ToolItem(Icons.print_outlined, 'Yazdır', Colors.deepOrange, _printPdf),
              ]),
              const ProConvertersSection(),
              const CamScannerSection(),
              const ProToolsSection(),
              _section('Diğer', [
                _ToolItem(Icons.call_split, 'PDF Böl', Colors.green, _splitPdf),
                _ToolItem(Icons.lock_outline, 'PDF Şifrele', Colors.redAccent, _lockPdf),
                _ToolItem(Icons.lock_open_outlined, 'PDF Kilidini Aç', Colors.indigo, _unlockPdf),
              ]),
            ],
            ),
          ),
          const ToolsHubView(),
          if (_loading)
            Container(color: Colors.black38, child: const Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }
}

// ==================== DOSYALARIM (KLASÖRLER) ====================

