import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'create_hub.dart';
import 'main.dart' show PdfService;
import 'open_handler.dart';
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;
import 'recent_store.dart';
import 'tools_screen.dart' show PageManagerScreen;
import 'ui_kit.dart';

class _Q {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const _Q(this.id, this.label, this.icon, this.color);
}

const List<_Q> _catalog = [
  _Q('convert', 'Dönüştür', Icons.sync_rounded, Color(0xFFEF5DA8)),
  _Q('merge', 'Birleştir', Icons.call_merge_rounded, Color(0xFF2F6FE6)),
  _Q('compress', 'Sıkıştır', Icons.compress_rounded, Color(0xFF22A06B)),
  _Q('edit', 'Düzenle', Icons.edit_rounded, Color(0xFFF08A24)),
  _Q('addpage', 'Sayfa Ekle', Icons.add_circle_outline_rounded, Color(0xFFF5B301)),
  _Q('delpage', 'Sayfa Sil', Icons.delete_outline_rounded, Color(0xFFE5484D)),
  _Q('last', 'Son Dosya', Icons.history_rounded, Color(0xFF6D4AFF)),
];
const List<String> _defaults = ['convert', 'merge', 'compress', 'edit', 'addpage', 'delpage'];

_Q? _byId(String id) {
  for (final q in _catalog) {
    if (q.id == id) return q;
  }
  return null;
}

// Ana sayfa: selam, arama, 3 buyuk kisayol, hizli araclar (uzun basinca degisir), son dosyalar.
class HomeDash extends StatefulWidget {
  final VoidCallback onTools;
  final VoidCallback onFiles;
  final VoidCallback onSettings;
  final VoidCallback onDone;
  const HomeDash({
    super.key,
    required this.onTools,
    required this.onFiles,
    required this.onSettings,
    required this.onDone,
  });

  @override
  State<HomeDash> createState() => _HomeDashState();
}

class _HomeDashState extends State<HomeDash> {
  final ImagePicker _imagePicker = ImagePicker();
  List<String> _ids = List<String>.of(_defaults);
  List<RecentEntry> _recent = [];

  @override
  void initState() {
    super.initState();
    _loadIds();
    _loadRecent();
  }

  Future<File> _cfg() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/home_quick.json');
  }

  Future<void> _loadIds() async {
    try {
      final f = await _cfg();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List) {
          final ids = data.whereType<String>().where((e) => _byId(e) != null).toList();
          if (ids.length == 6 && mounted) setState(() => _ids = ids);
        }
      }
    } catch (_) {}
  }

  Future<void> _saveIds() async {
    try {
      await (await _cfg()).writeAsString(jsonEncode(_ids));
    } catch (_) {}
  }

  Future<void> _loadRecent() async {
    try {
      final r = await RecentStore.load();
      if (mounted) setState(() => _recent = r);
    } catch (_) {}
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<T?> _busy<T>(Future<T> Function() job) async {
    if (!mounted) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(canPop: false, child: Center(child: CircularProgressIndicator())),
    );
    try {
      return await job();
    } catch (e) {
      _msg('Hata: $e');
      return null;
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'txt'],
    );
    if (picked == null || !mounted) return;
    final String name = picked.name;
    final path = picked.path;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      if (!mounted) return;
      if (name.toLowerCase().endsWith('.pdf')) {
        final f = await RecentStore.adopt(File(path), name);
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: name, displayFile: f)),
        );
      } else {
        await OpenHandler.open(context, path, name);
      }
    } else {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await OpenHandler.openBytes(context, bytes, name);
    }
    widget.onDone();
  }

  Future<({String name, Uint8List bytes})?> _pickPdf() async {
    final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final String name = picked.name;
    return (name: name, bytes: bytes);
  }

  Future<void> _openViewer(Uint8List bytes, String title, File? file) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: title, sourceFile: file, displayFile: file),
      ),
    );
    widget.onDone();
  }

  Future<void> _scan() async {
    final photo = await _imagePicker.pickImage(source: ImageSource.camera, imageQuality: 92);
    if (photo == null) return;
    final res = await _busy(() async {
      final img = await photo.readAsBytes();
      final pdf = await PdfService.imagesToPdf([img]);
      final name = 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final saved = await PdfService.saveBytesToLibrary(pdf, name);
      return (bytes: pdf, name: name, file: saved);
    });
    if (res == null) return;
    await _openViewer(res.bytes, res.name, res.file);
  }

  Future<void> _merge() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (files.length < 2) {
      if (files.isNotEmpty) _msg('Birleştirmek için en az 2 PDF seçin.');
      return;
    }
    final res = await _busy(() async {
      final list = <Uint8List>[];
      for (final f in files) {
        list.add(await f.readAsBytes());
      }
      final merged = await ProViewerOps.merge(list);
      final name = 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final saved = await PdfService.saveBytesToLibrary(merged, name);
      return (bytes: merged, name: name, file: saved);
    });
    if (res == null) return;
    _msg('${files.length} PDF birleştirildi.');
    await _openViewer(res.bytes, res.name, res.file);
  }

  Future<void> _compress() async {
    final p = await _pickPdf();
    if (p == null) return;
    final res = await _busy(() async {
      final comp = await ProViewerOps.compress(p.bytes, null);
      final name = 'Sikistirilmis_${p.name}';
      final saved = await PdfService.saveBytesToLibrary(comp, name);
      return (bytes: comp, name: name, file: saved);
    });
    if (res == null) return;
    _msg('Boyut: ${(p.bytes.length / 1024).toStringAsFixed(1)} KB → ${(res.bytes.length / 1024).toStringAsFixed(1)} KB');
    await _openViewer(res.bytes, res.name, res.file);
  }

  Future<void> _edit() async {
    final p = await _pickPdf();
    if (p == null) return;
    await _openViewer(p.bytes, p.name, null);
  }

  Future<void> _addPage() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ProPageOrganizerScreen(bytes: p.bytes, name: p.name)));
    widget.onDone();
  }

  Future<void> _delPage() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PageManagerScreen(bytes: p.bytes, name: p.name)));
    widget.onDone();
  }

  Future<void> _openRecent(RecentEntry r) async {
    final f = File(r.path);
    if (!await f.exists()) {
      _msg('Dosya bulunamadı.');
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: r.name, sourceFile: f, displayFile: f)),
    );
    widget.onDone();
  }

  void _run(String id) {
    switch (id) {
      case 'convert':
        widget.onTools();
      case 'merge':
        _merge();
      case 'compress':
        _compress();
      case 'edit':
        _edit();
      case 'addpage':
        _addPage();
      case 'delpage':
        _delPage();
      case 'last':
        if (_recent.isEmpty) {
          _msg('Henüz son dosya yok.');
        } else {
          _openRecent(_recent.first);
        }
    }
  }

  Future<void> _customize(int slot) async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Bu kutuyu değiştir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            for (final q in _catalog)
              ListTile(
                leading: TintIcon(q.icon, q.color, size: 40, iconSize: 20, radius: 12),
                title: Text(q.label),
                trailing: _ids.contains(q.id) ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(ctx, q.id),
              ),
          ],
        ),
      ),
    );
    if (pick == null) return;
    final next = List<String>.of(_ids);
    final at = next.indexOf(pick);
    if (at >= 0) {
      next[at] = next[slot];
    }
    next[slot] = pick;
    setState(() => _ids = next);
    await _saveIds();
  }

  Widget _bigTile(IconData icon, String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: SoftCard(
          radius: 22,
          padding: const EdgeInsets.symmetric(vertical: 16),
          onTap: onTap,
          child: Column(
            children: [
              TintIcon(icon, color, size: 52, iconSize: 27, radius: 17),
              const SizedBox(height: 10),
              Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quick(int slot) {
    final q = _byId(_ids[slot])!;
    return SoftCard(
      radius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () => _run(q.id),
      onLongPress: () => _customize(slot),
      child: Row(
        children: [
          TintIcon(q.icon, q.color, size: 38, iconSize: 20, radius: 12),
          const SizedBox(width: 10),
          Expanded(
            child: Text(q.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.sub(context)),
        ],
      ),
    );
  }

  Widget _recentCard(RecentEntry r, int i) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 138,
        child: SoftCard(
          radius: 22,
          padding: const EdgeInsets.all(8),
          onTap: () => _openRecent(r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PdfThumb(File(r.path), width: double.infinity, height: 118, radius: 14),
              const SizedBox(height: 8),
              Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              const SizedBox(height: 2),
              Text(fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms)), style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'Günaydın' : (h < 18 ? 'Merhaba' : 'İyi akşamlar');
    return RefreshIndicator(
      onRefresh: _loadRecent,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(greet, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
                    Text('PDF Master', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  AppSettingsToggle.toggle(context);
                },
                icon: Icon(AppTheme.isDark(context) ? Icons.light_mode_rounded : Icons.dark_mode_rounded, color: accent),
              ),
              IconButton(onPressed: widget.onSettings, icon: Icon(Icons.settings_rounded, color: accent)),
            ],
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: widget.onFiles,
            child: AbsorbPointer(
              child: TextField(
                readOnly: true,
                decoration: InputDecoration(
                  hintText: 'Dosyalarında ara',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _bigTile(Icons.folder_open_rounded, 'PDF Aç', const Color(0xFFE5484D), _pickFile),
              _bigTile(Icons.edit_note_rounded, 'Yeni Not', accent, () async {
                await CreateHub.show(context);
                widget.onDone();
              }),
              _bigTile(Icons.document_scanner_outlined, 'Tara', const Color(0xFF22A06B), _scan),
            ],
          ),
          const SizedBox(height: 22),
          SectionHeader('Hızlı Araçlar', Icons.bolt_rounded, action: 'Tümü', onAction: widget.onTools),
          const SizedBox(height: 4),
          Text('Değiştirmek için kutuya uzun bas.', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 3.0,
            children: [for (var i = 0; i < 6; i++) _quick(i)],
          ),
          const SizedBox(height: 22),
          SectionHeader('Son Kullanılanlar', Icons.access_time_rounded, action: 'Dosyalar', onAction: widget.onFiles),
          const SizedBox(height: 12),
          if (_recent.isEmpty)
            SoftCard(
              child: Row(children: [
                TintIcon(Icons.picture_as_pdf_outlined, accent),
                const SizedBox(width: 12),
                Expanded(child: Text('Henüz dosya açmadın. „PDF Aç” ile başla.', style: TextStyle(color: AppTheme.sub(context)))),
              ]),
            )
          else
            SizedBox(
              height: 192,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _recent.length > 10 ? 10 : _recent.length,
                itemBuilder: (_, i) => _recentCard(_recent[i], i),
              ),
            ),
        ],
      ),
    );
  }
}

class AppSettingsToggle {
  static void toggle(BuildContext context) {
    final dark = AppTheme.isDark(context);
    _set(dark ? 1 : 2);
  }

  static void _set(int v) {
    // ignore: invalid_use_of_visible_for_testing_member
    AppSettingsHolder.set(v);
  }
}
