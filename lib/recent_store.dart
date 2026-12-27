import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart' show PlatformFile;
import 'package:path_provider/path_provider.dart';

import 'main.dart' show PdfService;
import 'postit.dart' show movePostIts;

class RecentEntry {
  final String path;
  final String name;
  final int ms; // en son acilma zamani
  final int size;
  final String? lib; // Dosyalar'daki kopyanin yolu
  RecentEntry(this.path, this.name, this.ms, this.size, {this.lib});

  Map<String, dynamic> toJson() =>
      {'path': path, 'name': name, 'ms': ms, 'size': size, 'lib': lib};

  static RecentEntry? fromJson(Object? o) {
    if (o is! Map) return null;
    final p = o['path'];
    final n = o['name'];
    if (p is! String || n is! String) return null;
    final ms = o['ms'];
    final sz = o['size'];
    final l = o['lib'];
    return RecentEntry(p, n, ms is int ? ms : 0, sz is int ? sz : 0, lib: l is String ? l : null);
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
  static Future<void> remove(String path, {bool deleteCopy = false}) async {
    try {
      final list = await _read();
      list.removeWhere((e) => e.path == path);
      await _write(list);
      final rdir = (await _dir()).path;
      if (deleteCopy && path.startsWith(rdir)) {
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
      }
      await _write([]);
    } catch (_) {}
  }

  static const List<String> knownExt = ['pdf', 'docx', 'doc', 'xlsx', 'xls', 'pptx', 'ppt', 'txt'];

  // Uzantisi olmayan / yanlis olan dosyanin turunu icerigine bakarak bulur (Drive dosyalari).
  static String fixBytes(String name, List<int> b) {
    final dot = name.lastIndexOf('.');
    final ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (knownExt.contains(ext) || b.length < 4) return name;
    if (b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46) return '$name.pdf';
    if (b[0] == 0x50 && b[1] == 0x4B) {
      final s = latin1.decode(b);
      if (s.contains('word/document.xml')) return '$name.docx';
      if (s.contains('xl/workbook.xml')) return '$name.xlsx';
      if (s.contains('ppt/presentation.xml')) return '$name.pptx';
    }
    return name;
  }

  static Future<String> fixName(File f, String name) async {
    final dot = name.lastIndexOf('.');
    final ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
    if (knownExt.contains(ext)) return name;
    try {
      final head = <int>[];
      await for (final c in f.openRead(0, 4)) {
        head.addAll(c);
      }
      if (head.length < 4) return name;
      if (head[0] == 0x25) return fixBytes(name, head);
      if (head[0] == 0x50 && await f.length() < 40 * 1024 * 1024) {
        return fixBytes(name, await f.readAsBytes());
      }
    } catch (_) {}
    return name;
  }

  // Ayni adli dosyanin uzerine yazmadan yeni bir yol verir.
  static Future<File> _unique(String dir, String name) async {
    final n = _safe(name);
    final dot = n.lastIndexOf('.');
    final base = dot > 0 ? n.substring(0, dot) : n;
    final ext = dot > 0 ? n.substring(dot) : '';
    var f = File('$dir/$n');
    var i = 2;
    while (await f.exists()) {
      f = File('$dir/$base ($i)$ext');
      i++;
    }
    return f;
  }

  // Yuklenen dosyayi Dosyalar'a koyar (acmaz, son kullanilanlara eklemez).
  static Future<File> importToLibrary(PlatformFile f) async {
    final path = f.path;
    File src;
    var temp = false;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      src = File(path);
    } else {
      src = await materialize(f, (_) {});
      temp = true;
    }
    final name = await fixName(src, f.name);
    final lib = await PdfService.getSavedPdfsDir();
    final dst = await _unique(lib.path, name);
    await src.copy(dst.path);
    if (temp) {
      try {
        await src.delete();
      } catch (_) {}
    }
    return dst;
  }

  // Disaridan acilip duzenlenen dosyalarin guncel halini Dosyalar'a yazar.
  static Future<void> syncEdited() async {
    try {
      final list = await _read();
      final rdir = (await _dir()).path;
      var changed = false;
      for (var i = 0; i < list.length; i++) {
        final e = list[i];
        if (!e.path.startsWith(rdir)) continue;
        final f = File(e.path);
        if (!await f.exists()) continue;
        final st = await f.stat();
        if (st.modified.millisecondsSinceEpoch <= e.ms + 2000) continue;
        final old = e.lib;
        final dst = old != null && await File(old).exists()
            ? File(old)
            : await _unique((await PdfService.getSavedPdfsDir()).path, e.name);
        await PdfService.backupBeforeOverwrite(dst);
        await f.copy(dst.path);
        list[i] = RecentEntry(e.path, e.name, DateTime.now().millisecondsSinceEpoch, st.size, lib: dst.path);
        changed = true;
      }
      if (changed) await _write(list);
    } catch (_) {}
  }

  // Son kullanilanlardaki dosyayi Dosyalar'a kopyalar.
  static Future<void> addToLibrary(RecentEntry r) async {
    final lib = (await PdfService.getSavedPdfsDir()).path;
    if (r.path.startsWith(lib)) return;
    final old = r.lib;
    final dst = old != null && await File(old).exists() ? File(old) : await _unique(lib, r.name);
    await PdfService.backupBeforeOverwrite(dst);
    await File(r.path).copy(dst.path);
    final list = await _read();
    final i = list.indexWhere((e) => e.path == r.path);
    if (i >= 0) {
      list[i] = RecentEntry(r.path, r.name, DateTime.now().millisecondsSinceEpoch, list[i].size, lib: dst.path);
      await _write(list);
    }
  }

  // Dosyanin ve varsa Dosyalar'daki kopyasinin adini degistirir.
  static Future<void> rename(RecentEntry r, String newName) async {
    var n = newName.trim();
    if (n.isEmpty) return;
    final dot = r.name.lastIndexOf('.');
    final ext = dot > 0 ? r.name.substring(dot) : '';
    if (ext.isNotEmpty && !n.toLowerCase().endsWith(ext.toLowerCase())) n = '$n$ext';
    final f = File(r.path);
    final dst = await _unique(f.parent.path, n);
    await f.rename(dst.path);
    await movePostIts(r.path, dst.path);
    var lib = r.lib;
    if (lib != null && lib != r.path && await File(lib).exists()) {
      final ld = await _unique(File(lib).parent.path, n);
      await File(lib).rename(ld.path);
      await movePostIts(lib, ld.path);
      lib = ld.path;
    }
    final list = await _read();
    final i = list.indexWhere((e) => e.path == r.path);
    if (i >= 0) {
      list[i] = RecentEntry(dst.path, _safe(n), list[i].ms, list[i].size, lib: lib);
      await _write(list);
    }
  }

  // Acilan dosyayi listenin basina yazar.
  static Future<void> add(String path, String name) async {
    try {
      final file = File(path);
      if (!await file.exists()) return;
      await syncEdited();
      final st = await file.stat();
      final list = await _read();
      String? lib;
      for (final e in list) {
        if (e.path == path) lib = e.lib;
      }
      list.removeWhere((e) => e.path == path);
      list.insert(
        0,
        RecentEntry(path, name, DateTime.now().millisecondsSinceEpoch, st.size, lib: lib),
      );
      final rdir = (await _dir()).path;
      while (list.length > maxCount) {
        final old = list.removeLast();
      }
      await _write(list);
    } catch (_) {}
  }
}
