import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'create_hub.dart';
import 'files_screen.dart' show DocumentRow;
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
    _loadStats();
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
          if (favNames.contains(e.path) || favNames.contains(base)) favFiles.add(e);
        } else if (e is Directory && !base.startsWith('.')) {
          final fs = <File>[];
          await for (final f in e.list()) {
            if (f is File && f.path.toLowerCase().endsWith('.pdf')) {
              fs.add(f);
              if (favNames.contains(f.path) || favNames.contains(_base(f.path))) favFiles.add(f);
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

  int _libBytes = 0;

  String _homeSz(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _loadStats() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      var t = 0;
      await for (final e in root.list(recursive: true)) {
        if (e is File) t += await e.length();
      }
      if (mounted) setState(() => _libBytes = t);
    } catch (_) {}
  }

  Widget _roundAction(IconData icon) {
    return Container(
      width: 42,
      height: 42,
      decoration: const BoxDecoration(
        color: Color(0xFF16181F),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppTheme.text(context), size: 23),
    );
  }

  Widget _secHead(String t, {Widget? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(t, style: TextStyle(color: AppTheme.text(context), fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5)),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _qaTile(IconData icon, String label, Color bg, Color fg, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 7),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 2),
              child: Column(
                children: [
                  Icon(icon, color: fg, size: 32),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: AppTheme.text(context), fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showRecentAll() async {
    var list = List<RecentEntry>.of(_recent);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> refresh() async {
            await _loadRecent();
            set(() => list = List<RecentEntry>.of(_recent));
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.92,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Geçmiş (${list.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      if (list.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: const Text('Geçmişi temizle'),
                                content: const Text('Tüm geçmiş kayıtları kaldırılsın mı?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
                                  FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Temizle')),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await RecentStore.clearAll();
                              await refresh();
                            }
                          },
                          icon: const Icon(Icons.delete_sweep_rounded),
                          label: const Text('Tümünü temizle'),
                        ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? const Center(child: Text('Geçmiş boş.'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final r = list[i];
                            return ListTile(
                              leading: PdfThumb(File(r.path), width: 40, height: 54, radius: 8),
                              title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(_recentDetails(r)),
                              trailing: IconButton(
                                tooltip: 'Geçmişten kaldır',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () async {
                                  await RecentStore.remove(r.path);
                                  await refresh();
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openFile(File(r.path), r.name);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _moreHome(String v) async {
    if (v == 'open') {
      await _pickFile();
    } else if (v == 'note') {
      await CreateHub.show(context);
      widget.onDone();
    } else if (v == 'scan') {
      await _scan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    final recents = _recent.length > 4 ? _recent.sublist(0, 4) : _recent;
    final pct = (_libBytes / (500 * 1024 * 1024)).clamp(0.0, 1.0).toDouble();
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
        await _loadStats();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onFiles,
                child: _roundAction(Icons.search_rounded),
              ),
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                offset: const Offset(0, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                onSelected: _moreHome,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'open', child: Text('Dosya Aç')),
                  PopupMenuItem(value: 'note', child: Text('Yeni Not')),
                  PopupMenuItem(value: 'scan', child: Text('Tara')),
                ],
                child: _roundAction(Icons.more_horiz_rounded),
              ),
            ],
          ),
          const SizedBox(height: 28),
          _secHead(
            'Hızlı Erişim',
            trailing: InkWell(
              onTap: widget.onFiles,
              child: Row(
                children: [
                  Text('Tümünü Gör', style: TextStyle(color: txt, fontSize: 13)),
                  Icon(Icons.chevron_right, size: 18, color: txt),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _qaTile(Icons.folder_rounded, 'Dosyalar', const Color(0xFF16181F), const Color(0xFF2F7BFF), widget.onFiles),
              _qaTile(Icons.star_rounded, 'Favoriler', const Color(0xFF16181F), const Color(0xFF2F7BFF), () {
                if (_cols.isNotEmpty && _cols.first.fav) {
                  _showCol(_cols.first);
                } else {
                  widget.onFiles();
                }
              }),
              _qaTile(Icons.access_time_filled_rounded, 'Geçmiş', const Color(0xFF16181F), const Color(0xFF2F7BFF), _showRecentAll),
              _qaTile(Icons.download_rounded, 'İndirilenler', const Color(0xFF16181F), const Color(0xFF2F7BFF), _pickFile),
            ],
          ),
          const SizedBox(height: 34),
          _secHead(
            'Son Çalışmalar',
            trailing: IconButton(
              onPressed: widget.onFiles,
              icon: Icon(Icons.filter_list_rounded, color: txt),
            ),
          ),
          const SizedBox(height: 4),
          if (recents.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context))),
            )
          else
            for (var i = 0; i < recents.length; i++)
              DocumentRow(
                name: recents[i].name,
                details: _recentDetails(recents[i]),
                thumb: i == 3 ? File(recents[i].path) : null,
                onTap: () => _openFile(File(recents[i].path), recents[i].name),
                menuItems: () => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                onMenu: (v) async {
                  await RecentStore.remove(recents[i].path);
                  await _loadRecent();
                },
              ),
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.onFiles,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: const Color(0xFF16181F),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.line(context)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 66,
                    height: 66,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 62,
                          height: 62,
                          child: CircularProgressIndicator(
                            value: 1.0,
                            strokeWidth: 5,
                            backgroundColor: const Color(0xFF262A33),
                            valueColor: const AlwaysStoppedAnimation(Color(0xFF2F7BFF)),
                          ),
                        ),
                        Text(_homeSz(_libBytes), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: txt)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Depolama Alanı', style: TextStyle(fontSize: 15, color: txt, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 5),
                        Text('${_homeSz(_libBytes)} kullanılıyor', style: TextStyle(color: AppTheme.sub(context), fontSize: 13)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: txt),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _recentDetails(RecentEntry r) {
    var sz = '';
    try {
      sz = _homeSz(File(r.path).lengthSync());
    } catch (_) {}
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return sz.isEmpty ? ago : '$ago  •  $sz';
  }
}
