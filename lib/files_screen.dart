import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'open_handler.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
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

const Color _blue = Color(0xFF2F7BFF);

String _dateTr(DateTime d) {
  const m = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

Widget _kindBox(String name) {
  final l = name.toLowerCase();
  IconData ic = Icons.insert_drive_file_rounded;
  Color fg = const Color(0xFF6B7285);
  Color bg = const Color(0xFF262A33);
  if (l.endsWith('.pdf')) {
    ic = Icons.picture_as_pdf_rounded;
    fg = const Color(0xFFE5383B);
    bg = const Color(0xFF2A1518);
  } else if (l.endsWith('.doc') || l.endsWith('.docx')) {
    ic = Icons.description_rounded;
    fg = const Color(0xFF2B6CD9);
    bg = const Color(0xFF1B2740);
  } else if (l.endsWith('.xls') || l.endsWith('.xlsx')) {
    ic = Icons.table_chart_rounded;
    fg = const Color(0xFF1E8E4E);
    bg = const Color(0xFF10261A);
  }
  return Container(
    width: 47,
    height: 53,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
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
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Row(
          children: [
            if (thumb != null)
              PdfThumb(thumb!, width: 47, height: 53, radius: 9)
            else
              _kindBox(name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                  ),
                  const SizedBox(height: 5),
                  Text(details, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
            if (fav) const Icon(Icons.star_rounded, color: Color(0xFFF5B301), size: 19),
            if (menuItems != null)
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_vert_rounded, color: AppTheme.text(context), size: 22),
                onSelected: (v) => onMenu?.call(v),
                itemBuilder: (_) => menuItems!(),
              )
            else
              Icon(Icons.more_vert_rounded, color: AppTheme.text(context), size: 22),
          ],
        ),
      ),
    );
  }
}

class FolderRow extends StatelessWidget {
  final String name;
  final String count;
  final VoidCallback? onTap;
  final ValueChanged<String>? onMenu;

  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Row(
          children: [
            Container(
              width: 47,
              height: 47,
              decoration: BoxDecoration(
                color: const Color(0xFF1B2740),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.folder_rounded, color: _blue, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                  ),
                  const SizedBox(height: 5),
                  Text(count, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                ],
              ),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_horiz_rounded, color: AppTheme.text(context), size: 24),
              onSelected: (v) => onMenu?.call(v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'open', child: Text('Aç')),
                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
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
  final FocusNode _focus = FocusNode();
  final List<String> _filters = const ['Tümü', 'PDF', 'Word', 'Excel', 'Diğer'];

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
    return l.endsWith('.pdf') || l.endsWith('.doc') || l.endsWith('.docx') || l.endsWith('.xls') || l.endsWith('.xlsx') || l.endsWith('.txt');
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
      final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'docx', 'doc', 'xlsx', 'xls', 'txt']);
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
          await PdfService.deleteSavedPdf(d.file);
        } else {
          await d.file.delete();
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
        color: on ? const Color(0xFF1B2740) : null,
        child: Row(
          children: [
            if (_sel)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: on ? _blue : AppTheme.sub(context)),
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
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: d.name, sourceFile: d.file, displayFile: d.file)),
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
      await PdfService.deleteSavedPdf(d.file);
      await _load();
    }
  }

  bool _matchFilter(_Doc d) {
    final n = d.name.toLowerCase();
    switch (_filter) {
      case 'PDF':
        return n.endsWith('.pdf');
      case 'Word':
        return n.endsWith('.doc') || n.endsWith('.docx');
      case 'Excel':
        return n.endsWith('.xls') || n.endsWith('.xlsx');
      case 'Diğer':
        return !(n.endsWith('.pdf') || n.endsWith('.doc') || n.endsWith('.docx') || n.endsWith('.xls') || n.endsWith('.xlsx'));
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    _sFilter = _filter;
    _sFolder = _folder;
    _sSort = _sort;
    _sQ = _q;
    const chipBg = Color(0xFF16181F);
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
    final showFolders = _folder == null && q.isEmpty && (_filter == 'Tümü');
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton(
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        elevation: 3,
        shape: const CircleBorder(),
        onPressed: _import,
        child: const Icon(Icons.add_rounded, size: 30),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
          children: [
            if (_sel)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: const Color(0xFF1B2740), borderRadius: BorderRadius.circular(18)),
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
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: txt),
                  ),
                ),
                InkWell(
                  onTap: () => _focus.requestFocus(),
                  child: Icon(Icons.search_rounded, color: txt, size: 27),
                ),
                const SizedBox(width: 18),
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  tooltip: 'Sırala',
                  icon: Icon(Icons.sort_rounded, color: txt, size: 27),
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
                const SizedBox(width: 18),
                InkWell(
                  onTap: _newFolder,
                  child: Icon(Icons.create_new_folder_outlined, color: txt, size: 27),
                ),
              ],
            ),
            const SizedBox(height: 22),
            TextField(
              controller: _qc,
              focusNode: _focus,
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                hintText: 'Dosya ara...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 18),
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
                      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 11),
                      decoration: BoxDecoration(
                        color: sel ? _blue : chipBg,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Text(
                        f,
                        style: TextStyle(
                          color: sel ? Colors.white : txt,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 22),
            if (_loading)
              const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (showFolders)
                for (final f in _folders)
                  FolderRow(
                    name: f,
                    count: '${_docs.where((d) => d.folder == f).length} öğe',
                    onTap: () => setState(() => _folder = f),
                    onMenu: (v) {
                      if (v == 'open') {
                        setState(() => _folder = f);
                      } else {
                        _renameFolder(f);
                      }
                    },
                  ),
              if (showFolders) const SizedBox(height: 8),
              for (final d in list)
                _selWrap(
                  d,
                  DocumentRow(
                  name: d.name,
                  details: '${fmtSize(d.size)}  •  ${_dateTr(d.modified)}',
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
              if (list.isEmpty && !showFolders)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Center(child: Text('Dosya yok', style: TextStyle(color: AppTheme.sub(context)))),
                )
              else if (list.isEmpty && _folders.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Center(child: Text('Dosya eklemek için + düğmesine dokun.', style: TextStyle(color: AppTheme.sub(context)))),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
