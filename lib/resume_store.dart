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

  static Future<void> removeMark(String path, int page) async {
    final cur = await marks(path);
    cur.remove(page);
    final m = await _load();
    (m['marks'] as Map)[path] = cur;
    _flush();
  }
}
