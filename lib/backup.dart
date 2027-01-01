// Tum defterleri ve ayarlari tek dosyaya yedekler, geri yukler.
// Bicim: "PMYEDEK1\n", sonra her dosya icin [yol uzunlugu 4][yol][veri uzunlugu 8][veri], en sonda 0.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

const _magic = 'PMYEDEK1\n';

Future<Map<String, Directory>> _roots() async {
  final docs = await getApplicationDocumentsDirectory();
  final sup = await getApplicationSupportDirectory();
  return {'d': docs, 's': Directory('${sup.path}/ink')}; // s: silinebilir cizim kayitlari
}

Future<Uint8List> _pack() async {
  final out = BytesBuilder(copy: false)..add(ascii.encode(_magic));
  Uint8List big(int v, int n) {
    final b = ByteData(8)..setInt64(0, v);
    return b.buffer.asUint8List(8 - n);
  }

  for (final r in (await _roots()).entries) {
    if (!await r.value.exists()) continue;
    await for (final e in r.value.list(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = e.path.substring(r.value.path.length + 1);
      if (rel.startsWith('flutter_assets') || rel == 'res_timestamp' || rel.endsWith('.part')) continue;
      final name = utf8.encode('${r.key}/$rel');
      final data = await e.readAsBytes();
      out
        ..add(big(name.length, 4))
        ..add(name)
        ..add(big(data.length, 8))
        ..add(data);
    }
  }
  out.add(big(0, 4));
  return out.takeBytes();
}

// Dosyanin tamami okunup dogrulanir; bozuksa hicbir sey yazilmaz.
List<(String, String, Uint8List)> _unpack(Uint8List bytes) {
  var at = _magic.length;
  if (bytes.length < at || String.fromCharCodes(bytes, 0, at) != _magic) throw const FormatException('tur');
  final view = ByteData.sublistView(bytes);
  final out = <(String, String, Uint8List)>[];
  while (true) {
    final n = view.getUint32(at);
    at += 4;
    if (n == 0) return out;
    final full = utf8.decode(Uint8List.sublistView(bytes, at, at + n));
    at += n;
    final len = view.getInt64(at);
    at += 8;
    final data = Uint8List.sublistView(bytes, at, at + len);
    at += len;
    final root = full.split('/').first;
    final rel = full.substring(root.length + 1);
    if ((root != 'd' && root != 's') || rel.isEmpty || rel.startsWith('/') || rel.split('/').contains('..')) {
      throw const FormatException('yol');
    }
    out.add((root, rel, data));
  }
}

void _say(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(text)));
}

Future<T> _busy<T>(BuildContext context, Future<T> Function() job) async {
  showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
  try {
    return await job();
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

Future<void> backupAll(BuildContext context) async {
  try {
    final bytes = await _busy(context, _pack);
    final t = DateTime.now();
    String two(int v) => '$v'.padLeft(2, '0');
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Yedeği Kaydet',
      fileName: 'PDF Master yedek ${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}.${two(t.minute)}.pmyedek',
      bytes: bytes,
    );
    if (saved != null && context.mounted) _say(context, 'Yedek kaydedildi.');
  } catch (e) {
    if (context.mounted) _say(context, 'Yedeklenemedi: $e');
  }
}

Future<void> restoreAll(BuildContext context) async {
  try {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty || !context.mounted) return;
    final items = await _busy(context, () async => _unpack(await files.first.readAsBytes()));
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yedek geri yüklensin mi?'),
        content: Text('${items.length} kayıt yazılacak. Aynı adlı olanlar yedektekiyle değiştirilir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Geri yükle')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _busy(context, () async {
      final roots = await _roots();
      for (final (root, rel, data) in items) {
        final f = File('${roots[root]!.path}/$rel');
        await f.parent.create(recursive: true);
        final part = File('${f.path}.part');
        await part.writeAsBytes(data, flush: true);
        await part.rename(f.path);
      }
    });
    if (!context.mounted) return;
    // Acik uygulama eski listeleri bellekte tutar; yeniden acilmasi gerekir.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (d) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Geri yüklendi'),
          content: const Text('Uygulama şimdi kapanacak. Tekrar aç.'),
          actions: [FilledButton(onPressed: () => exit(0), child: const Text('Kapat'))],
        ),
      ),
    );
  } on FormatException {
    if (context.mounted) _say(context, 'Bu dosya bir PDF Master yedeği değil.');
  } on RangeError {
    if (context.mounted) _say(context, 'Yedek dosyası eksik ya da bozuk.');
  } catch (e) {
    if (context.mounted) _say(context, 'Geri yüklenemedi: $e');
  }
}
