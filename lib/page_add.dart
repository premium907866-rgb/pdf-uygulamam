import 'page_copy.dart';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'app_theme.dart';
import 'paper_tool.dart' show paperKinds, paperOfDoc, drawPaperOn, customPaper, customKind;

// Seçilen şablon ve konum.
class PageAddOpt {
  final int kind;
  final bool atEnd;
  final bool before;
  const PageAddOpt(this.kind, this.atEnd, [this.before = false]);
}

// PDF'e (ve defterlere) şablonlu yeni sayfa ekler. Mevcut içerik korunur.
class PageAdd {
  static Future<PageAddOpt?> ask(BuildContext context, {int? paper}) {
    var kind = paper ?? 0;
    var pos = 1; // 0 önce, 1 sonra, 2 sona
    return showModalBottomSheet<PageAddOpt>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SingleChildScrollView(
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
                    for (var i = 0; i < paperKinds.length; i++)
                      ChoiceChip(label: Text(paperKinds[i]), selected: kind == i, onSelected: (_) => set(() => kind = i)),
                    if (paper == customKind)
                      ChoiceChip(label: const Text('Kendi şablonum'), selected: kind == customKind, onSelected: (_) => set(() => kind = customKind)),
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
  static Future<Uint8List> insert(Uint8List bytes, int afterIdx, int kind, {bool before = false}) async {
    final img = kind == customKind ? await customPaper(bytes) : null;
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
        drawPaperOn(page, kind, paperOfDoc(doc)?.$2 ?? 0, size: size, image: img == null ? null : sf.PdfBitmap(img));
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  // Sablonu mevcut sayfaya / tum sayfalara uygular (atEnd = tum sayfalar).
  static Future<PageAddOpt?> askApply(BuildContext context, {bool notebook = false}) {
    var kind = 1;
    var all = false;
    return showModalBottomSheet<PageAddOpt>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SingleChildScrollView(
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
                    for (var i = 0; i < paperKinds.length; i++)
                      if (notebook || i != 3)
                        ChoiceChip(label: Text(paperKinds[i]), selected: kind == i, onSelected: (_) => set(() => kind = i)),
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

  // Sayfayi icerigiyle hemen arkasina kopyalar.
  static Future<Uint8List> duplicate(Uint8List bytes, int idx) {
    return Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final i = idx.clamp(0, doc.pages.count - 1).toInt();
        final src = doc.pages[i];
        final size = src.size;
        final rotation = src.rotation;
        final t = src.createTemplate();
        final page = doc.pages.insert(i + 1, size, sf.PdfMargins()..all = 0, rotation);
        page.graphics.drawPdfTemplate(t, Offset.zero);
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }

  // Defterde eski cizgiler kapatilip yeni kagit cizilir (kapak haric).
  // Diger PDF'lerde icerik korunur, cizgiler ustune eklenir.
  static Future<Uint8List> applyTemplate(Uint8List bytes, int idx, bool all, int kind) {
    return Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final nb = paperOfDoc(doc);
        final n = doc.pages.count;
        for (var i = 0; i < n; i++) {
          if (!all && i != idx) continue;
          if (i == 0 && nb != null && nb.$3) continue;
          final page = doc.pages[i];
          final g = page.graphics;
          final st = g.save();
          final size = uprightGraphics(g, page.size, page.rotation.index);
          drawPaperOn(page, kind, nb?.$2 ?? 0, size: size, fill: nb != null);
          g.restore(st);
        }
        if (all && nb != null) {
          doc.documentInformation.subject = 'pm-paper:$kind,${nb.$2},${nb.$3 ? 1 : 0}';
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
  }
}
