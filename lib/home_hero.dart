import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'create_hub.dart';
import 'main.dart' show PdfService;
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'open_handler.dart';
import 'paper_tool.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'quick_store.dart';
import 'recent_store.dart';
import 'settings_page.dart';
import 'tool_registry.dart';
import 'tools_screen.dart' show LibraryService, TrashScreen;
import 'ui_kit.dart' show PdfThumb, fmtAgo;

class _Col {
  final String name;
  final bool fav;
  final List<File> files;
  _Col(this.name, this.fav, this.files);
}

String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

String _ext(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

// Defter olarak oluşturulan dosyalar "Defter_..." adıyla kaydedilir.
bool _isNb(String name) => name.startsWith('Defter_') || name.startsWith('Defter ');

const List<String> _quickDefault = ['newfolder', 'newnb', 'upload', 'scan', 'note'];

// Defter görünümü: sol kenarda spiral cilt.
class _Spine extends StatelessWidget {
  final double width;
  const _Spine({this.width = 16});

  @override
  Widget build(BuildContext context) {
    final n = width < 12 ? 6 : 8;
    return Container(
      width: width,
      color: AppTheme.purple,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < n; i++)
            Container(
              width: width * 0.42,
              height: width * 0.42,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            ),
        ],
      ),
    );
  }
}

// Ana sayfa (Paperline): başlık, arama, son açılanlar, hızlı işlemler, kütüphane.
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
  List<RecentEntry> _recent = [];
  List<_Col> _cols = [];
  int _pdfCount = 0;
  int _trashCount = 0;
  List<File> _nbFiles = [];
  List<String> _quick = List<String>.of(_quickDefault);

  @override
  void initState() {
    super.initState();
    _loadRecent();
    _loadCols();
    _loadQuick();
    _loadOrder();
  }

  Future<void> _loadQuick() async {
    final s = await QuickStore.load('home');
    if (s != null && s.length == 5 && mounted) setState(() => _quick = s);
  }

  // Hazır işlemler + kayıtlı araçlar.
  Map<String, (IconData, String, VoidCallback)> _builtins() => {
        'newfolder': (Icons.create_new_folder_outlined, 'Yeni Klasör', _newFolder),
        'newnb': (
          Icons.menu_book_outlined,
          'Yeni Defter',
          () async {
            await PaperTool.run(context);
            widget.onDone();
          }
        ),
        'upload': (Icons.picture_as_pdf_outlined, 'PDF Yükle', _pickFile),
        'scan': (
          Icons.photo_camera_outlined,
          'Tara',
          () async {
            await CreateHub.scan(context);
            widget.onDone();
          }
        ),
        'note': (
          Icons.edit_outlined,
          'Hızlı Not',
          () async {
            await CreateHub.quickNote(context);
            widget.onDone();
          }
        ),
      };

  (IconData, String, VoidCallback) _resolve(String id) {
    final b = _builtins()[id];
    if (b != null) return b;
    if (id.startsWith('t:')) {
      final label = id.substring(2);
      final t = ToolRegistry.items[label];
      if (t != null) return (t.icon, t.label, t.onTap);
      return (Icons.apps_rounded, label, () => _msg('Araç henüz hazır değil, Araçlar sekmesini bir kez aç.'));
    }
    return _builtins()['newfolder']!;
  }

  Future<void> _editSlot(int i) async {
    final opts = <QuickOption>[];
    _builtins().forEach((k, v) => opts.add((k, v.$1, v.$2)));
    final tools = ToolRegistry.items.values.toList()..sort((a, b) => a.label.compareTo(b.label));
    final seen = <String>{};
    for (final t in tools) {
      if (seen.add(t.label)) opts.add(('t:${t.label}', t.icon, t.label));
    }
    final pick = await pickQuick(context, opts, _quick[i]);
    if (pick == null || !mounted) return;
    final next = List<String>.of(_quick);
    final dup = next.indexOf(pick);
    if (dup >= 0) next[dup] = next[i];
    next[i] = pick;
    setState(() => _quick = next);
    await QuickStore.save('home', next);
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
      var pdfs = 0;
      final nbs = <File>[];
      await for (final e in root.list()) {
        final base = _base(e.path);
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          pdfs++;
          if (favNames.contains(e.path) || favNames.contains(base)) favFiles.add(e);
          if (_isNb(base)) nbs.add(e);
        } else if (e is Directory && !base.startsWith('.')) {
          final fs = <File>[];
          await for (final f in e.list()) {
            if (f is File && f.path.toLowerCase().endsWith('.pdf')) {
              fs.add(f);
              pdfs++;
              if (favNames.contains(f.path) || favNames.contains(_base(f.path))) favFiles.add(f);
              if (_isNb(_base(f.path))) nbs.add(f);
            }
          }
          cols.add(_Col(base, false, fs));
        }
      }
      cols.sort((a, b) => a.name.compareTo(b.name));
      cols.insert(0, _Col('Favoriler', true, favFiles));
      var trash = 0;
      try {
        final td = await LibraryService.trashDir();
        await for (final e in td.list()) {
          if (e is File) trash++;
        }
      } catch (_) {}
      if (mounted) {
        setState(() {
          _cols = cols;
          _pdfCount = pdfs;
          _trashCount = trash;
          _nbFiles = nbs;
        });
      }
    } catch (_) {}
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'pptx', 'txt'],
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

  Future<void> _openRecent(RecentEntry r) async {
    final f = File(r.path);
    if (!await f.exists()) {
      _msg('Dosya bulunamadı.');
      return;
    }
    if (!mounted) return;
    if (_ext(r.name) == 'pdf') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _isNb(r.name) ? BigPdfViewerScreen(file: f, title: r.name) : ProPdfViewerScreen(title: r.name, sourceFile: f, displayFile: f)),
      );
    } else {
      await OpenHandler.open(context, f.path, r.name);
    }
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
      MaterialPageRoute(builder: (_) => _isNb(name) ? BigPdfViewerScreen(file: f, title: name) : ProPdfViewerScreen(title: name, sourceFile: f, displayFile: f)),
    );
    widget.onDone();
  }

  Future<void> _newFolder() async {
    final c = TextEditingController();
    final n = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeni klasör'),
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
      _msg('Klasör oluşturuldu.');
    } catch (e) {
      _msg('Oluşturulamadı: $e');
    }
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
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Text('Dosyalar ekranında bir dosyanın ⋮ menüsünden favorilere ekleyebilirsin.'),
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

  Widget _leadThumb(RecentEntry r) {
    if (_ext(r.name) != 'pdf') return _kindBox(r.name, 40, 54);
    final th = PdfThumb(File(r.path), width: 40, height: 54, radius: 8);
    if (!_isNb(r.name)) return th;
    return SizedBox(
      width: 40,
      height: 54,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            Positioned.fill(child: th),
            const Positioned(left: 0, top: 0, bottom: 0, child: _Spine(width: 10)),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Geçmişten kaldır'),
        content: const Text('Dosya silinmez, yalnızca son dosyalar listesinden kalkar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaldır')),
        ],
      ),
    );
    return ok == true;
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
                        child: Text('Son Kullanılanlar (${list.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
                              leading: _leadThumb(r),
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
                                _openRecent(r);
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

  Color _kindColor(String name) {
    if (_isNb(name)) return AppTheme.purple;
    switch (_ext(name)) {
      case 'pdf':
        return AppTheme.red;
      case 'docx':
      case 'doc':
        return const Color(0xFF2B6CD9);
      case 'xlsx':
      case 'xls':
        return const Color(0xFF1E8E4E);
      case 'pptx':
        return const Color(0xFFE0652B);
      default:
        return AppTheme.sub(context);
    }
  }

  IconData _kindIcon(String name) {
    if (_isNb(name)) return Icons.menu_book_rounded;
    switch (_ext(name)) {
      case 'pdf':
        return Icons.picture_as_pdf_rounded;
      case 'docx':
      case 'doc':
        return Icons.description_rounded;
      case 'xlsx':
      case 'xls':
        return Icons.table_chart_rounded;
      case 'pptx':
        return Icons.slideshow_rounded;
      default:
        return Icons.insert_drive_file_rounded;
    }
  }

  Widget _kindBox(String name, double w, double h) {
    final c = _kindColor(name);
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(9)),
      child: Icon(_kindIcon(name), color: c, size: w * 0.58),
    );
  }

  Widget _heading(String t, {String? action, VoidCallback? onAction}) {
    final sub = AppTheme.sub(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(t, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                children: [
                  Text(action, style: TextStyle(color: sub, fontSize: 13)),
                  Icon(Icons.chevron_right_rounded, color: sub, size: 20),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _recentCard(RecentEntry r) {
    final isPdf = _ext(r.name) == 'pdf';
    final nb = _isNb(r.name);
    final label = nb ? 'DEFTER' : _ext(r.name).toUpperCase();
    final badge = _kindColor(r.name);
    final shownName = nb && r.name.toLowerCase().endsWith('.pdf') ? r.name.substring(0, r.name.length - 4) : r.name;
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => _openRecent(r),
            child: Container(
              height: 142,
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(nb ? 12 : 15),
                border: Border.all(color: AppTheme.line(context)),
                boxShadow: AppTheme.isDark(context) ? null : const [BoxShadow(color: Color(0x0F17254A), blurRadius: 10, offset: Offset(0, 3))],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: isPdf
                        ? PdfThumb(File(r.path), radius: 0)
                        : Center(child: Icon(_kindIcon(r.name), color: badge, size: 46)),
                  ),
                  if (nb) const Positioned(left: 0, top: 0, bottom: 0, child: _Spine(width: 18)),
                  if (label.isNotEmpty)
                    Positioned(
                      left: nb ? 24 : 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(color: badge, borderRadius: BorderRadius.circular(6)),
                        child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        icon: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(color: AppTheme.card(context).withValues(alpha: 0.9), shape: BoxShape.circle),
                          child: Icon(Icons.more_vert_rounded, size: 16, color: AppTheme.text(context)),
                        ),
                        onSelected: (v) async {
                          if (!await _confirmRemove()) return;
                          await RecentStore.remove(r.path);
                          await _loadRecent();
                        },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(shownName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
          const SizedBox(height: 2),
          Text(fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms)), style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
        ],
      ),
    );
  }

  Widget _qa(IconData icon, String label, VoidCallback onTap, VoidCallback onLong, Color c) {
    final tint = Color.alphaBlend(c.withValues(alpha: AppTheme.isDark(context) ? 0.22 : 0.11), AppTheme.bg(context));
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLong,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: c, size: 23),
              ),
              const SizedBox(height: 7),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.text(context))),
            ],
          ),
        ),
      ),
    );
  }

  Widget _libRow(String title, String sub, IconData icon, Color color, VoidCallback onTap, {bool divider = true}) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              children: [
                Icon(icon, color: color, size: 30),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                      const SizedBox(height: 2),
                      Text(sub, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
              ],
            ),
          ),
        ),
        if (divider) Divider(height: 1, color: AppTheme.line(context)),
      ],
    );
  }

  // Bölüm sırası (Özelleştir ile değişir): tools, recent, fav.
  List<String> _order = ['tools', 'recent', 'fav'];

  Future<File> _orderFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/home_order.json');
  }

  Future<void> _loadOrder() async {
    try {
      final f = await _orderFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return;
      const all = ['tools', 'recent', 'fav'];
      final l = data.whereType<String>().where((e) => all.contains(e)).toSet().toList();
      for (final k in all) {
        if (!l.contains(k)) l.add(k);
      }
      if (mounted) setState(() => _order = l);
    } catch (_) {}
  }

  Future<void> _saveOrder() async {
    try {
      await (await _orderFile()).writeAsString(jsonEncode(_order));
    } catch (_) {}
  }

  Future<void> _customize() async {
    var list = List<String>.of(_order);
    const names = {'tools': 'Sizin için araçlar', 'recent': 'Son dosyalar', 'fav': 'Favoriler'};
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Ana sayfayı özelleştir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Bölümleri sürükleyerek sırala.'),
              ),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                onReorder: (a, b) {
                  var to = b;
                  if (to > a) to -= 1;
                  set(() {
                    final x = list.removeAt(a);
                    list.insert(to, x);
                  });
                  setState(() => _order = List<String>.of(list));
                  _saveOrder();
                },
                children: [
                  for (final k in list)
                    ListTile(
                      key: ValueKey(k),
                      leading: const Icon(Icons.drag_handle_rounded),
                      title: Text(names[k] ?? k),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          backgroundColor: AppTheme.bg(c),
          appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, toolbarHeight: 44),
          body: const SettingsPage(),
        ),
      ),
    );
  }

  Widget _favCard(File f) {
    final name = _base(f.path);
    final nb = _isNb(name);
    final shown = name.toLowerCase().endsWith('.pdf') ? name.substring(0, name.length - 4) : name;
    String ago = '';
    try {
      ago = fmtAgo(f.lastModifiedSync());
    } catch (_) {}
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => _openFile(f, name),
            child: Container(
              height: 142,
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(nb ? 12 : 15),
                border: Border.all(color: AppTheme.line(context)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(child: PdfThumb(f, radius: 0)),
                  if (nb) const Positioned(left: 0, top: 0, bottom: 0, child: _Spine(width: 18)),
                  const Positioned(right: 6, top: 6, child: Icon(Icons.star_rounded, color: AppTheme.amber, size: 20)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
          const SizedBox(height: 2),
          Text(ago, style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
        ],
      ),
    );
  }

  List<Widget> _sectionTools(Color txt) {
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
        decoration: const BoxDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: txt)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('değiştirmek için basılı tut', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _quick.length; i++)
                  Builder(builder: (_) {
                    final o = _resolve(_quick[i]);
                    return _qa(o.$1, o.$2, o.$3, () => _editSlot(i), const [Color(0xFF3864EF), Color(0xFF8952D8), Color(0xFFDF414E), Color(0xFF009E87), Color(0xFFD17C0C)][i % 5]);
                  }),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _sectionRecent() {
    final recents = _recent.length > 6 ? _recent.sublist(0, 6) : _recent;
    return [
      if (recents.isNotEmpty) ...[
        _heading('Kaldığın yerden', action: 'Tümü', onAction: _showRecentAll),
        const SizedBox(height: 10),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: recents.length > 4 ? 4 : recents.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _recentCard(recents[i]),
          ),
        ),
        const SizedBox(height: 22),
      ],
      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
      const SizedBox(height: 6),
      if (recents.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context))),
        )
      else
        for (final r in recents)
          InkWell(
            onTap: () => _openRecent(r),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8))),
              child: Row(
                children: [
                  _kindBox(r.name, 41, 43),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                        const SizedBox(height: 3),
                        Text(_recentDetails(r), style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
                    onSelected: (v) async {
                      if (!await _confirmRemove()) return;
                      await RecentStore.remove(r.path);
                      await _loadRecent();
                    },
                    itemBuilder: (_) => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                  ),
                ],
              ),
            ),
          ),
    ];
  }

  List<Widget> _sectionFav() {
    final favs = _cols.isNotEmpty && _cols.first.fav ? _cols.first.files : <File>[];
    return [
      _heading('Favoriler', action: favs.isEmpty ? null : 'Tümünü gör', onAction: () {
        if (_cols.isNotEmpty && _cols.first.fav) _showCol(_cols.first);
      }),
      const SizedBox(height: 10),
      if (favs.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('Dosyalar ekranında bir dosyanın ⋮ menüsünden favorilere ekleyebilirsin.', style: TextStyle(color: AppTheme.sub(context))),
        )
      else
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: favs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _favCard(favs[i]),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_rounded, color: AppTheme.accent(context), size: 32),
              const SizedBox(width: 9),
              Expanded(
                child: Text('Paperline', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: txt)),
              ),
              TextButton(onPressed: _customize, child: const Text('Özelleştir')),
              IconButton(
                tooltip: 'Ayarlar',
                icon: Icon(Icons.account_circle_outlined, color: txt, size: 30),
                onPressed: _openSettings,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: AppTheme.fill(context),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: widget.onFiles,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: AppTheme.sub(context)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Belge veya klasör ara', style: TextStyle(color: AppTheme.sub(context), fontSize: 14.5))),
                  ],
                ),
              ),
            ),
          ),
          for (final k in _order) ...[
            const SizedBox(height: 22),
            ...(k == 'tools' ? _sectionTools(txt) : (k == 'recent' ? _sectionRecent() : _sectionFav())),
          ],
        ],
      ),
    );
  }

  String _recentDetails(RecentEntry r) {
    var sz = '';
    try {
      final b = File(r.path).lengthSync();
      sz = b < 1024 * 1024 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    } catch (_) {}
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return sz.isEmpty ? ago : '$ago  •  $sz';
  }
}
