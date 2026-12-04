import 'dart:io';
import 'dart:typed_data';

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
import 'app_settings.dart';
import 'app_theme.dart';
import 'tools_screen.dart' show TrashService;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterApp());
}

class _SensitivityScrollBehavior extends IosScrollBehavior {
  const _SensitivityScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      _SensitivityScrollPhysics(parent: super.getScrollPhysics(context));
}

class _SensitivityScrollPhysics extends ScrollPhysics {
  const _SensitivityScrollPhysics({super.parent});

  @override
  ScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _SensitivityScrollPhysics(parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      super.applyPhysicsToUserOffset(position, offset) * AppSettings.scrollMul;
}

class PdfMasterApp extends StatelessWidget {
  const PdfMasterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppSettings.themeMode,
      builder: (context, modeValue, _) {
        final mode = modeValue == 1
            ? ThemeMode.light
            : modeValue == 2
                ? ThemeMode.dark
                : ThemeMode.system;
        return MaterialApp(
          title: 'PDF Master Premium',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _SensitivityScrollBehavior(),
          theme: AppTheme.data(Brightness.light),
          darkTheme: AppTheme.data(Brightness.dark),
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOutCubic,
          home: const AppShell(),
        );
      },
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
      'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ı': 'i', 'İ': 'I',
      'ö': 'o', 'Ö': 'O', 'ü': 'u', 'Ü': 'U', 'ç': 'c', 'Ç': 'C',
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

  static Future<List<Uint8List>> rasterPagesWithWhiteBackground(Uint8List bytes, double dpi, {String? password}) async {
    final doc = _openDoc(bytes, password: password);
    final out = <Uint8List>[];
    try {
      for (int i = 0; i < doc.pages.count; i++) {
        final sp = doc.pages[i];
        final singleDoc = sfpdf.PdfDocument();
        final tpl = sp.createTemplate();
        final sec = singleDoc.sections!.add();
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        final page = sec.pages.add();
        page.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(0, 0, tpl.size.width, tpl.size.height),
        );
        page.graphics.drawPdfTemplate(tpl, Offset.zero);
        page.rotation = sp.rotation;

        final singleBytes = Uint8List.fromList(await singleDoc.save());
        singleDoc.dispose();

        await for (final r in Printing.raster(singleBytes, pages: [0], dpi: dpi)) {
          out.add(await r.toPng());
          break;
        }
      }
    } finally {
      doc.dispose();
    }
    return out;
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
      section.pageSettings.margins.all = 0;
      final page = section.pages.add();
      final clientSize = page.getClientSize();

      page.graphics.drawRectangle(
        brush: sfpdf.PdfBrushes.white,
        bounds: Rect.fromLTWH(0, 0, clientSize.width, clientSize.height),
      );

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
        final dp = section.pages.add();
        dp.graphics.drawRectangle(
          brush: sfpdf.PdfBrushes.white,
          bounds: Rect.fromLTWH(0, 0, template.size.width, template.size.height),
        );
        dp.graphics.drawPdfTemplate(template, Offset.zero);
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
      final dp = section.pages.add();
      dp.graphics.drawRectangle(
        brush: sfpdf.PdfBrushes.white,
        bounds: Rect.fromLTWH(0, 0, template.size.width, template.size.height),
      );
      dp.graphics.drawPdfTemplate(template, Offset.zero);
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
