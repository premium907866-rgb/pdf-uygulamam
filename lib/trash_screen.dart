import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;

// Silinen dosyalar önce buraya taşınır; 30 gün sonra kalıcı silinir.
class Trash {
  static const int keepDays = 30;

  static Future<Directory> dir() async {
    final d = await getApplicationDocumentsDirectory();
    final t = Directory('${d.path}/trash');
    if (!await t.exists()) await t.create(recursive: true);
    return t;
  }

  static String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

  static Future<void> move(File f) async {
    try {
      final t = await dir();
      await f.rename('${t.path}/${DateTime.now().millisecondsSinceEpoch}__${_base(f.path)}');
    } catch (_) {
      try {
        await f.delete();
      } catch (_) {}
    }
  }

  static Future<void> open(BuildContext context) async {
    await purgeOld();
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const _TrashScreen()));
  }

  static Future<void> purgeOld() async {
    try {
      final t = await dir();
      final limit = DateTime.now().millisecondsSinceEpoch - keepDays * 86400000;
      await for (final e in t.list()) {
        if (e is! File) continue;
        final n = _base(e.path);
        final ms = int.tryParse(n.split('__').first) ?? 0;
        if (ms > 0 && ms < limit) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}

class _TItem {
  final File file;
  final String name;
  final int ms;
  final int size;
  _TItem(this.file, this.name, this.ms, this.size);
}

class _TrashScreen extends StatefulWidget {
  const _TrashScreen();

  @override
  State<_TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<_TrashScreen> {
  List<_TItem> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final out = <_TItem>[];
    try {
      final t = await Trash.dir();
      await for (final e in t.list()) {
        if (e is! File) continue;
        final n = Trash._base(e.path);
        final i = n.indexOf('__');
        final ms = i > 0 ? (int.tryParse(n.substring(0, i)) ?? 0) : 0;
        final name = i > 0 ? n.substring(i + 2) : n;
        out.add(_TItem(e, name, ms, await e.length()));
      }
    } catch (_) {}
    out.sort((a, b) => b.ms.compareTo(a.ms));
    if (mounted) {
      setState(() {
        _items = out;
        _loading = false;
      });
    }
  }

  String _size(int b) => b >= 1048576 ? '${(b / 1048576).toStringAsFixed(1)} MB' : '${(b / 1024).toStringAsFixed(0)} KB';

  String _left(_TItem e) {
    if (e.ms <= 0) return '';
    final days = Trash.keepDays - DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(e.ms)).inDays;
    return '$days gün sonra silinir';
  }

  Future<void> _restore(_TItem e) async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      var name = e.name;
      if (await File('${root.path}/$name').exists()) {
        final dot = name.lastIndexOf('.');
        final stem = dot > 0 ? name.substring(0, dot) : name;
        final ext = dot > 0 ? name.substring(dot) : '';
        name = '$stem (geri yüklendi)$ext';
      }
      await e.file.rename('${root.path}/$name');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Geri yüklendi: $name')));
      }
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Geri yüklenemedi: $err')));
    }
    await _load();
  }

  Future<void> _forever(_TItem e) async {
    try {
      await e.file.delete();
    } catch (_) {}
    await _load();
  }

  Future<void> _emptyAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çöp kutusu boşaltılsın mı?'),
        content: Text('${_items.length} dosya kalıcı olarak silinecek. Geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Boşalt')),
        ],
      ),
    );
    if (ok != true) return;
    for (final e in _items) {
      try {
        await e.file.delete();
      } catch (_) {}
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Çöp Kutusu', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (_items.isNotEmpty)
            TextButton(onPressed: _emptyAll, child: const Text('Boşalt')),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent(context)))
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 56, color: AppTheme.sub(context)),
                        const SizedBox(height: 10),
                        const Text('Çöp kutusu boş.\nSilinen dosyalar 30 gün burada bekler.', textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    for (final e in _items)
                      ListTile(
                        leading: Icon(Icons.insert_drive_file_rounded, color: AppTheme.sub(context)),
                        title: Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${_size(e.size)}  •  ${_left(e)}'),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => v == 'restore' ? _restore(e) : _forever(e),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'restore', child: Text('Geri yükle')),
                            PopupMenuItem(value: 'delete', child: Text('Kalıcı sil', style: TextStyle(color: Colors.red))),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}
