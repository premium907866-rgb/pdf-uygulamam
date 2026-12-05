import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'ui_kit.dart';

class _Doc {
  final File file;
  final String name;
  final int size;
  final DateTime modified;
  final String folder;
  _Doc(this.file, this.name, this.size, this.modified, this.folder);
}

String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

// Dosyalar: arama, Tümü / Favoriler / Son açılan / klasör sekmeleri, küçük resimli liste.
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<_Doc> _docs = [];
  List<_Doc> _recent = [];
  List<String> _folders = [];
  Set<String> _favs = {};
  String _q = '';
  String _tab = 'all';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<File> _favFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/favorites.json');
  }

  Future<void> _toggleFav(_Doc d) async {
    setState(() {
      if (!_favs.add(d.name)) _favs.remove(d.name);
    });
    try {
      await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final favs = <String>{};
      try {
        final ff = await _favFile();
        if (await ff.exists()) {
          final data = jsonDecode(await ff.readAsString());
          if (data is List) favs.addAll(data.whereType<String>());
        }
      } catch (_) {}
      final root = await PdfService.getSavedPdfsDir();
      final docs = <_Doc>[];
      final folders = <String>[];
      await for (final e in root.list()) {
        final base = _base(e.path);
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          final st = await e.stat();
          docs.add(_Doc(e, base, st.size, st.modified, ''));
        } else if (e is Directory && !base.startsWith('.')) {
          folders.add(base);
          await for (final f in e.list()) {
            if (f is File && f.path.toLowerCase().endsWith('.pdf')) {
              final st = await f.stat();
              docs.add(_Doc(f, _base(f.path), st.size, st.modified, base));
            }
          }
        }
      }
      docs.sort((a, b) => b.modified.compareTo(a.modified));
      folders.sort();
      final rec = <_Doc>[];
      for (final r in await RecentStore.load()) {
        rec.add(_Doc(File(r.path), r.name, r.size, DateTime.fromMillisecondsSinceEpoch(r.ms), ''));
      }
      if (mounted) {
        setState(() {
          _docs = docs;
          _recent = rec;
          _folders = folders;
          _favs = favs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(_Doc d) async {
    if (!await d.file.exists()) return;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),
    );
    await _load();
  }

  Future<void> _rename(_Doc d) async {
    final c = TextEditingController(text: d.name.replaceAll('.pdf', ''));
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeniden adlandır'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
    if (n != null && n.trim().isNotEmpty) {
      await PdfService.renameSavedPdf(d.file, n);
      await _load();
    }
  }

  Future<void> _menu(_Doc d, String v) async {
    if (v == 'open') {
      await _open(d);
    } else if (v == 'fav') {
      await _toggleFav(d);
    } else if (v == 'share') {
      final b = await d.file.readAsBytes();
      await PdfService.sharePdf(b, d.name);
    } else if (v == 'rename') {
      await _rename(d);
    } else if (v == 'delete') {
      await PdfService.deleteSavedPdf(d.file);
      await _load();
    } else if (v == 'unrecent') {
      await RecentStore.remove(d.file.path);
      await _load();
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await PdfService.saveBytesToLibrary(bytes, picked.name);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${picked.name} kütüphaneye eklendi.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Eklenemedi: $e')));
    }
  }

  Widget _row(_Doc d, bool isRecent) {
    final fav = _favs.contains(d.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
        onTap: () => _open(d),
        child: Row(
          children: [
            PdfThumb(d.file, width: 50, height: 66, radius: 10),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                  const SizedBox(height: 4),
                  Text(
                    '${fmtSize(d.size)} • ${fmtAgo(d.modified)}${d.folder.isNotEmpty ? ' • ${d.folder}' : ''}',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                  ),
                ],
              ),
            ),
            if (fav) const Icon(Icons.star_rounded, color: Color(0xFFF5B301), size: 20),
            PopupMenuButton<String>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
              icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context)),
              onSelected: (v) => _menu(d, v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Aç')),
                PopupMenuItem(value: 'fav', child: Text(fav ? 'Favorilerden çıkar' : 'Favorilere ekle')),
                const PopupMenuItem(value: 'share', child: Text('Paylaş')),
                if (!isRecent) const PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                if (!isRecent) const PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
                if (isRecent) const PopupMenuItem(value: 'unrecent', child: Text('Geçmişten kaldır')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    List<_Doc> list;
    if (_tab == 'recent') {
      list = _recent;
    } else if (_tab == 'all') {
      list = _docs;
    } else if (_tab == 'fav') {
      list = _docs.where((d) => _favs.contains(d.name)).toList();
    } else {
      list = _docs.where((d) => d.folder == _tab).toList();
    }
    if (q.isNotEmpty) list = list.where((d) => d.name.toLowerCase().contains(q)).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Row(
            children: [
              Expanded(child: Text('Dosyalar', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.text(context)))),
              Text('${_docs.length} belge', style: TextStyle(color: AppTheme.sub(context), fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'PDF içe aktar',
                onPressed: _import,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
              hintText: 'Dosyalarında ara',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
              contentPadding: EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                PillChip('Tümü', _tab == 'all', () => setState(() => _tab = 'all'), icon: Icons.grid_view_rounded),
                PillChip('Favoriler', _tab == 'fav', () => setState(() => _tab = 'fav'), icon: Icons.star_rounded),
                PillChip('Son açılan', _tab == 'recent', () => setState(() => _tab = 'recent'), icon: Icons.access_time_rounded),
                for (final f in _folders) PillChip(f, _tab == f, () => setState(() => _tab = f), icon: Icons.folder_outlined),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
          else if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 50),
              child: Column(children: [
                TintIcon(Icons.picture_as_pdf_outlined, AppTheme.accent(context), size: 64, iconSize: 32, radius: 20),
                const SizedBox(height: 14),
                Text('Burada henüz dosya yok', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                const SizedBox(height: 4),
                Text('Ana sayfadan dosya aç ya da yeni not oluştur.', style: TextStyle(color: AppTheme.sub(context))),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _import,
                  icon: const Icon(Icons.file_upload_outlined),
                  label: const Text('PDF içe aktar'),
                ),
              ]),
            )
          else
            for (final d in list) _row(d, _tab == 'recent'),
        ],
      ),
    );
  }
}
