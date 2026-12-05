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

class _Col {
  final String name;
  final bool fav;
  final List<File> files;
  _Col(this.name, this.fav, this.files);
}

String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

// Ana sayfa: hero, Dosya Aç / Yeni Not / Tara kartı, son çalışmalar, hızlı araçlar, koleksiyonlar.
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
  List<_Col> _cols = [];

  @override
  void initState() {
    super.initState();
    _loadIds();
    _loadRecent();
    _loadCols();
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

  Future<void> _loadCols() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      final docs = await getApplicationDocumentsDirectory();
      final favNames = <String>{};
      final ff = File('${docs.path}/favorites.json');
      if (await ff.exists()) {
        final data = jsonDecode(await ff.readAsString());
        if (data is List) favNames.addAll(data.whereType<String>());
      }
      final favFiles = <File>[];
      final cols = <_Col>[];
      await for (final e in root.list()) {
        final base = _base(e.path);
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          if (favNames.contains(base)) favFiles.add(e);
        } else if (e is Directory && !base.startsWith('.')) {
          final fs = <File>[];
          await for (final f in e.list()) {
            if (f is File && f.path.toLowerCase().endsWith('.pdf')) {
              fs.add(f);
              if (favNames.contains(_base(f.path))) favFiles.add(f);
            }
          }
          cols.add(_Col(base, false, fs));
        }
      }
      cols.sort((a, b) => a.name.compareTo(b.name));
      cols.insert(0, _Col('Favoriler', true, favFiles));
      if (mounted) setState(() => _cols = cols);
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

  Future<void> _openFile(File f, String name) async {
    if (!await f.exists()) {
      _msg('Dosya bulunamadı.');
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: name, sourceFile: f, displayFile: f)),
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
          _openFile(File(_recent.first.path), _recent.first.name);
        }
    }
  }

  Future<void> _customize(int slot) async {
    final pick = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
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

  Future<void> _showCol(_Col c) async {
    await showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text('${c.name} (${c.files.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              if (c.files.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Text(c.fav ? 'Dosyalar ekranında bir dosyanın ⋮ menüsünden favorilere ekleyebilirsin.' : 'Bu koleksiyon boş.'),
                )
              else
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final f in c.files)
                        ListTile(
                          leading: PdfThumb(f, width: 38, height: 50, radius: 8),
                          title: Text(_base(f.path), maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () {
                            Navigator.pop(ctx);
                            _openFile(f, _base(f.path));
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _newCol() async {
    final c = TextEditingController();
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeni koleksiyon'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Ad')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Oluştur')),
        ],
      ),
    );
    if (n == null) return;
    final clean = n.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    if (clean.isEmpty) return;
    try {
      final root = await PdfService.getSavedPdfsDir();
      await Directory('${root.path}/$clean').create(recursive: true);
      await _loadCols();
    } catch (e) {
      _msg('Oluşturulamadı: $e');
    }
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.card(context),
            border: Border.all(color: AppTheme.line(context)),
          ),
          child: Icon(icon, size: 20, color: AppTheme.accent(context)),
        ),
      ),
    );
  }

  Widget _paper(BuildContext c, double w, double h, Color bar) {
    return Container(
      width: w,
      height: h,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: AppTheme.isDark(c) ? const Color(0xFF2C2757) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        boxShadow: const [BoxShadow(color: Color(0x40402E96), blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 4, width: w * 0.5, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(3))),
          const SizedBox(height: 6),
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Container(height: 3, width: i == 3 ? w * 0.4 : double.infinity, decoration: BoxDecoration(color: AppTheme.line(c), borderRadius: BorderRadius.circular(3))),
            ),
        ],
      ),
    );
  }

  Widget _art(BuildContext context) {
    return Float(child: SizedBox(
      width: 128,
      height: 128,
      child: Stack(
        children: [
          Positioned(left: 4, top: 30, child: Transform.rotate(angle: -0.16, child: _paper(context, 64, 84, const Color(0xFFB69CFF)))),
          Positioned(left: 36, top: 8, child: Transform.rotate(angle: 0.12, child: _paper(context, 68, 90, const Color(0xFFF5B301)))),
          Positioned(
            right: 8,
            top: 14,
            child: Transform.rotate(
              angle: 0.5,
              child: Container(
                width: 10,
                height: 78,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF8266FF), Color(0xFF3D2AA8), Color(0xFF1C1440)]),
                ),
              ),
            ),
          ),
        ],
      ),
    ));
  }

  Widget _hero(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final accent = AppTheme.accent(context);
    return SoftCard(
      radius: 30,
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark ? const [Color(0xFF2A2366), Color(0xFF1A1733)] : const [Color(0xFFE6DEFF), Color(0xFFF7F4FF)],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PDF dünyasını', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.15, color: AppTheme.text(context))),
                Text('keşfetmenin', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.15, color: AppTheme.text(context))),
                Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Text('en kolay yolu', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, height: 1.2, color: accent)),
                    ),
                    Positioned(left: 0, bottom: 0, width: 120, child: SketchUnderline(accent)),
                  ],
                ),
              ],
            ),
          ),
          _art(context),
        ],
      ),
    );
  }

  Widget _action(IconData icon, Color color, String t, String s, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              TintIcon(icon, color, size: 48, iconSize: 25, radius: 16),
              const SizedBox(height: 8),
              Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 56, color: AppTheme.line(context));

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

  Widget _recentCard(RecentEntry r) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 138,
        child: SoftCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(8, 8, 2, 4),
          onTap: () => _openFile(File(r.path), r.name),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PdfThumb(File(r.path), width: double.infinity, height: 112, radius: 14),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                        Text(fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms)), style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert_rounded, size: 18, color: AppTheme.sub(context)),
                    onSelected: (v) async {
                      if (v == 'rm') {
                        await RecentStore.remove(r.path);
                        await _loadRecent();
                      }
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colCard(_Col c, int i) {
    final color = c.fav ? const Color(0xFFF5B301) : Tones.of(i);
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: SizedBox(
        width: 112,
        child: SoftCard(
          radius: 20,
          padding: const EdgeInsets.all(12),
          onTap: () => _showCol(c),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TintIcon(c.fav ? Icons.star_rounded : Icons.folder_rounded, color, size: 38, iconSize: 21, radius: 12),
              const SizedBox(height: 8),
              Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              Text('${c.files.length} dosya', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final dark = AppTheme.isDark(context);
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(colors: AppTheme.accentGradient(context)),
                ),
                child: Icon(Icons.edit_rounded, color: AppTheme.onAccent(context), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PDF Master', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.1, color: AppTheme.text(context))),
                    Text('Tüm PDF işlemleri', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.sub(context))),
                  ],
                ),
              ),
              _circleBtn(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, () => AppSettingsHolder.set(dark ? 1 : 2)),
              _circleBtn(Icons.settings_rounded, widget.onSettings),
            ],
          ),
          const SizedBox(height: 14),
          _hero(context),
          const SizedBox(height: 14),
          SoftCard(
            radius: 26,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Row(
              children: [
                _action(Icons.folder_open_rounded, const Color(0xFF3E63DD), 'Dosya Aç', 'PDF\'inizi açın', _pickFile),
                _divider(),
                _action(Icons.add_rounded, accent, 'Yeni Not', 'Not oluşturun', () async {
                  await CreateHub.show(context);
                  widget.onDone();
                }),
                _divider(),
                _action(Icons.document_scanner_outlined, const Color(0xFF22A06B), 'Tara', 'Belge tarayın', _scan),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SectionHeader('Son Çalışmalar', Icons.access_time_rounded, action: 'Tümünü Gör', onAction: widget.onFiles),
          const SizedBox(height: 12),
          if (_recent.isEmpty)
            SoftCard(
              child: Row(children: [
                TintIcon(Icons.picture_as_pdf_outlined, accent),
                const SizedBox(width: 12),
                Expanded(child: Text('Henüz dosya açmadın. „Dosya Aç“ ile başla.', style: TextStyle(color: AppTheme.sub(context)))),
              ]),
            )
          else
            SizedBox(
              height: 196,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _recent.length > 10 ? 10 : _recent.length,
                itemBuilder: (_, i) => _recentCard(_recent[i]),
              ),
            ),
          const SizedBox(height: 22),
          SectionHeader('Hızlı Araçlar', Icons.bolt_rounded, action: 'Tümünü Gör', onAction: widget.onTools),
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
          SectionHeader('Koleksiyonlar', Icons.collections_bookmark_outlined, action: 'Dosyalar', onAction: widget.onFiles),
          const SizedBox(height: 12),
          SizedBox(
            height: 110,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < _cols.length; i++) _colCard(_cols[i], i),
                SizedBox(
                  width: 112,
                  child: SoftCard(
                    radius: 20,
                    onTap: _newCol,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_rounded, color: accent, size: 28),
                        const SizedBox(height: 4),
                        Text('Yeni Koleksiyon', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.text2(context))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
