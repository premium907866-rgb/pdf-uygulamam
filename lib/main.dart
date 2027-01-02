import 'dart:ui' as ui;
import 'page_copy.dart';
import 'tool_jobs.dart' show nativeArrange, nativeMerge;
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:signature/signature.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;
import 'app_main.dart' show AppShell, PdfMasterShellApp;
import 'tools_screen.dart' show LibraryService, TrashService;
import 'postit.dart' show movePostIts;

final GlobalKey<ScaffoldMessengerState> pdfMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
final GlobalKey<NavigatorState> pdfNavKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PdfMasterShellApp());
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
    // Ayni adda farkli icerikli dosya varsa uzerine yazilmaz; ayni icerikse o kullanilir.
    final stem = clean.substring(0, clean.length - 4);
    final ext = clean.substring(clean.length - 4);
    var file = File('${dir.path}/$clean');
    var same = false;
    for (var i = 2; await file.exists(); i++) {
      if (await file.length() == bytes.length && listEquals(await file.readAsBytes(), bytes)) {
        same = true;
        break;
      }
      file = File('${dir.path}/${stem}_$i$ext');
    }
    if (!same) await file.writeAsBytes(bytes, flush: true);
    _announceSaved(file);
    return file;
  }

  static void _announceSaved(File file) {
    final m = pdfMessengerKey.currentState;
    if (m == null) return;
    final name = file.path.split('/').last;
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        persist: false,
        duration: const Duration(milliseconds: 6000),
        content: Text('Kaydedildi: $name', maxLines: 1, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(label: 'Ad Değiştir', onPressed: () => _renameAfterSave(file)),
      ),
    );
  }

  static Future<void> _renameAfterSave(File file) async {
    final ctx = pdfNavKey.currentContext;
    if (ctx == null) return;
    pdfMessengerKey.currentState?.hideCurrentSnackBar();
    final oldName = file.path.split('/').last.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    final ctrl = TextEditingController(text: oldName);
    final name = await showDialog<String>(
      context: ctx,
      builder: (dctx) => AlertDialog(
        title: const Text('Ad Değiştir'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Yeni dosya adı',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(dctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dctx, ctrl.text),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    final n = (name ?? '').trim();
    if (n.isEmpty || n == oldName) return;
    try {
      final renamed = await renameSavedPdf(file, n);
      pdfMessengerKey.currentState?.showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Yeni ad: ${renamed.path.split('/').last}')),
      );
    } catch (e) {
      pdfMessengerKey.currentState?.showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Ad değiştirilemedi: $e')),
      );
    }
  }

  static String backupPathFor(File f) {
    final name = f.path.split('/').last;
    return '${f.parent.parent.path}/pdf_backups/$name';
  }

  static Future<void> backupBeforeOverwrite(File f) async {
    try {
      if (!await f.exists()) return;
      if (await f.length() > 100 * 1024 * 1024) return;
      final b = File(backupPathFor(f));
      await b.parent.create(recursive: true);
      await f.copy(b.path);
    } catch (_) {}
  }

  static Future<File> renameSavedPdf(File file, String newName) async {
    var clean = newName.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (!clean.toLowerCase().endsWith('.pdf')) clean = '$clean.pdf';
    if (clean == file.path.split('/').last) return file;
    // Ayni ad varsa uzerine yazmak yerine _2, _3 eklenir.
    final newPath = await LibraryService.uniquePath(file.parent, clean);
    final oldPath = file.path;
    final renamed = await file.rename(newPath);
    await movePostIts(oldPath, renamed.path);
    return renamed;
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

  static Future<Uint8List> createPdfFromText({
    required String title,
    required String body,
    bool square = false, // hizli not: post-it boyutunda kare sayfa
  }) async {
    final document = sfpdf.PdfDocument();
    if (square) {
      document.pageSettings.orientation = pageOrientation(const Size(288, 288));
      document.pageSettings.size = const Size(288, 288);
      document.pageSettings.margins.all = 18;
    }
    final page = document.pages.add();
    final clientSize = page.getClientSize();

    final titleFontInfo =
        await _loadFont(square ? 16 : 20, style: sfpdf.PdfFontStyle.bold);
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

  static Future<Uint8List> imagesToPdfSync(List<Uint8List> imagesBytes) async {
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

  static Future<Uint8List> mergePdfsSync(List<Uint8List> pdfBytesList) async {
    final newDoc = sfpdf.PdfDocument();

    for (final pdfBytes in pdfBytesList) {
      final loaded = sfpdf.PdfDocument(inputBytes: pdfBytes);
      for (int i = 0; i < loaded.pages.count; i++) {
        copyPage(newDoc, loaded.pages[i]);
      }
      loaded.dispose();
    }

    final bytes = Uint8List.fromList(await newDoc.save());
    newDoc.dispose();
    return bytes;
  }

  static Future<Uint8List> splitOrExtractPagesSync({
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

    for (int i = from; i <= to; i++) {
      copyPage(outDoc, source.pages[i]);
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

  static Future<String> extractTextSync(
    Uint8List bytes, {
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    final extracted = sfpdf.PdfTextExtractor(doc).extractText();
    doc.dispose();
    return extracted;
  }

  static Future<Uint8List> protectWithPasswordSync({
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

  static Future<Uint8List> removePasswordSync({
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

  static Future<Uint8List> compressPdfSync(
    Uint8List bytes, {
    String? password,
  }) async {
    final doc = _openDoc(bytes, password: password);
    doc.compressionLevel = sfpdf.PdfCompressionLevel.best;
    doc.fileStructure.incrementalUpdate = false;
    final outBytes = Uint8List.fromList(await doc.save());
    doc.dispose();
    // Kuculmediyse orijinali verilir.
    return outBytes.length < bytes.length ? outBytes : bytes;
  }

  static Future<Uint8List> mergePdfs(List<Uint8List> pdfBytesList) async =>
      await nativeMerge(pdfBytesList) ?? await Isolate.run(() => mergePdfsSync(pdfBytesList));

  static Future<Uint8List> splitOrExtractPages({
    required Uint8List bytes,
    required int startPage,
    required int endPage,
    String? password,
  }) async {
    if (password == null || password.isEmpty) {
      final out = await nativeArrange([bytes], (counts) {
        final from = startPage.clamp(1, counts[0]) - 1;
        final to = endPage.clamp(startPage, counts[0]) - 1;
        return [for (var p = from; p <= to; p++) (0, p)];
      });
      if (out != null) return out;
    }
    return _splitInBackground(bytes, startPage, endPage, password);
  }

  static Future<Uint8List> _splitInBackground(Uint8List bytes, int startPage, int endPage, String? password) => Isolate.run(
        () => splitOrExtractPagesSync(
          bytes: bytes,
          startPage: startPage,
          endPage: endPage,
          password: password,
        ),
      );

  static Future<Uint8List> compressPdf(Uint8List bytes, {String? password}) =>
      Isolate.run(() => compressPdfSync(bytes, password: password));

  static Future<Uint8List> protectWithPassword({
    required Uint8List bytes,
    required String newPassword,
    String? currentPassword,
  }) =>
      Isolate.run(
        () => protectWithPasswordSync(
          bytes: bytes,
          newPassword: newPassword,
          currentPassword: currentPassword,
        ),
      );

  static Future<Uint8List> removePassword({
    required Uint8List bytes,
    required String currentPassword,
  }) =>
      Isolate.run(
        () => removePasswordSync(bytes: bytes, currentPassword: currentPassword),
      );

  static Future<String> extractText(Uint8List bytes, {String? password}) =>
      Isolate.run(() => extractTextSync(bytes, password: password));

  static Future<Uint8List> imagesToPdf(List<Uint8List> imagesBytes) =>
      Isolate.run(() => imagesToPdfSync(imagesBytes));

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
  double _w = 3.5;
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
        penStrokeWidth: _w,
        penColor: _penColor,
        exportBackgroundColor: Colors.transparent,
      );
    });
  }

  void _setWidth(double v) {
    final existingPoints = _controller.points;
    _controller.dispose();
    setState(() {
      _w = v;
      _controller = SignatureController(
        points: existingPoints,
        penStrokeWidth: _w,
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: const Text('İmza Çiz'),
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
                const SizedBox(width: 12),
                _ColorDot(
                  color: Colors.blue.shade700,
                  selected: _penColor == Colors.blue.shade700,
                  onTap: () => _changeColor(Colors.blue.shade700),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.edit_outlined, size: 18),
                Expanded(
                  child: Slider(
                    value: _w,
                    min: 1.5,
                    max: 7,
                    onChanged: _setWidth,
                  ),
                ),
              ],
            ),
            Container(
              height: 200,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                border: Border.all(color: Colors.grey.shade400),
                borderRadius: BorderRadius.circular(22),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Stack(
                  children: [
                    Signature(
                      controller: _controller,
                      backgroundColor: Colors.grey.shade100,
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 48,
                      child: IgnorePointer(
                        child: Container(height: 1.2, color: Colors.black26),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.keyboard_outlined, size: 18),
              label: const Text('Klavyeyle yaz'),
              onPressed: () async {
                final bytes = await showDialog<Uint8List>(
                  context: context,
                  builder: (_) => _TypedSignatureDialog(color: _penColor),
                );
                if (bytes != null && context.mounted) Navigator.pop(context, bytes);
              },
            ),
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
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () async {
            if (_controller.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Lütfen önce imza çizin.')),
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

// Adi yazip el yazisi gorunumlu imza (seffaf PNG) uretir.
class _TypedSignatureDialog extends StatefulWidget {
  final Color color;
  const _TypedSignatureDialog({required this.color});

  @override
  State<_TypedSignatureDialog> createState() => _TypedSignatureDialogState();
}

class _TypedSignatureDialogState extends State<_TypedSignatureDialog> {
  final _text = TextEditingController();
  int _style = 0;

  static const _fonts = ['cursive', 'serif', 'sans-serif'];

  TextStyle _ts(int i, double size) => TextStyle(
        fontFamily: _fonts[i],
        fontStyle: i == 0 ? FontStyle.normal : FontStyle.italic,
        fontSize: size,
        color: widget.color,
      );

  Future<void> _done() async {
    final name = _text.text.trim();
    if (name.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(text: name, style: _ts(_style, 96)),
      textDirection: TextDirection.ltr,
    )..layout();
    const pad = 16.0;
    final w = (tp.width + pad * 2).ceil();
    final h = (tp.height + pad * 2).ceil();
    final rec = ui.PictureRecorder();
    tp.paint(Canvas(rec), const Offset(pad, pad));
    final pic = rec.endRecording();
    final img = await pic.toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    pic.dispose();
    if (data != null && mounted) Navigator.pop(context, data.buffer.asUint8List());
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _text.text.trim();
    return AlertDialog(
      title: const Text('İmzanı yaz'),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _text,
                autofocus: true,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'Ad Soyad'),
                onChanged: (_) => setState(() {}),
              ),
              for (var i = 0; i < _fonts.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _style = i),
                  child: Container(
                    width: double.infinity,
                    height: 56,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _style == i ? Theme.of(context).colorScheme.primary : Colors.grey.shade300, width: _style == i ? 2 : 1),
                    ),
                    child: FittedBox(fit: BoxFit.scaleDown, child: Text(name.isEmpty ? 'Ad Soyad' : name, style: _ts(i, 28))),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('İptal')),
        FilledButton(onPressed: name.isEmpty ? null : _done, child: const Text('Onayla')),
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: selected ? 36 : 28,
        height: selected ? 36 : 28,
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
