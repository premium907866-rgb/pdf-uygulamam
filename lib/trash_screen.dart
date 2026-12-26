import 'dart:io';

import 'package:flutter/material.dart';

import 'tools_screen.dart' show LibraryService;
import 'trash_view.dart' show TrashScreen;

// Silinen dosyalar uygulamanin mevcut Geri Donusum Kutusu'na tasinir (30 gun sonra kalici silinir).
class Trash {
  static const int keepDays = 30;

  static String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

  static Future<void> move(File f) async {
    try {
      final t = await LibraryService.trashDir();
      await f.rename(await LibraryService.uniquePath(t, '${DateTime.now().millisecondsSinceEpoch}__${_base(f.path)}'));
    } catch (_) {
      try {
        final t = await LibraryService.trashDir();
        await f.copy(await LibraryService.uniquePath(t, '${DateTime.now().millisecondsSinceEpoch}__${_base(f.path)}'));
        await f.delete();
      } catch (_) {}
    }
  }

  static Future<void> open(BuildContext context) async {
    await purgeOld();
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const TrashScreen()));
  }

  static Future<void> purgeOld() async {
    try {
      final t = await LibraryService.trashDir();
      final limit = DateTime.now().millisecondsSinceEpoch - keepDays * 86400000;
      await for (final e in t.list()) {
        if (e is! File) continue;
        final ms = int.tryParse(_base(e.path).split('__').first) ?? 0;
        if (ms > 0 && ms < limit) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
