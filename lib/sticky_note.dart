import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Okuyucuda sayfaya kare yapiskan not (post-it) ekler. Istenildigi kadar eklenebilir.
class StickyNote {
  // Not eklenmis PDF baytlari doner (iptalde null).
  static Future<Uint8List?> make(BuildContext context, File file, int page) async {
    final cfg = await showDialog<_Cfg>(
      context: context,
      builder: (_) => _NoteDialog(page: page),
    );
    if (cfg == null) return null;
    final bytes = await file.readAsBytes();
    Uint8List? fontBytes;
    try {
      final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      fontBytes = d.buffer.asUint8List();
    } catch (_) {}
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      final idx = (page - 1).clamp(0, doc.pages.count - 1);
      final pg = doc.pages[idx];
      final size = pg.size;
      final side = cfg.side;
      const m = 20.0;
      final col = cfg.pos % 3;
      final row = cfg.pos ~/ 3;
      final x = col == 0
          ? m
          : (col == 1 ? (size.width - side) / 2 : size.width - side - m);
      final y = row == 0
          ? m
          : (row == 1 ? (size.height - side) / 2 : size.height - side - m);
      final g = pg.graphics;

      // golge
      g.save();
      g.setTransparency(0.22);
      g.drawRectangle(
        brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
        bounds: Rect.fromLTWH(x + 3, y + 3, side, side),
      );
      g.restore();

      final c = cfg.color;
      g.drawRectangle(
        brush: sf.PdfSolidBrush(sf.PdfColor(c.red, c.green, c.blue)),
        pen: sf.PdfPen(sf.PdfColor(150, 150, 150), width: 0.5),
        bounds: Rect.fromLTWH(x, y, side, side),
      );

      final dynamic font = (fontBytes != null && fontBytes.isNotEmpty)
          ? sf.PdfTrueTypeFont(fontBytes, cfg.fontSize)
          : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, cfg.fontSize);
      g.drawString(
        cfg.text,
        font as sf.PdfFont,
        brush: sf.PdfSolidBrush(sf.PdfColor(30, 30, 30)),
        bounds: Rect.fromLTWH(x + 8, y + 8, side - 16, side - 16),
      );
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }
}

class _Cfg {
  final String text;
  final Color color;
  final int size; // 0,1,2
  final int pos; // 0..8
  _Cfg(this.text, this.color, this.size, this.pos);
  double get side => size == 0 ? 110 : (size == 1 ? 150 : 200);
  double get fontSize => size == 0 ? 10 : (size == 1 ? 12 : 15);
}

class _NoteDialog extends StatefulWidget {
  final int page;
  const _NoteDialog({required this.page});

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _t = TextEditingController();
  int _size = 1;
  int _pos = 4;
  int _ci = 0;

  static const _colors = [
    Color(0xFFFFF59D), // acik sari
    Color(0xFFFFFFFF), // beyaz
    Color(0xFFF5DEB3), // bej
    Color(0xFFF8BBD0), // pembe
    Color(0xFFC8E6C9), // nane
    Color(0xFFBBDEFB), // acik mavi
  ];
  static const _colorNames = ['Sarı', 'Beyaz', 'Bej', 'Pembe', 'Yeşil', 'Mavi'];

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sayfa ${widget.page}\'e not ekle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _t,
              maxLines: 4,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Notunu yaz',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Renk'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 10,
              children: [
                for (var i = 0; i < _colors.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _ci = i),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _colors[i],
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: _ci == i ? Colors.deepPurple : Colors.grey,
                          width: _ci == i ? 3 : 1,
                        ),
                      ),
                      child: _ci == i
                          ? const Icon(Icons.check, size: 18, color: Colors.black87)
                          : null,
                    ),
                  ),
              ],
            ),
            Text(_colorNames[_ci], style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            const Text('Boyut'),
            Wrap(
              spacing: 8,
              children: [
                for (var i = 0; i < 3; i++)
                  ChoiceChip(
                    label: Text(['Küçük', 'Orta', 'Büyük'][i]),
                    selected: _size == i,
                    onSelected: (_) => setState(() => _size = i),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Sayfadaki yeri'),
            const SizedBox(height: 6),
            SizedBox(
              width: 120,
              child: GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (var i = 0; i < 9; i++)
                    GestureDetector(
                      onTap: () => setState(() => _pos = i),
                      child: Container(
                        decoration: BoxDecoration(
                          color: _pos == i ? _colors[_ci] : Colors.transparent,
                          border: Border.all(
                            color: _pos == i ? Colors.deepPurple : Colors.grey,
                            width: _pos == i ? 2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () {
            if (_t.text.trim().isEmpty) return;
            Navigator.pop(context, _Cfg(_t.text.trim(), _colors[_ci], _size, _pos));
          },
          child: const Text('Ekle'),
        ),
      ],
    );
  }
}
