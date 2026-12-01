import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;

// Bos defter: cesitli sayfa sablonlari (cizgili, kareli, noktali, Cornell, milimetrik, porte) ve istege bagli kapak.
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
  int _kind = 0;
  int _tone = 0;
  bool _landscape = false;
  int _pages = 5;
  bool _busy = false;
  bool _cover = false;
  int _coverColor = 0;
  final TextEditingController _coverTitle = TextEditingController(text: 'Defterim');

  static const _kinds = ['Çizgili', 'Kareli', 'Noktalı', 'Boş', 'Cornell', 'Milimetrik', 'Porte (müzik)', 'Dar çizgili'];
  static const _tones = ['Beyaz', 'Krem', 'Açık sarı'];
  static const _toneColors = [
    [255, 255, 255],
    [250, 244, 227],
    [255, 249, 196],
  ];
  static const _covers = [
    [183, 28, 28],
    [21, 101, 192],
    [46, 125, 50],
    [69, 39, 160],
    [38, 50, 56],
    [239, 108, 0],
    [173, 20, 87],
    [0, 105, 92],
  ];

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

  void _drawCover(sf.PdfDocument doc) {
    final page = doc.pages.add();
    final w = page.getClientSize().width;
    final h = page.getClientSize().height;
    final c = _covers[_coverColor];
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(sf.PdfColor(c[0], c[1], c[2])),
      bounds: Rect.fromLTWH(0, 0, w, h),
    );
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(sf.PdfColor((c[0] * 0.7).round(), (c[1] * 0.7).round(), (c[2] * 0.7).round())),
      bounds: Rect.fromLTWH(0, 0, w * 0.07, h),
    );
    final lx = w * 0.18;
    final lw = w * 0.68;
    final ly = h * 0.30;
    final lh = h * 0.16;
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)),
      bounds: Rect.fromLTWH(lx, ly, lw, lh),
    );
    page.graphics.drawRectangle(
      pen: sf.PdfPen(sf.PdfColor(c[0], c[1], c[2]), width: 1.5),
      bounds: Rect.fromLTWH(lx + 6, ly + 6, lw - 12, lh - 12),
    );
    final title = _fold(_coverTitle.text.trim().isEmpty ? 'Defter' : _coverTitle.text.trim());
    page.graphics.drawString(
      title,
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 28, style: sf.PdfFontStyle.bold),
      brush: sf.PdfSolidBrush(sf.PdfColor(30, 30, 40)),
      bounds: Rect.fromLTWH(lx + 10, ly + 8, lw - 20, lh - 16),
      format: sf.PdfStringFormat(
        alignment: sf.PdfTextAlignment.center,
        lineAlignment: sf.PdfVerticalAlignment.middle,
      ),
    );
    final now = DateTime.now();
    page.graphics.drawString(
      '${now.day}.${now.month}.${now.year}',
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
      brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)),
      bounds: Rect.fromLTWH(0, h * 0.88, w, 24),
      format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center),
    );
  }

  void _drawPaper(sf.PdfPage page) {
    final w = page.getClientSize().width;
    final h = page.getClientSize().height;
    final tc = _toneColors[_tone];
    final pen = sf.PdfPen(sf.PdfColor(170, 190, 215), width: 0.5);
    final dark = sf.PdfPen(sf.PdfColor(120, 135, 160), width: 0.9);
    final dot = sf.PdfSolidBrush(sf.PdfColor(150, 160, 175));
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(sf.PdfColor(tc[0], tc[1], tc[2])),
      bounds: Rect.fromLTWH(0, 0, w, h),
    );
    switch (_kind) {
      case 0:
        for (var y = 60.0; y < h - 20; y += 24) {
          page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
        }
      case 7:
        for (var y = 50.0; y < h - 20; y += 18) {
          page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
        }
      case 1:
        for (var y = 24.0; y < h - 10; y += 18) {
          page.graphics.drawLine(pen, Offset(18, y), Offset(w - 18, y));
        }
        for (var x = 18.0; x < w - 10; x += 18) {
          page.graphics.drawLine(pen, Offset(x, 24), Offset(x, h - 24));
        }
      case 2:
        for (var y = 30.0; y < h - 20; y += 20) {
          for (var x = 30.0; x < w - 20; x += 20) {
            page.graphics.drawEllipse(Rect.fromLTWH(x - 0.8, y - 0.8, 1.6, 1.6), brush: dot);
          }
        }
      case 4:
        // Cornell: baslik, ipucu sutunu, ozet alani
        page.graphics.drawLine(dark, const Offset(24, 70), Offset(w - 24, 70));
        final cx = w * 0.30;
        final sy = h - 130;
        page.graphics.drawLine(dark, Offset(cx, 70), Offset(cx, sy));
        page.graphics.drawLine(dark, Offset(24, sy), Offset(w - 24, sy));
        for (var y = 94.0; y < sy - 8; y += 24) {
          page.graphics.drawLine(pen, Offset(cx + 6, y), Offset(w - 24, y));
        }
        for (var y = sy + 24; y < h - 24; y += 24) {
          page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
        }
      case 5:
        // Milimetrik: 1 mm, 5 mm, 10 mm cizgileri
        const mm = 2.8346;
        final p1 = sf.PdfPen(sf.PdfColor(215, 228, 215), width: 0.2);
        final p5 = sf.PdfPen(sf.PdfColor(170, 200, 170), width: 0.4);
        final p10 = sf.PdfPen(sf.PdfColor(110, 160, 110), width: 0.7);
        var n = 0;
        for (var x = 14.0; x < w - 10; x += mm) {
          page.graphics.drawLine(n % 10 == 0 ? p10 : (n % 5 == 0 ? p5 : p1), Offset(x, 14), Offset(x, h - 14));
          n++;
        }
        n = 0;
        for (var y = 14.0; y < h - 10; y += mm) {
          page.graphics.drawLine(n % 10 == 0 ? p10 : (n % 5 == 0 ? p5 : p1), Offset(14, y), Offset(w - 14, y));
          n++;
        }
      case 6:
        // Porte: 5 cizgili dizek
        final sp = sf.PdfPen(sf.PdfColor(90, 95, 110), width: 0.7);
        for (var y = 56.0; y < h - 70; y += 78) {
          for (var k = 0; k < 5; k++) {
            page.graphics.drawLine(sp, Offset(26, y + k * 8), Offset(w - 26, y + k * 8));
          }
          page.graphics.drawLine(sp, Offset(26, y), Offset(26, y + 32));
          page.graphics.drawLine(sp, Offset(w - 26, y), Offset(w - 26, y + 32));
        }
      default:
        break;
    }
  }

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
        if (_cover) _drawCover(doc);
        for (var i = 0; i < _pages; i++) {
          _drawPaper(doc.pages.add());
        }
        final bytes = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        final stamp = DateTime.now();
        final name = 'Defter_${_fold(_kinds[_kind]).replaceAll(' ', '')}_${stamp.day}-${stamp.month}_${stamp.hour}${stamp.minute}.pdf'
            .replaceAll('(', '')
            .replaceAll(')', '');
        Navigator.pop(context, _PaperResult(bytes, name));
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Oluşturulamadı: $e')));
    }
  }

  @override
  void dispose() {
    _coverTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Boş Defter')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Sayfa şablonu'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _kinds.length; i++)
                ChoiceChip(label: Text(_kinds[i]), selected: _kind == i, onSelected: (_) => setState(() => _kind = i)),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Kâğıt rengi'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _tones.length; i++)
                ChoiceChip(label: Text(_tones[i]), selected: _tone == i, onSelected: (_) => setState(() => _tone = i)),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Yatay sayfa'),
            value: _landscape,
            onChanged: (v) => setState(() => _landscape = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Kapak ekle'),
            value: _cover,
            onChanged: (v) => setState(() => _cover = v),
          ),
          if (_cover) ...[
            TextField(
              controller: _coverTitle,
              decoration: const InputDecoration(labelText: 'Kapak başlığı'),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: [
                for (var i = 0; i < _covers.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _coverColor = i),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.fromARGB(255, _covers[i][0], _covers[i][1], _covers[i][2]),
                        border: Border.all(color: _coverColor == i ? Colors.white : Colors.transparent, width: 3),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Text('Sayfa sayısı: $_pages'),
          Slider(
            value: _pages.toDouble(),
            min: 1,
            max: 100,
            divisions: 99,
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
