import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

// Her PDF icin: en son kalinan yer (sayfa + sayfa icindeki konum + yakinlastirma) ve yer imleri.
class ResumeStore {
  static Map<String, dynamic>? _db;

  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/resume.json');
  }

  static Future<Map<String, dynamic>> _load() async {
    final c = _db;
    if (c != null) return c;
    Map<String, dynamic> m = {};
    try {
      final f = await _file();
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString());
        if (d is Map<String, dynamic>) m = d;
      }
    } catch (_) {}
    if (m['pos'] is! Map) m['pos'] = <String, dynamic>{};
    if (m['marks'] is! Map) m['marks'] = <String, dynamic>{};
    if (m['markNames'] is! Map) m['markNames'] = <String, dynamic>{};
    _db = m;
    return m;
  }

  static void _flush() {
    final m = _db;
    if (m == null) return;
    () async {
      try {
        final f = await _file();
        await f.writeAsString(jsonEncode(m));
      } catch (_) {}
    }();
  }

  // Okuyucu ayarlari (yatay gorunum, kelimeye yapisma).
  static Future<bool> flag(String key, bool def) async {
    try {
      final m = await _load();
      final v = (m['prefs'] is Map) ? (m['prefs'] as Map)[key] : null;
      if (v is bool) return v;
    } catch (_) {}
    return def;
  }

  static Future<void> setFlag(String key, bool value) async {
    final m = await _load();
    if (m['prefs'] is! Map) m['prefs'] = <String, dynamic>{};
    (m['prefs'] as Map)[key] = value;
    _flush();
  }

  static Future<Object?> value(String key) async {
    try {
      final m = await _load();
      return (m['prefs'] is Map) ? (m['prefs'] as Map)[key] : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> setValue(String key, Object v) async {
    final m = await _load();
    if (m['prefs'] is! Map) m['prefs'] = <String, dynamic>{};
    (m['prefs'] as Map)[key] = v;
    _flush();
  }

  static Future<List<double>?> get(String path) async {
    try {
      final m = await _load();
      final v = (m['pos'] as Map)[path];
      if (v is List && v.length == 16) {
        return [for (final x in v) (x as num).toDouble()];
      }
    } catch (_) {}
    return null;
  }

  static void _put(String path, List<double> l) {
    final m = _db;
    if (m == null) return;
    final pos = m['pos'] as Map;
    pos.remove(path);
    pos[path] = l;
    while (pos.length > 100) {
      pos.remove(pos.keys.first);
    }
    _flush();
  }

  // Okuyucunun su anki konumunu kaydeder (hazir degilse sessizce atlar).
  static void saveFrom(String path, dynamic controller) {
    try {
      if (controller.isReady != true) return;
      final dynamic mat = controller.value;
      final l = <double>[
        for (final x in (mat.storage as List)) (x as num).toDouble(),
      ];
      if (l.length != 16) return;
      if (_db == null) {
        _load().then((_) => _put(path, l));
      } else {
        _put(path, l);
      }
    } catch (_) {}
  }

  // Ana sayfadaki "Kaldigin yerden" karti icin: [sayfa, toplam sayfa].
  static Future<List<int>?> page(String path) async {
    try {
      final m = await _load();
      final v = (m['page'] is Map) ? (m['page'] as Map)[path] : null;
      if (v is List && v.length == 2) return [(v[0] as num).toInt(), (v[1] as num).toInt()];
    } catch (_) {}
    return null;
  }

  static void savePage(String path, int page, int total) {
    if (page < 1 || total < 1) return;
    void put() {
      final m = _db;
      if (m == null) return;
      if (m['page'] is! Map) m['page'] = <String, dynamic>{};
      final map = m['page'] as Map;
      map.remove(path);
      map[path] = [page, total];
      while (map.length > 100) {
        map.remove(map.keys.first);
      }
      _flush();
    }

    if (_db == null) {
      _load().then((_) => put());
    } else {
      put();
    }
  }

  // Dosyanin adi ya da yeri degisince yer imleri ve kalinan yer de tasinir.
  static Future<void> move(String oldPath, String newPath) async {
    final m = await _load();
    var changed = false;
    for (final k in const ['pos', 'page', 'marks', 'markNames']) {
      final map = m[k];
      if (map is Map && map.containsKey(oldPath)) {
        map[newPath] = map.remove(oldPath);
        changed = true;
      }
    }
    if (changed) _flush();
  }

  // Dosya cogaltilinca yer imleri ve kalinan yer kopyaya da gecer.
  static Future<void> copy(String from, String to) async {
    final m = await _load();
    for (final k in const ['pos', 'page', 'marks', 'markNames']) {
      final map = m[k];
      if (map is! Map) continue;
      if (map.containsKey(from)) {
        map[to] = jsonDecode(jsonEncode(map[from]));
      } else {
        map.remove(to);
      }
    }
    _flush();
  }

  static Future<List<int>> marks(String path) async {
    try {
      final m = await _load();
      final v = (m['marks'] as Map)[path];
      if (v is List) {
        final out = [for (final x in v) (x as num).toInt()];
        out.sort();
        return out;
      }
    } catch (_) {}
    return [];
  }

  static Future<void> addMark(String path, int page) async {
    final cur = await marks(path);
    if (cur.contains(page)) return;
    cur.add(page);
    cur.sort();
    final m = await _load();
    (m['marks'] as Map)[path] = cur;
    _flush();
  }

  static Future<Map<int, String>> markNames(String path) async {
    try {
      final m = await _load();
      final v = (m['markNames'] as Map)[path];
      if (v is Map) return {for (final e in v.entries) int.parse('${e.key}'): '${e.value}'};
    } catch (_) {}
    return {};
  }

  static Future<void> setMarkName(String path, int page, String name) async {
    final names = await markNames(path);
    if (name.trim().isEmpty) {
      names.remove(page);
    } else {
      names[page] = name.trim();
    }
    final m = await _load();
    (m['markNames'] as Map)[path] = {for (final e in names.entries) '${e.key}': e.value};
    _flush();
  }

  // Sayfalar eklenince/silinince/siralaninca yer imleri de tasinir (null = sayfa silindi).
  static Future<void> remapMarks(String path, int? Function(int) to) async {
    final old = await marks(path);
    if (old.isEmpty) return;
    final names = await markNames(path);
    final out = <int>[];
    final outNames = <String, String>{};
    for (final p in old) {
      final n = to(p);
      if (n == null) continue;
      out.add(n);
      if (names[p] != null) outNames['$n'] = names[p]!;
    }
    out.sort();
    final m = await _load();
    (m['marks'] as Map)[path] = out;
    (m['markNames'] as Map)[path] = outNames;
    _flush();
  }

  static Future<void> removeMark(String path, int page) async {
    await setMarkName(path, page, '');
    final cur = await marks(path);
    cur.remove(page);
    final m = await _load();
    (m['marks'] as Map)[path] = cur;
    _flush();
  }
}
