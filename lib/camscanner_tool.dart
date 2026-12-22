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

enum ScanFilter {
  magicColor,
  blackAndWhite,
  grayscale,
  sharp,
  original,
}

class ScanFilterEngine {
  static Future<Uint8List> apply(Uint8List imageBytes, ScanFilter filter) async {
    if (filter == ScanFilter.original) return imageBytes;

    final codec = await ui.instantiateImageCodec(imageBytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    List<double> matrix;
    switch (filter) {
      case ScanFilter.magicColor:
        matrix = const <double>[
          1.4, 0.0, 0.0, 0.0, 16,
          0.0, 1.4, 0.0, 0.0, 16,
          0.0, 0.0, 1.4, 0.0, 16,
          0.0, 0.0, 0.0, 1.0, 0,
        ];
        break;
      case ScanFilter.blackAndWhite:
        matrix = const <double>[
          2.6 * 0.2126, 2.6 * 0.7152, 2.6 * 0.0722, 0.0, -145,
          2.6 * 0.2126, 2.6 * 0.7152, 2.6 * 0.0722, 0.0, -145,
          2.6 * 0.2126, 2.6 * 0.7152, 2.6 * 0.0722, 0.0, -145,
          0.0, 0.0, 0.0, 1.0, 0,
        ];
        break;
      case ScanFilter.grayscale:
        matrix = const <double>[
          1.2 * 0.2126, 1.2 * 0.7152, 1.2 * 0.0722, 0.0, 12,
          1.2 * 0.2126, 1.2 * 0.7152, 1.2 * 0.0722, 0.0, 12,
          1.2 * 0.2126, 1.2 * 0.7152, 1.2 * 0.0722, 0.0, 12,
          0.0, 0.0, 0.0, 1.0, 0,
        ];
        break;
      case ScanFilter.sharp:
        matrix = const <double>[
          1.25, 0.0, 0.0, 0.0, 24,
          0.0, 1.25, 0.0, 0.0, 24,
          0.0, 0.0, 1.25, 0.0, 24,
          0.0, 0.0, 0.0, 1.0, 0,
        ];
        break;
      case ScanFilter.original:
        matrix = const <double>[
          1, 0, 0, 0, 0,
          0, 1, 0, 0, 0,
          0, 0, 1, 0, 0,
          0, 0, 0, 1, 0,
        ];
    }

    final paint = Paint()..colorFilter = ColorFilter.matrix(matrix);
    canvas.drawImage(image, Offset.zero, paint);

    final pic = recorder.endRecording();
    final outImg = await pic.toImage(image.width, image.height);
    final byteData = await outImg.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    outImg.dispose();
    return byteData!.buffer.asUint8List();
  }
}

// ==================== CAMSCANNER TARAYICI EKRANI ====================

class _ScanPage {
  final Uint8List originalBytes;
  Uint8List filteredBytes;
  ScanFilter filter;

  _ScanPage({
    required this.originalBytes,
    required this.filteredBytes,
    this.filter = ScanFilter.magicColor,
  });
}

class CamScannerScreen extends StatefulWidget {
  final List<Uint8List> initialPhotos;

  const CamScannerScreen({super.key, required this.initialPhotos});

  @override
  State<CamScannerScreen> createState() => _CamScannerScreenState();
}

class _CamScannerScreenState extends State<CamScannerScreen> {
  final List<_ScanPage> _pages = [];
  int _currentIndex = 0;
  bool _loading = true;
  bool _filtering = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
  }

  Future<void> _initPages() async {
    for (final bytes in widget.initialPhotos) {
      final enhanced = await ScanFilterEngine.apply(bytes, ScanFilter.magicColor);
      _pages.add(_ScanPage(originalBytes: bytes, filteredBytes: enhanced));
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addMorePhotos(ImageSource source) async {
    final picker = ImagePicker();
    final List<XFile> pickedList = [];
    if (source == ImageSource.camera) {
      final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 92);
      if (photo != null) pickedList.add(photo);
    } else {
      final photos = await picker.pickMultiImage(imageQuality: 92);
      pickedList.addAll(photos);
    }
    if (pickedList.isEmpty) return;

    setState(() => _filtering = true);
    for (final file in pickedList) {
      final bytes = await file.readAsBytes();
      final enhanced = await ScanFilterEngine.apply(bytes, ScanFilter.magicColor);
      _pages.add(_ScanPage(originalBytes: bytes, filteredBytes: enhanced));
    }
    if (mounted) {
      setState(() {
        _filtering = false;
        _currentIndex = _pages.length - 1;
      });
    }
  }

  Future<void> _changeFilter(ScanFilter newFilter) async {
    if (_pages.isEmpty) return;
    final page = _pages[_currentIndex];
    if (page.filter == newFilter) return;

    setState(() => _filtering = true);
    final newBytes = await ScanFilterEngine.apply(page.originalBytes, newFilter);
    page.filter = newFilter;
    page.filteredBytes = newBytes;
    if (mounted) setState(() => _filtering = false);
  }

  Future<void> _applyFilterToAll() async {
    if (_pages.isEmpty) return;
    final currentFilter = _pages[_currentIndex].filter;
    setState(() => _filtering = true);
    for (final page in _pages) {
      page.filter = currentFilter;
      page.filteredBytes = await ScanFilterEngine.apply(page.originalBytes, currentFilter);
    }
    if (mounted) {
      setState(() => _filtering = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('Seçilen filtre tüm sayfalara uygulandı.')),
      );
    }
  }

  void _deleteCurrentPage() {
    if (_pages.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('Son sayfa silinemez.')),
      );
      return;
    }
    setState(() {
      _pages.removeAt(_currentIndex);
      if (_currentIndex >= _pages.length) _currentIndex = _pages.length - 1;
    });
  }

  Future<void> _generatePdf() async {
    if (_pages.isEmpty) return;
    setState(() => _saving = true);
    try {
      final images = _pages.map((p) => p.filteredBytes).toList();
      final pdfBytes = await PdfService.imagesToPdf(images);
      final fileName = 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await PdfService.saveBytesToLibrary(pdfBytes, fileName);
      if (!mounted) return;
      setState(() => _saving = false);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            initialBytes: pdfBytes,
            title: fileName,
            sourceFile: file,
            displayFile: file,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('PDF oluşturma hatası: $e')),
      );
    }
  }

  Widget _filterChip(String label, ScanFilter f, IconData icon) {
    if (_pages.isEmpty) return const SizedBox.shrink();
    final selected = _pages[_currentIndex].filter == f;
    return ChoiceChip(
      avatar: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      onSelected: (_) => _changeFilter(f),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScanStudioScreen(initialPhotos: widget.initialPhotos);
  }

  // ignore: unused_element
  Widget _oldBuild(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_pages.isEmpty ? 'Belge Tarayıcı' : 'Sayfa ${_currentIndex + 1} / ${_pages.length}'),
        actions: [
          if (!_loading && _pages.isNotEmpty) ...[
            IconButton(
              tooltip: 'Tüm Sayfalara Uygula',
              icon: const Icon(Icons.copy_all),
              onPressed: _filtering ? null : _applyFilterToAll,
            ),
            IconButton(
              tooltip: 'Sayfayı Sil',
              icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
              onPressed: _pages.length > 1 ? _deleteCurrentPage : null,
            ),
            FilledButton.icon(
              onPressed: _saving ? null : _generatePdf,
              icon: _saving
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check),
              label: const Text('PDF Yap'),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _pages.isEmpty
              ? const Center(child: Text('Görsel bulunamadı.', style: TextStyle(color: Colors.white)))
              : Column(
                  children: [
                    Expanded(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          InteractiveViewer(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Image.memory(
                                _pages[_currentIndex].filteredBytes,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                          if (_filtering)
                            Container(
                              color: Colors.black45,
                              child: const Center(
                                child: CircularProgressIndicator(color: Colors.amber),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      color: const Color(0xFF1E1E1E),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _filterChip('Sihirli Renk', ScanFilter.magicColor, Icons.auto_fix_high),
                            const SizedBox(width: 8),
                            _filterChip('B&W Fotokopi', ScanFilter.blackAndWhite, Icons.filter_b_and_w),
                            const SizedBox(width: 8),
                            _filterChip('Gri Tonlama', ScanFilter.grayscale, Icons.gradient),
                            const SizedBox(width: 8),
                            _filterChip('Netleştir', ScanFilter.sharp, Icons.tune),
                            const SizedBox(width: 8),
                            _filterChip('Orijinal', ScanFilter.original, Icons.photo),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      color: const Color(0xFF141414),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SafeArea(
                        top: false,
                        child: SizedBox(
                          height: 70,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: _pages.length + 1,
                            itemBuilder: (context, i) {
                              if (i == _pages.length) {
                                return Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Kamera ile sayfa ekle',
                                      icon: const CircleAvatar(
                                        backgroundColor: Color(0xFF2C2C2C),
                                        child: Icon(Icons.add_a_photo, color: Colors.white, size: 20),
                                      ),
                                      onPressed: () => _addMorePhotos(ImageSource.camera),
                                    ),
                                    IconButton(
                                      tooltip: 'Galeriden sayfa ekle',
                                      icon: const CircleAvatar(
                                        backgroundColor: Color(0xFF2C2C2C),
                                        child: Icon(Icons.add_photo_alternate, color: Colors.white, size: 20),
                                      ),
                                      onPressed: () => _addMorePhotos(ImageSource.gallery),
                                    ),
                                  ],
                                );
                              }
                              final isSelected = i == _currentIndex;
                              return GestureDetector(
                                onTap: () => setState(() => _currentIndex = i),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 10),
                                  width: 50,
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: isSelected ? Colors.amber : Colors.grey.shade700,
                                      width: isSelected ? 2.5 : 1,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Image.memory(
                                      _pages[i].filteredBytes,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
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
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(text)));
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
