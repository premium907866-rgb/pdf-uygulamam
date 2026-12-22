import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// Uygulama ayarları (tema). settings.json içinde saklanır.
class AppSettings {
  // Tema: 0 Açık, 1 Koyu, 2 Sistem
  static final ValueNotifier<int> themeMode = ValueNotifier<int>(0);

  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/settings.json');
  }

  static Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is Map) {
        final t = m['theme'];
        if (t is int && t >= 0 && t <= 2) themeMode.value = t;
      }
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'theme': themeMode.value,
      }));
    } catch (_) {}
  }
}
