import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:signature/signature.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'app_main.dart' show AppShell;
import 'tools_screen.dart' show TrashService;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterApp());
}

class PdfMasterApp extends StatelessWidget {
  const PdfMasterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PDF Master',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFC62828),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFC62828),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const AppShell(),
    );
  }
}

// ==================== PDF MOTORU ====================

class PdfService {
  static Uint8List? _cachedFontBytes;

  static Future<Directory> getSavedPdfsDir() async {
    final baseDir = await getApplicationDocumentsDirectory();
    final pdfDir = Directory('${baseDir.path}/pdfs');
    if (!await pdfDir.exists()) {
      await pdfDir.create(recursive: true);
    }
    return pdfDir;
  }

  static Future<List<File>> listSavedPdfs() async {
    final dir = await getSavedPdfsDir();
    final entities = await dir.list().toList();
    final files = entities
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.pdf'))
        .toList();
    files.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    return files;
  }

  static Future<File> saveBytesToLibrary(
    Uint8List bytes,
    String rawName,
  ) async {
    final dir = await getSavedPdfsDir();
    var clean = rawName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (clean.isEmpty) clean = 'Belge_${DateTime.now().millisecondsSinceEpoch}';
    if (!clean.toLowerCase().endsWith('.pdf')) {
      clean = '$clean.pdf';
    }
    final file = File('${dir.path}/$clean');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<void> overwriteFile(File file, Uint8List bytes) async {
    await file.writeAsBytes(bytes, flush: true);
  }

  static Future<void> deleteSavedPdf(File file) async {
    if (await file.exists()) {
      await TrashService.moveToTrash(file);
    }
  }

  static Future<File> renameSavedPdf(File file, String newName) async {
    var clean = newName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (!clean.toLowerCase().endsWith('.pdf')) clean = '$clean.pdf';
    final newPath = '${file.parent.path}/$clean';
    return file.rename(newPath);
  }

  static Future<({sfpdf.PdfFont font, bool isUnicode})> _loadFont(
    double size, {
    sfpdf.PdfFontStyle? style,
  }) async {
    if (_cachedFontBytes == null) {
      try {
        final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        _cachedFontBytes = data.buffer.asUint8List();
      } catch (_) {
        _cachedFontBytes = Uint8List(0);
      }
    }

    if (_cachedFontBytes != null && _cachedFontBytes!.isNotEmpty) {
      return (
        font: sfpdf.PdfTrueTypeFont(_cachedFontBytes!, size, style: style),
        isUnicode: true,
      );
    }

    return (
      font: sfpdf.PdfStandardFont(
        sfpdf.PdfFontFamily.helvetica,
        size,
        style: style,
      ),
      isUnicode: false,
    );
  }

  static String _safeText(String text, bool isUnicode) {
    if (isUnicode) return text;
    const map = {
      'ş': 's',
      'Ş': 'S',
      'ğ': 'g',
      'Ğ': 'G',
      'ı': 'i',
      'İ': 'I',
      'ö': 'o',
      'Ö': 'O',
      'ü': 'u',
      'Ü': 'U',
      'ç': 'c',
      'Ç': 'C',
    };
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      if (map.containsKey(ch)) {
        buffer.write(map[ch]);
      } else if ((rune >= 32 && rune <= 255) || rune == 10 || rune == 13) {
        buffer.write(ch);
      } else {
        buffer.write(' ');
      }
    }
    return buffer.toString();
  }

  static sfpdf.PdfDocument _openDoc(Uint8List bytes, {String? password}) {
    final hasPass = password != null && password.isNotEmpty;
    return sfpdf.PdfDocument(
      inputBytes: bytes,
      password: hasPass ? password : null,
    );
  }

  static sfpdf.PdfColor _toPdfColor(Color c) {
    return sfpdf.PdfColor(
      (c.r * 255).round(),
      (c.g * 255).round(),
      (c.b * 255).round(),
    );
  }

  static Future<Uint8List> createPdfFromText({
    required String title,
    required String body,
  }) async {
    final document = sfpdf.PdfDocument();
    final page = document.pages.add();
    final clientSize = page.getClientSize();

    final titleFontInfo =
        await _loadFont(20, style: sfpdf.PdfFontStyle.bold);
    final bodyFontInfo = await _loadFont(12);

    final safeTitle = _safeText(title, titleFontInfo.isUnicode);
    final safeBody = _safeText(body, bodyFontInfo.isUnicode);

    double topOffset = 0;
    if (safeTitle.trim().isNotEmpty) {
      final titleResult = sfpdf.PdfTextElement(
        text: safeTitle,
        font: titleFontInfo.font,
        brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(20, 20, 20)),
      ).draw(
        page: page,
        bounds: Rect.fromLTWH(0, 0, clientSize.width, clientSize.height),
      );
      if (titleResult != null) {
        topOffset = titleResult.bounds.bottom + 16;
      }
    }

    sfpdf.PdfTextElement(
      text: safeBody,
      font: bodyFontInfo.font,
      brush: sfpdf.PdfSolidBrush(sfpdf.PdfColor(40, 40, 40)),
    ).draw(
      page: page,
      bounds: Rect.fromLTWH(
        0,
        topOffset,
        clientSize.width,
        clientSize.height - topOffset,
      ),
      format: sfpdf.PdfLayoutFormat(layoutType: sfpdf.PdfLayoutType.paginate),
    );

    final bytes = Uint8List.fromList(await document.save());
    document.dispose();
    return bytes;
  }

  static Future<Uint8List> imagesToPdf(List<Uint8List> imagesBytes) async {
    final document = sfpdf.PdfDocument();
    for (final imgBytes in imagesBytes) {
      final bitmap = sfpdf.PdfBitmap(imgBytes);
      final section = document.sections!.add();
      section.pageSettings.margins.all = 20;
      final page = section.pages.add();
      final clientSize = page.getClientSize();

      final imgRatio = bitmap.width / bitmap.height;
      final pageRatio = clientSize.width / clientSize.height;

      double drawW;
      double drawH;
      if (imgRatio > pageRatio) {
        drawW = clientSize.width;
        drawH = drawW / imgRatio;
      } else {
        drawH = clientSize.height;
        drawW = drawH * imgRatio;
      }

      final dx = (clientSize.width - drawW) / 2;
      final dy = (clientSize.height - drawH) / 2;
      page.graphics.drawImage(bitmap, Rect.fromLTWH(dx, dy, drawW, drawH));
    }

    final bytes = Uint8List.fromList(await document.save());
    document.dispose();
    return bytes;
  }

  static Future<Uint8List> mergePdfs(List<Uint8List> pdfBytesList) async {
    final newDoc = sfpdf.PdfDocument();
    sfpdf.PdfSection? section;

    for (final pdfBytes in pdfBytesList) {
      final loaded = sfpdf.PdfDocument(inputBytes: pdfBytes);
      for (int i = 0; i < loaded.pages.count; i++) {
        final template = loaded.pages[i].createTemplate();
        if (section == null || section.pageSettings.size != template.size) {
          section = newDoc.sections!.add();
          section.pageSettings.size = template.size;
          section.pageSettings.margins.all = 0;
        }
        section.pages.add().graphics.drawPdfTemplate(template, Offset.zero);
      }
      loaded.dispose();
    }

    final bytes = Uint8List.fromList(await newDoc.save());
    newDoc.dispose();
    return bytes;
  }

  static Future<Uint8List> splitOrExtractPages({
    required Uint8List bytes,
    required int startPage,
    required int endPage,
    String? password,
  }) async {
    final source = _openDoc(bytes, password: password);
    final total = source.pages.count;
    final from = startPage.clamp(1, total) - 1;
    final to = endPage.clamp(startPage, total) - 1;

    final outDoc = sfpdf.PdfDocument();
    sfpdf.PdfSection? section;

    for (int i = from; i <= to; i++) {
      final template = source.pages[i].createTemplate();
      if (section == null || section.pageSettings.size != template.size) {
        section = outDoc.sections!.add();
        section.pageSettings.size = template.size;
        section.pageSettings.margins.all = 0;
      }
      section.pages.add().graphics.drawPdfTemplate(template, Offset.zero);
    }

    source.dispose();
    final outBytes = Uint8List.fromList(await outDoc.save());
    outDoc.dispose();
    return outBytes;
  }

  static Future<Uint8List> rotatePage({
    required Uint8List bytes,
    required int pageIndex,
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    if (pageIndex >= 0 && pageIndex < doc.pages.count) {
      final page = doc.pages[pageIndex];
      page.rotation = switch (page.rotation) {
        sfpdf.PdfPageRotateAngle.rotateAngle0 =>
          sfpdf.PdfPageRotateAngle.rotateAngle90,
        sfpdf.PdfPageRotateAngle.rotateAngle90 =>
          sfpdf.PdfPageRotateAngle.rotateAngle180,
        sfpdf.PdfPageRotateAngle.rotateAngle180 =>
          sfpdf.PdfPageRotateAngle.rotateAngle270,
        sfpdf.PdfPageRotateAngle.rotateAngle270 =>
          sfpdf.PdfPageRotateAngle.rotateAngle0,
      };
    }
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> deletePage({
    required Uint8List bytes,
    required int pageIndex,
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    if (doc.pages.count <= 1) {
      doc.dispose();
      throw Exception('Tek sayfalik PDF belgesinin son sayfasi silinemez.');
    }
    doc.fileStructure.incrementalUpdate = false;
    doc.pages.removeAt(pageIndex);
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> addWatermark({
    required Uint8List bytes,
    required String text,
    double opacity = 0.25,
    Color color = const Color(0xFFD32F2F),
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    final fontInfo = await _loadFont(42, style: sfpdf.PdfFontStyle.bold);
    final safeWatermark = _safeText(text, fontInfo.isUnicode);
    final brush = sfpdf.PdfSolidBrush(_toPdfColor(color));

    for (int i = 0; i < doc.pages.count; i++) {
      final page = doc.pages[i];
      final size = page.getClientSize();
      final g = page.graphics;
      g.save();
      g.setTransparency(opacity);
      g.translateTransform(size.width / 2, size.height / 2);
      g.rotateTransform(-45);
      g.drawString(
        safeWatermark,
        fontInfo.font,
        brush: brush,
        bounds: Rect.fromLTWH(-size.width / 2, -35, size.width, 70),
        format: sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        ),
      );
      g.restore();
    }

    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> addTextAt({
    required Uint8List bytes,
    required int pageIndex,
    required Offset position,
    required String text,
    double fontSize = 15,
    Color color = const Color(0xFF111111),
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    final page = doc.pages[pageIndex];
    final fontInfo = await _loadFont(fontSize);
    final safe = _safeText(text, fontInfo.isUnicode);
    final availableW = (page.size.width - position.dx - 12).clamp(80.0, 500.0);

    page.graphics.drawString(
      safe,
      fontInfo.font,
      brush: sfpdf.PdfSolidBrush(_toPdfColor(color)),
      bounds: Rect.fromLTWH(
        position.dx.clamp(8.0, page.size.width - 80),
        position.dy.clamp(8.0, page.size.height - 24),
        availableW,
        200,
      ),
    );

    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> addSignatureAt({
    required Uint8List bytes,
    required int pageIndex,
    required Offset position,
    required Uint8List signaturePngBytes,
    double width = 130,
    double height = 65,
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    final page = doc.pages[pageIndex];
    final bitmap = sfpdf.PdfBitmap(signaturePngBytes);

    final dx = (position.dx - width / 2).clamp(0.0, page.size.width - width);
    final dy = (position.dy - height / 2).clamp(0.0, page.size.height - height);

    page.graphics.drawImage(bitmap, Rect.fromLTWH(dx, dy, width, height));

    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<String> extractText(
    Uint8List bytes, {
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    final extracted = sfpdf.PdfTextExtractor(doc).extractText();
    doc.dispose();
    return extracted;
  }

  static Future<Uint8List> protectWithPassword({
    required Uint8List bytes,
    required String newPassword,
    String? currentPassword,
  }) async {
    final doc = _openDoc(bytes, password: currentPassword);
    doc.security.userPassword = newPassword;
    doc.security.ownerPassword = newPassword;
    doc.security.algorithm = sfpdf.PdfEncryptionAlgorithm.aesx256Bit;
    doc.security.permissions.addAll([
      sfpdf.PdfPermissionsFlags.print,
      sfpdf.PdfPermissionsFlags.copyContent,
    ]);
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> removePassword({
    required Uint8List bytes,
    required String currentPassword,
  }) async {
    final doc = _openDoc(bytes, password: currentPassword);
    doc.security.userPassword = '';
    doc.security.ownerPassword = '';
    doc.security.permissions.clear();
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<Uint8List> compressPdf(
    Uint8List bytes, {
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    doc.compressionLevel = sfpdf.PdfCompressionLevel.best;
    doc.fileStructure.incrementalUpdate = false;
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    return outBytes;
  }

  static Future<void> printPdf(Uint8List bytes, String title) async {
    await Printing.layoutPdf(
      name: title,
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> sharePdf(Uint8List bytes, String fileName) async {
    final tempDir = await getTemporaryDirectory();
    var clean = fileName.trim();
    if (!clean.toLowerCase().endsWith('.pdf')) clean = '$clean.pdf';
    final tempFile = File('${tempDir.path}/$clean');
    await tempFile.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(tempFile.path)],
        subject: clean,
      ),
    );
  }

  static Future<bool> saveAsToDevice(Uint8List bytes, String fileName) async {
    var clean = fileName.trim();
    if (!clean.toLowerCase().endsWith('.pdf')) clean = '$clean.pdf';
    final saved = await FilePicker.saveFile(
      dialogTitle: 'PDF Dosyasini Kaydet',
      fileName: clean,
      bytes: bytes,
    );
    return saved != null;
  }
}

// ==================== IMZA CIZIM EKRANI ====================

class SignaturePadDialog extends StatefulWidget {
  const SignaturePadDialog({super.key});

  @override
  State<SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<SignaturePadDialog> {
  Color _penColor = Colors.black;
  late SignatureController _controller;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 3.5,
      penColor: _penColor,
      exportBackgroundColor: Colors.transparent,
    );
  }

  void _changeColor(Color color) {
    final existingPoints = _controller.points;
    _controller.dispose();
    setState(() {
      _penColor = color;
      _controller = SignatureController(
        points: existingPoints,
        penStrokeWidth: 3.5,
        penColor: _penColor,
        exportBackgroundColor: Colors.transparent,
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Imza Ciz'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ColorDot(
                  color: Colors.black,
                  selected: _penColor == Colors.black,
                  onTap: () => _changeColor(Colors.black),
                ),
                const SizedBox(width: 12),
                _ColorDot(
                  color: Colors.indigo,
                  selected: _penColor == Colors.indigo,
                  onTap: () => _changeColor(Colors.indigo),
                ),
                const SizedBox(width: 12),
                _ColorDot(
                  color: Colors.red.shade700,
                  selected: _penColor == Colors.red.shade700,
                  onTap: () => _changeColor(Colors.red.shade700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Signature(
                  controller: _controller,
                  backgroundColor: Colors.grey.shade100,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Imzanizi cizdikten sonra belge uzerinde koymak istediginiz yere dokunun.',
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => _controller.clear(),
          child: const Text('Temizle'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Iptal'),
        ),
        FilledButton(
          onPressed: () async {
            if (_controller.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Lutfen once imza cizin.')),
              );
              return;
            }
            final bytes = await _controller.toPngBytes();
            if (context.mounted) {
              Navigator.pop(context, bytes);
            }
          },
          child: const Text('Onayla'),
        ),
      ],
    );
  }
}

class _ColorDot extends StatelessWidget {
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _ColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.amber : Colors.grey.shade300,
            width: selected ? 3 : 1,
          ),
        ),
      ),
    );
  }
}

// ==================== ANA EKRAN ====================

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  List<File> _savedPdfs = [];
  String _searchFilter = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _refreshLibrary();
  }

  Future<void> _refreshLibrary() async {
    final files = await PdfService.listSavedPdfs();
    if (mounted) {
      setState(() => _savedPdfs = files);
    }
  }

  void _showMsg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openViewer(
    Uint8List bytes,
    String title, {
    File? sourceFile,
  }) async {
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
    await _refreshLibrary();
  }

  Future<void> _pickAndOpenPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;

    setState(() => _loading = true);
    try {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await _openViewer(bytes, picked.name);
    } catch (e) {
      _showMsg('Dosya acilamadi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _imagesToPdfFlow() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden Coklu Fotograf Sec'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Kameradan Belge Cek'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final List<Uint8List> imageBytesList = [];
    if (source == 'gallery') {
      final images = await _imagePicker.pickMultiImage(imageQuality: 92);
      for (final img in images) {
        imageBytesList.add(await img.readAsBytes());
      }
    } else {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo != null) {
        imageBytesList.add(await photo.readAsBytes());
      }
    }

    if (imageBytesList.isEmpty) return;

    setState(() => _loading = true);
    try {
      final pdfBytes = await PdfService.imagesToPdf(imageBytesList);
      final name = 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await PdfService.saveBytesToLibrary(pdfBytes, name);
      if (!mounted) return;
      await _openViewer(pdfBytes, name, sourceFile: file);
    } catch (e) {
      _showMsg('Fotograf PDF\'e donusturulemedi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _textToPdfFlow() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Metinden PDF Olustur'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Baslik',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bodyCtrl,
                maxLines: 7,
                decoration: const InputDecoration(
                  labelText: 'Icerik',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Iptal'),
          ),
          FilledButton(
            onPressed: () {
              if (bodyCtrl.text.trim().isEmpty &&
                  titleCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Olustur'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final bytes = await PdfService.createPdfFromText(
        title: titleCtrl.text,
        body: bodyCtrl.text,
      );
      final fileName = titleCtrl.text.trim().isNotEmpty
          ? '${titleCtrl.text.trim()}.pdf'
          : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await PdfService.saveBytesToLibrary(bytes, fileName);
      if (!mounted) return;
      await _openViewer(bytes, fileName, sourceFile: file);
    } catch (e) {
      _showMsg('PDF olusturma hatasi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _mergePdfsFlow() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.length < 2) {
      if (files.isNotEmpty) {
        _showMsg('Birlestirmek icin en az 2 PDF secmelisiniz.');
      }
      return;
    }

    setState(() => _loading = true);
    try {
      final bytesList = <Uint8List>[];
      for (final f in files) {
        bytesList.add(await f.readAsBytes());
      }
      final merged = await PdfService.mergePdfs(bytesList);
      final name = 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final saved = await PdfService.saveBytesToLibrary(merged, name);
      if (!mounted) return;
      _showMsg('${files.length} PDF basariyla birlestirildi.');
      await _openViewer(merged, name, sourceFile: saved);
    } catch (e) {
      _showMsg('Birlestirme hatasi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _compressFlow() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;

    setState(() => _loading = true);
    try {
      final orig = await picked.readAsBytes();
      final comp = await PdfService.compressPdf(orig);
      final beforeKb = (orig.length / 1024).toStringAsFixed(1);
      final afterKb = (comp.length / 1024).toStringAsFixed(1);
      final name = 'Sikistirilmis_${picked.name}';
      final saved = await PdfService.saveBytesToLibrary(comp, name);
      if (!mounted) return;
      _showMsg('Boyut: $beforeKb KB -> $afterKb KB');
      await _openViewer(comp, name, sourceFile: saved);
    } catch (e) {
      _showMsg('Sikistirma hatasi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _savedPdfs.where((f) {
      final name = f.uri.pathSegments.last.toLowerCase();
      return name.contains(_searchFilter.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Master'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshLibrary,
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshLibrary,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Hizli Araclar',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.05,
                  children: [
                    _ActionCard(
                      icon: Icons.folder_open,
                      label: 'PDF Ac',
                      color: Colors.red.shade600,
                      onTap: _pickAndOpenPdf,
                    ),
                    _ActionCard(
                      icon: Icons.photo_camera_back,
                      label: 'Foto -> PDF',
                      color: Colors.blue.shade600,
                      onTap: _imagesToPdfFlow,
                    ),
                    _ActionCard(
                      icon: Icons.note_add,
                      label: 'Metin -> PDF',
                      color: Colors.teal.shade600,
                      onTap: _textToPdfFlow,
                    ),
                    _ActionCard(
                      icon: Icons.call_merge,
                      label: 'Birlestir',
                      color: Colors.deepPurple.shade600,
                      onTap: _mergePdfsFlow,
                    ),
                    _ActionCard(
                      icon: Icons.compress,
                      label: 'Sikistir',
                      color: Colors.orange.shade700,
                      onTap: _compressFlow,
                    ),
                    _ActionCard(
                      icon: Icons.edit_document,
                      label: 'Imzala / Bol',
                      color: Colors.green.shade700,
                      onTap: _pickAndOpenPdf,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Kutuphanem (${filtered.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Kayitli PDF ara...',
                    prefixIcon: const Icon(Icons.search),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: (v) => setState(() => _searchFilter = v),
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Column(
                      children: [
                        Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 56,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Henuz kayitli PDF yok.\nYukaridaki araclardan baslayabilirsiniz.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  )
                else
                  ...filtered.map((file) {
                    final name = file.uri.pathSegments.last;
                    final stat = file.statSync();
                    final kb = (stat.size / 1024).toStringAsFixed(1);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.red.shade50,
                          child: Icon(
                            Icons.picture_as_pdf,
                            color: Colors.red.shade700,
                          ),
                        ),
                        title: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text('$kb KB'),
                        onTap: () async {
                          final bytes = await file.readAsBytes();
                          if (!mounted) return;
                          await _openViewer(bytes, name, sourceFile: file);
                        },
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            if (action == 'share') {
                              final bytes = await file.readAsBytes();
                              await PdfService.sharePdf(bytes, name);
                            } else if (action == 'rename') {
                              final ctrl = TextEditingController(
                                text: name.replaceAll('.pdf', ''),
                              );
                              final newName = await showDialog<String>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Yeniden Adlandir'),
                                  content: TextField(controller: ctrl),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('Iptal'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(ctx, ctrl.text),
                                      child: const Text('Kaydet'),
                                    ),
                                  ],
                                ),
                              );
                              if (newName != null &&
                                  newName.trim().isNotEmpty) {
                                await PdfService.renameSavedPdf(file, newName);
                                await _refreshLibrary();
                              }
                            } else if (action == 'delete') {
                              await PdfService.deleteSavedPdf(file);
                              await _refreshLibrary();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'share',
                              child: Text('Paylas'),
                            ),
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Yeniden Adlandir'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Sil',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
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

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== PDF GORUNTULEME VE DUZENLEME EKRANI ====================

enum _EditTool {
  none,
  highlight,
  underline,
  strikethrough,
  squiggly,
  placeNote,
  placeSignature,
  placeText,
}

class PdfViewerScreen extends StatefulWidget {
  final Uint8List initialBytes;
  final String title;
  final File? sourceFile;

  const PdfViewerScreen({
    super.key,
    required this.initialBytes,
    required this.title,
    this.sourceFile,
  });

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  static const ColorFilter _invertColorFilter = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  final GlobalKey<SfPdfViewerState> _pdfViewerKey = GlobalKey();
  final PdfViewerController _pdfController = PdfViewerController();
  final UndoHistoryController _undoController = UndoHistoryController();
  final TextEditingController _searchController = TextEditingController();

  PdfTextSearchResult _searchResult = PdfTextSearchResult();

  late Uint8List _pdfBytes;
  late String _fileName;
  File? _sourceFile;
  String? _knownPassword;

  int _viewerRevision = 0;
  int _currentPage = 1;
  int _totalPages = 0;

  bool _isDarkPdfMode = false;
  bool _isSinglePageMode = false;
  bool _isSearching = false;
  bool _hasViewerEdits = false;
  bool _isBusy = false;

  _EditTool _activeTool = _EditTool.none;
  Uint8List? _pendingSignatureBytes;
  Annotation? _selectedAnnotation;

  @override
  void initState() {
    super.initState();
    _pdfBytes = widget.initialBytes;
    _fileName = widget.title;
    _sourceFile = widget.sourceFile;
  }

  @override
  void dispose() {
    _searchResult.clear();
    _searchResult.dispose();
    _searchController.dispose();
    _pdfController.dispose();
    _undoController.dispose();
    super.dispose();
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<Uint8List> _getLatestBytesFromViewer() async {
    if (!_hasViewerEdits) return _pdfBytes;
    try {
      final saved = await _pdfController.saveDocument();
      _pdfBytes = Uint8List.fromList(saved);
      _hasViewerEdits = false;
    } catch (_) {}
    return _pdfBytes;
  }

  void _reloadViewerWith(Uint8List newBytes, {int? targetPage}) {
    setState(() {
      _pdfBytes = newBytes;
      _hasViewerEdits = false;
      _selectedAnnotation = null;
      _viewerRevision++;
      if (targetPage != null) {
        _currentPage = targetPage;
      }
    });
  }

  Future<T?> _runWithPasswordRetry<T>(
    Future<T> Function(String? password) action,
  ) async {
    setState(() => _isBusy = true);
    try {
      return await action(_knownPassword);
    } catch (e) {
      final err = e.toString().toLowerCase();
      if (err.contains('password') || err.contains('encrypt')) {
        if (mounted) {
          setState(() => _isBusy = false);
          final pass = await _askTextInput(
            title: 'Parola Gerekli',
            hint: 'Bu islem icin PDF parolasini girin',
            obscure: true,
          );
          if (pass != null && pass.isNotEmpty) {
            _knownPassword = pass;
            setState(() => _isBusy = true);
            try {
              return await action(_knownPassword);
            } catch (e2) {
              _showSnack('Hata: $e2');
            }
          }
        }
      } else {
        _showSnack('Hata: $e');
      }
      return null;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _setTool(_EditTool tool) {
    setState(() {
      _activeTool = tool;
      _pdfController.annotationMode = switch (tool) {
        _EditTool.highlight => PdfAnnotationMode.highlight,
        _EditTool.underline => PdfAnnotationMode.underline,
        _EditTool.strikethrough => PdfAnnotationMode.strikethrough,
        _EditTool.squiggly => PdfAnnotationMode.squiggly,
        _ => PdfAnnotationMode.none,
      };
    });
  }

  Future<void> _handlePageTap(PdfGestureDetails details) async {
    if (_activeTool == _EditTool.placeSignature &&
        _pendingSignatureBytes != null) {
      final baseBytes = await _getLatestBytesFromViewer();
      final updated = await _runWithPasswordRetry(
        (pass) => PdfService.addSignatureAt(
          bytes: baseBytes,
          pageIndex: details.pageNumber - 1,
          position: details.pagePosition,
          signaturePngBytes: _pendingSignatureBytes!,
          password: pass,
        ),
      );
      if (updated != null) {
        _pendingSignatureBytes = null;
        _setTool(_EditTool.none);
        _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Imza sayfaya eklendi.');
      }
      return;
    }

    if (_activeTool == _EditTool.placeText) {
      final textData = await _askAddTextDialog();
      if (textData == null) {
        _setTool(_EditTool.none);
        return;
      }
      final baseBytes = await _getLatestBytesFromViewer();
      final updated = await _runWithPasswordRetry(
        (pass) => PdfService.addTextAt(
          bytes: baseBytes,
          pageIndex: details.pageNumber - 1,
          position: details.pagePosition,
          text: textData.text,
          fontSize: textData.fontSize,
          color: textData.color,
          password: pass,
        ),
      );
      if (updated != null) {
        _setTool(_EditTool.none);
        _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Metin sayfaya eklendi.');
      }
      return;
    }

    if (_activeTool == _EditTool.placeNote) {
      final noteText = await _askTextInput(
        title: 'Yapiskan Not Ekle',
        hint: 'Notunuzu yazin...',
      );
      if (noteText != null && noteText.trim().isNotEmpty) {
        final note = StickyNoteAnnotation(
          pageNumber: details.pageNumber,
          text: noteText.trim(),
          position: details.pagePosition,
        );
        _pdfController.addAnnotation(note);
        _hasViewerEdits = true;
        _setTool(_EditTool.none);
        _showSnack('Not eklendi.');
      }
    }
  }

  Future<void> _openSignaturePad() async {
    final sigBytes = await showDialog<Uint8List>(
      context: context,
      builder: (_) => const SignaturePadDialog(),
    );
    if (sigBytes != null) {
      _pendingSignatureBytes = sigBytes;
      _setTool(_EditTool.placeSignature);
      _showSnack('Simdi belgede imzayi koymak istediginiz yere dokunun.');
    }
  }

  Future<void> _saveToLibrary() async {
    setState(() => _isBusy = true);
    try {
      final latest = await _getLatestBytesFromViewer();
      if (_sourceFile != null) {
        await PdfService.overwriteFile(_sourceFile!, latest);
        _showSnack('Degisiklikler dosyaya kaydedildi.');
      } else {
        final saved = await PdfService.saveBytesToLibrary(latest, _fileName);
        _sourceFile = saved;
        _showSnack('Kutuphaneye kaydedildi: $_fileName');
      }
    } catch (e) {
      _showSnack('Kayit hatasi: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveAsToDevice() async {
    final latest = await _getLatestBytesFromViewer();
    final ok = await PdfService.saveAsToDevice(latest, _fileName);
    if (ok) _showSnack('Cihaza kaydedildi.');
  }

  Future<void> _rotateCurrentPage() async {
    final baseBytes = await _getLatestBytesFromViewer();
    final updated = await _runWithPasswordRetry(
      (pass) => PdfService.rotatePage(
        bytes: baseBytes,
        pageIndex: (_currentPage - 1).clamp(0, (_totalPages - 1).clamp(0, 9999)),
        password: pass,
      ),
    );
    if (updated != null) {
      _reloadViewerWith(updated, targetPage: _currentPage);
      _showSnack('Sayfa 90 derece donduruldu.');
    }
  }

  Future<void> _deleteCurrentPage() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sayfayi Sil'),
        content: Text('$_currentPage. sayfayi silmek istediginize emin misiniz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Iptal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final baseBytes = await _getLatestBytesFromViewer();
    final updated = await _runWithPasswordRetry(
      (pass) => PdfService.deletePage(
        bytes: baseBytes,
        pageIndex: _currentPage - 1,
        password: pass,
      ),
    );
    if (updated != null) {
      final nextTarget = (_currentPage > 1) ? _currentPage - 1 : 1;
      _reloadViewerWith(updated, targetPage: nextTarget);
      _showSnack('Sayfa silindi.');
    }
  }

  Future<void> _addWatermarkDialog() async {
    final text = await _askTextInput(
      title: 'Filigran (Watermark) Ekle',
      hint: 'Ornek: GIZLIDIR / TASLAK',
    );
    if (text == null || text.trim().isEmpty) return;

    final baseBytes = await _getLatestBytesFromViewer();
    final updated = await _runWithPasswordRetry(
      (pass) => PdfService.addWatermark(
        bytes: baseBytes,
        text: text.trim(),
        password: pass,
      ),
    );
    if (updated != null) {
      _reloadViewerWith(updated, targetPage: _currentPage);
      _showSnack('Filigran tum sayfalara uygulandi.');
    }
  }

  Future<void> _extractPagesDialog() async {
    final range = await _askPageRangeDialog(_totalPages);
    if (range == null) return;

    final baseBytes = await _getLatestBytesFromViewer();
    final splitBytes = await _runWithPasswordRetry(
      (pass) => PdfService.splitOrExtractPages(
        bytes: baseBytes,
        startPage: range.$1,
        endPage: range.$2,
        password: pass,
      ),
    );
    if (splitBytes != null && mounted) {
      final newName =
          '${_fileName.replaceAll('.pdf', '')}_s${range.$1}-${range.$2}.pdf';
      final saved = await PdfService.saveBytesToLibrary(splitBytes, newName);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PdfViewerScreen(
            initialBytes: splitBytes,
            title: newName,
            sourceFile: saved,
          ),
        ),
      );
    }
  }

  Future<void> _extractAllText() async {
    final baseBytes = await _getLatestBytesFromViewer();
    final text = await _runWithPasswordRetry(
      (pass) => PdfService.extractText(baseBytes, password: pass),
    );
    if (text == null || !mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cikarilan Metin'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: SingleChildScrollView(
            child: SelectableText(
              text.trim().isEmpty
                  ? 'Bu PDF taranmis gorsel iceriyor olabilir (secilebilir metin bulunamadi).'
                  : text,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(ctx);
              _showSnack('Metin panoya kopyalandi.');
            },
            child: const Text('Kopyala'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  Future<void> _passwordActionDialog() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PDF Guvenlik'),
        content: const Text('Ne yapmak istiyorsunuz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'remove'),
            child: const Text('Sifreyi Kaldir'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'set'),
            child: const Text('Sifre Koy'),
          ),
        ],
      ),
    );
    if (choice == null) return;

    final baseBytes = await _getLatestBytesFromViewer();

    if (choice == 'set') {
      final newPass = await _askTextInput(
        title: 'Yeni PDF Parolasi',
        hint: 'Guclu bir parola girin',
        obscure: true,
      );
      if (newPass == null || newPass.isEmpty) return;
      final secured = await _runWithPasswordRetry(
        (pass) => PdfService.protectWithPassword(
          bytes: baseBytes,
          newPassword: newPass,
          currentPassword: pass,
        ),
      );
      if (secured != null) {
        _knownPassword = newPass;
        _reloadViewerWith(secured, targetPage: _currentPage);
        _showSnack('PDF sifrelendi.');
      }
    } else if (choice == 'remove') {
      final curPass = _knownPassword ??
          await _askTextInput(
            title: 'Mevcut Parola',
            hint: 'Sifreyi kaldirmak icin mevcut parolayi girin',
            obscure: true,
          );
      if (curPass == null || curPass.isEmpty) return;
      setState(() => _isBusy = true);
      try {
        final unlocked = await PdfService.removePassword(
          bytes: baseBytes,
          currentPassword: curPass,
        );
        _knownPassword = null;
        _reloadViewerWith(unlocked, targetPage: _currentPage);
        _showSnack('PDF sifresi kaldirildi.');
      } catch (e) {
        _showSnack('Parola hatali veya kaldirilamadi: $e');
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _compressCurrentPdf() async {
    final baseBytes = await _getLatestBytesFromViewer();
    final beforeKb = (baseBytes.length / 1024).toStringAsFixed(1);
    final compressed = await _runWithPasswordRetry(
      (pass) => PdfService.compressPdf(baseBytes, password: pass),
    );
    if (compressed != null) {
      final afterKb = (compressed.length / 1024).toStringAsFixed(1);
      _reloadViewerWith(compressed, targetPage: _currentPage);
      _showSnack('Optimize edildi: $beforeKb KB -> $afterKb KB');
    }
  }

  Future<void> _jumpToPageDialog() async {
    final input = await _askTextInput(
      title: 'Sayfaya Git (1 - $_totalPages)',
      hint: 'Sayfa numarasi',
      keyboardType: TextInputType.number,
    );
    final page = int.tryParse(input ?? '');
    if (page != null && page >= 1 && page <= _totalPages) {
      _pdfController.jumpToPage(page);
    }
  }

  void _startSearch(String query) {
    _searchResult.clear();
    if (query.trim().isEmpty) {
      setState(() {});
      return;
    }
    _searchResult = _pdfController.searchText(query.trim());
    _searchResult.addListener(() {
      if (mounted) setState(() {});
    });
  }

  Future<String?> _askTextInput({
    required String title,
    required String hint,
    bool obscure = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: obscure,
          keyboardType: keyboardType,
          autofocus: true,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Iptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  Future<({String text, double fontSize, Color color})?> _askAddTextDialog() {
    final ctrl = TextEditingController();
    double fontSize = 16;
    Color selectedColor = Colors.black;

    return showDialog<({String text, double fontSize, Color color})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Sayfaya Metin Ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                maxLines: 3,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Eklenecek metni yazin...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('Boyut: '),
                  Expanded(
                    child: Slider(
                      min: 10,
                      max: 36,
                      divisions: 13,
                      value: fontSize,
                      label: fontSize.round().toString(),
                      onChanged: (v) => setLocal(() => fontSize = v),
                    ),
                  ),
                  Text('${fontSize.round()}'),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final c in [
                    Colors.black,
                    Colors.blue.shade800,
                    Colors.red.shade700,
                    Colors.green.shade800,
                  ])
                    ChoiceChip(
                      label: const Text(''),
                      avatar: CircleAvatar(backgroundColor: c),
                      selected: selectedColor == c,
                      onSelected: (_) => setLocal(() => selectedColor = c),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Iptal'),
            ),
            FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.pop(ctx, (
                  text: ctrl.text,
                  fontSize: fontSize,
                  color: selectedColor,
                ));
              },
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
  }

  Future<(int, int)?> _askPageRangeDialog(int maxPage) {
    final startCtrl = TextEditingController(text: '1');
    final endCtrl = TextEditingController(text: '$maxPage');
    return showDialog<(int, int)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sayfa Araligi Bol (1 - $maxPage)'),
        content: Row(
          children: [
            Expanded(
              child: TextField(
                controller: startCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Baslangic',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: endCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Bitis',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Iptal'),
          ),
          FilledButton(
            onPressed: () {
              final s = int.tryParse(startCtrl.text) ?? 1;
              final e = int.tryParse(endCtrl.text) ?? maxPage;
              if (s < 1 || e < s || e > maxPage) return;
              Navigator.pop(ctx, (s, e));
            },
            child: const Text('Ayir'),
          ),
        ],
      ),
    );
  }

  String? get _activeBannerText => switch (_activeTool) {
        _EditTool.placeSignature =>
          'Imzayi yerlestirmek istediginiz yere dokunun',
        _EditTool.placeText =>
          'Metin yazmak istediginiz yere dokunun',
        _EditTool.placeNote =>
          'Not eklemek istediginiz yere dokunun',
        _EditTool.highlight => 'Vurgulama modu: Metnin uzerinden surukleyin',
        _EditTool.underline => 'Altini cizme modu: Metnin uzerinden surukleyin',
        _EditTool.strikethrough =>
          'Ustunu cizme modu: Metnin uzerinden surukleyin',
        _EditTool.squiggly =>
          'Dalgali cizgi modu: Metnin uzerinden surukleyin',
        _EditTool.none => null,
      };

  @override
  Widget build(BuildContext context) {
    Widget viewer = KeyedSubtree(
      key: ValueKey(_viewerRevision),
      child: SfPdfViewer.memory(
        _pdfBytes,
        key: _pdfViewerKey,
        controller: _pdfController,
        undoController: _undoController,
        initialPageNumber: _currentPage,
        pageLayoutMode: _isSinglePageMode
            ? PdfPageLayoutMode.single
            : PdfPageLayoutMode.continuous,
        scrollDirection: _isSinglePageMode
            ? PdfScrollDirection.horizontal
            : PdfScrollDirection.vertical,
        onDocumentLoaded: (details) {
          setState(() {
            _totalPages = details.document.pages.count;
          });
        },
        onPageChanged: (details) {
          setState(() {
            _currentPage = details.newPageNumber;
          });
        },
        onTap: _handlePageTap,
        onAnnotationAdded: (_) => _hasViewerEdits = true,
        onAnnotationEdited: (_) => _hasViewerEdits = true,
        onAnnotationRemoved: (_) => _hasViewerEdits = true,
        onFormFieldValueChanged: (_) => _hasViewerEdits = true,
        onAnnotationSelected: (annotation) {
          setState(() => _selectedAnnotation = annotation);
        },
        onAnnotationDeselected: (_) {
          setState(() => _selectedAnnotation = null);
        },
      ),
    );

    if (_isDarkPdfMode) {
      viewer = ColorFiltered(
        colorFilter: _invertColorFilter,
        child: viewer,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'PDF icinde ara...',
                  border: InputBorder.none,
                ),
                onSubmitted: _startSearch,
                onChanged: _startSearch,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _fileName,
                    style: const TextStyle(fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (_totalPages > 0)
                    Text(
                      'Sayfa $_currentPage / $_totalPages',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
        actions: [
          if (_isSearching) ...[
            if (_searchResult.hasResult)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '${_searchResult.currentInstanceIndex}/${_searchResult.totalInstanceCount}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_up),
              onPressed: () => _searchResult.previousInstance(),
            ),
            IconButton(
              icon: const Icon(Icons.keyboard_arrow_down),
              onPressed: () => _searchResult.nextInstance(),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: () {
                _searchController.clear();
                _searchResult.clear();
                setState(() => _isSearching = false);
              },
            ),
          ] else ...[
            IconButton(
              tooltip: 'Ara',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() => _isSearching = true),
            ),
            ValueListenableBuilder<UndoHistoryValue>(
              valueListenable: _undoController,
              builder: (_, value, __) => IconButton(
                tooltip: 'Geri Al',
                icon: const Icon(Icons.undo),
                onPressed: value.canUndo ? () => _undoController.undo() : null,
              ),
            ),
            IconButton(
              tooltip: 'Gece Modu',
              icon: Icon(
                _isDarkPdfMode ? Icons.light_mode : Icons.dark_mode,
              ),
              onPressed: () =>
                  setState(() => _isDarkPdfMode = !_isDarkPdfMode),
            ),
            IconButton(
              tooltip: 'Kaydet',
              icon: const Icon(Icons.save),
              onPressed: _saveToLibrary,
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                switch (value) {
                  case 'bookmarks':
                    _pdfViewerKey.currentState?.openBookmarkView();
                  case 'layout':
                    setState(() => _isSinglePageMode = !_isSinglePageMode);
                  case 'jump':
                    await _jumpToPageDialog();
                  case 'rotate':
                    await _rotateCurrentPage();
                  case 'delete_page':
                    await _deleteCurrentPage();
                  case 'split':
                    await _extractPagesDialog();
                  case 'watermark':
                    await _addWatermarkDialog();
                  case 'extract_text':
                    await _extractAllText();
                  case 'security':
                    await _passwordActionDialog();
                  case 'compress':
                    await _compressCurrentPdf();
                  case 'save_as':
                    await _saveAsToDevice();
                  case 'print':
                    final latest = await _getLatestBytesFromViewer();
                    await PdfService.printPdf(latest, _fileName);
                  case 'share':
                    final latest = await _getLatestBytesFromViewer();
                    await PdfService.sharePdf(latest, _fileName);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'bookmarks',
                  child: ListTile(
                    leading: Icon(Icons.bookmarks_outlined),
                    title: Text('Icindekiler / Yer Imleri'),
                    dense: true,
                  ),
                ),
                PopupMenuItem(
                  value: 'layout',
                  child: ListTile(
                    leading: const Icon(Icons.view_carousel_outlined),
                    title: Text(
                      _isSinglePageMode
                          ? 'Surekli Dikey Gorunum'
                          : 'Tek Sayfa Yatay Gorunum',
                    ),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'jump',
                  child: ListTile(
                    leading: Icon(Icons.pin_outlined),
                    title: Text('Sayfaya Git'),
                    dense: true,
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'rotate',
                  child: ListTile(
                    leading: Icon(Icons.rotate_right),
                    title: Text('Bu Sayfayi 90° Dondur'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete_page',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline, color: Colors.red),
                    title: Text('Bu Sayfayi Sil'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'split',
                  child: ListTile(
                    leading: Icon(Icons.content_cut),
                    title: Text('Sayfa Araligi Bol / Ayir'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'watermark',
                  child: ListTile(
                    leading: Icon(Icons.branding_watermark_outlined),
                    title: Text('Filigran (Watermark) Ekle'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'extract_text',
                  child: ListTile(
                    leading: Icon(Icons.text_snippet_outlined),
                    title: Text('PDF\'den Metin Cikar'),
                    dense: true,
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'security',
                  child: ListTile(
                    leading: Icon(Icons.lock_outline),
                    title: Text('Sifre Koy / Sifreyi Kaldir'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'compress',
                  child: ListTile(
                    leading: Icon(Icons.compress),
                    title: Text('Boyutu Optimize Et / Sikistir'),
                    dense: true,
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'save_as',
                  child: ListTile(
                    leading: Icon(Icons.save_as_outlined),
                    title: Text('Cihaza Farkli Kaydet'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'print',
                  child: ListTile(
                    leading: Icon(Icons.print_outlined),
                    title: Text('Yazdir'),
                    dense: true,
                  ),
                ),
                const PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: Icon(Icons.share_outlined),
                    title: Text('Paylas'),
                    dense: true,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (_activeBannerText != null)
                MaterialBanner(
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  content: Text(_activeBannerText!),
                  actions: [
                    TextButton(
                      onPressed: () => _setTool(_EditTool.none),
                      child: const Text('Iptal'),
                    ),
                  ],
                ),
              if (_selectedAnnotation != null)
                Container(
                  width: double.infinity,
                  color: Colors.amber.shade100,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Isaret secildi'),
                      TextButton.icon(
                        onPressed: () {
                          _pdfController.removeAnnotation(_selectedAnnotation!);
                          setState(() => _selectedAnnotation = null);
                        },
                        icon: const Icon(Icons.delete, color: Colors.red),
                        label: const Text(
                          'Isareti Sil',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(child: viewer),
            ],
          ),
          if (_isBusy)
            Container(
              color: Colors.black45,
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: Border(top: BorderSide(color: Colors.grey.shade300)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              _ToolBtn(
                icon: Icons.pan_tool_alt_outlined,
                label: 'Gezin',
                active: _activeTool == _EditTool.none,
                onTap: () => _setTool(_EditTool.none),
              ),
              _ToolBtn(
                icon: Icons.border_color,
                label: 'Vurgula',
                active: _activeTool == _EditTool.highlight,
                onTap: () => _setTool(
                  _activeTool == _EditTool.highlight
                      ? _EditTool.none
                      : _EditTool.highlight,
                ),
              ),
              _ToolBtn(
                icon: Icons.format_underlined,
                label: 'Alti Cizili',
                active: _activeTool == _EditTool.underline,
                onTap: () => _setTool(
                  _activeTool == _EditTool.underline
                      ? _EditTool.none
                      : _EditTool.underline,
                ),
              ),
              _ToolBtn(
                icon: Icons.strikethrough_s,
                label: 'Ustu Cizili',
                active: _activeTool == _EditTool.strikethrough,
                onTap: () => _setTool(
                  _activeTool == _EditTool.strikethrough
                      ? _EditTool.none
                      : _EditTool.strikethrough,
                ),
              ),
              _ToolBtn(
                icon: Icons.sticky_note_2_outlined,
                label: 'Not Ekle',
                active: _activeTool == _EditTool.placeNote,
                onTap: () => _setTool(
                  _activeTool == _EditTool.placeNote
                      ? _EditTool.none
                      : _EditTool.placeNote,
                ),
              ),
              _ToolBtn(
                icon: Icons.draw_outlined,
                label: 'Imza',
                active: _activeTool == _EditTool.placeSignature,
                onTap: _openSignaturePad,
              ),
              _ToolBtn(
                icon: Icons.text_fields,
                label: 'Metin Ekle',
                active: _activeTool == _EditTool.placeText,
                onTap: () => _setTool(
                  _activeTool == _EditTool.placeText
                      ? _EditTool.none
                      : _EditTool.placeText,
                ),
              ),
              _ToolBtn(
                icon: Icons.rotate_right,
                label: 'Dondur',
                active: false,
                onTap: _rotateCurrentPage,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToolBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: color,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
