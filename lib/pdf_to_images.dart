import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

// PDF sayfalarını PNG resim olarak ayrı dosyalara çevirip paylaş/kaydet menüsünü açar.
class PdfToImages {
  static Future<void> run(
    BuildContext context,
    Uint8List bytes,
    String title,
    int cur,
    int total,
  ) async {
    var all = false;
    var hi = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Sayfaları Resim Yap'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Hangi sayfalar?'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: Text('Bu sayfa (${cur + 1})'), selected: !all, onSelected: (_) => setS(() => all = false)),
                  ChoiceChip(label: Text('Tüm sayfalar ($total)'), selected: all, onSelected: (_) => setS(() => all = true)),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Kalite'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: const Text('Normal'), selected: !hi, onSelected: (_) => setS(() => hi = false)),
                  ChoiceChip(label: const Text('Yüksek'), selected: hi, onSelected: (_) => setS(() => hi = true)),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Oluştur')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;

    final pages = all ? List<int>.generate(total, (i) => i) : <int>[cur.clamp(0, total - 1).toInt()];
    final dpi = hi ? 200.0 : 130.0;
    final prog = ValueNotifier<int>(0);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: ValueListenableBuilder<int>(
            valueListenable: prog,
            builder: (_, v, __) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(value: pages.isEmpty ? null : v / pages.length),
                const SizedBox(height: 12),
                Text('$v / ${pages.length}'),
              ],
            ),
          ),
        ),
      ),
    );

    final files = <XFile>[];
    String? err;
    try {
      final tmp = await getTemporaryDirectory();
      final dir = Directory('${tmp.path}/pdf_resim');
      if (await dir.exists()) await dir.delete(recursive: true);
      await dir.create(recursive: true);
      final base = title
          .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '')
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      var k = 0;
      await for (final r in Printing.raster(bytes, pages: pages, dpi: dpi)) {
        final png = await r.toPng();
        final f = File('${dir.path}/${base}_sayfa_${pages[k] + 1}.png');
        await f.writeAsBytes(png, flush: true);
        files.add(XFile(f.path));
        k++;
        prog.value = k;
      }
    } catch (e) {
      err = '$e';
    }
    prog.dispose();
    if (!context.mounted) return;
    Navigator.of(context).pop();
    if (err != null || files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('Resim oluşturulamadı${err == null ? '' : ': $err'}')));
      return;
    }
    await SharePlus.instance.share(ShareParams(files: files, subject: title));
  }
}
