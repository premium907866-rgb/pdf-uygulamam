import 'page_copy.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Var olan PDF'e / deftere sinirsiz sayfa ekler (bos, cizgili, kareli, noktali).
class AddPages {
  // Basariliysa true doner.
  static Future<bool> show(BuildContext context, File pdf) async {
    int kind = 1;
    int count = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Sayfa Ekle'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final e in const ['Boş', 'Çizgili', 'Kareli', 'Noktalı'].asMap().entries)
                    ChoiceChip(label: Text(e.value), selected: kind == e.key, onSelected: (_) => set(() => kind = e.key)),
                ],
              ),
              const SizedBox(height: 12),
              Text('Sayfa sayısı: $count'),
              Slider(value: count.toDouble(), min: 1, max: 200, divisions: 199, onChanged: (v) => set(() => count = v.round())),
              const Text('Sayfalar belgenin sonuna eklenir.', style: TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ekle')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return false;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final src = await pdf.readAsBytes();
      final doc = sf.PdfDocument(inputBytes: src);
      try {
        var size = const Size(595.28, 841.89);
        if (doc.pages.count > 0) {
          final s = doc.pages[doc.pages.count - 1].size;
          size = Size(s.width, s.height);
        }
        doc.pageSettings.margins.all = 0;
        doc.pageSettings.orientation = pageOrientation(size);
        doc.pageSettings.size = size;
        final pen = sf.PdfPen(sf.PdfColor(170, 190, 215), width: 0.5);
        final dot = sf.PdfSolidBrush(sf.PdfColor(150, 160, 175));
        for (var i = 0; i < count; i++) {
          final page = doc.pages.add();
          final w = page.getClientSize().width;
          final h = page.getClientSize().height;
          if (kind == 1) {
            for (var y = 60.0; y < h - 20; y += 24) {
              page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
            }
          } else if (kind == 2) {
            for (var y = 24.0; y < h - 10; y += 18) {
              page.graphics.drawLine(pen, Offset(18, y), Offset(w - 18, y));
            }
            for (var x = 18.0; x < w - 10; x += 18) {
              page.graphics.drawLine(pen, Offset(x, 24), Offset(x, h - 24));
            }
          } else if (kind == 3) {
            for (var y = 30.0; y < h - 20; y += 20) {
              for (var x = 30.0; x < w - 20; x += 20) {
                page.graphics.drawEllipse(Rect.fromLTWH(x - 0.8, y - 0.8, 1.6, 1.6), brush: dot);
              }
            }
          }
        }
        final out = Uint8List.fromList(await doc.save());
        await pdf.writeAsBytes(out, flush: true);
      } finally {
        doc.dispose();
      }
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('$count sayfa eklendi.')));
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfa eklenemedi: $e')));
      return false;
    }
  }
}
