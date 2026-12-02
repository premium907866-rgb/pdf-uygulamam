import 'dart:io';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'tools_screen.dart' show LibraryService, TrashService;
import 'ui_kit.dart';

class _Doc {
  final File file;
  final String name;
  final int size;
  final DateTime modified;
  final String folder;
  _Doc(this.file, this.name, this.size, this.modified, this.folder);
}

// Dosyalar: arama, klasor/son acilan sekmeleri, kucuk resimli liste, uzun basinca islemler.
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<_Doc> _docs = [];
  List<_Doc> _recent = [];
  List<String> _folders = [];
  String _q = '';
  String _tab = 'all';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      final docs = <_Doc>[];
      final folders = <String>[];
      await for (final e in root.list()) {
        final base = LibraryService.baseName(e.path);
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          final st = await e.stat();
          docs.add(_Doc(e, base, st.size, st.modified, ''));
        } else if (e is Directory && !base.startsWith('.')) {
          folders.add(base);
          await for (final f in e.list()) {
            if (f is File && f.path.toLowerCase().endsWith('.pdf')) {
              final st = await f.stat();
              docs.add(_Doc(f, LibraryService.baseName(f.path), st.size, st.modified, base));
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

  Future<String?> _ask(String title, String label, {String initial = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Tamam')),
        ],
      ),
    );
  }

  Future<void> _newFolder() async {
    final n = await _ask('Yeni klasör', 'Klasör adı');
    if (n == null || n.trim().isEmpty) return;
    final root = await PdfService.getSavedPdfsDir();
    await LibraryService.createFolder(root, n);
    await _load();
  }

  Future<void> _move(_Doc d) async {
    final root = await PdfService.getSavedPdfsDir();
    final dirs = await LibraryService.listAllFolders();
    if (!mounted) return;
    final pick = await showModalBottomSheet<Directory>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(padding: EdgeInsets.all(16), child: Text('Klasöre taşı', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            ListTile(leading: const Icon(Icons.home_outlined), title: const Text('Ana kütüphane'), onTap: () => Navigator.pop(ctx, root)),
            for (final x in dirs)
              ListTile(leading: const Icon(Icons.folder_outlined), title: Text(LibraryService.baseName(x.path)), onTap: () => Navigator.pop(ctx, x)),
          ],
        ),
      ),
    );
    if (pick == null) return;
    await LibraryService.moveFile(d.file, pick);
    await _load();
  }

  Future<void> _menu(_Doc d, String v) async {
    if (v == 'open') {
      await _open(d);
    } else if (v == 'share') {
      final b = await d.file.readAsBytes();
      await PdfService.sharePdf(b, d.name);
    } else if (v == 'rename') {
      final n = await _ask('Yeniden adlandır', 'Yeni ad', initial: d.name.replaceAll('.pdf', ''));
      if (n != null && n.trim().isNotEmpty) {
        await PdfService.renameSavedPdf(d.file, n);
        await _load();
      }
    } else if (v == 'move') {
      await _move(d);
    } else if (v == 'trash') {
      await TrashService.moveToTrash(d.file);
      await _load();
    } else if (v == 'unrecent') {
      await RecentStore.remove(d.file.path);
      await _load();
    }
  }

  Widget _row(_Doc d, bool isRecent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        radius: 20,
        padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
        onTap: () => _open(d),
        onLongPress: () => _menu(d, 'rename'),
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
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context)),
              onSelected: (v) => _menu(d, v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'open', child: Text('Aç')),
                const PopupMenuItem(value: 'share', child: Text('Paylaş')),
                if (!isRecent) const PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                if (!isRecent) const PopupMenuItem(value: 'move', child: Text('Klasöre taşı')),
                if (!isRecent) const PopupMenuItem(value: 'trash', child: Text('Çöpe at', style: TextStyle(color: Colors.red))),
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
                PillChip('Son açılan', _tab == 'recent', () => setState(() => _tab = 'recent'), icon: Icons.access_time_rounded),
                for (final f in _folders) PillChip(f, _tab == f, () => setState(() => _tab = f), icon: Icons.folder_outlined),
                PillChip('Yeni klasör', false, _newFolder, icon: Icons.create_new_folder_outlined),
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
                Text('Alttaki + düğmesiyle oluştur ya da dosya aç.', style: TextStyle(color: AppTheme.sub(context))),
              ]),
            )
          else
            for (final d in list) _row(d, _tab == 'recent'),
        ],
      ),
    );
  }
}
