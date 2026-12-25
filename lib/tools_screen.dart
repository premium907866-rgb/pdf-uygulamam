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
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'camscanner_tool.dart';
import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_converters.dart';
import 'pdf_to_word.dart';
import 'pro_tools.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'tool_studio.dart';
import 'trash_view.dart';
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

  static Future<List<Directory>> listAllFolders() async {
    final root = await PdfService.getSavedPdfsDir();
    final result = <Directory>[];
    Future<void> walk(Directory d) async {
      await for (final e in d.list()) {
        if (e is Directory && !baseName(e.path).startsWith('.')) {
          result.add(e);
          await walk(e);
        }
      }
    }

    await walk(root);
    result.sort((a, b) => a.path.compareTo(b.path));
    return result;
  }

  static Future<File> moveFile(File file, Directory target) async {
    final newPath = await uniquePath(target, baseName(file.path));
    return file.rename(newPath);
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
    final target = '${trash.path}/$name';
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
      final text = DocxUtils.docxToText(bytes);
      if (text.isEmpty) throw 'Belgede okunabilir metin bulunamadı.';
      return PdfService.createPdfFromText(title: _stripExt(name), body: text);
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
    final pngs = await _busy(() => _rasterPages(p.bytes, 150));
    if (pngs == null || pngs.isEmpty) return;
    final dir = await getTemporaryDirectory();
    final stem = _stripExt(p.name);
    final files = <XFile>[];
    for (int i = 0; i < pngs.length; i++) {
      final f = File('${dir.path}/${stem}_sayfa_${i + 1}.png');
      await f.writeAsBytes(pngs[i], flush: true);
      files.add(XFile(f.path));
    }
    await SharePlus.instance.share(ShareParams(files: files, subject: '$stem (${pngs.length} resim)'));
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
      final pages = await _rasterPages(p.bytes, 110);
      if (pages.isEmpty) throw 'Sayfalar okunamadı.';
      return _stitchVertical(pages);
    });
    if (png == null) return;
    await _deliver(png, '${_stripExt(p.name)}_uzun.png');
  }

  // ---------- DÜZENLE ----------

  Future<void> _openForEdit(String hint) async {
    final p = await _pickPdf();
    if (p == null) return;
    _msg(hint);
    await _openViewer(p.bytes, p.name);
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

  Future<void> _managePages() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PageManagerScreen(bytes: p.bytes, name: p.name)));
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

  bool _hubTick = false;

  String _nk(String s) => s.replaceAll(RegExp(r'[^\wçğıöşüÇĞİÖŞÜ]'), '');

  Widget _glass(Widget inner) {
    return Container(
      margin: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Material(type: MaterialType.transparency, child: inner),
    );
  }

  Widget _hubTile(RegTool t, String label, bool pro) {
    return _glass(_hubTileInner(t, label, pro));
  }

  Widget _hubTileInner(RegTool t, String label, bool pro) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: t.color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(t.icon, color: t.color, size: 28),
                ),
                if (pro)
                  Positioned(
                    right: -8,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'PRO',
                        style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _hub(BuildContext context) {
    if (!_hubTick) {
      _hubTick = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    ToolRegistry.reg(Icons.edit_document, 'Form Doldur', Colors.indigo, () => ViewerExtras.fillFormPick(context));
    ToolRegistry.reg(Icons.format_list_numbered, 'Gelişmiş Sayfa Numarası', Colors.deepPurple, () => PageNumberTool.run(context));
    ToolRegistry.reg(Icons.compare, 'PDF Karşılaştır', Colors.teal, () => CompareTool.run(context));
    ToolRegistry.reg(Icons.sticky_note_2_outlined, 'Vurgu ve Notlar', Colors.amber.shade800, () => NotesList.pick(context));
    ToolRegistry.reg(Icons.note_add_outlined, 'Boş Defter', Colors.indigo, () => PaperTool.run(context));
    ToolRegistry.reg(Icons.manage_search, 'OCR (Metin Tanıma)', Colors.teal, () => OcrTool.pick(context));
    ToolRegistry.reg(Icons.drive_file_move_outlined, 'Sayfaları Başka PDF\'e Kopyala / Taşı', Colors.deepPurple, () => PageTransferTool.run(context));
    ToolRegistry.reg(Icons.compress, 'Toplu Sıkıştır', Colors.orange, () => BatchTool.compress(context));
    ToolRegistry.reg(Icons.dynamic_feed_rounded, 'Toplu Dönüştür', Colors.teal, () => BatchTool.convert(context));
    final byKey = <String, RegTool>{};
    for (final t in ToolRegistry.items.values) {
      byKey[_nk(t.label)] = t;
    }
    final used = <String>{};
    final cs = Theme.of(context).colorScheme;
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold);
    final descStyle = Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurface.withValues(alpha: 0.6));
    final out = <Widget>[];

    Widget? grid(List<(String, String, bool)> defs) {
      final tiles = <Widget>[];
      for (final d in defs) {
        final t = byKey[d.$1];
        if (t == null) continue;
        used.add(d.$1);
        tiles.add(_hubTile(t, d.$2, d.$3));
      }
      if (tiles.isEmpty) return null;
      return GridView.count(
        crossAxisCount: 4,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 0.72,
        children: tiles,
      );
    }

    void group(String title, String desc, List<(String, List<(String, String, bool)>)> parts) {
      final body = <Widget>[];
      for (final p in parts) {
        final g = grid(p.$2);
        if (g == null) continue;
        if (p.$1.isNotEmpty) {
          body.add(Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 2),
            child: Text(p.$1, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          ));
        }
        body.add(g);
      }
      if (body.isEmpty) return;
      out.add(Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                width: 4,
                height: 20,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFB388FF),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Expanded(child: Text(title, style: titleStyle)),
            ]),
            Text(desc, style: descStyle),
          ],
        ),
      ));
      out.addAll(body);
    }

    group('1. PDF İşlemleri', 'PDF dosyalarını birleştirme, ayırma ve sayfalarını düzenleme', [
      ('', [
        ('PDFBirleştir', 'PDF Birleştir', false),
        ('PDFBöl', 'PDF Böl', false),
        ('Sayfalarıyönet', 'Sayfaları Yönet', false),
        ('Sıkıştır', 'PDF Sıkıştır', false),
        ('TopluSıkıştır', 'Toplu Sıkıştır', false),
        ('SayfalarıBaşkaPDFeKopyalaTaşı', 'Sayfaları Başka PDF\'e Kopyala / Taşı', false),
        ('PDFDüzleştir', 'PDF Düzleştir', false),
        ('A4Standartlaştır', 'A4 Standartlaştır', false),
      ]),
    ]);
    group('2. PDF Düzenleyici', 'PDF içeriğine müdahale etme, yazı ve işaret ekleme', [
      ('', [
        ('MetniDüzelt', 'Metni Düzenle', false),
        ('Metinekle', 'Metin Ekle', false),
        ('Notekle', 'Not Ekle', false),
        ('BulDeğiştir', 'Bul ve Değiştir', true),
        ('FiligranEkle', 'Filigran Ekle', true),
        ('SayfaNoBates', 'Sayfa Numarası / Bates', true),
        ('İmzala', 'İmzala', false),
        ('FormDoldur', 'Form Doldur', false),
        ('BoşDefter', 'Boş Defter', false),
        ('VurguveNotlar', 'Vurgu ve Notlar', false),
        ('GelişmişSayfaNumarası', 'Gelişmiş Sayfa Numarası', false),
      ]),
    ]);
    group('3. PDF Dönüştürücü', "PDF'yi başka formatlara veya farklı dosyaları PDF'ye dönüştürme", [
      ("PDF'den diğer formatlara", [
        ('PDFdenWorde', "PDF'den Word'e", false),
        ('PDFExcelxlsx', "PDF'den Excel'e (.xlsx)", false),
        ('PDFPowerPoint', "PDF'den PowerPoint'e", true),
        ('PDFMetin', "PDF'den Metne", true),
        ('PDFJPG', "PDF'den JPG'ye", true),
        ('PDFResimSayfalar', "PDF'den Resme (Sayfalar)", false),
      ]),
      ("Diğer formatlardan PDF'ye", [
        ('WordtenPDFe', "Word'den PDF'ye", false),
        ('PowerPointPDF', "PowerPoint'ten PDF'ye", true),
        ('HTMLMDPDF', "HTML / Markdown'dan PDF'ye", true),
        ('MetindenPDFye', "Metinden PDF'ye", false),
        ('ResimdenPDFye', "Resimden PDF'ye", false),
      ]),
      ('Özel dönüştürme', [
        ('PDFPDFA', "PDF'den PDF/A'ya", true),
        ('TopluDönüştür', 'Toplu Dönüştür', false),
        ('PDFyiuzunresmedönüştür', "PDF'yi Uzun Resme Dönüştür", false),
      ]),
    ]);
    group('4. Tarama ve Görüntüleme', 'Kamera, belge tarama ve PDF içerisindeki görseller', [
      ('', [
        ('HızlıTaraKamera', 'Hızlı Tara (Kamera)', false),
        ('AkıllıBelgeTarayıcı', 'Akıllı Belge Tarayıcı', false),
        ('PDFiçindekiResimleriÇıkar', 'PDF İçindeki Resimleri Çıkar', false),
      ]),
    ]);
    group('5. Güvenlik ve Gizlilik', 'PDF dosyalarını koruma ve erişim izinlerini yönetme', [
      ('', [
        ('PDFŞifrele', 'PDF Şifrele', false),
        ('PDFKilidiniAç', 'PDF Kilidini Aç', false),
        ('İzinKilidiYazdırmaKopyalama', 'İzin Kilidi (Yazdırma / Kopyalama)', true),
        ('GizlilikMetadata', 'Gizlilik / Metadata', false),
      ]),
    ]);
    group('6. Dosya Yönetimi', 'Dosyalarını ve klasörlerini düzenleme', [
      ('', [
        ('DosyaİçeAktar', 'Dosya İçe Aktar', false),
        ('Klasöroluştur', 'Klasör Oluştur', false),
        ('Geridönüşümkutusu', 'Geri Dönüşüm Kutusu', false),
      ]),
    ]);
    group('7. Yazdırma', 'PDF belgelerini fiziksel çıktıya hazırlama', [
      ('', [
        ('Yazdır', 'Yazdır', false),
      ]),
    ]);
    group('8. Gelişmiş Araçlar', 'Daha özel ve profesyonel işlemler', [
      ('', [
        ('ProSayfaStüdyosu', 'Pro Sayfa Stüdyosu', true),
        ('PDFKarşılaştır', 'PDF Karşılaştır', false),
      ]),
    ]);

    final rest = <(String, String, bool)>[];
    for (final e in byKey.entries) {
      const hidden = {'PDFExcelCSV', 'ExcelCSVPDF'};
      if (!used.contains(e.key) && !hidden.contains(e.key)) rest.add((e.key, e.value.label, false));
    }
    group('Diğer Araçlar', 'Başka gruba girmeyen araçlar', [('', rest)]);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: out,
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
                _ToolItem(Icons.draw_outlined, 'İmzala', Colors.deepPurple, () => _openForEdit('Araç çubuğundan "İmza Kasası"nı seçin.')),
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
                _ToolItem(Icons.edit_note, 'Metni Düzelt', Colors.cyan, () => _openForEdit('Metin Ekle ile sayfaya yazı yazabilirsiniz.')),
                _ToolItem(Icons.text_fields, 'Metin ekle', Colors.blueAccent, () => _openForEdit('Araç çubuğundan "Metin Ekle"yi seçin.')),
                _ToolItem(Icons.sticky_note_2_outlined, 'Not ekle', Colors.deepOrangeAccent, () => _openForEdit('Araç çubuğundan "Not Ekle"yi seçin.')),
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
                _ToolItem(Icons.pages_outlined, 'Sayfaları yönet', Colors.deepPurple, _managePages),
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

// ==================== SAYFALARI YÖNET ====================

class _PageEntry {
  final int src;
  final Uint8List thumb;
  int turns = 0;
  int spin = 0;
  _PageEntry(this.src, this.thumb);
}

class PageManagerScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  const PageManagerScreen({super.key, required this.bytes, required this.name});

  @override
  State<PageManagerScreen> createState() => _PageManagerScreenState();
}

class _PageManagerScreenState extends State<PageManagerScreen> {
  List<_PageEntry> _pages = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entries = <_PageEntry>[];
      int i = 0;
      await for (final page in Printing.raster(widget.bytes, dpi: 40)) {
        entries.add(_PageEntry(i, await page.toPng()));
        i++;
      }
      if (mounted) setState(() { _pages = entries; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final src = sfpdf.PdfDocument(inputBytes: widget.bytes);
    final out = sfpdf.PdfDocument();
    for (final e in _pages) {
      final srcPage = src.pages[e.src];
      final template = srcPage.createTemplate();
      final section = out.sections!.add();
      section.pageSettings.size = template.size;
      section.pageSettings.margins.all = 0;
      final page = section.pages.add();
      page.graphics.drawPdfTemplate(template, Offset.zero);
      page.rotation = sfpdf.PdfPageRotateAngle.values[(srcPage.rotation.index + e.turns) % 4];
    }
    final bytes = Uint8List.fromList(await out.save());
    src.dispose();
    out.dispose();
    await PdfService.saveBytesToLibrary(bytes, 'Duzenlenmis_${widget.name}');
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Sayfaları Yönet', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
            ),
            onPressed: _saving || _loading
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _save();
                  },
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Kaydediliyor' : 'Kaydet (${_pages.length} sayfa)'),
          ),
        ),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: accent))
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Sıralamak için basılı tutup sürükle.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    buildDefaultDragHandles: false,
                    itemCount: _pages.length,
                    onReorder: (o, n) {
                      if (n > o) n -= 1;
                      HapticFeedback.selectionClick();
                      setState(() => _pages.insert(n, _pages.removeAt(o)));
                    },
                    itemBuilder: (context, i) {
                      final e = _pages[i];
                      return ReorderableDelayedDragStartListener(
                        key: ObjectKey(e),
                        index: i,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.card(context),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: AppTheme.line(context)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 60,
                                height: 78,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.line(context)),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: AnimatedRotation(
                                  turns: e.spin / 4.0,
                                  duration: const Duration(milliseconds: 320),
                                  curve: Curves.easeOutCubic,
                                  child: Image.memory(e.thumb, fit: BoxFit.contain),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Sayfa ${e.src + 1}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.text(context),
                                        )),
                                    Text('Sıra ${i + 1}',
                                        style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Döndür',
                                icon: Icon(Icons.rotate_right_rounded, color: accent),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    e.turns = (e.turns + 1) % 4;
                                    e.spin++;
                                  });
                                },
                              ),
                              IconButton(
                                tooltip: 'Sil',
                                icon: Icon(Icons.delete_outline_rounded,
                                    color: _pages.length > 1 ? Colors.red : AppTheme.sub(context)),
                                onPressed: _pages.length > 1
                                    ? () {
                                        HapticFeedback.mediumImpact();
                                        setState(() => _pages.removeAt(i));
                                      }
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}

// ==================== DOSYALARIM (KLASÖRLER) ====================

class FileManagerScreen extends StatefulWidget {
  final Directory? dir;
  const FileManagerScreen({super.key, this.dir});

  @override
  State<FileManagerScreen> createState() => _FileManagerScreenState();
}

class _FileManagerScreenState extends State<FileManagerScreen> {
  Directory? _current;
  Directory? _root;
  List<Directory> _folders = [];
  List<File> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final root = await PdfService.getSavedPdfsDir();
    final dir = widget.dir ?? root;
    final entities = await dir.list().toList();
    final folders = entities.whereType<Directory>().where((d) => !LibraryService.baseName(d.path).startsWith('.')).toList();
    final files = entities.whereType<File>().where((f) => f.path.toLowerCase().endsWith('.pdf')).toList();
    if (!mounted) return;
    setState(() { _root = root; _current = dir; _folders = folders; _files = files; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dosyalarım')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                ..._folders.map((d) => Card(child: ListTile(leading: const Icon(Icons.folder, color: Colors.amber), title: Text(LibraryService.baseName(d.path))))),
                ..._files.map((f) => Card(child: ListTile(leading: const Icon(Icons.picture_as_pdf, color: Colors.red), title: Text(LibraryService.baseName(f.path))))),
              ],
            ),
    );
  }
}
