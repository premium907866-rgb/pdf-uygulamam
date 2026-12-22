import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'app_theme.dart';
import 'create_hub.dart';
import 'main.dart' show PdfService;
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'open_handler.dart';
import 'page_add.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'ui_kit.dart';
import 'trash_screen.dart';
import 'recent_store.dart';

class _Doc {
  final File file;
  final String name;
  final int size;
  final DateTime modified;
  final String folder;
  _Doc(this.file, this.name, this.size, this.modified, this.folder);
}

String _base(String p) => p.split(RegExp(r'[\\/]')).where((e) => e.isNotEmpty).last;

String _dateTr(DateTime d) {
  const m = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

String _when(DateTime d) {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final hm = '${two(d.hour)}:${two(d.minute)}';
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Bugün, $hm';
  if (diff == 1) return 'Dün, $hm';
  return _dateTr(d);
}

String _extOf(String n) {
  final i = n.lastIndexOf('.');
  return i < 0 ? '' : n.substring(i + 1).toLowerCase();
}

class _DragItem {
  final _Doc? doc;
  final String? folder;
  _DragItem({this.doc, this.folder});
}

bool _isNb(String name) => name.startsWith('Defter_') || name.startsWith('Defter ');

Widget _kindBox(BuildContext context, String name, {double w = 52, double h = 56}) {
  final l = name.toLowerCase();
  IconData ic = Icons.insert_drive_file_rounded;
  Color fg = AppTheme.sub(context);
  if (_isNb(name)) {
    ic = Icons.menu_book_rounded;
    fg = AppTheme.purple;
  } else if (l.endsWith('.pdf')) {
    ic = Icons.picture_as_pdf_rounded;
    fg = AppTheme.red;
  } else if (l.endsWith('.doc') || l.endsWith('.docx')) {
    ic = Icons.description_rounded;
    fg = const Color(0xFF2B6CD9);
  } else if (l.endsWith('.xls') || l.endsWith('.xlsx')) {
    ic = Icons.table_chart_rounded;
    fg = const Color(0xFF1E8E4E);
  } else if (l.endsWith('.ppt') || l.endsWith('.pptx')) {
    ic = Icons.slideshow_rounded;
    fg = const Color(0xFFE0652B);
  }
  return Container(
    width: w,
    height: h,
    decoration: BoxDecoration(color: fg.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(11)),
    child: Icon(ic, color: fg, size: 28),
  );
}

class DocumentRow extends StatelessWidget {
  final String name;
  final String details;
  final File? thumb;
  final bool fav;
  final VoidCallback? onTap;
  final List<PopupMenuEntry<String>> Function()? menuItems;
  final ValueChanged<String>? onMenu;

  const DocumentRow({
    super.key,
    required this.name,
    required this.details,
    this.thumb,
    this.fav = false,
    this.onTap,
    this.menuItems,
    this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8))),
        child: Row(
          children: [
            if (thumb != null)
              PdfThumb(thumb!, width: 56, height: 64, radius: 10)
            else
              _kindBox(context, name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(details, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
            if (fav) const Icon(Icons.star_rounded, color: AppTheme.amber, size: 20),
            if (menuItems != null)
              PopupMenuButton<String>(
                popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
                onSelected: (v) => onMenu?.call(v),
                itemBuilder: (_) => menuItems!(),
              )
            else
              Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
          ],
        ),
      ),
    );
  }
}

class FolderRow extends StatefulWidget {
  final String name;
  final String count;
  final VoidCallback? onTap;
  final ValueChanged<String>? onMenu;
  final Color? color;
  final IconData? icon;

  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu, this.color, this.icon});

  @override
  State<FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<FolderRow> {
  final GlobalKey<PopupMenuButtonState<String>> _mk = GlobalKey<PopupMenuButtonState<String>>();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8))),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: widget.color == null ? AppTheme.accentSoft(context) : widget.color!.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
              child: Icon(widget.icon ?? Icons.folder_rounded, color: widget.color ?? AppTheme.accent(context), size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.text(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(widget.count, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
            PopupMenuButton<String>(
              popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
              key: _mk,
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
              onSelected: (v) => widget.onMenu?.call(v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Aç')),
                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                PopupMenuItem(value: 'color', child: Text('Renk')),
                PopupMenuItem(value: 'icon', child: Text('Simge')),
                PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  List<_Doc> _docs = [];
  List<String> _folders = [];
  Set<String> _favs = {};
  Map<String, int> _fcol = {};
  Map<String, int> _ficon = {};
  int _only = 0;
  Directory? _root;
  String _q = '';
  String _filter = 'Tümü';
  String? _folder;
  int _view = 0; // 0 Klasörler, 1 Tüm PDF'ler
  bool _grid = false;
  static bool _sFavTop = false;
  bool _favTop = _sFavTop;
  bool _loading = true;
  final FocusNode _focus = FocusNode();

  static String _sFilter = 'Tümü';
  static String? _sFolder;
  static String _sSort = 'Yeni';
  static String _sQ = '';
  static int _sView = 0;
  static bool _sGrid = false;
  String _sort = 'Yeni';
  final Set<String> _selSet = {};
  bool _selMode = false;
  bool get _sel => _selMode || _selSet.isNotEmpty;
  final TextEditingController _qc = TextEditingController(text: _sQ);

  @override
  void initState() {
    super.initState();
    _filter = _sFilter;
    _folder = _sFolder;
    _q = _sQ;
    _sort = _sSort;
    _view = _sView;
    _grid = _sGrid;
    _loadColors();
    _loadIcons();
    _load();
  }

  @override
  void dispose() {
    _focus.dispose();
    _qc.dispose();
    super.dispose();
  }

  bool _okExt(String p) {
    final l = p.toLowerCase();
    return l.endsWith('.pdf') ||
        l.endsWith('.doc') ||
        l.endsWith('.docx') ||
        l.endsWith('.xls') ||
        l.endsWith('.xlsx') ||
        l.endsWith('.ppt') ||
        l.endsWith('.pptx') ||
        l.endsWith('.txt');
  }

  bool _isFav(_Doc d) => _favs.contains(d.file.path) || _favs.contains(d.name);

  Future<File> _favFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/favorites.json');
  }

  Future<void> _saveFavs() async {
    try {
      await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
  }

  Future<void> _toggleFav(_Doc d) async {
    setState(() {
      final k = d.file.path;
      if (_favs.contains(k) || _favs.contains(d.name)) {
        _favs.remove(k);
        _favs.remove(d.name);
      } else {
        _favs.add(k);
      }
    });
    await _saveFavs();
  }

  Future<File> _colFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/folder_colors.json');
  }

  Future<void> _loadColors() async {
    try {
      final f = await _colFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is Map && mounted) {
        setState(() => _fcol = {for (final e in m.entries) if (e.value is num) e.key.toString(): (e.value as num).toInt()});
      }
    } catch (_) {}
  }

  Future<void> _saveColors() async {
    try {
      await (await _colFile()).writeAsString(jsonEncode(_fcol));
    } catch (_) {}
  }

  static const List<IconData> _fIcons = [
    Icons.folder_rounded,
    Icons.work_rounded,
    Icons.school_rounded,
    Icons.home_rounded,
    Icons.favorite_rounded,
    Icons.star_rounded,
    Icons.receipt_long_rounded,
    Icons.photo_rounded,
    Icons.music_note_rounded,
    Icons.flight_rounded,
    Icons.shopping_cart_rounded,
    Icons.lock_rounded,
  ];

  IconData? _iconOf(String f) {
    final i = _ficon[f];
    return (i != null && i >= 0 && i < _fIcons.length) ? _fIcons[i] : null;
  }

  Future<File> _icoFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/folder_icons.json');
  }

  Future<void> _loadIcons() async {
    try {
      final f = await _icoFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is Map && mounted) {
        setState(() => _ficon = {for (final e in m.entries) if (e.value is num) e.key.toString(): (e.value as num).toInt()});
      }
    } catch (_) {}
  }

  Future<void> _saveIcons() async {
    try {
      await (await _icoFile()).writeAsString(jsonEncode(_ficon));
    } catch (_) {}
  }

  Future<void> _pickFolderIcon(String f) async {
    final r = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Klasör simgesi'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var i = 0; i < _fIcons.length; i++)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, i),
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: (_ficon[f] ?? 0) == i ? AppTheme.accentSoft(ctx) : AppTheme.fill(ctx),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: (_ficon[f] ?? 0) == i ? AppTheme.accent(ctx) : Colors.transparent),
                  ),
                  child: Icon(_fIcons[i], color: AppTheme.text(ctx)),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, -1), child: const Text('Varsayılan')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
        ],
      ),
    );
    if (r == null) return;
    setState(() {
      if (r <= 0) {
        _ficon.remove(f);
      } else {
        _ficon[f] = r;
      }
    });
    await _saveIcons();
  }

  Future<void> _moveFolder(String f, String to) async {
    if (_root == null) return;
    if (to == f || to.startsWith('$f/') || _parentOf(f) == to) return;
    final newRel = to.isEmpty ? _lastOf(f) : '$to/${_lastOf(f)}';
    final oldDir = '${_root!.path}/$f';
    final newDir = '${_root!.path}/$newRel';
    if (await Directory(newDir).exists()) {
      if (mounted) _snack('Orada aynı adlı bir klasör var.');
      return;
    }
    final docs = _docs.where((x) => _inFolder(x, f)).toList();
    await Directory(oldDir).rename(newDir);
    String mv(String k) => k == f ? newRel : '$newRel${k.substring(f.length)}';
    final ck = _fcol.keys.where((k) => k == f || k.startsWith('$f/')).toList();
    for (final k in ck) {
      final v = _fcol.remove(k)!;
      _fcol[mv(k)] = v;
    }
    if (ck.isNotEmpty) await _saveColors();
    final ik = _ficon.keys.where((k) => k == f || k.startsWith('$f/')).toList();
    for (final k in ik) {
      final v = _ficon.remove(k)!;
      _ficon[mv(k)] = v;
    }
    if (ik.isNotEmpty) await _saveIcons();
    for (final d in docs) {
      await _moveMeta(d.file.path, d.file.path.replaceFirst(oldDir, newDir));
    }
    if (_folder != null && (_folder == f || _folder!.startsWith('$f/'))) _folder = null;
  }

  Future<void> _dropOn(_DragItem it, String target) async {
    try {
      if (it.doc != null) {
        if (it.doc!.folder == target) return;
        await _moveFile(it.doc!.file, target);
        if (mounted) _snack('Taşındı.');
      } else if (it.folder != null) {
        await _moveFolder(it.folder!, target);
      }
    } catch (e) {
      if (mounted) _snack('Taşınamadı: $e');
    }
    await _load();
  }

  bool _canDrop(_DragItem it, String f) {
    if (it.doc != null) return it.doc!.folder != f;
    final x = it.folder!;
    return x != f && !f.startsWith('$x/') && _parentOf(x) != f;
  }

  Widget _dragFeedback(String name, IconData ic) => Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.accent(context),
            borderRadius: BorderRadius.circular(14),
            boxShadow: const [BoxShadow(blurRadius: 12, color: Color(0x33000000))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ic, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      );

  Widget _docDrag(_Doc d, Widget child) => LongPressDraggable<_DragItem>(
        data: _DragItem(doc: d),
        maxSimultaneousDrags: _sel ? 0 : 1,
        feedback: _dragFeedback(d.name, Icons.description_rounded),
        childWhenDragging: Opacity(opacity: 0.35, child: child),
        child: child,
      );

  Widget _folderDrop(String f, Widget child) => DragTarget<_DragItem>(
        onWillAcceptWithDetails: (d) => _canDrop(d.data, f),
        onAcceptWithDetails: (d) => _dropOn(d.data, f),
        builder: (ctx, cand, rej) => LongPressDraggable<_DragItem>(
          data: _DragItem(folder: f),
          feedback: _dragFeedback(_lastOf(f), Icons.folder_rounded),
          childWhenDragging: Opacity(opacity: 0.35, child: child),
          child: Container(
            decoration: BoxDecoration(
              color: cand.isNotEmpty ? AppTheme.accentSoft(ctx) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            child: child,
          ),
        ),
      );

  Future<void> _pickFolderColor(String f) async {
    const cols = [0xFFE53935, 0xFFF57C00, 0xFFFBC02D, 0xFF43A047, 0xFF00897B, 0xFF1E88E5, 0xFF5E35B1, 0xFFD81B60, 0xFF6D4C41, 0xFF546E7A];
    final r = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Klasör rengi'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in cols)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, c),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle),
                  child: _fcol[f] == c ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Varsayılan')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
        ],
      ),
    );
    if (r == null) return;
    setState(() {
      if (r == 0) {
        _fcol.remove(f);
      } else {
        _fcol[f] = r;
      }
    });
    await _saveColors();
  }

  Future<void> _load() async {
    try {
      await RecentStore.syncEdited();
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
      Future<void> walk(Directory dir, String rel) async {
        await for (final e in dir.list()) {
          final base = _base(e.path);
          if (e is File && _okExt(e.path)) {
            final st = await e.stat();
            docs.add(_Doc(e, base, st.size, st.modified, rel));
          } else if (e is Directory && !base.startsWith('.')) {
            final r = rel.isEmpty ? base : '$rel/$base';
            folders.add(r);
            await walk(e, r);
          }
        }
      }

      await walk(root, '');
      docs.sort((a, b) => b.modified.compareTo(a.modified));
      folders.sort();
      if (mounted) {
        setState(() {
          _root = root;
          _docs = docs;
          _folders = folders;
          _favs = favs;
          if (_folder != null && !folders.contains(_folder)) _folder = null;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  String _parentOf(String rel) {
    final i = rel.lastIndexOf('/');
    return i < 0 ? '' : rel.substring(0, i);
  }

  String _lastOf(String rel) {
    final i = rel.lastIndexOf('/');
    return i < 0 ? rel : rel.substring(i + 1);
  }

  Future<String> _uniqueIn(String dir, String name) async {
    var cand = '$dir/$name';
    if (!await File(cand).exists()) return cand;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var i = 2;
    while (true) {
      cand = '$dir/${stem}_$i$ext';
      if (!await File(cand).exists()) return cand;
      i++;
    }
  }

  Future<void> _moveMeta(String oldPath, String newPath) async {
    var favChanged = false;
    if (_favs.remove(oldPath)) {
      _favs.add(newPath);
      favChanged = true;
    }
    if (favChanged) await _saveFavs();
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final oh = oldPath.hashCode.toUnsigned(32).toRadixString(16);
      final nh = newPath.hashCode.toUnsigned(32).toRadixString(16);
      final pf = File('${docsDir.path}/postits/$oh.json');
      if (await pf.exists()) await pf.rename('${docsDir.path}/postits/$nh.json');
    } catch (_) {}
  }

  Future<File> _moveFile(File f, String folderRel) async {
    final root = _root ?? await PdfService.getSavedPdfsDir();
    final dir = folderRel.isEmpty ? root.path : '${root.path}/$folderRel';
    final target = await _uniqueIn(dir, _base(f.path));
    File moved;
    try {
      moved = await f.rename(target);
    } catch (_) {
      moved = await f.copy(target);
      await f.delete();
    }
    await _moveMeta(f.path, moved.path);
    return moved;
  }

  Future<void> _quickNote() async {
    try {
      final bytes = await PageAdd.quickNote();
      final n = DateTime.now();
      String t(int v) => v.toString().padLeft(2, '0');
      final name = 'Defter Hızlı Not ${n.day}.${n.month} ${t(n.hour)}.${t(n.minute)}.pdf';
      final saved = await PdfService.saveBytesToLibrary(bytes, name);
      final f = _folder != null ? await _moveFile(saved, _folder!) : saved;
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: f, title: name)));
      await _load();
    } catch (e) {
      if (mounted) _snack('Hızlı not açılamadı: $e');
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'doc', 'xlsx', 'xls', 'pptx', 'txt'],
      );
      if (picked == null) return;
      final f = await RecentStore.importToLibrary(picked);
      if (_folder != null) await _moveFile(f, _folder!);
      await _load();
      if (!mounted) return;
      _snack('${picked.name} kütüphaneye eklendi.');
    } catch (e) {
      if (!mounted) return;
      _snack('Eklenemedi: $e');
    }
  }

  Future<void> _deleteSel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Dosyalar silinsin mi?'),
        content: Text('${_selSet.length} dosya silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    for (final d in _docs.where((d) => _selSet.contains(d.file.path)).toList()) {
      try {
        await Trash.move(d.file);
      } catch (_) {}
    }
    if (mounted) setState(() => _selSet.clear());
    await _load();
  }

  Future<void> _favSel() async {
    final docs = _docs.where((d) => _selSet.contains(d.file.path)).toList();
    final allFav = docs.isNotEmpty && docs.every(_isFav);
    setState(() {
      for (final d in docs) {
        if (allFav) {
          _favs.remove(d.file.path);
          _favs.remove(d.name);
        } else {
          _favs.add(d.file.path);
        }
      }
      _selSet.clear();
    });
    await _saveFavs();
  }

  Future<String?> _pickFolder(String title) async {
    final all = <String>['', ..._folders];
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final f in all)
                      ListTile(
                        leading: Icon(f.isEmpty ? Icons.home_rounded : Icons.folder_rounded, color: AppTheme.accent(ctx)),
                        title: Text(f.isEmpty ? 'Ana klasör' : f),
                        onTap: () => Navigator.pop(ctx, f.isEmpty ? '/' : f),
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

  Future<void> _moveSel() async {
    final docs = _docs.where((d) => _selSet.contains(d.file.path)).toList();
    if (docs.isEmpty) return;
    final to = await _pickFolder('Taşı');
    if (to == null) return;
    final rel = to == '/' ? '' : to;
    for (final d in docs) {
      try {
        await _moveFile(d.file, rel);
      } catch (_) {}
    }
    if (mounted) setState(() => _selSet.clear());
    await _load();
    if (mounted) _snack('Taşındı.');
  }

  Future<void> _copyDoc(_Doc d) async {
    try {
      final dot = d.name.lastIndexOf('.');
      final stem = dot > 0 ? d.name.substring(0, dot) : d.name;
      final ext = dot > 0 ? d.name.substring(dot) : '';
      final target = await _uniqueIn(d.file.parent.path, '$stem (kopya)$ext');
      await d.file.copy(target);
      await _load();
      if (mounted) _snack('Kopyası oluşturuldu.');
    } catch (e) {
      if (mounted) _snack('Çoğaltılamadı: $e');
    }
  }

  Future<void> _mergeSel() async {
    final docs = _docs.where((d) => _selSet.contains(d.file.path) && d.name.toLowerCase().endsWith('.pdf')).toList();
    if (docs.length < 2) {
      _snack('Birleştirmek için en az 2 PDF seç.');
      return;
    }
    final order = _selSet.toList();
    docs.sort((a, b) => order.indexOf(a.file.path).compareTo(order.indexOf(b.file.path)));
    try {
      final out = sfpdf.PdfDocument();
      for (final d in docs) {
        final src = sfpdf.PdfDocument(inputBytes: await d.file.readAsBytes());
        for (var i = 0; i < src.pages.count; i++) {
          final t = src.pages[i].createTemplate();
          final section = out.sections!.add();
          section.pageSettings.size = t.size;
          section.pageSettings.margins.all = 0;
          section.pages.add().graphics.drawPdfTemplate(t, Offset.zero);
        }
        src.dispose();
      }
      final bytes = Uint8List.fromList(await out.save());
      out.dispose();
      final saved = await PdfService.saveBytesToLibrary(bytes, 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf');
      if (_folder != null) await _moveFile(saved, _folder!);
      if (mounted) setState(() => _selSet.clear());
      await _load();
      if (mounted) _snack('${docs.length} PDF birleştirildi.');
    } catch (e) {
      if (mounted) _snack('Birleştirilemedi: $e');
    }
  }

  void _toggleSel(_Doc d) {
    setState(() {
      if (!_selSet.remove(d.file.path)) _selSet.add(d.file.path);
    });
  }

  Widget _selWrap(_Doc d, Widget row) {
    final on = _selSet.contains(d.file.path);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      child: Container(
        color: on ? AppTheme.accentSoft(context) : null,
        child: Row(
          children: [
            if (_sel)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(
                  on ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                  color: on ? AppTheme.accent(context) : AppTheme.sub(context),
                ),
              ),
            Expanded(child: row),
          ],
        ),
      ),
    );
  }

  Future<String?> _ask(String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
  }

  String _clean(String n) => n.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<void> _newFolder() async {
    final n = await _ask('Yeni klasör', '');
    if (n == null || _clean(n).isEmpty || _root == null) return;
    try {
      final base = _folder == null ? _root!.path : '${_root!.path}/$_folder';
      await Directory('$base/${_clean(n)}').create(recursive: true);
      await _load();
    } catch (e) {
      if (mounted) _snack('Klasör oluşturulamadı: $e');
    }
  }

  bool _inFolder(_Doc d, String f) => d.folder == f || d.folder.startsWith('$f/');

  Future<void> _deleteFolder(String f) async {
    final inF = _docs.where((d) => _inFolder(d, f)).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Klasör silinsin mi?'),
        content: Text(inF.isEmpty ? '"${_lastOf(f)}" klasörü silinecek.' : '"${_lastOf(f)}" klasörü ve içindeki ${inF.length} dosya silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || _root == null) return;
    for (final d in inF) {
      try {
        await Trash.move(d.file);
      } catch (_) {}
    }
    try {
      final dir = Directory('${_root!.path}/$f');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      if (mounted) _snack('Silinemedi: $e');
    }
    if (_folder != null && (_folder == f || _folder!.startsWith('$f/'))) _folder = _parentOf(f).isEmpty ? null : _parentOf(f);
    await _load();
    if (mounted) _snack('Klasör silindi.');
  }

  Future<void> _renameFolder(String f) async {
    final n = await _ask('Klasörü yeniden adlandır', _lastOf(f));
    if (n == null || _clean(n).isEmpty || _root == null) return;
    try {
      final parent = _parentOf(f);
      final newRel = parent.isEmpty ? _clean(n) : '$parent/${_clean(n)}';
      final oldDir = '${_root!.path}/$f';
      final newDir = '${_root!.path}/$newRel';
      await Directory(oldDir).rename(newDir);
      if (_fcol.containsKey(f)) {
        _fcol[newRel] = _fcol.remove(f)!;
        await _saveColors();
      }
      if (_ficon.containsKey(f)) {
        _ficon[newRel] = _ficon.remove(f)!;
        await _saveIcons();
      }
      for (final d in _docs.where((x) => _inFolder(x, f)).toList()) {
        final np = d.file.path.replaceFirst(oldDir, newDir);
        await _moveMeta(d.file.path, np);
      }
      if (_folder != null && (_folder == f || _folder!.startsWith('$f/'))) _folder = null;
      await _load();
    } catch (e) {
      if (mounted) _snack('Değiştirilemedi: $e');
    }
  }

  Future<void> _open(_Doc d) async {
    if (!await d.file.exists()) return;
    if (!mounted) return;
    if (!d.name.toLowerCase().endsWith('.pdf')) {
      await OpenHandler.open(context, d.file.path, d.name);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _isNb(d.name) ? BigPdfViewerScreen(file: d.file, title: d.name) : ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),
    );
    await _load();
  }

  Future<void> _rename(_Doc d) async {
    final n = await _ask('Yeniden adlandır', d.name.replaceAll('.pdf', ''));
    if (n != null && n.trim().isNotEmpty) {
      final before = _docs.map((x) => x.file.path).toSet();
      final wasFav = _isFav(d);
      if (d.name.toLowerCase().endsWith('.pdf')) {
        await PdfService.renameSavedPdf(d.file, n);
      } else {
        final dot = d.name.lastIndexOf('.');
        final ext = dot >= 0 ? d.name.substring(dot) : '';
        var nn = n.trim().replaceAll(RegExp(r'[\\/]'), '_');
        if (ext.isNotEmpty && !nn.toLowerCase().endsWith(ext.toLowerCase())) nn = nn + ext;
        try {
          await d.file.rename('${d.file.parent.path}/$nn');
        } catch (_) {}
      }
      await _load();
      if (wasFav) {
        final fresh = _docs.where((x) => !before.contains(x.file.path)).toList();
        if (fresh.length == 1) {
          _favs.remove(d.file.path);
          _favs.remove(d.name);
          _favs.add(fresh.first.file.path);
          await _saveFavs();
          if (mounted) setState(() {});
        }
      }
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
    } else if (v == 'copy') {
      await _copyDoc(d);
    } else if (v == 'move') {
      final to = await _pickFolder('Taşı');
      if (to == null) return;
      try {
        await _moveFile(d.file, to == '/' ? '' : to);
      } catch (e) {
        if (mounted) _snack('Taşınamadı: $e');
      }
      await _load();
    } else if (v == 'merge') {
      setState(() => _selSet.add(d.file.path));
      _snack('Seçtiğin sırayla birleştirilir. Birleştirmek istediğin PDF\'leri seç, sonra Birleştir\'e bas.');
    } else if (v == 'delete') {
      try {
        await Trash.move(d.file);
      } catch (_) {}
      await _load();
    }
  }

  List<PopupMenuEntry<String>> _docItems(_Doc d) => [
        const PopupMenuItem(value: 'open', child: Text('Aç')),
        PopupMenuItem(value: 'fav', child: Text(_isFav(d) ? 'Favorilerden çıkar' : 'Favorilere ekle')),
        const PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
        const PopupMenuItem(value: 'copy', child: Text('Çoğalt')),
        const PopupMenuItem(value: 'move', child: Text('Taşı')),
        if (d.name.toLowerCase().endsWith('.pdf')) const PopupMenuItem(value: 'merge', child: Text('Birleştir')),
        const PopupMenuItem(value: 'share', child: Text('Paylaş')),
        const PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
      ];

  static const List<String> _filters = ['Tümü', 'Favoriler', 'PDF', 'Word', 'Excel', 'PowerPoint', 'Defter', 'Diğer'];

  bool _matchFilter(_Doc d) {
    final n = d.name.toLowerCase();
    final isWord = n.endsWith('.doc') || n.endsWith('.docx');
    final isXls = n.endsWith('.xls') || n.endsWith('.xlsx');
    final isPpt = n.endsWith('.ppt') || n.endsWith('.pptx');
    switch (_filter) {
      case 'Favoriler':
        return _isFav(d);
      case 'PDF':
        return n.endsWith('.pdf');
      case 'Word':
        return isWord;
      case 'Excel':
        return isXls;
      case 'PowerPoint':
        return isPpt;
      case 'Defter':
        return _isNb(d.name);
      case 'Diğer':
        return !(n.endsWith('.pdf') || isWord || isXls || isPpt);
      default:
        return true;
    }
  }

  Widget _roundBtn(IconData ic, Color c) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
        child: Icon(ic, color: c, size: 22),
      );

  Widget _chip(String label, IconData ic, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: on ? AppTheme.accent(context) : AppTheme.fill(context),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ic, size: 18, color: on ? Colors.white : AppTheme.text(context)),
                const SizedBox(width: 7),
                Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: on ? Colors.white : AppTheme.text(context))),
              ],
            ),
          ),
        ),
      );

  void _setChip(String f, int v) => setState(() {
        _filter = f;
        _view = v;
        _folder = null;
      });

  Widget _chipRow() => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _chip('Tümü', Icons.grid_view_rounded, _filter == 'Tümü', () => _setChip('Tümü', 0)),
            _chip(_selMode ? 'Bitti' : 'Seç', Icons.check_circle_outline_rounded, _selMode, () => setState(() {
                  _selMode = !_selMode;
                  if (!_selMode) _selSet.clear();
                })),
            _chip('PDF', Icons.picture_as_pdf_outlined, _filter == 'PDF', () => _setChip('PDF', 1)),
            _chip('Defterler', Icons.menu_book_outlined, _filter == 'Defter', () => _setChip('Defter', 1)),
            _chip('Word', Icons.description_outlined, _filter == 'Word', () => _setChip('Word', 1)),
            _chip('Excel', Icons.table_chart_outlined, _filter == 'Excel', () => _setChip('Excel', 1)),
            _chip('Sunum', Icons.slideshow_rounded, _filter == 'PowerPoint', () => _setChip('PowerPoint', 1)),
            _chip('Yıldızlılar', Icons.star_outline_rounded, _filter == 'Favoriler', () => _setChip('Favoriler', 1)),
            _chip('Çöp Kutusu', Icons.delete_outline_rounded, false, () {
              Trash.open(context).then((_) => _load());
            }),
          ],
        ),
      );

  Widget _pill(String label, {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: AppTheme.text(context)), const SizedBox(width: 6)],
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
        ],
      ),
    );
  }

  Widget _groupRows() {
    Widget row(IconData ic, String title, int? n, bool on, VoidCallback tap) => InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: tap,
          child: Container(
            height: 58,
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: on ? AppTheme.accentSoft(context) : Colors.transparent, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(color: on ? AppTheme.accent(context) : AppTheme.fill(context), shape: BoxShape.circle),
                  child: Icon(ic, size: 20, color: on ? Colors.white : AppTheme.text(context)),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context)))),
                if (n != null) Text('$n', style: TextStyle(fontSize: 13, color: AppTheme.sub(context))),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.line(context)),
      ),
      child: Column(
        children: [
          row(Icons.access_time_rounded, 'Son Eklenenler', _docs.length, _view == 1 && _filter == 'Tümü', () {
            setState(() {
              _view = 1;
              _filter = 'Tümü';
              _sort = 'Yeni';
              _folder = null;
            });
          }),
          row(Icons.star_outline_rounded, 'Yıldızlılar', _docs.where(_isFav).length, _filter == 'Favoriler', () {
            setState(() {
              _view = 1;
              _filter = 'Favoriler';
              _folder = null;
            });
          }),
          row(Icons.smartphone_rounded, 'Bu Cihazda', _docs.length, _view == 0 && _filter == 'Tümü', () {
            setState(() {
              _view = 0;
              _filter = 'Tümü';
              _folder = null;
            });
          }),
          row(Icons.delete_outline_rounded, 'Çöp Kutusu', null, false, () {
            Trash.open(context).then((_) => _load());
          }),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Text(t, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
    );
  }

  Widget _segments() {
    const names = ['Klasörler', 'Tüm PDF\'ler'];
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          for (var i = 0; i < 2; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _view = i;
                  _folder = null;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: _view == i ? AppTheme.segment(context) : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    names[i],
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _view == i ? AppTheme.onAccent(context) : AppTheme.text(context),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _gridCard(_Doc d, bool thumb) {
    final on = _selSet.contains(d.file.path);
    return GestureDetector(
      onTap: () => _sel ? _toggleSel(d) : _open(d),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: on ? AppTheme.accentSoft(context) : AppTheme.card(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: on ? AppTheme.accent(context) : AppTheme.line(context)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: thumb ? PdfThumb(d.file, radius: 0) : Center(child: _kindBox(context, d.name, w: 56, h: 60)),
                    ),
                  ),
                  if (_isFav(d)) const Positioned(right: 4, top: 4, child: Icon(Icons.star_rounded, color: AppTheme.amber, size: 20)),
                  if (_sel)
                    Positioned(
                      left: 4,
                      top: 4,
                      child: Icon(
                        on ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                        color: on ? AppTheme.accent(context) : AppTheme.sub(context),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                      const SizedBox(height: 2),
                      Text(_when(d.modified), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
                    ],
                  ),
                ),
                SizedBox(
                  width: 28,
                  height: 28,
                  child: PopupMenuButton<String>(
                    popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 20),
                    onSelected: (v) => _menu(d, v),
                    itemBuilder: (_) => _docItems(d),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    _sFilter = _filter;
    _sFolder = _folder;
    _sSort = _sort;
    _sQ = _q;
    _sView = _view;
    _sGrid = _grid;
    final q = _q.trim().toLowerCase();
    var list = _docs.where(_matchFilter).toList();
    if (q.isNotEmpty) {
      list = list.where((d) => d.name.toLowerCase().contains(q)).toList();
    } else if (_view == 0 && _filter != 'Favoriler') {
      list = list.where((d) => d.folder == (_folder ?? '')).toList();
    }
    if (_sort == 'Ad') {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else if (_sort == 'Boyut') {
      list.sort((a, b) => b.size.compareTo(a.size));
    } else if (_sort == 'Eski') {
      list.sort((a, b) => a.modified.compareTo(b.modified));
    } else if (_sort == 'Tür') {
      list.sort((a, b) {
        final c = _extOf(a.name).compareTo(_extOf(b.name));
        return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    if (_favTop) {
      final fv = list.where(_isFav).toList();
      final rest = list.where((d) => !_isFav(d)).toList();
      list = [...fv, ...rest];
    }
    if (_only == 2) list = <_Doc>[];
    final showFolders = _view == 0 && q.isEmpty && _filter == 'Tümü' && _only != 1;
    final subFolders = _folders.where((f) => _parentOf(f) == (_folder ?? '')).toList();
    if (_sort == 'Ad') subFolders.sort((a, b) => _lastOf(a).toLowerCase().compareTo(_lastOf(b).toLowerCase()));
    final selPdfs = _docs.where((d) => _selSet.contains(d.file.path) && d.name.toLowerCase().endsWith('.pdf')).length;
    var thumbs = 0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            if (_sel)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() {
                        _selSet.clear();
                        _selMode = false;
                      }),
                    ),
                    Expanded(child: Text('${_selSet.length} seçili', style: const TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(tooltip: 'Favori', icon: const Icon(Icons.star_outline_rounded), onPressed: _favSel),
                    IconButton(tooltip: 'Taşı', icon: const Icon(Icons.drive_file_move_outline), onPressed: _moveSel),
                    if (selPdfs >= 2) IconButton(tooltip: 'Birleştir', icon: const Icon(Icons.call_merge_rounded), onPressed: _mergeSel),
                    IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline_rounded, color: Colors.red), onPressed: _deleteSel),
                  ],
                ),
              ),
            Row(
              children: [
                if (_folder != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      onTap: () => setState(() => _folder = _parentOf(_folder!).isEmpty ? null : _parentOf(_folder!)),
                      child: DragTarget<_DragItem>(
                        onWillAcceptWithDetails: (_) => true,
                        onAcceptWithDetails: (dd) => _dropOn(dd.data, _parentOf(_folder ?? '')),
                        builder: (c, cand, rej) => Icon(Icons.arrow_back_rounded, color: cand.isNotEmpty ? AppTheme.accent(context) : txt, size: 26),
                      ),
                    ),
                  ),
                Expanded(
                  child: Text(
                    _folder == null ? 'Dosyalar' : _lastOf(_folder!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: txt),
                  ),
                ),
                PopupMenuButton<String>(
                  popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                  tooltip: 'Oluştur',
                  padding: EdgeInsets.zero,
                  icon: _roundBtn(Icons.create_new_folder_outlined, AppTheme.accent(context)),
                  onSelected: (v) async {
                    if (v == 'quick') {
                      await _quickNote();
                    } else if (v == 'folder') {
                      await _newFolder();
                    } else if (v == 'doc') {
                      await CreateHub.show(context);
                      await _load();
                    } else if (v == 'scan') {
                      await CreateHub.scan(context);
                      await _load();
                    } else if (v == 'imgpdf') {
                      await CreateHub.show(context, initial: '_import');
                      await _load();
                    } else {
                      await _import();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'quick', child: Text('Hızlı not')),
                    PopupMenuItem(value: 'folder', child: Text('Yeni klasör')),
                    PopupMenuItem(value: 'doc', child: Text('Yeni belge')),
                    PopupMenuItem(value: 'imgpdf', child: Text('Resimden / belgeden PDF')),
                    PopupMenuItem(value: 'scan', child: Text('Belge tara')),
                    PopupMenuItem(value: 'import', child: Text('Dosya içe aktar')),
                  ],
                ),
                PopupMenuButton<String>(
                  popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                  padding: EdgeInsets.zero,
                  icon: _roundBtn(Icons.more_horiz_rounded, txt),
                  onSelected: (v) {
                    if (v.startsWith('sort:')) {
                      setState(() => _sort = v.substring(5));
                    } else if (v.startsWith('f:')) {
                      setState(() => _filter = v.substring(2));
                    } else if (v.startsWith('only:')) {
                      final n = int.tryParse(v.substring(5)) ?? 0;
                      setState(() => _only = _only == n ? 0 : n);
                    } else if (v == 'favtop') {
                      setState(() {
                        _favTop = !_favTop;
                        _sFavTop = _favTop;
                      });
                    } else if (v == 'trash') {
                      Trash.open(context).then((_) => _load());
                    } else if (v == 'delfolder') {
                      if (_folder != null) _deleteFolder(_folder!);
                    } else if (v == 'view') {
                      setState(() => _grid = !_grid);
                    } else {
                      _load();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem<String>(enabled: false, height: 32, child: Text('Sırala', style: TextStyle(fontWeight: FontWeight.w800))),
                    for (final o in const ['Yeni', 'Eski', 'Ad', 'Boyut', 'Tür'])
                      CheckedPopupMenuItem<String>(
                        value: 'sort:$o',
                        checked: _sort == o,
                        child: Text(o == 'Yeni' ? 'Tarih (en yeni)' : (o == 'Eski' ? 'Tarih (en eski)' : (o == 'Ad' ? 'Ad' : (o == 'Boyut' ? 'Boyut' : 'Tür')))),
                      ),
                    const PopupMenuDivider(),
                    CheckedPopupMenuItem<String>(value: 'favtop', checked: _favTop, child: const Text('Favoriler üstte')),
                    PopupMenuItem(value: 'view', child: Text(_grid ? 'Liste görünümü' : 'Izgara görünümü')),
                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),
                    if (_folder != null) const PopupMenuItem(value: 'delfolder', child: Text('Bu klasörü sil', style: TextStyle(color: Colors.red))),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _qc,
              focusNode: _focus,
              onChanged: (v) => setState(() => _q = v),
              decoration: InputDecoration(
                hintText: 'Dosya, klasör veya içerikte ara...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: PopupMenuButton<String>(
                  popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                  tooltip: 'Sırala',
                  icon: Icon(Icons.tune_rounded, color: AppTheme.text(context)),
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'Yeni', child: Text('Son Eklenen')),
                    PopupMenuItem(value: 'Eski', child: Text('En Eski')),
                    PopupMenuItem(value: 'Ad', child: Text('Ada Göre')),
                    PopupMenuItem(value: 'Boyut', child: Text('Boyuta Göre')),
                    PopupMenuItem(value: 'Tür', child: Text('Türe Göre')),
                  ],
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
            const SizedBox(height: 12),
            _chipRow(),
            if (_only != 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(label: Text(_only == 1 ? 'Sadece belgeler' : 'Sadece klasörler'), onDeleted: () => setState(() => _only = 0)),
                ),
              ),
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (showFolders && subFolders.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(top: 18),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  decoration: BoxDecoration(
                    color: AppTheme.card(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppTheme.line(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
                        child: Text('Klasörlerim', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: txt)),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final f in subFolders)
                            Builder(builder: (_) {
                              final inF = _docs.where((d) => _inFolder(d, f)).toList();
                              const pal = [Color(0xFF3B82F6), Color(0xFFA855F7), Color(0xFF10B981), Color(0xFFF97316)];
                              final fc = _fcol[f] == null ? pal[subFolders.indexOf(f) % 4] : Color(_fcol[f]!);
                              final w = (MediaQuery.of(context).size.width - 36 - 28 - 10) / 2;
                              return _folderDrop(
                                f,
                                SizedBox(
                                  width: w,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => setState(() => _folder = f),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 12, 0, 12),
                                      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(16)),
                                      child: Row(
                                        children: [
                                          Icon(_iconOf(f) ?? Icons.folder_rounded, color: fc, size: 38),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(_lastOf(f), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: txt)),
                                                const SizedBox(height: 2),
                                                Text('${inF.length} öğe', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                                              ],
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                                            padding: EdgeInsets.zero,
                                            icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 20),
                                            onSelected: (v) {
                                              if (v == 'open') {
                                                setState(() => _folder = f);
                                              } else if (v == 'icon') {
                                                _pickFolderIcon(f);
                                              } else if (v == 'color') {
                                                _pickFolderColor(f);
                                              } else if (v == 'delete') {
                                                _deleteFolder(f);
                                              } else {
                                                _renameFolder(f);
                                              }
                                            },
                                            itemBuilder: (_) => const [
                                              PopupMenuItem(value: 'open', child: Text('Aç')),
                                              PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                                              PopupMenuItem(value: 'color', child: Text('Renk')),
                                              PopupMenuItem(value: 'icon', child: Text('Simge')),
                                              PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              if (list.isNotEmpty) _sectionTitle(q.isNotEmpty ? 'Sonuçlar' : (_filter == 'Favoriler' ? 'Yıldızlılar' : (_view == 1 ? 'Son Eklenenler' : 'Belgeler'))),
              if (_grid && list.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.74,
                    children: [
                      for (final d in list) _docDrag(d, _gridCard(d, d.name.toLowerCase().endsWith('.pdf') && thumbs++ < 30)),
                    ],
                  ),
                )
              else
                for (final d in list)
                  _docDrag(d, _selWrap(
                    d,
                    DocumentRow(
                      name: d.name,
                      details: '${_when(d.modified)}  •  ${fmtSize(d.size)}',
                      thumb: d.name.toLowerCase().endsWith('.pdf') && thumbs++ < 30 ? d.file : null,
                      fav: _isFav(d),
                      onTap: () => _sel ? _toggleSel(d) : _open(d),
                      onMenu: (v) => _menu(d, v),
                      menuItems: () => _docItems(d),
                    ),
                  )),
              if (list.isEmpty && !(showFolders && subFolders.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Center(child: Text('Dosya yok', style: TextStyle(color: AppTheme.sub(context)))),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
