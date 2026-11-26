import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;

// Bos defter: cizgili, kareli, noktali ya da bos sayfalardan yeni PDF olusturur.
class PaperTool {
  static Future<void> run(BuildContext context) async {
    final out = await Navigator.push<_PaperResult>(
      context,
      MaterialPageRoute(builder: (_) => const _PaperScreen()),
    );
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out.bytes, out.name);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${out.name} kütüphaneye kaydedildi.')),
    );
  }
}

class _PaperResult {
  final Uint8List bytes;
  final String name;
  _PaperResult(this.bytes, this.name);
}

class _PaperScreen extends StatefulWidget {
  const _PaperScreen();

  @override
  State<_PaperScreen> createState() => _PaperScreenState();
}

class _PaperScreenState extends State<_PaperScreen> {
  int _kind = 0; // 0 cizgili, 1 kareli, 2 noktali, 3 bos
  int _tone = 0; // 0 beyaz, 1 krem, 2 acik sari
  bool _landscape = false;
  int _pages = 5;
  bool _busy = false;

  static const _kinds = ['Çizgili', 'Kareli', 'Noktalı', 'Boş'];
  static const _tones = ['Beyaz', 'Krem', 'Açık sarı'];
  static const _toneColors = [
    [255, 255, 255],
    [250, 244, 227],
    [255, 249, 196],
  ];

  Future<void> _make() async {
    setState(() => _busy = true);
    try {
      final doc = sf.PdfDocument();
      try {
        doc.pageSettings.size = sf.PdfPageSize.a4;
        doc.pageSettings.margins.all = 0;
        if (_landscape) {
          doc.pageSettings.orientation = sf.PdfPageOrientation.landscape;
        }
        final tc = _toneColors[_tone];
        final pen = sf.PdfPen(sf.PdfColor(170, 190, 215), width: 0.5);
        final dot = sf.PdfSolidBrush(sf.PdfColor(150, 160, 175));
        for (var i = 0; i < _pages; i++) {
          final page = doc.pages.add();
          final w = page.getClientSize().width;
          final h = page.getClientSize().height;
          page.graphics.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(tc[0], tc[1], tc[2])),
            bounds: Rect.fromLTWH(0, 0, w, h),
          );
          const step = 24.0;
          if (_kind == 0) {
            for (var y = 60.0; y < h - 20; y += step) {
              page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
            }
          } else if (_kind == 1) {
            for (var y = 24.0; y < h - 10; y += 18) {
              page.graphics.drawLine(pen, Offset(18, y), Offset(w - 18, y));
            }
            for (var x = 18.0; x < w - 10; x += 18) {
              page.graphics.drawLine(pen, Offset(x, 24), Offset(x, h - 24));
            }
          } else if (_kind == 2) {
            for (var y = 30.0; y < h - 20; y += 20) {
              for (var x = 30.0; x < w - 20; x += 20) {
                page.graphics.drawEllipse(
                  Rect.fromLTWH(x - 0.8, y - 0.8, 1.6, 1.6),
                  brush: dot,
                );
              }
            }
          }
        }
        final bytes = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        final stamp = DateTime.now();
        final name =
            'Defter_${_kinds[_kind]}_${stamp.day}-${stamp.month}_${stamp.hour}${stamp.minute}.pdf'
                .replaceAll('ç', 'c')
                .replaceAll('Ç', 'C')
                .replaceAll('ı', 'i')
                .replaceAll('ş', 's')
                .replaceAll('Ş', 'S')
                .replaceAll('ğ', 'g')
                .replaceAll('ö', 'o')
                .replaceAll('ü', 'u');
        Navigator.pop(context, _PaperResult(bytes, name));
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Oluşturulamadı: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Boş Defter')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Kâğıt türü'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _kinds.length; i++)
                ChoiceChip(
                  label: Text(_kinds[i]),
                  selected: _kind == i,
                  onSelected: (_) => setState(() => _kind = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Kâğıt rengi'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _tones.length; i++)
                ChoiceChip(
                  label: Text(_tones[i]),
                  selected: _tone == i,
                  onSelected: (_) => setState(() => _tone = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Yatay sayfa'),
            value: _landscape,
            onChanged: (v) => setState(() => _landscape = v),
          ),
          Text('Sayfa sayısı: $_pages'),
          Slider(
            value: _pages.toDouble(),
            min: 1,
            max: 50,
            divisions: 49,
            onChanged: (v) => setState(() => _pages = v.round()),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _make,
            icon: const Icon(Icons.note_add_outlined),
            label: Text(_busy ? 'Hazırlanıyor…' : 'Defteri Oluştur'),
          ),
        ],
      ),
    );
  }
}
