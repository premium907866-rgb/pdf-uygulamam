import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;
import 'open_handler.dart';
import 'library_picker.dart';
import 'add_pages.dart';
import 'export_sheet.dart';
import 'img_pdf.dart';
import 'recent_store.dart';
import 'tools_screen.dart' show FileManagerScreen;

class _QuickTool {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const _QuickTool(this.id, this.label, this.icon, this.color);
}

const List<_QuickTool> _catalog = [
  _QuickTool('open', 'PDF Ac', Icons.folder_open, Color(0xFFE53935)),
  _QuickTool('doc', 'Belge Ac', Icons.description, Color(0xFF3949AB)),
  _QuickTool('photo', 'Foto -> PDF', Icons.photo_camera_back, Color(0xFF1E88E5)),
  _QuickTool('text', 'Metin -> PDF', Icons.note_add, Color(0xFF00897B)),
  _QuickTool('merge', 'Birlestir', Icons.call_merge, Color(0xFF5E35B1)),
  _QuickTool('compress', 'Sikistir', Icons.compress, Color(0xFFF57C00)),
  _QuickTool('sign', 'Imzala / Bol', Icons.edit_document, Color(0xFF388E3C)),
  _QuickTool('last', 'Son Dosya', Icons.history, Color(0xFF6D4C41)),
];

const List<String> _defaultIds = [
  'open',
  'photo',
  'text',
  'merge',
  'compress',
  'sign',
];

_QuickTool? _toolById(String id) {
  for (final t in _catalog) {
    if (t.id == id) return t;
  }
  return null;
}

class _PdfInfo {
  final File file;
  final String name;
  final String lower;
  final int size;
  final DateTime modified;
  _PdfInfo(this.file, this.name, this.size, this.modified)
      : lower = name.toLowerCase();
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final ImagePicker _imagePicker = ImagePicker();
  List<_PdfInfo> _files = [];
  List<String> _toolIds = List<String>.of(_defaultIds);
  String _filter = '';
  bool _loading = false;
  double? _dl;
  List<_PdfInfo> _recents = [];
  int _tab = 0;
  Set<String> _favs = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTools();
    _loadFavs();
    _refreshLibrary();
  }

  bool _picking = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _picking && mounted) {
      setState(() => _loading = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<PlatformFile?> _pick({
    required FileType type,
    List<String>? allowedExtensions,
  }) async {
    _picking = true;
    if (mounted) setState(() => _loading = true);
    try {
      return await FilePicker.pickFile(
        type: type,
        allowedExtensions: allowedExtensions,
      );
    } finally {
      _picking = false;
      if (mounted && _dl == null) setState(() => _loading = false);
    }
  }

  Future<File> _toolsFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/quick_tools.json');
  }

  Future<void> _loadTools() async {
    try {
      final f = await _toolsFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List) {
          final ids = data
              .whereType<String>()
              .where((id) => _toolById(id) != null)
              .toList();
          if (ids.isNotEmpty && mounted) {
            setState(() => _toolIds = ids);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _saveTools() async {
    try {
      final f = await _toolsFile();
      await f.writeAsString(jsonEncode(_toolIds));
    } catch (_) {}
  }

  Future<void> _loadRecents() async {
    try {
      final list = await RecentStore.load();
      final infos = <_PdfInfo>[];
      for (final e in list) {
        infos.add(_PdfInfo(File(e.path), e.name, e.size,
            DateTime.fromMillisecondsSinceEpoch(e.ms)));
      }
      if (mounted) setState(() => _recents = infos);
    } catch (_) {}
  }

  Future<void> _refreshLibrary() async {
    _loadRecents();
    try {
      final dir = await PdfService.getSavedPdfsDir();
      final infos = <_PdfInfo>[];
      await for (final e in dir.list()) {
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          final st = await e.stat();
          infos.add(_PdfInfo(e, e.uri.pathSegments.last, st.size, st.modified));
        }
      }
      infos.sort((a, b) => b.modified.compareTo(a.modified));
      if (mounted) setState(() => _files = infos);
    } catch (_) {}
  }

  void _showMsg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(text)));
  }

  Future<void> _openViewer(
    Uint8List bytes,
    String title, {
    File? sourceFile,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: bytes,
          title: title,
          sourceFile: sourceFile,
        ),
      ),
    );
    await _refreshLibrary();
  }

  // OPTİMİZASYON: Dosyayı RAM'e almadan doğrudan disk üzerinden 0.05 sn'de açar.
  Future<void> _openInfo(_PdfInfo info) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          title: info.name,
          sourceFile: info.file,
          displayFile: info.file,
        ),
      ),
    );
    await _refreshLibrary();
  }

  Future<void> _pickAndOpenPdf() async {
    final picked = await _pick(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final path = picked.path;
    if (path != null && path.isNotEmpty && await File(path).exists()) {
      if (mounted) setState(() => _loading = true);
      final adopted = await RecentStore.adopt(File(path), picked.name);
      if (!mounted) return;
      setState(() => _loading = false);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            title: picked.name,
            displayFile: adopted,
          ),
        ),
      );
      await _refreshLibrary();
      return;
    }

    setState(() => _loading = true);
    try {
      final got = await RecentStore.materialize(picked, (v) {
        if (mounted) setState(() => _dl = v);
      });
      if (!mounted) return;
      setState(() {
        _loading = false;
        _dl = null;
      });
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            title: picked.name,
            displayFile: got,
          ),
        ),
      );
      await _refreshLibrary();
    } catch (e) {
      _showMsg('Dosya acilamadi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _openAnyDoc() async {
    final picked = await _pick(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'txt'],
    );
    if (picked == null) return;
    final path = picked.path;
    if (path != null &&
        path.isNotEmpty &&
        picked.name.toLowerCase().endsWith('.pdf') &&
        await File(path).exists()) {
      if (!mounted) return;
      await OpenHandler.open(context, path, picked.name);
      await _refreshLibrary();
      return;
    }

    setState(() => _loading = true);
    try {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() => _loading = false);
      await OpenHandler.openBytes(context, bytes, picked.name);
      await _refreshLibrary();
    } catch (e) {
      _showMsg('Dosya acilamadi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<File> _favFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/favorites.json');
  }

  Future<void> _loadFavs() async {
    try {
      final f = await _favFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List && mounted) {
          setState(() => _favs = data.whereType<String>().toSet());
        }
      }
    } catch (_) {}
  }

  Future<void> _toggleFav(_PdfInfo info) async {
    setState(() {
      if (!_favs.add(info.name)) _favs.remove(info.name);
    });
    try {
      final f = await _favFile();
      await f.writeAsString(jsonEncode(_favs.toList()));
    } catch (_) {}
  }

  Future<void> _importToLibrary() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.isEmpty) return;
    setState(() => _loading = true);
    try {
      for (final f in files) {
        final bytes = await f.readAsBytes();
        await PdfService.saveBytesToLibrary(bytes, f.name as String);
      }
      _showMsg('${files.length} PDF kütüphaneye aktarıldı.');
      await _refreshLibrary();
    } catch (e) {
      _showMsg('İçe aktarma hatası: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addMenu() async {
    final choice = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('PDF Aç'),
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Belge Aç (Word, Excel, Metin)'),
              onTap: () => Navigator.pop(ctx, 'doc'),
            ),
            ListTile(
              leading: const Icon(Icons.file_download_outlined),
              title: const Text('Kütüphaneye PDF İçe Aktar'),
              onTap: () => Navigator.pop(ctx, 'import'),
            ),
          ],
        ),
      ),
    );
    if (choice == 'open') {
      await _pickAndOpenPdf();
    } else if (choice == 'doc') {
      await _openAnyDoc();
    } else if (choice == 'import') {
      await _importToLibrary();
    }
  }

  Future<void> _openLast() async {
    if (_files.isEmpty) {
      _showMsg('Henüz kayıtlı PDF yok.');
      return;
    }
    await _openInfo(_files.first);
  }

  Future<void> _imagesToPdfFlow() async {
    final source = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden Coklu Fotograf Sec'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Kameradan Belge Cek'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final List<Uint8List> imageBytesList = [];
    if (source == 'gallery') {
      final images = await _imagePicker.pickMultiImage(imageQuality: 92);
      for (final img in images) {
        imageBytesList.add(await img.readAsBytes());
      }
    } else {
      final photo = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo != null) {
        imageBytesList.add(await photo.readAsBytes());
      }
    }
    if (imageBytesList.isEmpty) return;

    setState(() => _loading = true);
    try {
      if (mounted) setState(() => _loading = false);
      final pdfBytes = await ImgPdf.edit(context, imageBytesList);
      if (pdfBytes == null) return;
      if (mounted) setState(() => _loading = true);
      final name = 'Tarama_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await PdfService.saveBytesToLibrary(pdfBytes, name);
      if (!mounted) return;
      setState(() => _loading = false);
      await _openViewer(pdfBytes, name, sourceFile: file);
    } catch (e) {
      _showMsg('Fotograf PDF\'e donusturulemedi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _textToPdfFlow() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Metinden PDF Olustur'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Baslik',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: bodyCtrl,
                maxLines: 7,
                decoration: const InputDecoration(
                  labelText: 'Icerik',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Iptal'),
          ),
          FilledButton(
            onPressed: () {
              if (bodyCtrl.text.trim().isEmpty && titleCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Olustur'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    setState(() => _loading = true);
    try {
      final bytes = await PdfService.createPdfFromText(
        title: titleCtrl.text,
        body: bodyCtrl.text,
      );
      final fileName = titleCtrl.text.trim().isNotEmpty
          ? '${titleCtrl.text.trim()}.pdf'
          : 'Not_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = await PdfService.saveBytesToLibrary(bytes, fileName);
      if (!mounted) return;
      setState(() => _loading = false);
      await _openViewer(bytes, fileName, sourceFile: file);
    } catch (e) {
      _showMsg('PDF olusturma hatasi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _mergePdfsFlow() async {
    final lf = await LibraryPicker.ask(context, multi: true);
    if (lf != null) {
      if (lf.length < 2) {
        if (lf.isNotEmpty) _showMsg('Birlestirmek icin en az 2 PDF secmelisiniz.');
        return;
      }
      setState(() => _loading = true);
      try {
        final list = <Uint8List>[];
        for (final f in lf) {
          list.add(await f.readAsBytes());
        }
        final merged = await ProViewerOps.merge(list);
        final name = 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf';
        final saved = await PdfService.saveBytesToLibrary(merged, name);
        if (!mounted) return;
        setState(() => _loading = false);
        _showMsg('${lf.length} PDF basariyla birlestirildi.');
        await _openViewer(merged, name, sourceFile: saved);
      } catch (e) {
        _showMsg('Birlestirme hatasi: $e');
      } finally {
        if (mounted && _loading) setState(() => _loading = false);
      }
      return;
    }
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (files.length < 2) {
      if (files.isNotEmpty) {
        _showMsg('Birlestirmek icin en az 2 PDF secmelisiniz.');
      }
      return;
    }

    setState(() => _loading = true);
    try {
      final bytesList = <Uint8List>[];
      for (final f in files) {
        bytesList.add(await f.readAsBytes());
      }
      final merged = await ProViewerOps.merge(bytesList);
      final name = 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final saved = await PdfService.saveBytesToLibrary(merged, name);
      if (!mounted) return;
      setState(() => _loading = false);
      _showMsg('${files.length} PDF basariyla birlestirildi.');
      await _openViewer(merged, name, sourceFile: saved);
    } catch (e) {
      _showMsg('Birlestirme hatasi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  Future<void> _compressFlow() async {
    final lf = await LibraryPicker.ask(context);
    if (lf != null) {
      if (lf.isEmpty) return;
      setState(() => _loading = true);
      try {
        final orig = await lf.first.readAsBytes();
        final comp = await ProViewerOps.compress(orig, null);
        final name = 'Sikistirilmis_${lf.first.uri.pathSegments.last}';
        final saved = await PdfService.saveBytesToLibrary(comp, name);
        if (!mounted) return;
        setState(() => _loading = false);
        _showMsg('Boyut: ${(orig.length / 1024).toStringAsFixed(1)} KB -> ${(comp.length / 1024).toStringAsFixed(1)} KB');
        await _openViewer(comp, name, sourceFile: saved);
      } catch (e) {
        _showMsg('Sikistirma hatasi: $e');
      } finally {
        if (mounted && _loading) setState(() => _loading = false);
      }
      return;
    }
    final picked = await _pick(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;

    setState(() => _loading = true);
    try {
      final orig = await picked.readAsBytes();
      final comp = await ProViewerOps.compress(orig, null);
      final beforeKb = (orig.length / 1024).toStringAsFixed(1);
      final afterKb = (comp.length / 1024).toStringAsFixed(1);
      final name = 'Sikistirilmis_${picked.name}';
      final saved = await PdfService.saveBytesToLibrary(comp, name);
      if (!mounted) return;
      setState(() => _loading = false);
      _showMsg('Boyut: $beforeKb KB -> $afterKb KB');
      await _openViewer(comp, name, sourceFile: saved);
    } catch (e) {
      _showMsg('Sikistirma hatasi: $e');
    } finally {
      if (mounted && _loading) setState(() => _loading = false);
    }
  }

  void _runTool(String id) {
    switch (id) {
      case 'open':
      case 'sign':
        _pickAndOpenPdf();
      case 'doc':
        _openAnyDoc();
      case 'photo':
        _imagesToPdfFlow();
      case 'text':
        _textToPdfFlow();
      case 'merge':
        _mergePdfsFlow();
      case 'compress':
        _compressFlow();
      case 'last':
        _openLast();
    }
  }

  Future<void> _customize() async {
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CustomizeSheet(initial: _toolIds),
    );
    if (result != null && result.isNotEmpty) {
      setState(() => _toolIds = result);
      await _saveTools();
    }
  }

  Future<void> _renameInfo(_PdfInfo info) async {
    final ctrl = TextEditingController(text: info.name.replaceAll('.pdf', ''));
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Yeniden Adlandir'),
        content: TextField(controller: ctrl),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Iptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (newName != null && newName.trim().isNotEmpty) {
      await PdfService.renameSavedPdf(info.file, newName);
      await _refreshLibrary();
    }
  }

  Future<void> _restoreInfo(_PdfInfo info) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Önceki sürüme dönülsün mü?'),
        content: const Text(
          'Dosya, son kaydetmeden önceki haline döner. '
          'Şimdiki hali yedek olarak saklanır; tekrar basıp geri dönebilirsiniz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Dön'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final done = await PdfService.restoreBackup(info.file);
    _showMsg(done ? 'Önceki sürüme dönüldü.' : 'Yedek bulunamadı.');
    await _refreshLibrary();
  }

  Widget _fileTile(_PdfInfo info) {
    final kb = info.size >= 1048576
        ? '${(info.size / 1048576).toStringAsFixed(1).replaceAll('.', ',')} MB'
        : '${(info.size / 1024).toStringAsFixed(1).replaceAll('.', ',')} KB';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF2A1518),
          child: Icon(Icons.picture_as_pdf, color: Colors.red.shade700),
        ),
        title: Text(info.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(kb),
        onTap: () => _openInfo(info),
        trailing: PopupMenuButton<String>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
          onSelected: (action) async {
            if (action == 'share') {
              final bytes = await info.file.readAsBytes();
              await PdfService.sharePdf(bytes, info.name);
            } else if (action == 'fav') {
              await _toggleFav(info);
            } else if (action == 'unrecent') {
              await RecentStore.remove(info.file.path);
              await _refreshLibrary();
            } else if (action == 'unrecent_all') {
              await RecentStore.clearAll();
              await _refreshLibrary();
            } else if (action == 'export') {
              await ExportSheet.show(context, info.file, info.name);
            } else if (action == 'addpages') {
              await AddPages.show(context, info.file);
              await _refreshLibrary();
            } else if (action == 'restore') {
              await _restoreInfo(info);
            } else if (action == 'rename') {
              await _renameInfo(info);
            } else if (action == 'delete') {
              await PdfService.deleteSavedPdf(info.file);
              await _refreshLibrary();
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'fav',
              child: Text(_favs.contains(info.name) ? 'Favorilerden Çıkar' : 'Favorilere Ekle'),
            ),
            PopupMenuItem(value: 'share', child: Text('Paylaş')),
            const PopupMenuItem(value: 'addpages', child: Text('Sayfa ekle…')),
            const PopupMenuItem(value: 'export', child: Text('Dışa aktar…')),
            if (_tab == 1) const PopupMenuItem(value: 'unrecent', child: Text('Geçmişten kaldır')),
            if (_tab == 1) const PopupMenuItem(value: 'unrecent_all', child: Text('Geçmişi temizle')),
            PopupMenuItem(value: 'rename', child: Text('Yeniden Adlandir')),
            if (File(PdfService.backupPathFor(info.file)).existsSync())
              const PopupMenuItem(
                value: 'restore',
                child: Text('Önceki Sürüme Dön'),
              ),
            PopupMenuItem(
              value: 'delete',
              child: Text('Sil', style: TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _filter.toLowerCase();
    var base = _files;
    if (_tab == 1) base = _recents.isNotEmpty ? _recents : _files.take(10).toList();
    if (_tab == 2) {
      final all = <_PdfInfo>[..._files];
      for (final r in _recents) {
        if (!all.any((x) => x.file.path == r.file.path)) all.add(r);
      }
      base = all.where((f) => _favs.contains(f.name)).toList();
    }
    final filtered =
        q.isEmpty ? base : base.where((f) => f.lower.contains(q)).toList();
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        );
    final tools = <_QuickTool>[];
    for (final id in _toolIds) {
      final t = _toolById(id);
      if (t != null) tools.add(t);
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 0,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshLibrary,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Kütüphanem (${filtered.length})', style: titleStyle),
                        const SizedBox(height: 8),
                        TextField(
                          decoration: InputDecoration(
                            hintText: 'Kayıtlı PDF ara...',
                            prefixIcon: const Icon(Icons.search),
                            isDense: true,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onChanged: (v) => setState(() => _filter = v),
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final e in const ['Tümü', 'Son Kullanılanlar', 'Favoriler'].asMap().entries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(e.value),
                                    selected: _tab == e.key,
                                    onSelected: (_) {
                                      if (e.key == 3) {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(builder: (_) => const FileManagerScreen()),
                                        );
                                      } else {
                                        setState(() => _tab = e.key);
                                      }
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
                if (filtered.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36),
                      child: Column(
                        children: [
                          Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 56,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Henüz kayıtlı PDF yok.\nAşağıdaki Araçlar sekmesinden veya + düğmesinden başlayabilirsiniz.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => _fileTile(filtered[i]),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
          if (_loading)
            Container(
              color: Colors.black38,
              child: Center(
                child: _dl == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text(
                            'Dosya alınıyor… (Drive dosyaları biraz sürebilir)',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 220,
                            child: LinearProgressIndicator(value: _dl),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Dosya alınıyor… %${((_dl ?? 0) * 100).round()}',
                            style: const TextStyle(color: Colors.white),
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

class _QuickCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickCard({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 30),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomizeSheet extends StatefulWidget {
  final List<String> initial;
  const _CustomizeSheet({required this.initial});

  @override
  State<_CustomizeSheet> createState() => _CustomizeSheetState();
}

class _CustomizeSheetState extends State<_CustomizeSheet> {
  late List<String> _order;
  late Set<String> _on;

  @override
  void initState() {
    super.initState();
    _on = widget.initial.toSet();
    _order = [
      ...widget.initial,
      ..._catalog.map((t) => t.id).where((id) => !_on.contains(id)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                'Hizli Araclari Duzenle',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Anahtarla ac/kapat. Siralamak icin satiri basili tutup surukleyin.',
              ),
            ),
            Expanded(
              child: ReorderableListView(
                onReorder: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final id = _order.removeAt(oldIndex);
                    _order.insert(newIndex, id);
                  });
                },
                children: [
                  for (final id in _order)
                    SwitchListTile(
                      key: ValueKey(id),
                      secondary: Icon(_toolById(id)!.icon, color: _toolById(id)!.color),
                      title: Text(_toolById(id)!.label),
                      value: _on.contains(id),
                      onChanged: (v) => setState(() {
                        if (v) {
                          _on.add(id);
                        } else {
                          _on.remove(id);
                        }
                      }),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, List<String>.of(_defaultIds)),
                    child: const Text('Varsayilan'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      final result = _order.where(_on.contains).toList();
                      if (result.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text('En az bir arac secin.')),
                        );
                        return;
                      }
                      Navigator.pop(context, result);
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
