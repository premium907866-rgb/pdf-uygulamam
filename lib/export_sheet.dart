import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

// Disa aktarma ve paylasma: PDF olarak ya da sayfalar resim (PNG) olarak, kalite secimiyle.
class ExportSheet {
  static Future<void> show(BuildContext context, File pdf, String name) async {
    int dpi = 150;
    final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      backgroundColor: const Color(0xFF16181F),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Dışa Aktar / Paylaş', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: const Text('PDF olarak paylaş'),
                  onTap: () => Navigator.pop(ctx, 'pdf'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.image_outlined),
                  title: const Text('Sayfaları resim (PNG) olarak paylaş'),
                  onTap: () => Navigator.pop(ctx, 'png'),
                ),
                const Text('Resim kalitesi', style: TextStyle(color: Colors.white60)),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final e in const {'Düşük': 100, 'Orta': 150, 'Yüksek': 220}.entries)
                      ChoiceChip(
                        label: Text(e.key),
                        selected: dpi == e.value,
                        onSelected: (_) => set(() => dpi = e.value),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (choice == 'pdf') {
        await SharePlus.instance.share(ShareParams(files: [XFile(pdf.path)]));
        return;
      }
      messenger.showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfalar resme dönüştürülüyor…')));
      final bytes = await pdf.readAsBytes();
      final dir = await getTemporaryDirectory();
      final base = name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '').replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final files = <XFile>[];
      var i = 1;
      await for (final page in Printing.raster(bytes, dpi: dpi.toDouble())) {
        final png = await page.toPng();
        final f = File('${dir.path}/${base}_$i.png');
        await f.writeAsBytes(png);
        files.add(XFile(f.path));
        i++;
        if (i > 60) break;
      }
      if (files.isEmpty) {
        messenger.showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfa oluşturulamadı.')));
        return;
      }
      await SharePlus.instance.share(ShareParams(files: files));
    } catch (e) {
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Dışa aktarma hatası: $e')));
    }
  }
}
