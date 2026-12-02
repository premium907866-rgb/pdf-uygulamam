import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'app_settings.dart';
import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'open_handler.dart';
import 'paper_tool.dart';
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;
import 'recent_store.dart';
import 'settings_page.dart';
import 'tools_screen.dart' show PageManagerScreen;

class _Q {
  final String id;
  final String label;
  final IconData icon;
  final Color color;
  const _Q(this.id, this.label, this.icon, this.color);
}

const List<_Q> _catalog = [
  _Q('convert', 'Dönüştür', Icons.sync_rounded, Color(0xFFE5484D)),
  _Q('merge', 'Birleştir', Icons.call_merge_rounded, Color(0xFF3E63DD)),
  _Q('compress', 'Sıkıştır', Icons.compress_rounded, Color(0xFF30A46C)),
  _Q('edit', 'Düzenle', Icons.edit_rounded, Color(0xFFF76B15)),
  _Q('addpage', 'Sayfa Ekle', Icons.add_circle_outline_rounded, Color(0xFFE5A400)),
  _Q('delpage', 'Sayfa Sil', Icons.delete_outline_rounded, Color(0xFFE5484D)),
  _Q('split', 'PDF Böl', Icons.call_split_rounded, Color(0xFF12A594)),
  _Q('lock', 'PDF Kilitle', Icons.lock_outline_rounded, Color(0xFF8E4EC6)),
  _Q('print', 'Yazdır', Icons.print_outlined, Color(0xFF6E56CF)),
  _Q('paper', 'Boş Defter', Icons.menu_book_outlined, Color(0xFFD6409F)),
  _Q('last', 'Son Dosya', Icons.history_rounded, Color(0xFF0090FF)),
  _Q('pick', 'Dosya Aç', Icons.folder_open_rounded, Color(0xFFAB6400)),
];

const List<String> _defaultIds = ['convert', 'merge', 'compress', 'edit', 'addpage', 'delpage'];

_Q _byId(String id) {
  for (final q in _catalog) {
    if (q.id == id) return q;
  }
  return _catalog.first;
}

// Ana sayfa: mockup tasarimi. Baslik, Dosya Sec, 2 sutun hizli islemler (basili tut = degistir), Son Islemler.
class HomeDash extends StatefulWidget {
  final VoidCallback onTools;
  final VoidCallback onFiles;
  final VoidCallback onDone;
  const HomeDash({super.key, required this.onTools, required this.onFiles, required this.onDone});

  @override
  State<HomeDash> createState() => _HomeDashState();
}

class _HomeDashState extends State<HomeDash> {
  List<String> _ids = List<String>.of(_defaultIds);
  List<RecentEntry> _recent = [];

  @override
  void initState() {
    super.initState();
    _loadIds();
    _loadRecent();
  }

  Future<File> _quickFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/home_quick.json');
  }

  Future<void> _loadIds() async {
    try {
      final f = await _quickFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString());
      if (data is List) {
        final ids = data.whereType<String>().toList();
        if (ids.length == 6 && ids.every((i) => _catalog.any((q) => q.id == i)) && mounted) {
          setState(() => _ids = ids);
        }
      }
    } catch (_) {}
  }

  Future<void> _saveIds() async {
    try {
      final f = await _quickFile();
      await f.writeAsString(jsonEncode(_ids));
    } catch (_) {}
  }

  Future<void> _loadRecent() async {
    try {
      var list = await RecentStore.load();
      if (list.isEmpty) {
        final dir = await PdfService.getSavedPdfsDir();
        final tmp = <RecentEntry>[];
        await for (final e in dir.list()) {
          if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
            final st = await e.stat();
            tmp.add(RecentEntry(e.path, e.uri.pathSegments.last, st.modified.millisecondsSinceEpoch, st.size));
          }
        }
        tmp.sort((a, b) => b.ms.compareTo(a.ms));
        list = tmp;
      }
      if (mounted) setState(() => _recent = list.take(3).toList());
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
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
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
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final String name = picked.name;
    return (name: name, bytes: bytes);
  }

  String _stem(String n) {
    final i = n.lastIndexOf('.');
    return i > 0 ? n.substring(0, i) : n;
  }

  Future<void> _openViewer(Uint8List bytes, String title, File? file) async {
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          initialBytes: bytes,
          title: title,
          sourceFile: file,
          displayFile: file,
        ),
      ),
    );
    widget.onDone();
  }

  Future<void> _merge() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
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
    final before = (p.bytes.length / 1024).toStringAsFixed(1);
    final after = (res.bytes.length / 1024).toStringAsFixed(1);
    _msg('Boyut: $before KB → $after KB');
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
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPageOrganizerScreen(bytes: p.bytes, name: p.name)),
    );
    widget.onDone();
  }

  Future<void> _delPage() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PageManagerScreen(bytes: p.bytes, name: p.name)),
    );
    widget.onDone();
  }

  Future<void> _split() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    int total;
    try {
      final d = sfpdf.PdfDocument(inputBytes: p.bytes);
      total = d.pages.count;
      d.dispose();
    } catch (_) {
      _msg('PDF açılamadı.');
      return;
    }
    if (!mounted) return;
    final fromCtrl = TextEditingController(text: '1');
    final toCtrl = TextEditingController(text: '$total');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('PDF Böl ($total sayfa)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: fromCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Başlangıç')),
            const SizedBox(height: 12),
            TextField(controller: toCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bitiş')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Ayır')),
        ],
      ),
    );
    if (ok != true) return;
    final from = int.tryParse(fromCtrl.text.trim()) ?? 1;
    final to = int.tryParse(toCtrl.text.trim()) ?? total;
    final res = await _busy(() async {
      final out = await PdfService.splitOrExtractPages(bytes: p.bytes, startPage: from, endPage: to);
      final name = '${_stem(p.name)}_$from-$to.pdf';
      final saved = await PdfService.saveBytesToLibrary(out, name);
      return (bytes: out, name: name, file: saved);
    });
    if (res == null) return;
    await _openViewer(res.bytes, res.name, res.file);
  }

  Future<void> _lock() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PDF Kilitle'),
        content: TextField(controller: ctrl, obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Yeni şifre')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kilitle')),
        ],
      ),
    );
    if (ok != true || ctrl.text.isEmpty) return;
    final out = await _busy(() async {
      final b = await PdfService.protectWithPassword(bytes: p.bytes, newPassword: ctrl.text);
      await PdfService.saveBytesToLibrary(b, 'Kilitli_${p.name}');
      return b;
    });
    if (out != null) {
      _msg('Kilitli PDF kaydedildi.');
      widget.onDone();
    }
  }

  Future<void> _print() async {
    final p = await _pickPdf();
    if (p == null) return;
    try {
      await PdfService.printPdf(p.bytes, p.name);
    } catch (e) {
      _msg('Yazdırma hatası: $e');
    }
  }

  Future<void> _openRecent(RecentEntry e) async {
    final f = File(e.path);
    if (!await f.exists()) {
      _msg('Dosya bulunamadı.');
      await _loadRecent();
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: e.name, displayFile: f)),
    );
    await _loadRecent();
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
      case 'split':
        _split();
      case 'lock':
        _lock();
      case 'print':
        _print();
      case 'paper':
        PaperTool.run(context).then((_) => widget.onDone());
      case 'last':
        if (_recent.isEmpty) {
          _msg('Henüz dosya yok.');
        } else {
          _openRecent(_recent.first);
        }
      case 'pick':
        _pickFile();
    }
  }

  Future<void> _customize(int slot) async {
    HapticFeedback.mediumImpact();
    final dark = AppTheme.isDark(context);
    final pick = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: dark ? const Color(0xFF16181F) : const Color(0xFFF7F3FF),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.78),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Kısayolu değiştir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final q in _catalog)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: q.color.withValues(alpha: 0.15),
                          child: Icon(q.icon, color: q.color),
                        ),
                        title: Text(q.label),
                        trailing: _ids.contains(q.id) ? const Icon(Icons.check_circle, size: 20) : null,
                        onTap: () => Navigator.pop(ctx, q.id),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: TextButton.icon(
                  onPressed: () => Navigator.pop(ctx, '__reset'),
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('Varsayılana dön'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !mounted) return;
    setState(() {
      if (pick == '__reset') {
        _ids = List<String>.of(_defaultIds);
      } else {
        final i = _ids.indexOf(pick);
        if (i >= 0) {
          final tmp = _ids[slot];
          _ids[slot] = pick;
          _ids[i] = tmp;
        } else {
          _ids[slot] = pick;
        }
      }
    });
    await _saveIds();
  }

  String _ago(int ms) {
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
    if (d.inMinutes < 1) return 'az önce';
    if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
    if (d.inHours < 24) return '${d.inHours} saat önce';
    return '${d.inDays} gün önce';
  }

  String _size(int b) {
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  // ---------------- GÖRÜNÜM ----------------

  Widget _logoBadge() {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFF5C7A), Color(0xFFE5173F)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.5),
        boxShadow: [
          BoxShadow(color: const Color(0xFFE5173F).withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
        ],
      ),
      child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 32),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap, String tip) {
    return Tooltip(
      message: tip,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.glass(context),
            border: Border.all(color: AppTheme.glassBorder(context)),
          ),
          child: Icon(icon, color: AppTheme.accent(context), size: 23),
        ),
      ),
    );
  }

  Widget _illustration() {
    final accent = AppTheme.accent(context);
    return SizedBox(
      width: 150,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.35,
            child: Container(
              width: 146,
              height: 60,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.elliptical(73, 30)),
                border: Border.all(color: accent.withValues(alpha: 0.6), width: 2.2),
              ),
            ),
          ),
          Positioned(
            bottom: 14,
            child: Transform.rotate(
              angle: -0.1,
              child: Container(
                width: 96,
                height: 22,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: AppTheme.glass(context),
                  border: Border.all(color: AppTheme.glassBorder(context)),
                ),
              ),
            ),
          ),
          Transform.rotate(
            angle: 0.2,
            child: Container(
              width: 92,
              height: 116,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFF6B86), Color(0xFFE5173F)],
                ),
                boxShadow: [
                  BoxShadow(color: const Color(0xFFE5173F).withValues(alpha: 0.5), blurRadius: 26, offset: const Offset(0, 10)),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.28),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: const Text(
                      'PDF',
                      style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.2),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 48),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill() {
    final grad = AppTheme.accentGradient(context);
    final on = AppTheme.onAccent(context);
    return Container(
      height: 62,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(31),
        gradient: LinearGradient(colors: grad),
        boxShadow: [
          BoxShadow(color: grad[1].withValues(alpha: 0.42), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(31),
          onTap: _pickFile,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Icon(Icons.folder_open_rounded, color: on, size: 28),
                const SizedBox(width: 14),
                Text('Dosya Seç', style: TextStyle(color: on, fontSize: 20, fontWeight: FontWeight.w700)),
                const Spacer(),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: on.withValues(alpha: 0.18)),
                  child: Icon(Icons.arrow_forward_rounded, color: on, size: 22),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(int slot) {
    final q = _byId(_ids[slot]);
    final dark = AppTheme.isDark(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: AppTheme.glass(context),
        border: Border.all(color: AppTheme.glassBorder(context), width: 1.2),
        boxShadow: dark
            ? null
            : [BoxShadow(color: const Color(0xFF7C4DFF).withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _run(q.id),
          onLongPress: () => _customize(slot),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(q.icon, color: q.color, size: 30),
                  const SizedBox(height: 6),
                  Text(
                    q.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.text(context)),
                  ),
                ],
              ),
              Positioned(
                right: 12,
                child: Icon(Icons.chevron_right_rounded, color: AppTheme.accent(context).withValues(alpha: 0.8), size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _recentCard() {
    final dark = AppTheme.isDark(context);
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: AppTheme.glass(context),
        border: Border.all(color: AppTheme.glassBorder(context), width: 1.2),
        boxShadow: dark
            ? null
            : [BoxShadow(color: const Color(0xFF7C4DFF).withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.access_time_rounded, color: txt, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Son İşlemler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: txt)),
              ),
              TextButton(
                onPressed: widget.onFiles,
                child: Text(
                  'Tümünü Gör →',
                  style: TextStyle(color: AppTheme.accent(context), fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ],
          ),
          if (_recent.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 8, 8, 12),
              child: Text('Henüz işlem yok. Bir dosya seçerek başlayın.', style: TextStyle(color: sub)),
            )
          else
            for (final e in _recent)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openRecent(e),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 46,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFFF5C7A), Color(0xFFE5173F)],
                          ),
                        ),
                        child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: txt)),
                            const SizedBox(height: 2),
                            Text('${_size(e.size)} • ${_ago(e.ms)}', style: TextStyle(fontSize: 12.5, color: sub)),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        icon: Icon(Icons.more_vert_rounded, color: sub),
                        onSelected: (v) async {
                          if (v == 'remove') {
                            await RecentStore.remove(e.path);
                            await _loadRecent();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'remove', child: Text('Geçmişten kaldır')),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Row(
          children: [
            _logoBadge(),
            const Spacer(),
            _circleBtn(
              dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              () {
                AppSettings.themeMode.value = dark ? 1 : 2;
                AppSettings.save();
              },
              dark ? 'Aydınlık tema' : 'Karanlık tema',
            ),
            const SizedBox(width: 10),
            _circleBtn(Icons.settings_outlined, () {
              Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()));
            }, 'Ayarlar'),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 150,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('PDF İşlemlerinizi', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: txt, height: 1.1)),
                    ShaderMask(
                      shaderCallback: (r) => LinearGradient(colors: AppTheme.accentGradient(context)).createShader(r),
                      child: const Text(
                        'Hızlı Yapın',
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white, height: 1.15),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Dönüştür, düzenle, birleştir ve daha fazlası...', style: TextStyle(fontSize: 13.5, color: sub)),
                  ],
                ),
              ),
              _illustration(),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _pill(),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 2.15,
          children: [for (var i = 0; i < 6; i++) _tile(i)],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 14),
          child: Center(
            child: Text('Kısayolu değiştirmek için kutuya basılı tutun', style: TextStyle(fontSize: 11.5, color: sub)),
          ),
        ),
        _recentCard(),
      ],
    );
  }
}
