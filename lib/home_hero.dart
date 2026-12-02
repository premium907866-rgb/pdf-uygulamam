import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'open_handler.dart';
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;
import 'recent_store.dart';
import 'tools_screen.dart' show PageManagerScreen;

// Ana ekranin ustundeki karsilama alani: baslik, "Dosya Sec" dugmesi ve hizli islem kutulari.
class HomeHero extends StatefulWidget {
  final VoidCallback onTools;
  final VoidCallback onDone;
  const HomeHero({super.key, required this.onTools, required this.onDone});

  @override
  State<HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends State<HomeHero> {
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

  Widget _illustration(BuildContext context) {
    final accent = AppTheme.accent(context);
    return SizedBox(
      width: 112,
      height: 112,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.35,
            child: Container(
              width: 108,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.elliptical(54, 22)),
                border: Border.all(color: accent.withValues(alpha: 0.55), width: 2),
              ),
            ),
          ),
          Transform.rotate(
            angle: 0.16,
            child: Container(
              width: 68,
              height: 86,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFF6B86), Color(0xFFE5173F)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFE5173F).withValues(alpha: 0.45),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'PDF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 34),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(BuildContext context) {
    final grad = AppTheme.accentGradient(context);
    final on = AppTheme.onAccent(context);
    return Container(
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(colors: grad),
        boxShadow: [
          BoxShadow(
            color: grad[1].withValues(alpha: 0.40),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: _pickFile,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Row(
              children: [
                Icon(Icons.folder_open_rounded, color: on, size: 26),
                const SizedBox(width: 12),
                Text(
                  'Dosya Seç',
                  style: TextStyle(color: on, fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on.withValues(alpha: 0.18),
                  ),
                  child: Icon(Icons.arrow_forward_rounded, color: on, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String label, Color color, VoidCallback onTap) {
    final dark = AppTheme.isDark(context);
    return Container(
      width: 94,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: AppTheme.glass(context),
        border: Border.all(color: AppTheme.glassBorder(context)),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF7C4DFF).withValues(alpha: 0.10),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(height: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.text(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    final sub = AppTheme.sub(context);
    final tiles = <(IconData, String, Color, VoidCallback)>[
      (Icons.sync_rounded, 'Dönüştür', const Color(0xFFE5484D), widget.onTools),
      (Icons.call_merge_rounded, 'Birleştir', const Color(0xFF3E63DD), _merge),
      (Icons.compress_rounded, 'Sıkıştır', const Color(0xFF30A46C), _compress),
      (Icons.edit_rounded, 'Düzenle', const Color(0xFFF76B15), _edit),
      (Icons.add_circle_outline_rounded, 'Sayfa Ekle', const Color(0xFFE5A400), _addPage),
      (Icons.delete_outline_rounded, 'Sayfa Sil', const Color(0xFFE5484D), _delPage),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 112,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'PDF İşlemlerinizi',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: txt,
                          height: 1.1,
                        ),
                      ),
                      ShaderMask(
                        shaderCallback: (r) =>
                            LinearGradient(colors: AppTheme.accentGradient(context)).createShader(r),
                        child: const Text(
                          'Hızlı Yapın',
                          style: TextStyle(
                            fontSize: 27,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Dönüştür, düzenle, birleştir ve daha fazlası...',
                        style: TextStyle(fontSize: 12.5, color: sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _illustration(context),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _pill(context),
          const SizedBox(height: 12),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: tiles.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (ctx, i) {
                final t = tiles[i];
                return _tile(ctx, t.$1, t.$2, t.$3, t.$4);
              },
            ),
          ),
        ],
      ),
    );
  }
}
