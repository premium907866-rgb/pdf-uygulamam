import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart' show PlatformFile;
import 'package:path_provider/path_provider.dart';

import 'main.dart' show PdfService;

class RecentEntry {
  final String path;
  final String name;
  final int ms; // en son acilma zamani
  final int size;
  RecentEntry(this.path, this.name, this.ms, this.size);

  Map<String, dynamic> toJson() =>
      {'path': path, 'name': name, 'ms': ms, 'size': size};

  static RecentEntry? fromJson(Object? o) {
    if (o is! Map) return null;
    final p = o['path'];
    final n = o['name'];
    if (p is! String || n is! String) return null;
    final ms = o['ms'];
    final sz = o['size'];
    return RecentEntry(p, n, ms is int ? ms : 0, sz is int ? sz : 0);
  }
}

// Acilan her PDF'in kaydi (Son Kullanilanlar). Kitaplik disindan (Drive, indirilenler,
// baska uygulama) acilan dosyalar uygulama klasorune tasinir/kopyalanir; onbellek temizlense de kalir.
class RecentStore {
  static const int maxCount = 40;
  static const int maxCopyBytes = 300 * 1024 * 1024;

  static Future<File> _index() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/recent_files.json');
  }

  static Future<Directory> _dir() async {
    final d = await getApplicationDocumentsDirectory();
    final r = Directory('${d.path}/recent');
    if (!await r.exists()) await r.create(recursive: true);
    return r;
  }

  static Future<List<RecentEntry>> _read() async {
    try {
      final f = await _index();
      if (!await f.exists()) return [];
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return [];
      final out = <RecentEntry>[];
      for (final o in data) {
        final e = RecentEntry.fromJson(o);
        if (e != null) out.add(e);
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<RecentEntry> list) async {
    try {
      final f = await _index();
      await f.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  // Var olan dosyalari en son acilandan basa dogru verir.
  static Future<List<RecentEntry>> load() async {
    final list = await _read();
    final out = <RecentEntry>[];
    for (final e in list) {
      if (await File(e.path).exists()) out.add(e);
    }
    return out;
  }

  static String _safe(String n) => n.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  // Kutuphane/son-kullanilanlar disindaki dosyayi uygulama klasorune alir ve yeni yolu dondurur.
  // Onbellekteki dosya (Drive/secici) kopyalanmaz, tasinir: buyuk dosyada anlik olur.
  static Future<File> adopt(File src, String name) async {
    try {
      final lib = (await PdfService.getSavedPdfsDir()).path;
      final rdir = await _dir();
      final p = src.path;
      if (p.startsWith(lib) || p.startsWith(rdir.path)) return src;
      final len = await src.length();
      final list = await _read();
      for (final e in list) {
        if (e.name == name &&
            e.size == len &&
            e.path.startsWith(rdir.path) &&
            await File(e.path).exists()) {
          return File(e.path);
        }
      }
      final dst = File(
        '${rdir.path}/${DateTime.now().millisecondsSinceEpoch}_${_safe(name)}',
      );
      if (p.contains('/cache/')) {
        try {
          await src.rename(dst.path);
          return dst;
        } catch (_) {}
      }
      if (len > maxCopyBytes) return src;
      await src.copy(dst.path);
      return dst;
    } catch (_) {
      return src;
    }
  }

  // Yolu olmayan (bulut) dosyayi RAM'e almadan parca parca diske yazar, ilerleme bildirir.
  static Future<File> materialize(
    PlatformFile f,
    void Function(double) onProgress,
  ) async {
    final rdir = await _dir();
    final dst = File(
      '${rdir.path}/${DateTime.now().millisecondsSinceEpoch}_${_safe(f.name)}',
    );
    final dynamic d = f;
    int total = 0;
    try {
      final dynamic v = d.size;
      if (v is int) total = v;
    } catch (_) {}
    Stream<List<int>>? stream;
    try {
      final dynamic s = await Future.value(d.readAsByteStream());
      stream = s as Stream<List<int>>;
    } catch (_) {
      stream = null;
    }
    if (stream == null) {
      final bytes = await f.readAsBytes();
      await dst.writeAsBytes(bytes, flush: true);
      onProgress(1.0);
      return dst;
    }
    final sink = dst.openWrite();
    var got = 0;
    try {
      await for (final chunk in stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          onProgress((got / total).clamp(0.0, 1.0).toDouble());
        }
      }
    } finally {
      await sink.close();
    }
    return dst;
  }

  // Tek kaydi gecmisten siler (kutuphane dosyasi silinmez; kopya ise kopya silinir).
  static Future<void> remove(String path) async {
    try {
      final list = await _read();
      list.removeWhere((e) => e.path == path);
      await _write(list);
      final rdir = (await _dir()).path;
      if (path.startsWith(rdir)) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final list = await _read();
      final rdir = (await _dir()).path;
      for (final e in list) {
        if (e.path.startsWith(rdir)) {
          try {
            await File(e.path).delete();
          } catch (_) {}
        }
      }
      await _write([]);
    } catch (_) {}
  }

  // Acilan dosyayi listenin basina yazar.
  static Future<void> add(String path, String name) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final st = await file.stat();
      final list = await _read();
      list.removeWhere((e) => e.path == path);
      list.insert(
        0,
        RecentEntry(path, name, DateTime.now().millisecondsSinceEpoch, st.size),
      );
      final rdir = (await _dir()).path;
      while (list.length > maxCount) {
        final old = list.removeLast();
        if (old.path.startsWith(rdir)) {
          try {
            await File(old.path).delete();
          } catch (_) {}
        }
      }
      await _write(list);
    } catch (_) {}
  }
}
