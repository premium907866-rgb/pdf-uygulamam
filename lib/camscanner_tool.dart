import 'tool_registry.dart';
import 'dart:convert';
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

import 'main.dart' show PdfService;
import 'scan_studio.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;

// ==================== CAMSCANNER GORUNTU FILTRELERI ====================

// ==================== CAMSCANNER TARAYICI EKRANI ====================

class CamScannerScreen extends StatefulWidget {
  final List<Uint8List> initialPhotos;

  const CamScannerScreen({super.key, required this.initialPhotos});

  @override
  State<CamScannerScreen> createState() => _CamScannerScreenState();
}

class _CamScannerScreenState extends State<CamScannerScreen> {

  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return ScanStudioScreen(initialPhotos: widget.initialPhotos);
  }

}

// ==================== CAMSCANNER & PRO EKSTRA ARACLAR BOLUMU ====================

class CamScannerSection extends StatefulWidget {
  const CamScannerSection({super.key});

  @override
  State<CamScannerSection> createState() => _CamScannerSectionState();
}

class _CamScannerSectionState extends State<CamScannerSection> {
  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(text)));
  }

  Future<T?> _busy<T>(String message, Future<T> Function() job) async {
    if (!mounted) return null;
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
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
    try {
      return await job();
    } catch (e) {
      _msg('Hata: $e');
      return null;
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _startCamScanner() async {
    final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.blue),
              title: const Text('Kamerayla Belge Çek'),
              subtitle: const Text('Otomatik gölge temizleme ve netleştirme'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.green),
              title: const Text('Galeriden Fotoğraf Seç'),
              subtitle: const Text('Var olan fotoğrafları netleştir'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    final picker = ImagePicker();
    final List<Uint8List> photos = [];
    if (choice == 'camera') {
      final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 92);
      if (photo != null) photos.add(await photo.readAsBytes());
    } else {
      final list = await picker.pickMultiImage(imageQuality: 92);
      for (final p in list) {
        photos.add(await p.readAsBytes());
      }
    }
    if (photos.isEmpty || !mounted) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CamScannerScreen(initialPhotos: photos),
      ),
    );
  }

  Future<void> _extractImagesFromPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null || !mounted) return;

    final out = await _busy('PDF sayfaları yüksek kalitede resme çevriliyor...', () async {
      final bytes = await picked.readAsBytes();
      final List<Uint8List> pngs = [];
      await for (final page in Printing.raster(bytes, dpi: 150)) {
        pngs.add(await page.toPng());
      }
      return pngs;
    });

    if (out == null || out.isEmpty || !mounted) return;

    final tmpBase = await getTemporaryDirectory();
    final dir = Directory('${tmpBase.path}/share_out');
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    await dir.create(recursive: true);
    final stem = picked.name.contains('.') ? picked.name.substring(0, picked.name.lastIndexOf('.')) : picked.name;
    final List<XFile> files = [];
    for (int i = 0; i < out.length; i++) {
      final f = File('${dir.path}/${stem}_sayfa_${i + 1}.png');
      await f.writeAsBytes(out[i], flush: true);
      files.add(XFile(f.path));
    }

    await SharePlus.instance.share(
      ShareParams(files: files, subject: '$stem (${out.length} Resim)'),
    );
    _msg('${out.length} sayfa resim olarak hazırlandı ve paylaşıldı.');
  }

  Future<void> _cleanMetadata() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null || !mounted) return;

    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    String? currentTitle;
    String? currentAuthor;
    try {
      final doc = sfpdf.PdfDocument(inputBytes: bytes);
      try {
        currentTitle = doc.documentInformation.title;
        currentAuthor = doc.documentInformation.author;
      } finally {
        doc.dispose();
      }
    } catch (e) {
      _msg('Hata: $e');
      return;
    }

    final titleCtrl = TextEditingController(text: currentTitle);
    final authorCtrl = TextEditingController(text: currentAuthor);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gizlilik ve Belge Bilgisi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('PDF içindeki yazar, başlık ve izleme bilgilerini temizleyin veya güncelleyin.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Başlık', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: authorCtrl, decoration: const InputDecoration(labelText: 'Yazar / Sahip', border: OutlineInputBorder())),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              titleCtrl.clear();
              authorCtrl.clear();
            },
            child: const Text('Tümünü Temizle'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    final cleanedBytes = await _busy('Belge bilgileri temizleniyor...', () async {
      final d = sfpdf.PdfDocument(inputBytes: bytes);
      d.documentInformation.title = titleCtrl.text.trim();
      d.documentInformation.author = authorCtrl.text.trim();
      d.documentInformation.creator = 'PDF';
      d.documentInformation.producer = 'PDF';
      d.documentInformation.subject = '';
      d.documentInformation.keywords = '';
      final outBytes = Uint8List.fromList(await d.save());
      d.dispose();
      return outBytes;
    });

    if (cleanedBytes == null) return;
    final stem = picked.name.contains('.') ? picked.name.substring(0, picked.name.lastIndexOf('.')) : picked.name;
    final saved = await PdfService.saveBytesToLibrary(cleanedBytes, 'Temiz_${stem}.pdf');
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: cleanedBytes,
          title: 'Temiz_${stem}.pdf',
          sourceFile: saved,
          displayFile: saved,
        ),
      ),
    );
    _msg('Gizli üstveriler temizlendi.');
  }

  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {
    ToolRegistry.reg(icon, label, color, onTap);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color),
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

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Row(
            children: [
              Text(
                'Belge Tarayıcı & Stüdyo',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'NETLEŞTİRME',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.blue.shade900,
                  ),
                ),
              ),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.72,
          children: [
            _tile(Icons.document_scanner, 'Akıllı Belge Tarayıcı', Colors.blue.shade700, _startCamScanner),
            _tile(Icons.collections_outlined, 'PDF içindeki Resimleri Çıkar', Colors.teal, _extractImagesFromPdf),
            _tile(Icons.shield_outlined, 'Gizlilik / Metadata', Colors.deepOrange, _cleanMetadata),
          ],
        ),
      ],
    );
  }
}
