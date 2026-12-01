import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;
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
        var n = 0;
        await for (final p in Printing.raster(widget.bytes, dpi: _dpi)) {
          imgs.add(await p.toPng());
          n++;
          if (n >= 40) break;
        }
      } else {
        imgs.add(widget.bytes);
      }
      for (var i = 0; i < imgs.length; i++) {
        if (!mounted) return;
        setState(() {
          _status = 'Sayfa ${i + 1} / ${imgs.length} okunuyor…';
          _prog = i / imgs.length;
        });
        final f = File('${dir.path}/ocr_$i.${_isPdf ? 'png' : 'img'}');
        await f.writeAsBytes(imgs[i]);
        final res = await rec.processImage(InputImage.fromFilePath(f.path));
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
      if (_pages.length > 1) sb.writeln('--- Sayfa ${i + 1} ---');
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
        final name = 'OCR_$base.pdf';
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF oluşturulamadı: $e')));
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
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Kopyalandı')));
                },
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('OCR')),
      body: _err != null
          ? Padding(padding: const EdgeInsets.all(16), child: Text('OCR hatası: $_err'))
          : !_done
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(width: 220, child: LinearProgressIndicator(value: _prog == 0 ? null : _prog)),
                      const SizedBox(height: 12),
                      Text(_status),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _savePdf,
                            icon: const Icon(Icons.manage_search),
                            label: Text(_saving ? 'Hazırlanıyor…' : 'Aranabilir PDF kaydet'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          tooltip: 'Metni kopyala',
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _text));
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Metin kopyalandı')));
                          },
                        ),
                      ],
                    ),
                    _chips('Telefon', _found(RegExp(r'(\+?\d[\d\s().-]{8,}\d)')), Icons.phone_outlined),
                    _chips('E-posta', _found(RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+')), Icons.mail_outline),
                    _chips('Bağlantı', _found(RegExp(r'(https?://|www\.)[^\s]+')), Icons.link),
                    const SizedBox(height: 16),
                    Text(_text.isEmpty ? 'Metin bulunamadı.' : '', style: const TextStyle(color: Colors.white54)),
                    SelectableText(_text),
                  ],
                ),
    );
  }
}
