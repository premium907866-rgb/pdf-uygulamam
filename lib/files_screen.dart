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
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'ui_kit.dart';
import 'trash_screen.dart';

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
              PdfThumb(thumb!, width: 52, height: 56, radius: 11)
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

  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu});

  @override
  State<FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<FolderRow> {
  final GlobalKey<PopupMenuButtonState<String>> _mk = GlobalKey<PopupMenuButtonState<String>>();

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      onLongPress: () => _mk.currentState?.showButtonMenu(),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8))),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.folder_rounded, color: AppTheme.accent(context), size: 28),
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
              key: _mk,
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 22),
              onSelected: (v) => widget.onMenu?.call(v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Aç')),
                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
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
  Directory? _root;
  String _q = '';
  String _filter = 'Tümü';
  String? _folder;
  bool _loading = true;
  bool _allFolders = false;
  final FocusNode _focus = FocusNode();
  final List<String> _filters = const ['Tümü', 'PDF', 'Word', 'Excel', 'PowerPoint', 'Diğer'];

  @override
  void initState() {
    super.initState();
    _filter = _sFilter;
    _folder = _sFolder;
    _q = _sQ;
    _sort = _sSort;
    _load();
  }

  @override
  void dispose() {
    _focus.dispose();
    _qc.dispose();
    super.dispose();
  }

  static String _sFilter = 'Tümü';
  static String? _sFolder;
  static String _sSort = 'Yeni';
  static String _sQ = '';
  String _sort = 'Yeni';
  final Set<String> _selSet = {};
  bool get _sel => _selSet.isNotEmpty;
  final TextEditingController _qc = TextEditingController(text: _sQ);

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
        if (e is File && _okExt(e.path)) {
          final st = await e.stat();
          docs.add(_Doc(e, base, st.size, st.modified, ''));
        } else if (e is Directory && !base.startsWith('.')) {
          folders.add(base);
          await for (final f in e.list()) {
            if (f is File && _okExt(f.path)) {
              final st = await f.stat();
              docs.add(_Doc(f, _base(f.path), st.size, st.modified, base));
            }
          }
        }
      }
      docs.sort((a, b) => b.modified.compareTo(a.modified));
      folders.sort();
      if (mounted) {
        setState(() {
          _root = root;
          _docs = docs;
          _folders = folders;
          _favs = favs;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String t) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'docx', 'doc', 'xlsx', 'xls', 'pptx', 'txt'],
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (picked.name.toLowerCase().endsWith('.pdf')) {
        await PdfService.saveBytesToLibrary(bytes, picked.name);
      } else {
        final r = _root ?? await PdfService.getSavedPdfsDir();
        await File('${r.path}/${picked.name}').writeAsBytes(bytes);
      }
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
        if (d.name.toLowerCase().endsWith('.pdf')) {
          await Trash.move(d.file);
        } else {
          await Trash.move(d.file);
        }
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
    try {
      await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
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
      onLongPress: () => setState(() => _selSet.add(d.file.path)),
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

  Future<void> _newFolder() async {
    final n = await _ask('Yeni klasör', '');
    if (n == null || n.trim().isEmpty || _root == null) return;
    try {
      await Directory('${_root!.path}/${n.trim().replaceAll(RegExp(r'[\\/]'), '_')}').create(recursive: true);
      await _load();
    } catch (e) {
      if (mounted) _snack('Klasör oluşturulamadı: $e');
    }
  }

  Future<void> _deleteFolder(String f) async {
    final inF = _docs.where((d) => d.folder == f).toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Klasör silinsin mi?'),
        content: Text(inF.isEmpty ? '"$f" klasörü silinecek.' : '"$f" klasörü ve içindeki ${inF.length} dosya silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || _root == null) return;
    for (final d in inF) {
      try {
        if (d.name.toLowerCase().endsWith('.pdf')) {
          await Trash.move(d.file);
        } else {
          await Trash.move(d.file);
        }
      } catch (_) {}
    }
    try {
      final dir = Directory('${_root!.path}/$f');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      if (mounted) _snack('Silinemedi: $e');
    }
    if (_folder == f) _folder = null;
    await _load();
    if (mounted) _snack('Klasör silindi.');
  }

  Future<void> _renameFolder(String f) async {
    final n = await _ask('Klasörü yeniden adlandır', f);
    if (n == null || n.trim().isEmpty || _root == null) return;
    try {
      await Directory('${_root!.path}/$f').rename('${_root!.path}/${n.trim().replaceAll(RegExp(r'[\\/]'), '_')}');
      final nn2 = n.trim().replaceAll(RegExp(r'[\\/]'), '_');
      final docsDir = await getApplicationDocumentsDirectory();
      var favChanged = false;
      for (final d in _docs.where((x) => x.folder == f).toList()) {
        final np = '${_root!.path}/$nn2/${d.name}';
        if (_favs.remove(d.file.path)) {
          _favs.add(np);
          favChanged = true;
        }
        try {
          final oh = d.file.path.hashCode.toUnsigned(32).toRadixString(16);
          final nh = np.hashCode.toUnsigned(32).toRadixString(16);
          final pf = File('${docsDir.path}/postits/$oh.json');
          if (await pf.exists()) await pf.rename('${docsDir.path}/postits/$nh.json');
        } catch (_) {}
      }
      if (favChanged) {
        try {
          await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
        } catch (_) {}
      }
      if (_folder == f) _folder = null;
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
          try {
            await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
          } catch (_) {}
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
    } else if (v == 'delete') {
      if (d.name.toLowerCase().endsWith('.pdf')) {
        await Trash.move(d.file);
      } else {
        try {
          await Trash.move(d.file);
        } catch (_) {}
      }
      await _load();
    }
  }

  bool _matchFilter(_Doc d) {
    final n = d.name.toLowerCase();
    final isWord = n.endsWith('.doc') || n.endsWith('.docx');
    final isXls = n.endsWith('.xls') || n.endsWith('.xlsx');
    final isPpt = n.endsWith('.ppt') || n.endsWith('.pptx');
    switch (_filter) {
      case 'PDF':
        return n.endsWith('.pdf');
      case 'Word':
        return isWord;
      case 'Excel':
        return isXls;
      case 'PowerPoint':
        return isPpt;
      case 'Diğer':
        return !(n.endsWith('.pdf') || isWord || isXls || isPpt);
      default:
        return true;
    }
  }

  Widget _tile(IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppTheme.line(context)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: AppTheme.accent(context), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.text(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String t, {String? action, VoidCallback? onAction}) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(t, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
          if (action != null)
            InkWell(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Text(action, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),
              ),
            ),
        ],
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
    final q = _q.trim().toLowerCase();
    var list = _docs.where(_matchFilter).toList();
    if (_folder != null) {
      list = list.where((d) => d.folder == _folder).toList();
    } else if (q.isEmpty) {
      list = list.where((d) => d.folder.isEmpty).toList();
    }
    if (q.isNotEmpty) list = list.where((d) => d.name.toLowerCase().contains(q)).toList();
    if (_sort == 'Ad') {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else if (_sort == 'Boyut') {
      list.sort((a, b) => b.size.compareTo(a.size));
    } else if (_sort == 'Eski') {
      list.sort((a, b) => a.modified.compareTo(b.modified));
    }
    final showFolders = _folder == null && q.isEmpty && _filter == 'Tümü';
    final showTiles = _folder == null && q.isEmpty;
    final shownFolders = _allFolders ? _folders : _folders.take(4).toList();
    var thumbs = 0;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            if (_sel)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _selSet.clear())),
                    Expanded(child: Text('${_selSet.length} seçili', style: const TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(tooltip: 'Favori', icon: const Icon(Icons.star_outline_rounded), onPressed: _favSel),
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
                      onTap: () => setState(() => _folder = null),
                      child: Icon(Icons.arrow_back_rounded, color: txt, size: 26),
                    ),
                  ),
                Expanded(
                  child: Text(
                    _folder ?? 'Dosyalar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: txt),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.search_rounded, color: txt, size: 26),
                  onPressed: () => _focus.requestFocus(),
                ),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.more_horiz_rounded, color: txt, size: 26),
                  onSelected: (v) {
                    if (v == 'folder') {
                      _newFolder();
                    } else if (v == 'import') {
                      _import();
                    } else if (v == 'trash') {
                      Trash.open(context).then((_) => _load());
                    } else if (v == 'delfolder') {
                      if (_folder != null) _deleteFolder(_folder!);
                    } else {
                      _load();
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'folder', child: Text('Yeni Klasör')),
                    const PopupMenuItem(value: 'import', child: Text('İçe Aktar')),
                    const PopupMenuItem(value: 'trash', child: Text('\u00c7\u00f6p Kutusu')),
                    const PopupMenuItem(value: 'refresh', child: Text('Yenile')),
                    if (_folder != null)
                      const PopupMenuItem(value: 'delfolder', child: Text('Bu klasörü sil', style: TextStyle(color: Colors.red))),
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
                hintText: 'Dosya ara...',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
                suffixIcon: PopupMenuButton<String>(
                  tooltip: 'Sırala',
                  icon: Icon(Icons.tune_rounded, color: AppTheme.sub(context)),
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => [
                    for (final o in const ['Yeni', 'Eski', 'Ad', 'Boyut'])
                      CheckedPopupMenuItem<String>(
                        value: o,
                        checked: _sort == o,
                        child: Text(o == 'Yeni' ? 'En yeni' : (o == 'Eski' ? 'En eski' : (o == 'Ad' ? 'Ada göre' : 'Boyuta göre'))),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _filters.map((f) {
                  final sel = _filter == f;
                  return GestureDetector(
                    onTap: () => setState(() => _filter = f),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 9),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        color: sel ? AppTheme.segment(context) : AppTheme.fill(context),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        f,
                        style: TextStyle(
                          color: sel ? AppTheme.onAccent(context) : txt,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (showTiles) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  _tile(Icons.create_new_folder_outlined, 'Yeni Klasör', _newFolder),
                  const SizedBox(width: 12),
                  _tile(Icons.note_add_outlined, 'Yeni Belge', () async {
                    await CreateHub.show(context);
                    await _load();
                  }),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _tile(Icons.document_scanner_outlined, 'Tarama Yap', () async {
                    await CreateHub.scan(context);
                    await _load();
                  }),
                  const SizedBox(width: 12),
                  _tile(Icons.file_download_outlined, 'İçe Aktar', _import),
                ],
              ),
            ],
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (showFolders && _folders.isNotEmpty) ...[
                _sectionTitle(
                  'Klasörler',
                  action: _folders.length > 4 ? (_allFolders ? 'Daha az' : 'Tümünü Gör') : null,
                  onAction: () => setState(() => _allFolders = !_allFolders),
                ),
                for (final f in shownFolders)
                  Builder(builder: (_) {
                    final inF = _docs.where((d) => d.folder == f).toList();
                    final bytes = inF.fold<int>(0, (a, b) => a + b.size);
                    return FolderRow(
                      name: f,
                      count: '${inF.length} dosya  •  ${fmtSize(bytes)}',
                      onTap: () => setState(() => _folder = f),
                      onMenu: (v) {
                        if (v == 'open') {
                          setState(() => _folder = f);
                        } else if (v == 'delete') {
                          _deleteFolder(f);
                        } else {
                          _renameFolder(f);
                        }
                      },
                    );
                  }),
              ],
              if (list.isNotEmpty) _sectionTitle(q.isNotEmpty ? 'Sonuçlar' : 'Belgeler'),
              for (final d in list)
                _selWrap(
                  d,
                  DocumentRow(
                    name: d.name,
                    details: '${_when(d.modified)}  •  ${fmtSize(d.size)}',
                    thumb: d.name.toLowerCase().endsWith('.pdf') && thumbs++ < 30 ? d.file : null,
                    fav: _isFav(d),
                    onTap: () => _sel ? _toggleSel(d) : _open(d),
                    onMenu: (v) => _menu(d, v),
                    menuItems: () => [
                      const PopupMenuItem(value: 'open', child: Text('Aç')),
                      PopupMenuItem(value: 'fav', child: Text(_isFav(d) ? 'Favorilerden çıkar' : 'Favorilere ekle')),
                      const PopupMenuItem(value: 'share', child: Text('Paylaş')),
                      const PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                      const PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
                    ],
                  ),
                ),
              if (list.isEmpty && !(showFolders && _folders.isNotEmpty))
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
