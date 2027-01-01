import 'paper_tool.dart' show keepPaper;
import 'page_copy.dart';
import 'page_render.dart';
import 'dart:isolate';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'tool_registry.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'pro_tools.dart'; // Döngüsel referans önlemi için self import

// ==================== PRO SAYFA STÜDYOSU EKRANI ====================

class _StudioPage {
  final String id;
  final int? srcDocIndex;
  final int srcPageIndex;
  Future<Uint8List?>? thumb;
  rx.PdfDocument? source;
  int turns = 0;
  bool selected = false;

  _StudioPage({
    required this.id,
    required this.srcDocIndex,
    required this.srcPageIndex,
  });
}

// Sayfa listesi: (kaynak belge, sayfa, ceyrek donus). Kaynak null ise bos sayfa.
typedef _PageSpec = (int?, int, int);

Future<Uint8List> _compileIsolate(List<Uint8List> sources, List<_PageSpec> spec) => Isolate.run(() => _compileStudio(sources, spec));

sfpdf.PdfPageRotateAngle _turned(int quarter) => sfpdf.PdfPageRotateAngle.values[quarter % 4];

// Bos sayfa yoksa PDFium ile birlestirilir: cok daha hizli ve yer imleri korunur.
Future<Uint8List?> _nativeCompile(List<Uint8List> sources, List<_PageSpec> spec) async {
  if (spec.any((s) => s.$1 == null)) return null;
  final docs = <int, rx.PdfDocument>{};
  try {
    final pages = <rx.PdfPage>[];
    for (final s in spec) {
      final di = s.$1!;
      final d = docs[di] ??= await rx.PdfDocument.openData(sources[di], sourceName: 'studio-save-$di-${DateTime.now().microsecondsSinceEpoch}');
      final page = d.pages[s.$2];
      final turns = s.$3 % 4;
      pages.add(turns == 0 ? page : page.rotatedBy(rx.PdfPageRotation.values[turns]));
    }
    final out = docs[0] ?? docs[spec.first.$1!]!;
    out.pages = pages;
    final bytes = await out.encodePdf();
    // Sayfa sayisi tutmuyorsa eski yontem kullanilir (sayfa kaybina karsi).
    final check = await rx.PdfDocument.openData(Uint8List.fromList(bytes), sourceName: 'studio-check-${DateTime.now().microsecondsSinceEpoch}');
    final count = check.pages.length;
    await check.dispose();
    return count == spec.length ? bytes : null;
  } catch (_) {
    return null;
  } finally {
    for (final d in docs.values) {
      await d.dispose();
    }
  }
}

Future<Uint8List> _compileStudio(List<Uint8List> sources, List<_PageSpec> spec) async {
  // Sira degismeden sadece silme/dondurme varsa asil belge duzenlenir (hizli, yer imleri kalir).
  var inPlace = true;
  var prev = -1;
  for (final p in spec) {
    if (p.$1 != 0 || p.$2 <= prev) {
      inPlace = false;
      break;
    }
    prev = p.$2;
  }
  if (inPlace) {
    final doc = sfpdf.PdfDocument(inputBytes: sources[0]);
    try {
      final turns = {for (final p in spec) p.$2: p.$3};
      for (var i = doc.pages.count - 1; i >= 0; i--) {
        final t = turns[i];
        if (t == null) {
          doc.pages.removeAt(i);
        } else if (t % 4 != 0) {
          final page = doc.pages[i];
          page.rotation = _turned(page.rotation.index + t);
        }
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }
  final openDocs = <int, sfpdf.PdfDocument>{};
  final out = sfpdf.PdfDocument();
  try {
    for (final p in spec) {
      final dIdx = p.$1;
      if (dIdx == null) {
        final sec = out.sections!.add();
        sec.pageSettings.orientation = pageOrientation(sfpdf.PdfPageSize.a4);
        sec.pageSettings.size = sfpdf.PdfPageSize.a4;
        sec.pageSettings.margins.all = 0;
        sec.pageSettings.rotate = _turned(p.$3);
        sec.pages.add();
      } else {
        openDocs[dIdx] ??= sfpdf.PdfDocument(inputBytes: sources[dIdx]);
        final src = openDocs[dIdx]!.pages[p.$2];
        final tpl = src.createTemplate();
        final sec = out.sections!.add();
        sec.pageSettings.orientation = pageOrientation(tpl.size);
        sec.pageSettings.size = tpl.size;
        sec.pageSettings.margins.all = 0;
        sec.pageSettings.rotate = _turned(src.rotation.index + p.$3);
        sec.pages.add().graphics.drawPdfTemplate(tpl, Offset.zero);
      }
    }
    return Uint8List.fromList(await out.save());
  } finally {
    for (final d in openDocs.values) {
      d.dispose();
    }
    out.dispose();
  }
}

// Defterde yerinde duzenleme sonucu. order[i]: yeni i. sayfanin eski sirasi (eklenen sayfada null).
class StudioResult {
  final Uint8List bytes;
  final List<int?> order;
  final Set<int> turned; // dondurulen eski sayfalar
  final Future<Uint8List> Function(Uint8List) rebuild; // ayni duzeni cizimsiz tabana uygular
  const StudioResult(this.bytes, this.order, this.turned, this.rebuild);
}

class ProPageOrganizerScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final bool inPlace; // onay tusu kopya cikarmaz, sonucu okuyucuya verir

  final Set<int> marks; // yer imli sayfalar (1'den)

  const ProPageOrganizerScreen({super.key, required this.bytes, required this.name, this.inPlace = false, this.marks = const {}});

  @override
  State<ProPageOrganizerScreen> createState() => _ProPageOrganizerScreenState();
}

class _ProPageOrganizerScreenState extends State<ProPageOrganizerScreen> {
  final List<Uint8List> _sources = [];
  final List<_StudioPage> _pages = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _onlyMarked = false;

  bool _marked(_StudioPage e) => e.srcDocIndex == 0 && widget.marks.contains(e.srcPageIndex + 1);

  @override
  void initState() {
    super.initState();
    _sources.add(widget.bytes);
    _loadSource(0, widget.bytes);
  }

  final List<rx.PdfDocument> _docs = [];
  Future<void> _renderChain = Future.value();

  // Tum sayfalar hemen listelenir; kucuk resimler goruldukce sirayla cizilir.
  Future<void> _loadSource(int docIdx, Uint8List bytes) async {
    try {
      rx.pdfrxFlutterInitialize();
      final doc = await rx.PdfDocument.openData(bytes, sourceName: 'studio_${docIdx}_${DateTime.now().microsecondsSinceEpoch}');
      if (!mounted) {
        await doc.dispose();
        return;
      }
      _docs.add(doc);
      for (var p = 0; p < doc.pages.length; p++) {
        _pages.add(_StudioPage(id: 'doc_${docIdx}_page_$p', srcDocIndex: docIdx, srcPageIndex: p)..source = doc);
      }
      setState(() { _loading = false; if (_pages.isEmpty) _error = 'Sayfalar okunamadı.'; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; if (_pages.isEmpty) _error = 'Sayfalar okunamadı: $e'; });
      if (_pages.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('PDF eklenemedi.')));
    }
  }

  Future<Uint8List?> _thumbOf(_StudioPage e) => e.thumb ??= () {
        final c = _renderChain.then((_) async {
          if (!mounted) return null;
          try {
            return await renderPagePng(e.source!.pages[e.srcPageIndex], 0.5);
          } catch (_) {
            return null;
          }
        });
        _renderChain = c.then((_) {}, onError: (_) {});
        return c;
      }();

  @override
  void dispose() {
    final docs = List.of(_docs);
    _renderChain.whenComplete(() {
      for (final d in docs) {
        d.dispose();
      }
    });
    super.dispose();
  }

  void _addBlankPage() {
    setState(() {
      _pages.add(_StudioPage(
        id: 'blank_${DateTime.now().millisecondsSinceEpoch}',
        srcDocIndex: null,
        srcPageIndex: 0,
      ));
    });
  }

  Future<void> _addAnotherPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return;
    setState(() => _loading = true);
    final bytes = await picked.readAsBytes();
    final idx = _sources.length;
    _sources.add(bytes);
    await _loadSource(idx, bytes);
  }

  void _deletePageAt(int index) {
    if (_pages.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Son sayfa silinemez.')));
      return;
    }
    setState(() { _pages.removeAt(index); });
  }

  Future<void> _movePageDirectly(int fromIndex) async {
    final ctrl = TextEditingController(text: '${fromIndex + 1}');
    final targetStr = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${fromIndex + 1}. Sayfayı Taşı'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Hedef Sıra (1 - ${_pages.length})',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Taşı')),
        ],
      ),
    );

    final target = int.tryParse(targetStr ?? '');
    if (target != null && target >= 1 && target <= _pages.length && target - 1 != fromIndex) {
      setState(() {
        final item = _pages.removeAt(fromIndex);
        _pages.insert(target - 1, item);
      });
    }
  }

  // Yeni sayfalar belgenin son sayfasiyla ayni olcude eklenir; birlestirme
  // PDFium ile yapilir, boylece sayfalardaki baglanti ve notlar korunur.
  Future<void> _finishInPlace() async {
    final items = List<_StudioPage>.of(_pages);
    final last = _docs.first.pages.last;
    final size = Size(last.width, last.height);
    final blank = sfpdf.PdfDocument();
    blank.pageSettings.orientation = pageOrientation(size);
    blank.pageSettings.size = size;
    blank.pageSettings.margins.all = 0;
    blank.pages.add();
    final blankBytes = Uint8List.fromList(await blank.save());
    blank.dispose();
    final sources = List<Uint8List>.of(_sources);
    final blankIdx = sources.length;
    final burnedIdx = blankIdx + 1;
    final burned = widget.bytes;
    final order = <int?>[for (final e in items) e.srcDocIndex == 0 ? e.srcPageIndex : null];
    final turned = <int>{for (final e in items) if (e.srcDocIndex == 0 && e.turns % 4 != 0) e.srcPageIndex};
    final blanks = [for (var i = 0; i < items.length; i++) if (items[i].srcDocIndex == null) i];
    final keepsFirst = order.first == 0;
    Future<Uint8List> compile(Uint8List first, bool base) async {
      final src = <Uint8List>[first, ...sources.skip(1), blankBytes, burned];
      final spec = <_PageSpec>[
        for (final e in items)
          if (e.srcDocIndex == null)
            (blankIdx, 0, e.turns)
          else if (base && e.srcDocIndex == 0 && e.turns % 4 != 0)
            // Dondurulen sayfanin cizimleri sayfaya islenmis haliyle alinir.
            (burnedIdx, e.srcPageIndex, e.turns)
          else
            (e.srcDocIndex, e.srcPageIndex, e.turns),
      ];
      final out = await _nativeCompile(src, spec);
      if (out == null) throw 'Sayfalar birleştirilemedi.';
      return keepPaper(first, out, blanks, keepsFirst);
    }

    final same = items.length == _docs.first.pages.length &&
        turned.isEmpty &&
        [for (var i = 0; i < order.length; i++) order[i] == i].every((v) => v);
    final out = same ? null : await compile(burned, false);
    if (!mounted) return;
    Navigator.pop(context, out == null ? null : StudioResult(out, order, turned, (b) => compile(b, true)));
  }

  Future<void> _save({required bool onlySelected}) async {
    final targets = onlySelected ? _pages.where((e) => e.selected).toList() : _pages;
    if (targets.isEmpty) return;
    setState(() => _saving = true);
    try {
      if (widget.inPlace && !onlySelected) {
        await _finishInPlace();
        return;
      }
      final spec = <_PageSpec>[for (final e in targets) (e.srcDocIndex, e.srcPageIndex, e.turns)];
      var outBytes = await _nativeCompile(_sources, spec) ?? await _compileIsolate(List.of(_sources), spec);
      final blanks = [for (var i = 0; i < targets.length; i++) if (targets[i].srcDocIndex == null) i];
      final keepsFirst = targets.first.srcDocIndex == 0 && targets.first.srcPageIndex == 0;
      outBytes = await keepPaper(widget.bytes, outBytes, blanks, keepsFirst);
      var stem = widget.name;
      if (stem.toLowerCase().endsWith('.pdf')) stem = stem.substring(0, stem.length - 4);
      final outName = onlySelected ? '${stem}_secili.pdf' : 'Studyo_$stem.pdf';
      final file = await PdfService.saveBytesToLibrary(outBytes, outName);
      if (!mounted) return;
      setState(() => _saving = false);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            initialBytes: outBytes,
            title: outName,
            sourceFile: file,
            displayFile: file,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kaydetme hatası: $e')));
    }
  }

  Widget _buildCardContent(int i, _StudioPage e) {
    return Card(
      elevation: 2,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: e.selected ? Theme.of(context).colorScheme.primary : Colors.grey.shade300,
          width: e.selected ? 2.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              children: [
                InkWell(
                  onTap: () => _movePageDirectly(i),
                  borderRadius: BorderRadius.circular(4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      children: [
                        Text('S.${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.black87)),
                        const Icon(Icons.arrow_drop_down, size: 16, color: Colors.black54),
                      ],
                    ),
                  ),
                ),
                if (_marked(e)) const Icon(Icons.bookmark_rounded, size: 18, color: Color(0xFFE5484D)),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => e.selected = !e.selected),
                  child: Icon(
                    e.selected ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 20,
                    color: e.selected ? Theme.of(context).colorScheme.primary : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => e.selected = !e.selected),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Container(
                  color: Colors.white,
                  child: e.srcDocIndex == null
                      ? Container(color: Colors.grey.shade100, child: const Center(child: Text('Boş A4', style: TextStyle(color: Colors.grey))))
                      : FutureBuilder<Uint8List?>(
                          key: ValueKey(e.id),
                          future: _thumbOf(e),
                          builder: (_, snap) => snap.data == null
                              ? const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                              : RotatedBox(quarterTurns: e.turns, child: Image.memory(snap.data!, fit: BoxFit.contain)),
                        ),
                ),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: '90° Döndür',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.rotate_right, size: 20, color: Colors.black87),
                  onPressed: () => setState(() => e.turns = (e.turns + 1) % 4),
                ),
                IconButton(
                  tooltip: 'Sayfayı Sil',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                  onPressed: () => _deletePageAt(i),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_saving,
        child: Stack(
          children: [
            _screen(context),
            if (_saving)
              const Positioned.fill(
                child: Material(
                  color: Colors.black54,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 14),
                        Text('Kaydediliyor…', style: TextStyle(color: Colors.white, fontSize: 16)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _screen(BuildContext context) {
    final selectedCount = _pages.where((e) => e.selected).length;
    final hasMarked = _pages.any(_marked);
    final shown = [
      for (var i = 0; i < _pages.length; i++)
        if (!_onlyMarked || !hasMarked || _marked(_pages[i])) i,
    ];
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        title: Text('Sayfa Stüdyosu (${_pages.length})'),
        actions: [
          if (!_loading && _error == null && selectedCount > 0)
            TextButton(
              onPressed: _saving ? null : () => _save(onlySelected: true),
              child: Text('Seçili ($selectedCount)', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          if (!_loading && _error == null && hasMarked)
            IconButton(
              tooltip: _onlyMarked ? 'Tüm sayfalar' : 'Yalnız yer imliler',
              icon: Icon(_onlyMarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded),
              onPressed: () => setState(() => _onlyMarked = !_onlyMarked),
            ),
          if (!_loading && _error == null)
            IconButton(
              tooltip: widget.inPlace ? 'Deftere uygula' : 'Tümünü Kaydet',
              icon: const Icon(Icons.check),
              onPressed: _saving ? null : () => _save(onlySelected: false),
            ),
        ],
      ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              child: Container(
                color: AppTheme.card(context),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addBlankPage,
                        icon: const Icon(Icons.note_add_outlined),
                        label: const Text('Boş Sayfa'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _addAnotherPdf,
                        icon: const Icon(Icons.library_add_outlined),
                        label: const Text('PDF Ekle'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.68,
                  ),
                  itemCount: shown.length,
                  itemBuilder: (_, k) {
                    final i = shown[k];
                    final e = _pages[i];
                    return LongPressDraggable<int>(
                      key: ValueKey(e.id),
                      data: i,
                      feedback: Material(
                        elevation: 10,
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(width: 140, height: 195, child: _buildCardContent(i, e)),
                      ),
                      childWhenDragging: Opacity(opacity: 0.25, child: _buildCardContent(i, e)),
                      child: DragTarget<int>(
                        onWillAcceptWithDetails: (details) => details.data != i,
                        onAcceptWithDetails: (details) {
                          final from = details.data;
                          setState(() {
                            final item = _pages.removeAt(from);
                            _pages.insert(i, item);
                          });
                        },
                        builder: (ctx, candidates, rejects) => _buildCardContent(i, e),
                      ),
                    );
                  },
                ),
    );
  }
}

// ==================== PRO ARAÇLAR BÖLÜMÜ ====================

class ProToolsSection extends StatefulWidget {
  const ProToolsSection({super.key});

  @override
  State<ProToolsSection> createState() => _ProToolsSectionState();
}

class _ProToolsSectionState extends State<ProToolsSection> {
  static Uint8List? _cachedFont;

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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          content: Row(
            children: [
              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, strokeCap: StrokeCap.round)),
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

  Future<({String name, Uint8List bytes})?> _pickPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (name: picked.name as String, bytes: bytes);
  }

  Future<void> _saveAndOpen(Uint8List bytes, String name) async {
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: bytes,
          title: name,
          sourceFile: file,
          displayFile: file,
        ),
      ),
    );
  }

  Future<Uint8List?> _getFontBytes() async {
    if (_cachedFont != null) return _cachedFont;
    try {
      final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _cachedFont = data.buffer.asUint8List();
      return _cachedFont;
    } catch (_) {
      return null;
    }
  }

  sfpdf.PdfFont _buildFont(Uint8List? fontBytes, double size) {
    if (fontBytes != null) return sfpdf.PdfTrueTypeFont(fontBytes, size);
    return sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size);
  }

  String _asciiSafe(String s) {
    const map = {
      'ğ': 'g', 'Ğ': 'G', 'ü': 'u', 'Ü': 'U', 'ş': 's', 'Ş': 'S',
      'ı': 'i', 'İ': 'I', 'ö': 'o', 'Ö': 'O', 'ç': 'c', 'Ç': 'C',
    };
    final sb = StringBuffer();
    for (final ch in s.split('')) {
      sb.write(map[ch] ?? ch);
    }
    return sb.toString();
  }

  void _drawSafeText(
    sfpdf.PdfGraphics graphics,
    String text,
    Uint8List? fontBytes,
    double size, {
    required sfpdf.PdfBrush brush,
    required Rect bounds,
    sfpdf.PdfStringFormat? format,
  }) {
    final font = _buildFont(fontBytes, size);
    final toDraw = fontBytes != null ? text : _asciiSafe(text);
    try {
      graphics.drawString(toDraw, font, brush: brush, bounds: bounds, format: format);
    } catch (_) {
      graphics.drawString(_asciiSafe(text), sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size), brush: brush, bounds: bounds, format: format);
    }
  }

  Future<void> _addWatermark() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    final textCtrl = TextEditingController(text: 'GİZLİ');
    double opacity = 0.25;
    double angle = -45;
    int colorIndex = 0;
    const colors = [
      (label: 'Kırmızı', ui: Colors.red, r: 210, g: 30, b: 30),
      (label: 'Gri', ui: Colors.grey, r: 100, g: 100, b: 100),
      (label: 'Mavi', ui: Colors.blue, r: 25, g: 95, b: 210),
      (label: 'Siyah', ui: Colors.black, r: 20, g: 20, b: 20),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Filigran Ekle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(controller: textCtrl, decoration: const InputDecoration(labelText: 'Filigran metni', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: ['GİZLİ', 'TASLAK', 'KOPYA', 'ONAYLI'].map((preset) => ActionChip(label: Text(preset), onPressed: () => setS(() => textCtrl.text = preset))).toList(),
                ),
                const SizedBox(height: 12),
                const Text('Renk'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: List.generate(colors.length, (i) {
                    return ChoiceChip(
                      label: Text(colors[i].label),
                      selected: colorIndex == i,
                      avatar: CircleAvatar(backgroundColor: colors[i].ui),
                      onSelected: (_) => setS(() => colorIndex = i),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                Text('Şeffaflık: ${(opacity * 100).round()}%'),
                Slider(value: opacity, min: 0.1, max: 0.7, divisions: 6, onChanged: (v) => setS(() => opacity = v)),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Çapraz yerleştir (-45°)'), value: angle != 0, onChanged: (v) => setS(() => angle = v ? -45 : 0)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Uygula')),
          ],
        ),
      ),
    );
    if (ok != true || textCtrl.text.trim().isEmpty) return;

    final label = textCtrl.text.trim();
    final c = colors[colorIndex];
    final out = await _busy('Filigran ekleniyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(c.r, c.g, c.b));
        final format = sfpdf.PdfStringFormat(alignment: sfpdf.PdfTextAlignment.center, lineAlignment: sfpdf.PdfVerticalAlignment.middle);
        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          final state = g.save();
          final sz = uprightGraphics(g, page.getClientSize(), page.rotation.index);
          final fontSize = (sz.width / 8).clamp(24.0, 68.0);
          g.translateTransform(sz.width / 2, sz.height / 2);
          g.setTransparency(opacity);
          if (angle != 0) g.rotateTransform(angle);
          _drawSafeText(g, label, fontBytes, fontSize, brush: brush, bounds: Rect.fromCenter(center: Offset.zero, width: sz.width * 1.4, height: fontSize * 2), format: format);
          g.restore(state);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'Filigranli_${p.name}');
  }

  Future<void> _findAndReplace() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    final findCtrl = TextEditingController();
    final repCtrl = TextEditingController();
    bool matchCase = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Bul ve Değiştir'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: findCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Aranacak metin', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: repCtrl, decoration: const InputDecoration(labelText: 'Yeni metin', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              CheckboxListTile(contentPadding: EdgeInsets.zero, title: const Text('Büyük/küçük harf duyarlı'), value: matchCase, onChanged: (v) => setS(() => matchCase = v ?? false)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () { if (findCtrl.text.isNotEmpty) Navigator.pop(ctx, true); }, child: const Text('Değiştir')),
          ],
        ),
      ),
    );
    if (ok != true || findCtrl.text.isEmpty) return;

    final find = findCtrl.text;
    final rep = repCtrl.text;
    final res = await _busy('Metin aranıyor ve değiştiriliyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      int count = 0;
      try {
        final extractor = sfpdf.PdfTextExtractor(doc);
        for (int pi = 0; pi < doc.pages.count; pi++) {
          final page = doc.pages[pi];
          final lines = extractor.extractTextLines(startPageIndex: pi, endPageIndex: pi);
          for (final line in lines) {
            final hasMatch = matchCase ? line.text.contains(find) : line.text.toLowerCase().contains(find.toLowerCase());
            if (!hasMatch) continue;
            count++;
            final updatedLine = matchCase ? line.text.replaceAll(find, rep) : line.text.replaceAll(RegExp(RegExp.escape(find), caseSensitive: false), rep);
            final fSize = (line.fontSize > 4 && line.fontSize < 96) ? line.fontSize : 11.0;
            page.graphics.drawRectangle(brush: sfpdf.PdfBrushes.white, bounds: Rect.fromLTWH(line.bounds.left - 1, line.bounds.top - 1, line.bounds.width + 2, line.bounds.height + 2));
            if (updatedLine.isNotEmpty) {
              _drawSafeText(page.graphics, updatedLine, fontBytes, fSize, brush: sfpdf.PdfBrushes.black, bounds: Rect.fromLTWH(line.bounds.left, line.bounds.top, 0, 0));
            }
          }
        }
        if (count == 0) return (bytes: Uint8List(0), count: 0);
        return (bytes: Uint8List.fromList(await doc.save()), count: count);
      } finally {
        doc.dispose();
      }
    });

    if (res == null) return;
    if (res.count == 0) {
      _msg('"$find" bulunamadı.');
      return;
    }
    _msg('${res.count} yerde metin değiştirildi.');
    await _saveAndOpen(res.bytes, 'Duzenlenmis_${p.name}');
  }

  Future<void> _addPageNumbers() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    String pos = 'bottom_center';
    String style = 'slash';
    final prefixCtrl = TextEditingController(text: 'BELGE-');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Sayfa Numarası / Bates'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: pos,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'bottom_center', child: Text('Alt Orta')),
                  DropdownMenuItem(value: 'bottom_right', child: Text('Alt Sağ')),
                  DropdownMenuItem(value: 'top_right', child: Text('Üst Sağ')),
                ],
                onChanged: (v) => setS(() => pos = v ?? 'bottom_center'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: style,
                decoration: const InputDecoration(border: OutlineInputBorder()),
                items: const [
                  DropdownMenuItem(value: 'slash', child: Text('1 / 10')),
                  DropdownMenuItem(value: 'sayfa', child: Text('Sayfa 1')),
                  DropdownMenuItem(value: 'bates', child: Text('Bates (BELGE-0001)')),
                ],
                onChanged: (v) => setS(() => style = v ?? 'slash'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final out = await _busy('Sayfa numaraları ekleniyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final total = doc.pages.count;
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(60, 60, 60));
        for (int i = 0; i < total; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          final state = g.save();
          final sz = uprightGraphics(g, page.getClientSize(), page.rotation.index);
          final n = i + 1;
          final text = style == 'sayfa' ? 'Sayfa $n' : (style == 'bates' ? '${prefixCtrl.text.trim()}${n.toString().padLeft(4, '0')}' : '$n / $total');
          final isTop = pos == 'top_right';
          final isCenter = pos == 'bottom_center';
          final bounds = isCenter ? Rect.fromLTWH(0, sz.height - 28, sz.width, 20) : Rect.fromLTWH(0, isTop ? 12 : sz.height - 28, sz.width - 24, 20);
          final align = isCenter ? sfpdf.PdfTextAlignment.center : sfpdf.PdfTextAlignment.right;
          _drawSafeText(g, text, fontBytes, 10, brush: brush, bounds: bounds, format: sfpdf.PdfStringFormat(alignment: align));
          g.restore(state);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'Numarali_${p.name}');
  }

  Future<void> _flattenPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    final out = await _busy('Formlar ve notlar düzleştiriliyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        try { doc.form.flattenAllFields(); } catch (_) {}
        for (int i = 0; i < doc.pages.count; i++) {
          try { doc.pages[i].annotations.flattenAllAnnotations(); } catch (_) {}
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    _msg('İmzalar ve formlar kalıcı gömüldü.');
    await _saveAndOpen(out, 'Duzlestirilmis_${p.name}');
  }

  Future<void> _proPermissionsLock() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    final ownerCtrl = TextEditingController();
    bool blockPrint = true;
    bool blockCopy = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('İzin Kilidi (Yazdırma/Kopyalama)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: ownerCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Yönetici Şifresi *', border: OutlineInputBorder())),
              const SizedBox(height: 8),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Yazdırmayı engelle'), value: blockPrint, onChanged: (v) => setS(() => blockPrint = v)),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Metin kopyalamayı engelle'), value: blockCopy, onChanged: (v) => setS(() => blockCopy = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () { if (ownerCtrl.text.isNotEmpty) Navigator.pop(ctx, true); }, child: const Text('Kilitle')),
          ],
        ),
      ),
    );
    if (ok != true || ownerCtrl.text.isEmpty) return;

    final out = await _busy('Şifreleniyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final sec = doc.security;
        sec.algorithm = sfpdf.PdfEncryptionAlgorithm.aesx256Bit;
        sec.ownerPassword = ownerCtrl.text;
        sec.permissions.clear();
        if (!blockPrint) sec.permissions.add(sfpdf.PdfPermissionsFlags.print);
        if (!blockCopy) sec.permissions.add(sfpdf.PdfPermissionsFlags.copyContent);
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out, 'Korumali_${p.name}');
    _msg('Korumalı PDF kaydedildi.');
  }

  Future<void> _openProPageStudio() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPageOrganizerScreen(bytes: p.bytes, name: p.name)),
    );
  }

  Future<void> _standardizeA4() async {
    final p = await _pickPdf();
    if (p == null) return;
    final out = await _busy('A4 boyutuna uyarlanıyor...', () async {
      final src = sfpdf.PdfDocument(inputBytes: p.bytes);
      final outDoc = sfpdf.PdfDocument();
      try {
        for (int i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final isLand = tpl.size.width > tpl.size.height;
          final target = isLand ? Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width) : sfpdf.PdfPageSize.a4;
          final sec = outDoc.sections!.add();
          sec.pageSettings.orientation = pageOrientation(target);
          sec.pageSettings.size = target;
          sec.pageSettings.margins.all = 0;
          sec.pageSettings.rotate = sp.rotation;
          // En-boy orani korunur, sayfaya ortalanir.
          final wr = target.width / tpl.size.width;
          final hr = target.height / tpl.size.height;
          final k = wr < hr ? wr : hr;
          final fit = Size(tpl.size.width * k, tpl.size.height * k);
          sec.pages.add().graphics.drawPdfTemplate(tpl, Offset((target.width - fit.width) / 2, (target.height - fit.height) / 2), fit);
        }
        return Uint8List.fromList(await outDoc.save());
      } finally {
        src.dispose();
        outDoc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'A4_${p.name}');
  }

  Future<void> _pdfToTxt() async {
    final p = await _pickPdf();
    if (p == null) return;
    final text = await _busy('Metin çıkarılıyor...', () async => PdfService.extractText(p.bytes));
    if (text == null || text.trim().isEmpty) return;
    if (!mounted) return;
    final stem = p.name.contains('.') ? p.name.substring(0, p.name.lastIndexOf('.')) : p.name;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$stem.txt');
    await f.writeAsString(text, flush: true);
    await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], subject: '$stem.txt'));
  }

  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {
    ToolRegistry.reg(icon, label, color, onTap);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [color.withValues(alpha: 0.24), color.withValues(alpha: 0.10)],
                ),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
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
              Text('Pro Araçlar', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(12)),
                child: const Text('PRO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber)),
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
            _tile(Icons.branding_watermark_outlined, 'Filigran Ekle', Colors.redAccent, _addWatermark),
            _tile(Icons.find_replace, 'Bul & Değiştir', Colors.teal, _findAndReplace),
            _tile(Icons.format_list_numbered, 'Sayfa No / Bates', Colors.indigo, _addPageNumbers),
            _tile(Icons.layers_clear_outlined, 'PDF Düzleştir', Colors.deepOrange, _flattenPdf),
            _tile(Icons.enhanced_encryption_outlined, 'İzin Kilidi (Yazdırma/Kopyalama)', Colors.purple, _proPermissionsLock),
            _tile(Icons.grid_view_rounded, 'Pro Sayfa Stüdyosu', Colors.deepPurple, _openProPageStudio),
            _tile(Icons.crop_free, 'A4 Standartlaştır', Colors.blueGrey, _standardizeA4),
            _tile(Icons.text_snippet, 'PDF → Metin', Colors.brown, _pdfToTxt),
          ],
        ),
      ],
    );
  }
}
