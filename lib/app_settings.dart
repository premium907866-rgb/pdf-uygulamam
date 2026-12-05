import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// Uygulama ayarları (kaydırma hissi). settings.json içinde saklanır.
class AppSettings {
  // 0 Hassas, 1 Dengeli, 2 Akıcı
  static int profile = 1;
  // Süzülme katsayısı çarpanı: küçük = hızlı durur (hassas), büyük = uzun süzülür.
  static double scrollMul = 1.0;
  // Koyu mod kaldırıldı: her zaman aydınlık (1).
  static final ValueNotifier<int> themeMode = ValueNotifier<int>(1);

  static const List<double> profileMul = [0.4, 1.0, 1.9];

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
        final p = m['profile'];
        final s = m['scrollMul'];
        if (p is int && p >= 0 && p <= 2) profile = p;
        if (s is num) scrollMul = s.toDouble().clamp(0.2, 3.0).toDouble();
      }
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'profile': profile,
        'scrollMul': scrollMul,
      }));
    } catch (_) {}
  }
}
