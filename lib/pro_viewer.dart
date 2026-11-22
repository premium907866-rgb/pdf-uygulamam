import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import 'main.dart' show PdfService;
import 'page_editor.dart' show PenEditorScreen, TextFixScreen;
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer_ops.dart';

enum _ProTool {
  none,
  highlight,
  underline,
  strikethrough,
  squiggly,
  placeNote,
  placeSignature,
  placeStamp,
  placeImage,
  placeText,
  placeRedact,
}

class ProPdfViewerScreen extends StatefulWidget {
  final Uint8List? initialBytes;
  final String title;
  final File? sourceFile;
  final File? displayFile;

  const ProPdfViewerScreen({
    super.key,
    this.initialBytes,
    required this.title,
    this.sourceFile,
    this.displayFile,
  });

  @override
  State<ProPdfViewerScreen> createState() => _ProPdfViewerScreenState();
}

class _ProPdfViewerScreenState extends State<ProPdfViewerScreen> {
  static const ColorFilter _invertColorFilter = ColorFilter.matrix(<double>[
    -1, 0, 0, 0, 255,
    0, -1, 0, 0, 255,
    0, 0, -1, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  static Uint8List? _cachedFontBytes;

  final GlobalKey<SfPdfViewerState> _pdfViewerKey = GlobalKey();
  final PdfViewerController _pdfController = PdfViewerController();
  final UndoHistoryController _undoController = UndoHistoryController();
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<int> _pageNotifier = ValueNotifier(1);
  final ValueNotifier<int> _totalNotifier = ValueNotifier(0);

  PdfTextSearchResult _searchResult = PdfTextSearchResult();

  Uint8List? _pdfBytes;
  File? _sourceFile;
  File? _activeDisplayFile;
  File? _tempViewFile;
  late String _fileName;
  String? _knownPassword;

  int _viewerRevision = 0;
  bool _isDarkPdfMode = false;
  bool _isSinglePageMode = false;
  bool _isSearching = false;
  bool _hasViewerEdits = false;
  bool _isBusy = false;

  _ProTool _activeTool = _ProTool.none;
  Uint8List? _pendingSignatureBytes;
  Uint8List? _pendingImageBytes;
  double _pendingImageWidth = 170;
  ({String label, int r, int g, int b})? _pendingStamp;
  ({double w, double h, bool destroyText}) _pendingRedact =
      (w: 150, h: 28, destroyText: true);
  Annotation? _selectedAnnotation;

  @override
  void initState() {
    super.initState();
    _fileName = widget.title;
    _sourceFile = widget.sourceFile;
    _pdfBytes = widget.initialBytes;
    _activeDisplayFile = widget.sourceFile ?? widget.displayFile;
    if (_activeDisplayFile == null &&
        _pdfBytes != null &&
        _pdfBytes!.length > 512 * 1024) {
      _prepareTempForBytes(_pdfBytes!, targetPage: 1);
    }
  }

  @override
  void dispose() {
    _searchResult.clear();
    _searchResult.dispose();
    _searchController.dispose();
    _pdfController.dispose();
    _undoController.dispose();
    _pageNotifier.dispose();
    _totalNotifier.dispose();
    _deleteTempQuiet(_tempViewFile);
    super.dispose();
  }

  void _deleteTempQuiet(File? f) {
    if (f == null) return;
    try {
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  Future<void> _prepareTempForBytes(Uint8List bytes, {int? targetPage}) async {
    try {
      final dir = await getTemporaryDirectory();
      final rev = _viewerRevision + 1;
      final f = File(
        '${dir.path}/pro_view_${DateTime.now().millisecondsSinceEpoch}_$rev.pdf',
      );
      await f.writeAsBytes(bytes, flush: true);
      if (!mounted) {
        _deleteTempQuiet(f);
        return;
      }
      final old = _tempViewFile;
      setState(() {
        _tempViewFile = f;
        _activeDisplayFile = f;
        _pdfBytes = bytes;
        _hasViewerEdits = false;
        _selectedAnnotation = null;
        _viewerRevision = rev;
        if (targetPage != null) _pageNotifier.value = targetPage;
      });
      _deleteTempQuiet(old);
    } catch (_) {}
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<Uint8List?> _getFontBytes() async {
    if (_cachedFontBytes != null) {
      return _cachedFontBytes!.isEmpty ? null : _cachedFontBytes;
    }
    try {
      final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _cachedFontBytes = data.buffer.asUint8List();
    } catch (_) {
      _cachedFontBytes = Uint8List(0);
    }
    return _cachedFontBytes!.isEmpty ? null : _cachedFontBytes;
  }

  Future<Uint8List> _ensureBytes() async {
    if (_hasViewerEdits) {
      try {
        final saved = await _pdfController.saveDocument();
        _pdfBytes = Uint8List.fromList(saved);
        _hasViewerEdits = false;
        return _pdfBytes!;
      } catch (_) {}
    }
    if (_pdfBytes != null) return _pdfBytes!;
    final f = _sourceFile ?? _activeDisplayFile;
    if (f != null && await f.exists()) {
      _pdfBytes = await f.readAsBytes();
      return _pdfBytes!;
    }
    throw Exception('PDF verisi okunamadı.');
  }

  Future<void> _reloadViewerWith(Uint8List newBytes, {int? targetPage}) async {
    if (newBytes.length > 512 * 1024) {
      await _prepareTempForBytes(newBytes, targetPage: targetPage);
      return;
    }
    final old = _tempViewFile;
    setState(() {
      _tempViewFile = null;
      _activeDisplayFile = null;
      _pdfBytes = newBytes;
      _hasViewerEdits = false;
      _selectedAnnotation = null;
      _viewerRevision++;
      if (targetPage != null) _pageNotifier.value = targetPage;
    });
    _deleteTempQuiet(old);
  }

  Future<T?> _runBytesOp<T>(
    Future<T> Function(Uint8List base, String? password) action,
  ) async {
    setState(() => _isBusy = true);
    try {
      final base = await _ensureBytes();
      return await action(base, _knownPassword);
    } catch (e) {
      final err = e.toString().toLowerCase();
      if (err.contains('password') || err.contains('encrypt')) {
        if (mounted) {
          setState(() => _isBusy = false);
          final pass = await ProViewerDialogs.askText(
            context,
            title: 'Parola Gerekli',
            hint: 'Bu işlem için PDF parolasını girin',
            obscure: true,
          );
          if (pass != null && pass.isNotEmpty) {
            _knownPassword = pass;
            setState(() => _isBusy = true);
            try {
              final base = await _ensureBytes();
              return await action(base, _knownPassword);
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

  void _setTool(_ProTool tool) {
    setState(() {
      _activeTool = tool;
      _pdfController.annotationMode = switch (tool) {
        _ProTool.highlight => PdfAnnotationMode.highlight,
        _ProTool.underline => PdfAnnotationMode.underline,
        _ProTool.strikethrough => PdfAnnotationMode.strikethrough,
        _ProTool.squiggly => PdfAnnotationMode.squiggly,
        _ => PdfAnnotationMode.none,
      };
    });
  }

  Future<void> _openSignatureVault() async {
    final sigBytes =
        await ProViewerDialogs.openSignatureVault(context, _showSnack);
    if (sigBytes != null && mounted) {
      _pendingSignatureBytes = sigBytes;
      _setTool(_ProTool.placeSignature);
      _showSnack('Belgede imzayı koymak istediğiniz yere dokunun.');
    }
  }

  Future<void> _pickStampDialog() async {
    final st = await ProViewerDialogs.pickStamp(context);
    if (st != null && mounted) {
      _pendingStamp = st;
      _setTool(_ProTool.placeStamp);
      _showSnack('Damgayı basmak istediğiniz yere dokunun.');
    }
  }

  Future<void> _pickImageToPlace() async {
    final res = await ProViewerDialogs.pickImageToPlace(context);
    if (res != null && mounted) {
      _pendingImageBytes = res.bytes;
      _pendingImageWidth = res.width;
      _setTool(_ProTool.placeImage);
      _showSnack('Resmi koymak istediğiniz yere dokunun.');
    }
  }

  Future<void> _pickRedactOptions() async {
    final res = await ProViewerDialogs.pickRedactOptions(context);
    if (res != null && mounted) {
      _pendingRedact = res;
      _setTool(_ProTool.placeRedact);
      _showSnack('Karartmak istediğiniz yazının üzerine dokunun.');
    }
  }

  Future<void> _handlePageTap(PdfGestureDetails details) async {
    final pIdx = details.pageNumber - 1;
    final pos = details.pagePosition;

    if (_activeTool == _ProTool.placeSignature &&
        _pendingSignatureBytes != null) {
      final sig = _pendingSignatureBytes!;
      final updated = await _runBytesOp(
        (base, pass) => ProViewerOps.addImage(
          base, pIdx, pos.dx, pos.dy, sig, 130, 65, pass,
        ),
      );
      if (updated != null) {
        _pendingSignatureBytes = null;
        _setTool(_ProTool.none);
        await _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('İmza eklendi.');
      }
      return;
    }

    if (_activeTool == _ProTool.placeImage && _pendingImageBytes != null) {
      final img = _pendingImageBytes!;
      final w = _pendingImageWidth;
      final updated = await _runBytesOp(
        (base, pass) => ProViewerOps.addImage(
          base, pIdx, pos.dx, pos.dy, img, w, 0, pass,
        ),
      );
      if (updated != null) {
        _pendingImageBytes = null;
        _setTool(_ProTool.none);
        await _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Resim eklendi.');
      }
      return;
    }

    if (_activeTool == _ProTool.placeStamp && _pendingStamp != null) {
      final st = _pendingStamp!;
      final fontBytes = await _getFontBytes();
      final updated = await _runBytesOp(
        (base, pass) => ProViewerOps.addStamp(
          base, pIdx, pos.dx, pos.dy, st.label, st.r, st.g, st.b, fontBytes, pass,
        ),
      );
      if (updated != null) {
        _pendingStamp = null;
        _setTool(_ProTool.none);
        await _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Damga basıldı.');
      }
      return;
    }

    if (_activeTool == _ProTool.placeRedact) {
      final cfg = _pendingRedact;
      final updated = await _runBytesOp((base, pass) async {
        final boxed = await ProViewerOps.drawRedactBox(
          base, pIdx, pos.dx, pos.dy, cfg.w, cfg.h, pass,
        );
        if (!cfg.destroyText) return boxed;
        Uint8List? pagePng;
        await for (final r
            in Printing.raster(boxed, pages: [pIdx], dpi: 150)) {
          pagePng = await r.toPng();
          break;
        }
        if (pagePng == null) return boxed;
        return ProViewerOps.replacePageWithPng(boxed, pIdx, pagePng, pass);
      });
      if (updated != null) {
        _setTool(_ProTool.none);
        await _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Alan kalıcı olarak sansürlendi.');
      }
      return;
    }

    if (_activeTool == _ProTool.placeText) {
      final textData = await ProViewerDialogs.askAddText(context);
      if (textData == null) {
        _setTool(_ProTool.none);
        return;
      }
      final fontBytes = await _getFontBytes();
      final c = textData.color;
      final updated = await _runBytesOp(
        (base, pass) => ProViewerOps.addText(
          base,
          pIdx,
          pos.dx,
          pos.dy,
          textData.text,
          textData.fontSize,
          (c.r * 255).round(),
          (c.g * 255).round(),
          (c.b * 255).round(),
          fontBytes,
          pass,
        ),
      );
      if (updated != null) {
        _setTool(_ProTool.none);
        await _reloadViewerWith(updated, targetPage: details.pageNumber);
        _showSnack('Metin eklendi.');
      }
      return;
    }

    if (_activeTool == _ProTool.placeNote) {
      final noteText = await ProViewerDialogs.askText(
        context,
        title: 'Yapışkan Not Ekle',
        hint: 'Notunuzu yazın...',
      );
      if (noteText != null && noteText.trim().isNotEmpty) {
        final note = StickyNoteAnnotation(
          icon: PdfStickyNoteIcon.comment,
          pageNumber: details.pageNumber,
          text: noteText.trim(),
          position: details.pagePosition,
        );
        _pdfController.addAnnotation(note);
        _hasViewerEdits = true;
        _setTool(_ProTool.none);
        _showSnack('Not eklendi.');
      }
    }
  }

  Future<void> _openPenEditor() async {
    _setTool(_ProTool.none);
    setState(() => _isBusy = true);
    Uint8List base;
    try {
      base = await _ensureBytes();
    } catch (e) {
      if (mounted) setState(() => _isBusy = false);
      _showSnack('Hata: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _isBusy = false);

    final pageNum = _pageNotifier.value;
    final out = await Navigator.push<Uint8List?>(
      context,
      MaterialPageRoute(
        builder: (_) => PenEditorScreen(
          bytes: base,
          pageIndex: (pageNum - 1).clamp(0, 9999),
          password: _knownPassword,
        ),
      ),
    );
    if (out != null && mounted) {
      await _reloadViewerWith(out, targetPage: pageNum);
      _showSnack('Çizim sayfaya kaydedildi.');
    }
  }

  Future<void> _openTextFixEditor() async {
    _setTool(_ProTool.none);
    setState(() => _isBusy = true);
    Uint8List base;
    try {
      base = await _ensureBytes();
    } catch (e) {
      if (mounted) setState(() => _isBusy = false);
      _showSnack('Hata: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _isBusy = false);

    final pageNum = _pageNotifier.value;
    final out = await Navigator.push<Uint8List?>(
      context,
      MaterialPageRoute(
        builder: (_) => TextFixScreen(
          bytes: base,
          pageIndex: (pageNum - 1).clamp(0, 9999),
          password: _knownPassword,
        ),
      ),
    );
    if (out != null && mounted) {
      await _reloadViewerWith(out, targetPage: pageNum);
      _showSnack('Yazı düzeltme kaydedildi.');
    }
  }

  Future<void> _openPageStudio() async {
    setState(() => _isBusy = true);
    Uint8List base;
    try {
      base = await _ensureBytes();
    } catch (e) {
      if (mounted) setState(() => _isBusy = false);
      _showSnack('Hata: $e');
      return;
    }
    if (!mounted) return;
    setState(() => _isBusy = false);

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPageOrganizerScreen(bytes: base, name: _fileName),
      ),
    );
  }

  Future<void> _saveToLibrary() async {
    setState(() => _isBusy = true);
    try {
      final latest = await _ensureBytes();
      if (_sourceFile != null) {
        final tmp = File('${_sourceFile!.path}.tmp');
        await tmp.writeAsBytes(latest, flush: true);
        await tmp.rename(_sourceFile!.path);
        _showSnack('Değişiklikler dosyaya kaydedildi.');
      } else {
        final saved = await PdfService.saveBytesToLibrary(latest, _fileName);
        _sourceFile = saved;
        _showSnack('Kütüphaneye kaydedildi: $_fileName');
      }
    } catch (e) {
      _showSnack('Kayıt hatası: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _saveAsToDevice() async {
    final latest = await _ensureBytes();
    final ok = await PdfService.saveAsToDevice(latest, _fileName);
    if (ok) _showSnack('Cihaza kaydedildi.');
  }

  Future<void> _rotateCurrentPage() async {
    final cur = _pageNotifier.value;
    final tot = _totalNotifier.value;
    final updated = await _runBytesOp(
      (base, pass) => ProViewerOps.rotatePage(
        base, (cur - 1).clamp(0, (tot - 1).clamp(0, 9999)), pass,
      ),
    );
    if (updated != null) {
      await _reloadViewerWith(updated, targetPage: cur);
      _showSnack('Sayfa 90° döndürüldü.');
    }
  }

  Future<void> _deleteCurrentPage() async {
    final cur = _pageNotifier.value;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sayfayı Sil'),
        content: Text('$cur. sayfayı silmek istediğinize emin misiniz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('İptal'),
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
    final updated = await _runBytesOp(
      (base, pass) => ProViewerOps.deletePage(base, cur - 1, pass),
    );
    if (updated != null) {
      await _reloadViewerWith(updated, targetPage: cur > 1 ? cur - 1 : 1);
      _showSnack('Sayfa silindi.');
    }
  }

  Future<void> _addWatermarkDialog() async {
    final text = await ProViewerDialogs.askText(
      context,
      title: 'Filigran Ekle',
      hint: 'Örnek: GİZLİ / TASLAK',
    );
    if (text == null || text.trim().isEmpty) return;
    final fontBytes = await _getFontBytes();
    final updated = await _runBytesOp(
      (base, pass) => ProViewerOps.watermark(base, text.trim(), fontBytes, pass),
    );
    if (updated != null) {
      await _reloadViewerWith(updated, targetPage: _pageNotifier.value);
      _showSnack('Filigran tüm sayfalara uygulandı.');
    }
  }

  Future<void> _flattenCurrentPdf() async {
    final updated = await _runBytesOp(
      (base, pass) => ProViewerOps.flatten(base, pass),
    );
    if (updated != null) {
      await _reloadViewerWith(updated, targetPage: _pageNotifier.value);
      _showSnack('İmza, not ve formlar kalıcı olarak düzleştirildi.');
    }
  }

  Future<void> _extractPagesDialog() async {
    final range =
        await ProViewerDialogs.askPageRange(context, _totalNotifier.value);
    if (range == null) return;
    final splitBytes = await _runBytesOp(
      (base, pass) => ProViewerOps.split(base, range.$1, range.$2, pass),
    );
    if (splitBytes != null && mounted) {
      final newName =
          '${_fileName.replaceAll('.pdf', '')}_s${range.$1}-${range.$2}.pdf';
      final saved = await PdfService.saveBytesToLibrary(splitBytes, newName);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            initialBytes: splitBytes,
            title: newName,
            sourceFile: saved,
          ),
        ),
      );
    }
  }

  Future<void> _extractAllText() async {
    final text = await _runBytesOp(
      (base, pass) => ProViewerOps.extractText(base, pass),
    );
    if (text == null || !mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çıkarılan Metin'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: SingleChildScrollView(
            child: SelectableText(
              text.trim().isEmpty
                  ? 'Bu PDF taranmış görsel içeriyor olabilir.'
                  : text,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(ctx);
              _showSnack('Metin panoya kopyalandı.');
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
        title: const Text('PDF Güvenlik'),
        content: const Text('Ne yapmak istiyorsunuz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'remove'),
            child: const Text('Şifreyi Kaldır'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'set'),
            child: const Text('Şifre Koy'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    if (choice == 'set') {
      final newPass = await ProViewerDialogs.askText(
        context,
        title: 'Yeni PDF Parolası',
        hint: 'Güçlü bir parola girin',
        obscure: true,
      );
      if (newPass == null || newPass.isEmpty) return;
      final secured = await _runBytesOp(
        (base, pass) => ProViewerOps.protect(base, newPass, pass),
      );
      if (secured != null) {
        _knownPassword = newPass;
        await _reloadViewerWith(secured, targetPage: _pageNotifier.value);
        _showSnack('PDF AES-256 ile şifrelendi.');
      }
    } else {
      final curPass = _knownPassword ??
          await ProViewerDialogs.askText(
            context,
            title: 'Mevcut Parola',
            hint: 'Mevcut parolayı girin',
            obscure: true,
          );
      if (curPass == null || curPass.isEmpty) return;
      setState(() => _isBusy = true);
      try {
        final base = await _ensureBytes();
        final unlocked = await ProViewerOps.removePassword(base, curPass);
        _knownPassword = null;
        await _reloadViewerWith(unlocked, targetPage: _pageNotifier.value);
        _showSnack('PDF şifresi kaldırıldı.');
      } catch (e) {
        _showSnack('Parola hatalı veya kaldırılamadı: $e');
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _compressCurrentPdf() async {
    final res = await _runBytesOp((base, pass) async {
      final comp = await ProViewerOps.compress(base, pass);
      return (before: base.length, bytes: comp);
    });
    if (res != null) {
      final beforeKb = (res.before / 1024).toStringAsFixed(1);
      final afterKb = (res.bytes.length / 1024).toStringAsFixed(1);
      await _reloadViewerWith(res.bytes, targetPage: _pageNotifier.value);
      _showSnack('Optimize edildi: $beforeKb KB -> $afterKb KB');
    }
  }

  Future<void> _jumpToPageDialog() async {
    final tot = _totalNotifier.value;
    final input = await ProViewerDialogs.askText(
      context,
      title: 'Sayfaya Git (1 - $tot)',
      hint: 'Sayfa numarası',
      keyboardType: TextInputType.number,
    );
    final page = int.tryParse(input ?? '');
    if (page != null && page >= 1 && page <= tot) {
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

  String? get _activeBannerText => switch (_activeTool) {
        _ProTool.placeSignature => 'İmzayı yerleştirmek istediğiniz yere dokunun',
        _ProTool.placeStamp => 'Damgayı basmak istediğiniz yere dokunun',
        _ProTool.placeImage => 'Resmi yerleştirmek istediğiniz yere dokunun',
        _ProTool.placeRedact => 'Karartmak istediğiniz yazının üzerine dokunun',
        _ProTool.placeText => 'Metin yazmak istediğiniz yere dokunun',
        _ProTool.placeNote => 'Not eklemek istediğiniz yere dokunun',
        _ProTool.highlight => 'Vurgulama: Metnin üzerinden sürükleyin',
        _ProTool.underline => 'Altını çizme: Metnin üzerinden sürükleyin',
        _ProTool.strikethrough => 'Üstünü çizme: Metnin üzerinden sürükleyin',
        _ProTool.squiggly => 'Dalgalı çizgi: Metnin üzerinden sürükleyin',
        _ProTool.none => null,
      };

  Widget _buildPdfViewer() {
    final layout = _isSinglePageMode
        ? PdfPageLayoutMode.single
        : PdfPageLayoutMode.continuous;
    final dir = _isSinglePageMode
        ? PdfScrollDirection.horizontal
        : PdfScrollDirection.vertical;

    void onLoaded(PdfDocumentLoadedDetails details) {
      _totalNotifier.value = details.document.pages.count;
    }

    void onChanged(PdfPageChangedDetails details) {
      _pageNotifier.value = details.newPageNumber;
    }

    if (_activeDisplayFile != null) {
      return SfPdfViewer.file(
        _activeDisplayFile!,
        key: _pdfViewerKey,
        controller: _pdfController,
        undoController: _undoController,
        initialPageNumber: _pageNotifier.value,
        pageLayoutMode: layout,
        scrollDirection: dir,
        onDocumentLoaded: onLoaded,
        onPageChanged: onChanged,
        onTap: _handlePageTap,
        onAnnotationAdded: (_) => _hasViewerEdits = true,
        onAnnotationEdited: (_) => _hasViewerEdits = true,
        onAnnotationRemoved: (_) => _hasViewerEdits = true,
        onFormFieldValueChanged: (_) => _hasViewerEdits = true,
        onAnnotationSelected: (a) => setState(() => _selectedAnnotation = a),
        onAnnotationDeselected: (_) =>
            setState(() => _selectedAnnotation = null),
      );
    }

    if (_pdfBytes != null) {
      return SfPdfViewer.memory(
        _pdfBytes!,
        key: _pdfViewerKey,
        controller: _pdfController,
        undoController: _undoController,
        initialPageNumber: _pageNotifier.value,
        pageLayoutMode: layout,
        scrollDirection: dir,
        onDocumentLoaded: onLoaded,
        onPageChanged: onChanged,
        onTap: _handlePageTap,
        onAnnotationAdded: (_) => _hasViewerEdits = true,
        onAnnotationEdited: (_) => _hasViewerEdits = true,
        onAnnotationRemoved: (_) => _hasViewerEdits = true,
        onFormFieldValueChanged: (_) => _hasViewerEdits = true,
        onAnnotationSelected: (a) => setState(() => _selectedAnnotation = a),
        onAnnotationDeselected: (_) =>
            setState(() => _selectedAnnotation = null),
      );
    }

    return const Center(child: CircularProgressIndicator());
  }

  PopupMenuItem<String> _menuRow(String val, IconData ic, String title,
      {Color? color}) {
    return PopupMenuItem(
      value: val,
      child: ListTile(
        leading: Icon(ic, color: color),
        title: Text(title),
        dense: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget viewer = RepaintBoundary(
      child: KeyedSubtree(
        key: ValueKey(_viewerRevision),
        child: _buildPdfViewer(),
      ),
    );
    if (_isDarkPdfMode) {
      viewer = ColorFiltered(colorFilter: _invertColorFilter, child: viewer);
    }

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'PDF içinde ara...',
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
                  ValueListenableBuilder<int>(
                    valueListenable: _totalNotifier,
                    builder: (_, total, __) {
                      if (total <= 0) return const SizedBox.shrink();
                      return ValueListenableBuilder<int>(
                        valueListenable: _pageNotifier,
                        builder: (_, page, __) => Text(
                          'Sayfa $page / $total',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      );
                    },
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
              icon: Icon(_isDarkPdfMode ? Icons.light_mode : Icons.dark_mode),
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
                  case 'studio':
                    await _openPageStudio();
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
                  case 'flatten':
                    await _flattenCurrentPdf();
                  case 'extract_text':
                    await _extractAllText();
                  case 'security':
                    await _passwordActionDialog();
                  case 'compress':
                    await _compressCurrentPdf();
                  case 'save_as':
                    await _saveAsToDevice();
                  case 'print':
                    final latest = await _ensureBytes();
                    await PdfService.printPdf(latest, _fileName);
                  case 'share':
                    final latest = await _ensureBytes();
                    await PdfService.sharePdf(latest, _fileName);
                }
              },
              itemBuilder: (_) => [
                _menuRow('studio', Icons.grid_view_rounded,
                    'Sayfa Stüdyosu (Düzenle)',
                    color: Colors.deepPurple),
                _menuRow('bookmarks', Icons.bookmarks_outlined,
                    'İçindekiler / Yer İmleri'),
                _menuRow(
                  'layout',
                  Icons.view_carousel_outlined,
                  _isSinglePageMode
                      ? 'Sürekli Dikey Görünüm'
                      : 'Tek Sayfa Yatay Görünüm',
                ),
                _menuRow('jump', Icons.pin_outlined, 'Sayfaya Git'),
                const PopupMenuDivider(),
                _menuRow('rotate', Icons.rotate_right, 'Bu Sayfayı 90° Döndür'),
                _menuRow('delete_page', Icons.delete_outline, 'Bu Sayfayı Sil',
                    color: Colors.red),
                _menuRow(
                    'split', Icons.content_cut, 'Sayfa Aralığı Böl / Ayır'),
                _menuRow('watermark', Icons.branding_watermark_outlined,
                    'Filigran Ekle'),
                _menuRow('flatten', Icons.layers_clear_outlined,
                    'PDF Düzleştir (Flatten)'),
                _menuRow('extract_text', Icons.text_snippet_outlined,
                    'PDF\'den Metin Çıkar'),
                const PopupMenuDivider(),
                _menuRow(
                    'security', Icons.lock_outline, 'Şifre Koy / Şifreyi Kaldır'),
                _menuRow(
                    'compress', Icons.compress, 'Optimize Et / Sıkıştır'),
                const PopupMenuDivider(),
                _menuRow('save_as', Icons.save_as_outlined,
                    'Cihaza Farklı Kaydet'),
                _menuRow('print', Icons.print_outlined, 'Yazdır'),
                _menuRow('share', Icons.share_outlined, 'Paylaş'),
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
                      onPressed: () => _setTool(_ProTool.none),
                      child: const Text('İptal'),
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
                      const Text('İşaret seçildi'),
                      TextButton.icon(
                        onPressed: () {
                          _pdfController.removeAnnotation(_selectedAnnotation!);
                          setState(() => _selectedAnnotation = null);
                        },
                        icon: const Icon(Icons.delete, color: Colors.red),
                        label: const Text(
                          'İşareti Sil',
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
              _ProToolBtn(
                icon: Icons.pan_tool_alt_outlined,
                label: 'Gezin',
                active: _activeTool == _ProTool.none,
                onTap: () => _setTool(_ProTool.none),
              ),
              _ProToolBtn(
                icon: Icons.gesture,
                label: 'Kalem',
                active: false,
                onTap: _openPenEditor,
              ),
              _ProToolBtn(
                icon: Icons.edit_note,
                label: 'Yazı Düzelt',
                active: false,
                onTap: _openTextFixEditor,
              ),
              _ProToolBtn(
                icon: Icons.border_color,
                label: 'Vurgula',
                active: _activeTool == _ProTool.highlight,
                onTap: () => _setTool(
                  _activeTool == _ProTool.highlight
                      ? _ProTool.none
                      : _ProTool.highlight,
                ),
              ),
              _ProToolBtn(
                icon: Icons.format_underlined,
                label: 'Altı Çiz',
                active: _activeTool == _ProTool.underline,
                onTap: () => _setTool(
                  _activeTool == _ProTool.underline
                      ? _ProTool.none
                      : _ProTool.underline,
                ),
              ),
              _ProToolBtn(
                icon: Icons.strikethrough_s,
                label: 'Üstü Çiz',
                active: _activeTool == _ProTool.strikethrough,
                onTap: () => _setTool(
                  _activeTool == _ProTool.strikethrough
                      ? _ProTool.none
                      : _ProTool.strikethrough,
                ),
              ),
              _ProToolBtn(
                icon: Icons.waves,
                label: 'Dalgalı',
                active: _activeTool == _ProTool.squiggly,
                onTap: () => _setTool(
                  _activeTool == _ProTool.squiggly
                      ? _ProTool.none
                      : _ProTool.squiggly,
                ),
              ),
              _ProToolBtn(
                icon: Icons.draw_outlined,
                label: 'İmza Kasası',
                active: _activeTool == _ProTool.placeSignature,
                onTap: _openSignatureVault,
              ),
              _ProToolBtn(
                icon: Icons.approval_outlined,
                label: 'Damga',
                active: _activeTool == _ProTool.placeStamp,
                onTap: _pickStampDialog,
              ),
              _ProToolBtn(
                icon: Icons.add_photo_alternate_outlined,
                label: 'Resim',
                active: _activeTool == _ProTool.placeImage,
                onTap: _pickImageToPlace,
              ),
              _ProToolBtn(
                icon: Icons.text_fields,
                label: 'Metin Ekle',
                active: _activeTool == _ProTool.placeText,
                onTap: () => _setTool(
                  _activeTool == _ProTool.placeText
                      ? _ProTool.none
                      : _ProTool.placeText,
                ),
              ),
              _ProToolBtn(
                icon: Icons.sticky_note_2_outlined,
                label: 'Not Ekle',
                active: _activeTool == _ProTool.placeNote,
                onTap: () => _setTool(
                  _activeTool == _ProTool.placeNote
                      ? _ProTool.none
                      : _ProTool.placeNote,
                ),
              ),
              _ProToolBtn(
                icon: Icons.visibility_off_outlined,
                label: 'Sansürle',
                active: _activeTool == _ProTool.placeRedact,
                onTap: _pickRedactOptions,
              ),
              _ProToolBtn(
                icon: Icons.rotate_right,
                label: 'Döndür',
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

class _ProToolBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ProToolBtn({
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
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
