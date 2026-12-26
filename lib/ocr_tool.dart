import 'page_copy.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart' show PdfDocument, pdfrxFlutterInitialize;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;
import 'app_theme.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;

// OCR (cihazda, internetsiz): taranmis PDF / resimden metin, aranabilir PDF, telefon / e-posta / link tanima.
class OcrTool {
  static Future<void> pick(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (picked == null || !context.mounted) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _OcrScreen(bytes, picked.name)),
    );
  }
}

class _Line {
  final String text;
  final Rect box; // piksel
  _Line(this.text, this.box);
}

class _PageRes {
  final Uint8List png;
  final int w;
  final int h;
  final List<_Line> lines;
  _PageRes(this.png, this.w, this.h, this.lines);
}

class _OcrScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  const _OcrScreen(this.bytes, this.name);

  @override
  State<_OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<_OcrScreen> {
  final List<_PageRes> _pages = [];
  double _prog = 0;
  String _status = 'Hazırlanıyor…';
  bool _done = false;
  String? _err;
  bool _saving = false;
  // Taranan ilk sayfa (0 tabanli) ve dosyadaki toplam sayfa.
  int _first = 0;
  int _count = 0;
  static const int _maxPages = 40;

  Future<int?> _askStart(int count) async {
    var text = '1';
    final r = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: Text('$count sayfalık PDF'),
        content: TextFormField(
          initialValue: '1',
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Başlangıç sayfası', helperText: 'Her seferinde en çok 40 sayfa okunur.'),
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, text), child: const Text('Tara')),
        ],
      ),
    );
    if (r == null) return null;
    return (int.tryParse(r.trim()) ?? 1).clamp(1, count).toInt() - 1;
  }

  bool get _isPdf => widget.name.toLowerCase().endsWith('.pdf');
  static const double _dpi = 200;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final rec = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final dir = await getTemporaryDirectory();
      final imgs = <Uint8List>[];
      if (_isPdf) {
        List<int>? wanted;
        try {
          pdfrxFlutterInitialize();
          final d = await PdfDocument.openData(widget.bytes, sourceName: 'ocr-${DateTime.now().microsecondsSinceEpoch}');
          _count = d.pages.length;
          await d.dispose();
        } catch (_) {}
        if (_count > _maxPages) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;
          final start = await _askStart(_count);
          if (start == null) {
            if (mounted) Navigator.pop(context);
            return;
          }
          _first = start;
          wanted = [for (var i = start; i < _count && i < start + _maxPages; i++) i];
        }
        var n = 0;
        await for (final p in Printing.raster(widget.bytes, pages: wanted, dpi: _dpi)) {
          imgs.add(await p.toPng());
          n++;
          if (n >= _maxPages) break;
        }
      } else {
        imgs.add(widget.bytes);
      }
      for (var i = 0; i < imgs.length; i++) {
        if (!mounted) return;
        setState(() {
          _status = 'Sayfa ${_first + i + 1} okunuyor… (${i + 1} / ${imgs.length})';
          _prog = i / imgs.length;
        });
        final f = File('${dir.path}/ocr_$i.${_isPdf ? 'png' : 'img'}');
        await f.writeAsBytes(imgs[i]);
        final RecognizedText res;
        try {
          res = await rec.processImage(InputImage.fromFilePath(f.path));
        } catch (_) {
          try {
            await f.delete();
          } catch (_) {}
          rethrow;
        }
        final lines = <_Line>[];
        for (final b in res.blocks) {
          for (final l in b.lines) {
            lines.add(_Line(l.text, l.boundingBox));
          }
        }
        final bmp = sf.PdfBitmap(imgs[i]);
        _pages.add(_PageRes(imgs[i], bmp.width, bmp.height, lines));
        try {
          await f.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      await rec.close();
    }
  }

  String get _text {
    final sb = StringBuffer();
    for (var i = 0; i < _pages.length; i++) {
      if (_pages.length > 1) sb.writeln('--- Sayfa ${_first + i + 1} ---');
      for (final l in _pages[i].lines) {
        sb.writeln(l.text);
      }
      sb.writeln();
    }
    return sb.toString().trim();
  }

  List<String> _found(RegExp re) {
    final out = <String>{};
    for (final m in re.allMatches(_text)) {
      out.add(m.group(0)!.trim());
    }
    return out.toList();
  }

  Future<void> _savePdf() async {
    setState(() => _saving = true);
    try {
      sf.PdfFont? ttf;
      Uint8List? fontBytes;
      try {
        final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        fontBytes = d.buffer.asUint8List();
      } catch (_) {}
      final doc = sf.PdfDocument();
      try {
        doc.pageSettings.margins.all = 0;
        final k = 72.0 / _dpi;
        for (final p in _pages) {
          final w = p.w * (_isPdf ? k : 0.75);
          final h = p.h * (_isPdf ? k : 0.75);
          doc.pageSettings.orientation = pageOrientation(Size(w, h));
          doc.pageSettings.size = Size(w, h);
          final page = doc.pages.add();
          page.graphics.drawImage(sf.PdfBitmap(p.png), Rect.fromLTWH(0, 0, w, h));
          final sc = w / p.w;
          final g = page.graphics;
          try {
            (g as dynamic).setTransparency(0.0);
          } catch (_) {}
          for (final l in p.lines) {
            final fs = (l.box.height * sc * 0.8).clamp(4.0, 60.0).toDouble();
            if (fontBytes != null) {
              ttf = sf.PdfTrueTypeFont(fontBytes, fs);
            } else {
              ttf = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fs);
            }
            final t = fontBytes != null ? l.text : _fold(l.text);
            g.drawString(
              t,
              ttf,
              brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
              bounds: Rect.fromLTWH(l.box.left * sc, l.box.top * sc, l.box.width * sc + 40, l.box.height * sc + 4),
            );
          }
          try {
            (g as dynamic).setTransparency(1.0);
          } catch (_) {}
        }
        final out = Uint8List.fromList(await doc.save());
        final base = widget.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        final range = _count > _maxPages ? '_s${_first + 1}-${_first + _pages.length}' : '';
        final name = 'OCR_$base$range.pdf';
        final file = await PdfService.saveBytesToLibrary(out, name);
        if (!mounted) return;
        setState(() => _saving = false);
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: out, title: name, sourceFile: file)),
        );
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('PDF oluşturulamadı: $e')));
    }
  }

  static String _fold(String s) => s
      .replaceAll('ç', 'c')
      .replaceAll('Ç', 'C')
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'I')
      .replaceAll('ş', 's')
      .replaceAll('Ş', 'S')
      .replaceAll('ğ', 'g')
      .replaceAll('Ğ', 'G')
      .replaceAll('ö', 'o')
      .replaceAll('Ö', 'O')
      .replaceAll('ü', 'u')
      .replaceAll('Ü', 'U');

  Widget _chips(String title, List<String> items, IconData icon) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        Wrap(
          spacing: 8,
          children: [
            for (final t in items)
              ActionChip(
                avatar: Icon(icon, size: 16),
                label: Text(t),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: t));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kopyalandı')));
                },
              ),
          ],
        ),
      ],
    );
  }

  Widget _group(BuildContext context, String title, List<String> items, IconData icon, int idx) {
    if (items.isEmpty) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset.zero, child: ch),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.line(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 19, color: AppTheme.accent(context)),
                  const SizedBox(width: 8),
                  Text('$title (${items.length})',
                      style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in items)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        Clipboard.setData(ClipboardData(text: t));
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kopyalandı')));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.accentSoft(context),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(t,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.accent(context),
                            )),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(BuildContext context, String v, String label, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppTheme.accent(context)),
          const SizedBox(height: 6),
          Text(v,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppTheme.text(context),
              )),
          Text(label, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final Widget body;
    if (_err != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 54, color: AppTheme.sub(context)),
              const SizedBox(height: 10),
              Text('OCR hatası: $_err', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    } else if (!_done) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: _prog),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (c, v, _) => SizedBox(
                width: 150,
                height: 150,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: _prog == 0 ? null : v,
                        strokeWidth: 9,
                        strokeCap: StrokeCap.round,
                        color: accent,
                        backgroundColor: AppTheme.accentSoft(context),
                      ),
                    ),
                    Text(
                      _prog == 0 ? '' : '${(v * 100).round()}%',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: accent),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _status,
                key: ValueKey(_status),
                style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.text2(context)),
              ),
            ),
            const SizedBox(height: 6),
            Text('Cihazda okunuyor, internet gerekmez.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
          ],
        ),
      );
    } else {
      final lines = _pages.fold<int>(0, (a, p) => a + p.lines.length);
      final words = _text.split(RegExp(r'\s+')).where((e) => e.isNotEmpty).length;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Row(
              children: [
                _stat(context, '${_pages.length}', 'sayfa', Icons.description_rounded),
                _stat(context, '$lines', 'satır', Icons.format_align_left_rounded),
                _stat(context, '$words', 'kelime', Icons.text_fields_rounded),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: _saving
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _savePdf();
                  },
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.manage_search_rounded),
            label: Text(_saving ? 'Hazırlanıyor' : 'Aranabilir PDF kaydet'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () {
              HapticFeedback.selectionClick();
              Clipboard.setData(ClipboardData(text: _text));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Metin kopyalandı')));
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Tüm metni kopyala'),
          ),
          _group(context, 'Telefon', _found(RegExp(r'(\+?\d[\d\s().-]{8,}\d)')), Icons.phone_rounded, 0),
          _group(context, 'E-posta', _found(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+')), Icons.mail_rounded, 1),
          _group(context, 'Bağlantı', _found(RegExp(r'(https?://|www\.)[^\s]+')), Icons.link_rounded, 2),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Okunan metin',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                const SizedBox(height: 10),
                _text.isEmpty
                    ? Text('Metin bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))
                    : SelectableText(_text, style: TextStyle(height: 1.4, color: AppTheme.text2(context))),
              ],
            ),
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Metin Tanıma (OCR)', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: KeyedSubtree(key: ValueKey('$_done-${_err != null}'), child: body),
      ),
    );
  }
}
