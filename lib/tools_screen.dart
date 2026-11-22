  ),
            Limport 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'docx_utils.dart';
import 'main.dart';
import 'pro_tools.dart';

// ==================== KUTUPHANE / CÖP KUTUSU YARDIMCILARI ====================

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
    if (!await File(candidate).exists() &&
        !await Directory(candidate).exists()) {
      return candidate;
    }
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    int i = 2;
    while (true) {
      candidate = '${dir.path}/${stem}_$i$ext';
      if (!await File(candidate).exists() &&
          !await Directory(candidate).exists()) {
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
  /// Dosyayi kalici silmek yerine cop kutusuna tasir.
  static Future<void> moveToTrash(File file) async {
    if (!await file.exists()) return;
    final trash = await LibraryService.trashDir();
    final name =
        '${DateTime.now().millisecondsSinceEpoch}__${LibraryService.baseName(file.path)}';
    await file.rename('${trash.path}/$name');
  }

  static String displayName(String path) {
    final b = LibraryService.baseName(path);
    final i = b.indexOf('__');
    return i >= 0 ? b.substring(i + 2) : b;
  }
}

// ==================== ORTAK DIYALOGLAR ====================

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
        decoration: InputDecoration(
          labelText: label,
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
          child: Text(okText),
        ),
      ],
    ),
  );
}

// ==================== ARACLAR EKRANI ====================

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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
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

  Future<void> _openViewer(
    Uint8List bytes,
    String title, {
    File? sourceFile,
  }) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          initialBytes: bytes,
          title: title,
          sourceFile: sourceFile,
        ),
      ),
    );
  }

  Future<void> _saveAndOpen(Uint8List bytes, String name) async {
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    await _openViewer(bytes, name, sourceFile: file);
  }

  /// Tek bir cikti dosyasini paylasma veya cihaza kaydetme secenegi sunar.
  Future<void> _deliver(Uint8List bytes, String fileName) async {
    if (!mounted) return;
    final choice = await showModalBottomSheet<String>(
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

  // ---------- DONUSTUR ----------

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
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo == null) break;
      pages.add(await photo.readAsBytes());
      if (!mounted) return;
      final more = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${pages.length}. sayfa eklendi'),
          content: const Text('Başka bir sayfa taramak ister misiniz?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Bitir'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sayfa ekle'),
            ),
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
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['docx'],
    );
    if (picked == null) return;
    final name = picked.name as String;
    final pdf = await _busy(() async {
      final bytes = await picked.readAsBytes();
      final text = DocxUtils.docxToText(bytes);
      if (text.isEmpty) {
        throw 'Belgede okunabilir metin bulunamadı.';
      }
      return PdfService.createPdfFromText(title: _stripExt(name), body: text);
    });
    if (pdf == null) return;
    _msg('Not: Yalnızca metin aktarılır; resim ve tablolar dahil edilmez.');
    await _saveAndOpen(pdf, '${_stripExt(name)}.pdf');
  }

  Future<void> _pdfToWord() async {
    final p = await _pickPdf();
    if (p == null) return;
    final docx = await _busy(() async {
      final text = await PdfService.extractText(p.bytes);
      if (text.trim().isEmpty) {
        throw 'PDF içinde metin bulunamadı (taranmış/resim tabanlı olabilir).';
      }
      return DocxUtils.textToDocx(text);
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
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Başlık',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bodyCtrl,
                maxLines: 7,
                decoration: const InputDecoration(
                  labelText: 'İçerik',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () {
              if (bodyCtrl.text.trim().isEmpty &&
                  titleCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Oluştur'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final bytes = await _busy(
      () => PdfService.createPdfFromText(
        title: titleCtrl.text,
        body: bodyCtrl.text,
      ),
    );
    if (bytes == null) return;
    final fileName = titleCtrl.text.trim().isNotEmpty
        ? '${titleCtrl.text.trim()}.pdf'
        : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
    await _saveAndOpen(bytes, fileName);
  }

  Future<void> _pdfToImages() async {
    final p = await _pickPdf();
    if (p == null) return;
    final pngs = await _busy(() => _rasterPages(p.bytes, 150));
    if (pngs == null) return;
    if (pngs.isEmpty) {
      _msg('PDF sayfaları okunamadı. Şifreli olabilir.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final stem = _stripExt(p.name);
    final files = <XFile>[];
    for (int i = 0; i < pngs.length; i++) {
      final f = File('${dir.path}/${stem}_sayfa_${i + 1}.png');
      await f.writeAsBytes(pngs[i], flush: true);
      files.add(XFile(f.path));
    }
    await SharePlus.instance.share(
      ShareParams(files: [for (final f in files) f], subject: '$stem (${pngs.length} resim)'),
    );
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
    if (scale < 0.35) {
      for (final im in images) {
        im.dispose();
      }
      throw 'Sayfa sayısı çok fazla; uzun resim için daha az sayfalı bir PDF seçin.';
    }

    final outW = (width * scale).round();
    final outH = (height * scale).round();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    double y = 0;
    for (final im in images) {
      final dw = im.width * scale;
      final dh = im.height * scale;
      final dx = (outW - dw) / 2;
      canvas.drawImageRect(
        im,
        Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()),
        Rect.fromLTWH(dx, y, dw, dh),
        Paint()..filterQuality = FilterQuality.high,
      );
      y += dh;
    }

    final picture = recorder.endRecording();
    final result = await picture.toImage(outW, outH);
    final data = await result.toByteData(format: ui.ImageByteFormat.png);
    for (final im in images) {
      im.dispose();
    }
    result.dispose();
    if (data == null) throw 'Resim oluşturulamadı.';
    return data.buffer.asUint8List();
  }

  Future<void> _pdfToLongImage() async {
    final p = await _pickPdf();
    if (p == null) return;
    final png = await _busy(() async {
      final pages = await _rasterPages(p.bytes, 110);
      if (pages.isEmpty) {
        throw 'PDF sayfaları okunamadı. Şifreli olabilir.';
      }
      return _stitchVertical(pages);
    });
    if (png == null) return;
    await _deliver(png, '${_stripExt(p.name)}_uzun.png');
  }

  // ---------- DUZENLE ----------

  Future<void> _openForEdit(String hint) async {
    final p = await _pickPdf();
    if (p == null) return;
    _msg(hint);
    await _openViewer(p.bytes, p.name);
  }

  // ---------- YONET ----------

  Future<void> _importFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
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
    final name = await _askText(
      context,
      title: 'Klasör Oluştur',
      label: 'Klasör adı',
      okText: 'Oluştur',
    );
    if (name == null || name.trim().isEmpty) return;
    final root = await PdfService.getSavedPdfsDir();
    await LibraryService.createFolder(root, name);
    _msg('Klasör oluşturuldu.');
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FileManagerScreen()),
    );
  }

  Future<void> _openTrash() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const TrashScreen()),
    );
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

  // ---------- DIGER ----------

  Future<void> _mergePdfs() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.length < 2) {
      if (files.isNotEmpty) {
        _msg('Birleştirmek için en az 2 PDF seçmelisiniz.');
      }
      return;
    }
    final merged = await _busy(() async {
      final list = <Uint8List>[];
      for (final f in files) {
        list.add(await f.readAsBytes());
      }
      return PdfService.mergePdfs(list);
    });
    if (merged == null) return;
    await _saveAndOpen(
      merged,
      'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  Future<void> _splitPdf() async {
    final p = await _pickPdf();
    if (p == null) return;

    int total;
    try {
      final d = sfpdf.PdfDocument(inputBytes: p.bytes);
      total = d.pages.count;
      d.dispose();
    } catch (_) {
      _msg('PDF açılamadı. Şifreliyse önce "PDF Kilidini Aç" aracını kullanın.');
      return;
    }
    if (!mounted) return;

    final fromCtrl = TextEditingController(text: '1');
    final toCtrl = TextEditingController(text: '$total');
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('PDF Böl ($total sayfa)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: fromCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Başlangıç sayfası',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: toCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Bitiş sayfası',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'each'),
            child: const Text('Hepsini ayır'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'range'),
            child: const Text('Aralığı çıkar'),
          ),
        ],
      ),
    );
    if (action == null) return;

    final stem = _stripExt(p.name);

    if (action == 'each') {
      final done = await _busy(() async {
        for (int i = 1; i <= total; i++) {
          final out = await PdfService.splitOrExtractPages(
            bytes: p.bytes,
            startPage: i,
            endPage: i,
          );
          await PdfService.saveBytesToLibrary(out, '${stem}_sayfa_$i.pdf');
        }
        return total;
      });
      if (done != null) {
        _msg('$done sayfa ayrı PDF olarak kütüphaneye kaydedildi.');
      }
      return;
    }

    final from = int.tryParse(fromCtrl.text.trim()) ?? 1;
    final to = int.tryParse(toCtrl.text.trim()) ?? total;
    if (from < 1 || to < from || to > total) {
      _msg('Geçersiz sayfa aralığı (1-$total).');
      return;
    }
    final out = await _busy(
      () => PdfService.splitOrExtractPages(
        bytes: p.bytes,
        startPage: from,
        endPage: to,
      ),
    );
    if (out == null) return;
    await _saveAndOpen(out, '${stem}_$from-$to.pdf');
  }

  Future<void> _managePages() async {
    final p = await _pickPdf();
    if (p == null) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PageManagerScreen(bytes: p.bytes, name: p.name),
      ),
    );
  }

  Future<void> _compressPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    final comp = await _busy(() => PdfService.compressPdf(p.bytes));
    if (comp == null) return;
    final before = (p.bytes.length / 1024).toStringAsFixed(1);
    final after = (comp.length / 1024).toStringAsFixed(1);
    _msg('Boyut: $before KB -> $after KB');
    await _saveAndOpen(comp, 'Sikistirilmis_${p.name}');
  }

  Future<void> _lockPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    if (!mounted) return;
    final pw = await _askText(
      context,
      title: 'PDF Kilitle',
      label: 'Yeni şifre',
      obscure: true,
      okText: 'Kilitle',
    );
    if (pw == null || pw.isEmpty) return;
    final out = await _busy(
      () => PdfService.protectWithPassword(bytes: p.bytes, newPassword: pw),
    );
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out, 'Kilitli_${p.name}');
    _msg('Kilitli PDF kütüphaneye kaydedildi.');
  }

  Future<void> _unlockPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    if (!mounted) return;
    final pw = await _askText(
      context,
      title: 'PDF Kilidini Aç',
      label: 'Mevcut şifre',
      obscure: true,
      okText: 'Kilidi aç',
    );
    if (pw == null || pw.isEmpty) return;
    final out = await _busy(
      () => PdfService.removePassword(bytes: p.bytes, currentPassword: pw),
    );
    if (out == null) return;
    await _saveAndOpen(out, 'Kilitsiz_${p.name}');
  }

  // ---------- ARAYUZ ----------

  Widget _tile(_ToolItem t) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: t.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: t.color.withValues(alpha: 0.15),
              child: Icon(t.icon, color: t.color),
            ),
            const SizedBox(height: 6),
            Text(
              t.label,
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

  Widget _section(String title, List<_ToolItem> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Araçlar')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              const ProToolsSection(),
              _section('Dönüştür', [
                _ToolItem(Icons.image_outlined, 'Resimden PDF\'ye',
                    Colors.blue, _imagesToPdf),
                _ToolItem(Icons.document_scanner_outlined, 'PDF\'ye tara',
                    Colors.green, _scanToPdf),
                _ToolItem(Icons.description_outlined, 'Word\'ten PDF\'e',
                    Colors.lightBlue, _wordToPdf),
                _ToolItem(Icons.article_outlined, 'PDF\'den Word\'e',
                    Colors.red, _pdfToWord),
                _ToolItem(Icons.text_snippet_outlined, 'Metinden PDF\'ye',
                    Colors.amber.shade800, _textToPdf),
                _ToolItem(Icons.photo_library_outlined, 'PDF\'yi resme dönüştür',
                    Colors.deepOrange, _pdfToImages),
                _ToolItem(Icons.view_day_outlined,
                    'PDF\'yi uzun resme dönüştür', Colors.indigo,
                    _pdfToLongImage),
              ]),
              _section('Düzenle', [
                _ToolItem(
                  Icons.edit_note,
                  'Metin düzenleme',
                  Colors.cyan,
                  () => _openForEdit(
                    'Araç çubuğundan "Metin Ekle" ile sayfaya yeni metin yazabilirsiniz.',
                  ),
                ),
                _ToolItem(
                  Icons.text_fields,
                  'Metin ekle',
                  Colors.blueAccent,
                  () => _openForEdit('Araç çubuğundan "Metin Ekle"yi seçin.'),
                ),
                _ToolItem(
                  Icons.sticky_note_2_outlined,
                  'Not ekle',
                  Colors.deepOrangeAccent,
                  () => _openForEdit('Araç çubuğundan "Not Ekle"yi seçin.'),
                ),
                _ToolItem(
                  Icons.draw_outlined,
                  'İmzalamak',
                  Colors.deepPurple,
                  () => _openForEdit('Araç çubuğundan "İmza"yı seçin.'),
                ),
              ]),
              _section('Yönet', [
                _ToolItem(Icons.file_download_outlined, 'Dosyaları içe aktarın',
                    Colors.blue, _importFiles),
                _ToolItem(Icons.create_new_folder_outlined, 'Klasör oluştur',
                    Colors.indigoAccent, _createFolder),
                _ToolItem(Icons.delete_outline, 'Geri dönüşüm kutusu',
                    Colors.teal, _openTrash),
                _ToolItem(Icons.print_outlined, 'Yazdır', Colors.deepOrange,
                    _printPdf),
              ]),
              _section('Diğer', [
                _ToolItem(Icons.call_merge, 'PDF Birleştir', Colors.amber.shade800,
                    _mergePdfs),
                _ToolItem(Icons.call_split, 'PDF Böl', Colors.green, _splitPdf),
                _ToolItem(Icons.pages_outlined, 'Sayfaları yönet',
                    Colors.deepPurple, _managePages),
                _ToolItem(Icons.compress, 'Sıkıştır', Colors.orange,
                    _compressPdf),
                _ToolItem(Icons.lock_outline, 'PDF Kilitle', Colors.redAccent,
                    _lockPdf),
                _ToolItem(Icons.lock_open_outlined, 'PDF Kilidini Aç',
                    Colors.indigo, _unlockPdf),
              ]),
            ],
          ),
          if (_loading)
            Container(
              color: Colors.black38,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }
}

// ==================== SAYFALARI YONET ====================

class _PageEntry {
  final int src;
  final Uint8List thumb;
  int turns = 0;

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
  String? _error;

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
      if (!mounted) return;
      setState(() {
        _pages = entries;
        _loading = false;
        if (entries.isEmpty) {
          _error = 'Sayfalar okunamadı. PDF şifreli olabilir.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Sayfalar okunamadı: $e';
      });
    }
  }

  Future<Uint8List> _buildPdf() async {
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
      final base = srcPage.rotation.index;
      page.rotation =
          sfpdf.PdfPageRotateAngle.values[(base + e.turns) % 4];
    }
    final bytes = Uint8List.fromList(await out.save());
    src.dispose();
    out.dispose();
    return bytes;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final bytes = await _buildPdf();
      var stem = widget.name;
      if (stem.toLowerCase().endsWith('.pdf')) {
        stem = stem.substring(0, stem.length - 4);
      }
      await PdfService.saveBytesToLibrary(bytes, 'Duzenlenmis_$stem.pdf');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Düzenlenen PDF kütüphaneye kaydedildi.')),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kaydetme hatası: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sayfaları Yönet'),
        actions: [
          if (!_loading && _error == null)
            IconButton(
              tooltip: 'Kaydet',
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              onPressed: _saving ? null : _save,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.all(12),
                  buildDefaultDragHandles: false,
                  itemCount: _pages.length,
                  onReorder: (oldIndex, newIndex) {
                    setState(() {
                      if (newIndex > oldIndex) newIndex -= 1;
                      final item = _pages.removeAt(oldIndex);
                      _pages.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, i) {
                    final e = _pages[i];
                    return Card(
                      key: ObjectKey(e),
                      child: ListTile(
                        leading: SizedBox(
                          width: 52,
                          child: RotatedBox(
                            quarterTurns: e.turns,
                            child: Image.memory(e.thumb, fit: BoxFit.contain),
                          ),
                        ),
                        title: Text('Sayfa ${e.src + 1}'),
                        subtitle: Text('Yeni sıra: ${i + 1}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Döndür',
                              icon: const Icon(Icons.rotate_right),
                              onPressed: () =>
                                  setState(() => e.turns = (e.turns + 1) % 4),
                            ),
                            IconButton(
                              tooltip: 'Sil',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: _pages.length > 1
                                  ? () => setState(() => _pages.removeAt(i))
                                  : null,
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_handle),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

// ==================== DOSYALARIM (KLASORLER) ====================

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

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _load() async {
    final root = await PdfService.getSavedPdfsDir();
    final dir = widget.dir ?? root;
    final entities = await dir.list().toList();

    final folders = entities
        .whereType<Directory>()
        .where((d) => !LibraryService.baseName(d.path).startsWith('.'))
        .toList()
      ..sort((a, b) => LibraryService.baseName(a.path)
          .toLowerCase()
          .compareTo(LibraryService.baseName(b.path).toLowerCase()));

    final files = entities
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    if (!mounted) return;
    setState(() {
      _root = root;
      _current = dir;
      _folders = folders;
      _files = files;
      _loading = false;
    });
  }

  Future<void> _newFolder() async {
    final name = await _askText(
      context,
      title: 'Yeni Klasör',
      label: 'Klasör adı',
      okText: 'Oluştur',
    );
    if (name == null || name.trim().isEmpty || _current == null) return;
    await LibraryService.createFolder(_current!, name);
    await _load();
  }

  Future<void> _deleteFolder(Directory d) async {
    final isEmpty = await d.list().isEmpty;
    if (!isEmpty) {
      _msg('Klasör boş değil. Önce içindeki dosyaları taşıyın veya silin.');
      return;
    }
    await d.delete();
    await _load();
  }

  Future<void> _moveFile(File file) async {
    final root = _root;
    if (root == null) return;
    final folders = await LibraryService.listAllFolders();
    final targets = <Directory>[root, ...folders];
    if (!mounted) return;
    final target = await showDialog<Directory>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Klasöre taşı'),
        children: targets.map((t) {
          final label = t.path == root.path
              ? 'Ana klasör'
              : t.path.substring(root.path.length + 1);
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, t),
            child: Text(label),
          );
        }).toList(),
      ),
    );
    if (target == null) return;
    if (target.path == file.parent.path) return;
    await LibraryService.moveFile(file, target);
    await _load();
  }

  Future<void> _openFile(File file) async {
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          initialBytes: bytes,
          title: LibraryService.baseName(file.path),
          sourceFile: file,
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.dir == null
        ? 'Dosyalarım'
        : LibraryService.baseName(widget.dir!.path);
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Yeni klasör',
            icon: const Icon(Icons.create_new_folder_outlined),
            onPressed: _loading ? null : _newFolder,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_folders.isEmpty && _files.isEmpty)
              ? const Center(child: Text('Bu klasör boş.'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    ..._folders.map(
                      (d) => Card(
                        child: ListTile(
                          leading: const Icon(Icons.folder, color: Colors.amber),
                          title: Text(LibraryService.baseName(d.path)),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => FileManagerScreen(dir: d),
                              ),
                            );
                            await _load();
                          },
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'delete') _deleteFolder(d);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Klasörü sil (boşsa)'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    ..._files.map((f) {
                      final name = LibraryService.baseName(f.path);
                      final kb = (f.statSync().size / 1024).toStringAsFixed(1);
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            Icons.picture_as_pdf,
                            color: Colors.red.shade700,
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text('$kb KB'),
                          onTap: () => _openFile(f),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'share') {
                                final bytes = await f.readAsBytes();
                                await PdfService.sharePdf(bytes, name);
                              } else if (v == 'move') {
                                await _moveFile(f);
                              } else if (v == 'trash') {
                                await TrashService.moveToTrash(f);
                                _msg('Geri dönüşüm kutusuna taşındı.');
                                await _load();
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'share',
                                child: Text('Paylaş'),
                              ),
                              PopupMenuItem(
                                value: 'move',
                                child: Text('Klasöre taşı'),
                              ),
                              PopupMenuItem(
                                value: 'trash',
                                child: Text('Çöpe at'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}

// ==================== GERI DONUSUM KUTUSU ====================

class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<File> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final trash = await LibraryService.trashDir();
    final files = (await trash.list().toList()).whereType<File>().toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    if (!mounted) return;
    setState(() {
      _files = files;
      _loading = false;
    });
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _restore(File f) async {
    final root = await PdfService.getSavedPdfsDir();
    final target = await LibraryService.uniquePath(
      root,
      TrashService.displayName(f.path),
    );
    await f.rename(target);
    _msg('Geri yüklendi.');
    await _load();
  }

  Future<void> _deleteForever(File f) async {
    final ok = await _confirm('Bu dosya kalıcı olarak silinecek. Emin misiniz?');
    if (ok != true) return;
    await f.delete();
    await _load();
  }

  Future<void> _emptyTrash() async {
    if (_files.isEmpty) return;
    final ok = await _confirm('Çöp kutusundaki tüm dosyalar kalıcı olarak silinecek.');
    if (ok != true) return;
    for (final f in _files) {
      if (await f.exists()) await f.delete();
    }
    await _load();
  }

  Future<bool?> _confirm(String text) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Emin misiniz?'),
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Geri Dönüşüm Kutusu'),
        actions: [
          IconButton(
            tooltip: 'Kutuyu boşalt',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _files.isEmpty ? null : _emptyTrash,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _files.isEmpty
              ? const Center(child: Text('Geri dönüşüm kutusu boş.'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: _files.map((f) {
                    final name = TrashService.displayName(f.path);
                    return Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.picture_as_pdf,
                          color: Colors.grey.shade600,
                        ),
                        title: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Geri yükle',
                              icon: const Icon(Icons.restore),
                              onPressed: () => _restore(f),
                            ),
                            IconButton(
                              tooltip: 'Kalıcı sil',
                              icon: const Icon(
                                Icons.delete_forever,
                                color: Colors.red,
                              ),
                              onPressed: () => _deleteForever(f),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
    );
  }
}
