import 'page_copy.dart';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'app_theme.dart';

// Seçilen şablon ve konum.
class PageAddOpt {
  final int kind;
  final bool atEnd;
  final bool before;
  const PageAddOpt(this.kind, this.atEnd, [this.before = false]);
}

// PDF'e (ve defterlere) şablonlu yeni sayfa ekler. Mevcut içerik korunur.
class PageAdd {
  static const kinds = ['Boş', 'Çizgili', 'Kareli', 'Noktalı', 'Cornell'];

  static Future<PageAddOpt?> ask(BuildContext context) {
    var kind = 1;
    var pos = 1; // 0 önce, 1 sonra, 2 sona
    return showModalBottomSheet<PageAddOpt>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sayfa Ekle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                const SizedBox(height: 14),
                Text('Şablon', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 0; i < kinds.length; i++)
                      ChoiceChip(label: Text(kinds[i]), selected: kind == i, onSelected: (_) => set(() => kind = i)),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Konum', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(label: const Text('Bu sayfadan önce'), selected: pos == 0, onSelected: (_) => set(() => pos = 0)),
                    ChoiceChip(label: const Text('Bu sayfadan sonra'), selected: pos == 1, onSelected: (_) => set(() => pos = 1)),
                    ChoiceChip(label: const Text('Sona'), selected: pos == 2, onSelected: (_) => set(() => pos = 2)),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                  onPressed: () => Navigator.pop(ctx, PageAddOpt(kind, pos == 2, pos == 0)),
                  icon: const Icon(Icons.note_add_rounded),
                  label: const Text('Ekle'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // afterIdx: bu sayfadan sonra (before ise önce) eklenir; -1 ise sona.
  static Future<Uint8List> insert(Uint8List bytes, int afterIdx, int kind, {bool before = false}) {
    return Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final n = doc.pages.count;
        final ref = afterIdx < 0 ? n - 1 : afterIdx.clamp(0, n - 1);
        // Dondurulmus sayfada ekranda gorunen en/boy kullanilir.
        final s = doc.pages[ref].size;
        final size = doc.pages[ref].rotation.index.isOdd ? Size(s.height, s.width) : s;
        final at = afterIdx < 0 ? n : (before ? ref : ref + 1);
        // Kenar boslugu verilmezse sablon kayik ve kesik cizilir.
        final page = doc.pages.insert(at, size, sf.PdfMargins()..all = 0);
        _paper(page, size.width, size.height, kind);
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  // Sablonu mevcut sayfaya / tum sayfalara uygular (atEnd = tum sayfalar).
  static Future<PageAddOpt?> askApply(BuildContext context) {
    var kind = 1;
    var all = false;
    return showModalBottomSheet<PageAddOpt>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şablonu Uygula', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (var i = 1; i < kinds.length; i++)
                      ChoiceChip(label: Text(kinds[i]), selected: kind == i, onSelected: (_) => set(() => kind = i)),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(label: const Text('Bu sayfaya'), selected: !all, onSelected: (_) => set(() => all = false)),
                    ChoiceChip(label: const Text('Tüm sayfalara'), selected: all, onSelected: (_) => set(() => all = true)),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: const StadiumBorder()),
                  onPressed: () => Navigator.pop(ctx, PageAddOpt(kind, all)),
                  icon: const Icon(Icons.grid_on_rounded),
                  label: const Text('Uygula'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<Uint8List> applyTemplate(Uint8List bytes, int idx, bool all, int kind) {
    return Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final n = doc.pages.count;
        for (var i = 0; i < n; i++) {
          if (!all && i != idx) continue;
          final page = doc.pages[i];
          final g = page.graphics;
          final st = g.save();
          final size = uprightGraphics(g, page.size, page.rotation.index);
          _paper(page, size.width, size.height, kind);
          g.restore(st);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  // Hizli not: post-it boyutunda tek kare beyaz sayfa.
  static Future<Uint8List> quickNote() async {
    final doc = sf.PdfDocument();
    try {
      doc.pageSettings.orientation = pageOrientation(const Size(288, 288));
      doc.pageSettings.size = const Size(288, 288);
      doc.pageSettings.margins.all = 0;
      doc.documentInformation.subject = 'pm-paper:0,0';
      doc.pages.add();
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }

  static void _paper(sf.PdfPage page, double w, double h, int kind) {
    final g = page.graphics;
    final pen = sf.PdfPen(sf.PdfColor(170, 190, 215), width: 0.5);
    final dark = sf.PdfPen(sf.PdfColor(120, 135, 160), width: 0.9);
    final dot = sf.PdfSolidBrush(sf.PdfColor(150, 160, 175));
    switch (kind) {
      case 1:
        for (var y = 60.0; y < h - 20; y += 24) {
          g.drawLine(pen, Offset(24, y), Offset(w - 24, y));
        }
      case 2:
        for (var y = 24.0; y < h - 10; y += 18) {
          g.drawLine(pen, Offset(18, y), Offset(w - 18, y));
        }
        for (var x = 18.0; x < w - 10; x += 18) {
          g.drawLine(pen, Offset(x, 24), Offset(x, h - 24));
        }
      case 3:
        for (var y = 30.0; y < h - 20; y += 20) {
          for (var x = 30.0; x < w - 20; x += 20) {
            g.drawEllipse(Rect.fromLTWH(x - 0.8, y - 0.8, 1.6, 1.6), brush: dot);
          }
        }
      case 4:
        g.drawLine(dark, const Offset(24, 70), Offset(w - 24, 70));
        final cx = w * 0.30;
        final sy = h - 130;
        g.drawLine(dark, Offset(cx, 70), Offset(cx, sy));
        g.drawLine(dark, Offset(24, sy), Offset(w - 24, sy));
        for (var y = 94.0; y < sy - 8; y += 24) {
          g.drawLine(pen, Offset(cx + 6, y), Offset(w - 24, y));
        }
        for (var y = sy + 24; y < h - 24; y += 24) {
          g.drawLine(pen, Offset(24, y), Offset(w - 24, y));
        }
      default:
        break;
    }
  }
}
