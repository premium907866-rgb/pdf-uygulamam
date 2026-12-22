import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart' show PdfService;
import 'tools_screen.dart' show LibraryService, TrashService;

// Geri donusum kutusu: geri yukle, kalici sil, tumunu geri yukle, kutuyu bosalt.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<File> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _stamp(File f) {
    final b = LibraryService.baseName(f.path);
    final i = b.indexOf('__');
    return i > 0 ? (int.tryParse(b.substring(0, i)) ?? 0) : 0;
  }

  Future<void> _load() async {
    final trash = await LibraryService.trashDir();
    final files = (await trash.list().toList()).whereType<File>().toList();
    files.sort((a, b) => _stamp(b).compareTo(_stamp(a)));
    if (!mounted) return;
    setState(() {
      _files = files;
      _loading = false;
    });
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  Future<void> _restoreOne(File f) async {
    final root = await PdfService.getSavedPdfsDir();
    final target = await LibraryService.uniquePath(root, TrashService.displayName(f.path));
    try {
      await f.rename(target);
    } catch (_) {
      await f.copy(target);
      await f.delete();
    }
  }

  Future<void> _restore(File f) async {
    try {
      await _restoreOne(f);
      _msg('"${TrashService.displayName(f.path)}" geri yüklendi. Ana ekranda görünür.');
    } catch (e) {
      _msg('Geri yüklenemedi: $e');
    }
    await _load();
  }

  Future<void> _restoreAll() async {
    var n = 0;
    for (final f in List<File>.of(_files)) {
      try {
        await _restoreOne(f);
        n++;
      } catch (_) {}
    }
    _msg('$n dosya geri yüklendi.');
    await _load();
  }

  Future<bool> _confirm(String title, String body, String ok) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ok)),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _deleteForever(File f) async {
    final name = TrashService.displayName(f.path);
    if (!await _confirm('Kalıcı olarak sil', '"$name" tamamen silinecek. Bu işlem geri alınamaz.', 'Sil')) return;
    try {
      await f.delete();
    } catch (e) {
      _msg('Silinemedi: $e');
    }
    await _load();
  }

  Future<void> _emptyAll() async {
    if (_files.isEmpty) return;
    if (!await _confirm('Kutuyu boşalt', '${_files.length} dosya kalıcı olarak silinecek. Geri alınamaz.', 'Boşalt')) return;
    for (final f in List<File>.of(_files)) {
      try {
        await f.delete();
      } catch (_) {}
    }
    _msg('Kutu boşaltıldı.');
    await _load();
  }

  String _date(int ms) {
    if (ms <= 0) return '';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String t(int v) => v.toString().padLeft(2, '0');
    return '${t(d.day)}.${t(d.month)}.${d.year} ${t(d.hour)}:${t(d.minute)}';
  }

  String _size(File f) {
    try {
      final n = f.lengthSync();
      if (n >= 1048576) return '${(n / 1048576).toStringAsFixed(1)} MB';
      return '${(n / 1024).toStringAsFixed(0)} KB';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Geri Dönüşüm Kutusu'),
        actions: [
          if (_files.isNotEmpty)
            IconButton(
              tooltip: 'Tümünü geri yükle',
              icon: const Icon(Icons.restore_page_outlined),
              onPressed: _restoreAll,
            ),
          if (_files.isNotEmpty)
            IconButton(
              tooltip: 'Kutuyu boşalt',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _emptyAll,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _files.isEmpty
              ? const Center(child: Text('Kutu boş.'))
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    for (final f in _files)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.picture_as_pdf, color: Colors.grey),
                          title: Text(TrashService.displayName(f.path), maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${_date(_stamp(f))}  •  ${_size(f)}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Geri yükle',
                                icon: const Icon(Icons.restore, color: Colors.greenAccent),
                                onPressed: () => _restore(f),
                              ),
                              IconButton(
                                tooltip: 'Kalıcı olarak sil',
                                icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                                onPressed: () => _deleteForever(f),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
