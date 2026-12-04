import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

// Uygulama ayarlari (kaydirma hissi, tema). settings.json icinde saklanir.
class AppSettings {
  // 0 Hassas, 1 Dengeli, 2 Akici
  static int profile = 1;
  // Suzulme katsayisi carpani: kucuk = hizli durur (hassas), buyuk = uzun suzulur.
  static final ValueNotifier<double> scrollMultiplier = ValueNotifier<double>(1.0);
  static double get scrollMul => scrollMultiplier.value;
  static set scrollMul(double value) => scrollMultiplier.value = value;
  // Tema: 0 Sistem, 1 Aydinlik, 2 Karanlik
  static final ValueNotifier<int> themeMode = ValueNotifier<int>(2);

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
        final t = m['theme'];
        if (p is int && p >= 0 && p <= 2) profile = p;
        if (s is num) scrollMultiplier.value = s.toDouble().clamp(0.2, 3.0).toDouble();
        if (t is int && t >= 0 && t <= 2) themeMode.value = t;
      }
    } catch (_) {}
  }

  static Future<void> save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode({
        'profile': profile,
        'scrollMul': scrollMultiplier.value,
        'theme': themeMode.value,
      }));
    } catch (_) {}
  }
}
