import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'studio_export.dart';
import 'studio_models.dart';

class _B {
  String type;
  final TextEditingController c;
  Uint8List? img;
  _B(this.type, String text, [this.img]) : c = TextEditingController(text: text);
}

// Belge yazıcı (Word tarzı): başlık, alt başlık, paragraf, madde işareti, resim. PDF ve DOCX çıktı.
class DocEditorScreen extends StatefulWidget {
  const DocEditorScreen({super.key});

  @override
  State<DocEditorScreen> createState() => _DocEditorScreenState();
}

class _DocEditorScreenState extends State<DocEditorScreen> {
  final TextEditingController _title = TextEditingController(text: 'Belge');
  final List<_B> _blocks = [_B('h1', 'Başlık'), _B('p', '')];
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    for (final b in _blocks) {
      b.c.dispose();
    }
    super.dispose();
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  List<DBlock> get _model => [for (final b in _blocks) DBlock(b.type, b.c.text, b.img)];

  String get _safeName {
    const m = {'ç': 'c', 'Ç': 'C', 'ı': 'i', 'İ': 'I', 'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ö': 'o', 'Ö': 'O', 'ü': 'u', 'Ü': 'U'};
    var o = _title.text.trim().isEmpty ? 'Belge' : _title.text.trim();
    m.forEach((k, v) => o = o.replaceAll(k, v));
    return o.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '').trim().replaceAll(' ', '_');
  }

  Future<void> _addImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (x == null) return;
    final b = await x.readAsBytes();
    if (!mounted) return;
    setState(() => _blocks.add(_B('img', '', b)));
  }

  Future<void> _export() async {
    final c = await showModalBottomSheet<String>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: const Text('PDF olarak kaydet (Kütüphane)'), onTap: () => Navigator.pop(ctx, 'pdf')),
            ListTile(leading: const Icon(Icons.description_outlined), title: const Text('Word (.docx) olarak paylaş / kaydet'), onTap: () => Navigator.pop(ctx, 'docx')),
          ],
        ),
      ),
    );
    if (c == null) return;
    setState(() => _busy = true);
    try {
      if (c == 'pdf') {
        final bytes = await StudioExport.docToPdf(_title.text, _model);
        final name = '$_safeName.pdf';
        final f = await PdfService.saveBytesToLibrary(bytes, name);
        if (!mounted) return;
        setState(() => _busy = false);
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: f)));
      } else {
        final bytes = StudioExport.docToDocx(_title.text, _model);
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/$_safeName.docx');
        await f.writeAsBytes(bytes);
        if (!mounted) return;
        setState(() => _busy = false);
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
      }
    } catch (e) {
      _msg('Oluşturulamadı: $e');
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  TextStyle _style(String t) {
    switch (t) {
      case 'h1':
        return const TextStyle(fontSize: 24, fontWeight: FontWeight.w800);
      case 'h2':
        return const TextStyle(fontSize: 19, fontWeight: FontWeight.w700);
      default:
        return const TextStyle(fontSize: 15.5, height: 1.4);
    }
  }

  Widget _block(int i) {
    final b = _blocks[i];
    return Card(
      key: ObjectKey(b),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: b.type == 'img'
                  ? Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Image.memory(b.img!, height: 160, fit: BoxFit.contain))
                  : TextField(
                      controller: b.c,
                      maxLines: null,
                      style: _style(b.type),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        filled: false,
                        hintText: b.type == 'h1' ? 'Başlık' : (b.type == 'h2' ? 'Alt başlık' : (b.type == 'b' ? 'Her satır bir madde' : 'Yazınız…')),
                        prefixText: b.type == 'b' ? '•  ' : null,
                      ),
                    ),
            ),
            PopupMenuButton<String>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (v) => setState(() {
                if (v == 'up' && i > 0) {
                  _blocks.insert(i - 1, _blocks.removeAt(i));
                } else if (v == 'down' && i < _blocks.length - 1) {
                  _blocks.insert(i + 1, _blocks.removeAt(i));
                } else if (v == 'del') {
                  _blocks.removeAt(i).c.dispose();
                } else if (v == 'h1' || v == 'h2' || v == 'p' || v == 'b') {
                  b.type = v;
                }
              }),
              itemBuilder: (_) => [
                if (b.type != 'img') ...const [
                  PopupMenuItem(value: 'h1', child: Text('Başlık')),
                  PopupMenuItem(value: 'h2', child: Text('Alt başlık')),
                  PopupMenuItem(value: 'p', child: Text('Paragraf')),
                  PopupMenuItem(value: 'b', child: Text('Madde işareti')),
                  PopupMenuDivider(),
                ],
                const PopupMenuItem(value: 'up', child: Text('Yukarı taşı')),
                const PopupMenuItem(value: 'down', child: Text('Aşağı taşı')),
                const PopupMenuItem(value: 'del', child: Text('Sil', style: TextStyle(color: Colors.red))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Belge Yaz'),
        actions: [IconButton(tooltip: 'Dışa aktar', icon: const Icon(Icons.ios_share), onPressed: _busy ? null : _export)],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                TextField(
                  controller: _title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(hintText: 'Belge adı / başlığı', border: InputBorder.none, filled: false),
                ),
                const Divider(),
                for (var i = 0; i < _blocks.length; i++) _block(i),
                const SizedBox(height: 70),
              ],
            ),
          ),
          Material(
            color: Theme.of(context).colorScheme.surfaceContainer,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    ActionChip(avatar: const Icon(Icons.title, size: 18), label: const Text('Başlık'), onPressed: () => setState(() => _blocks.add(_B('h1', '')))),
                    ActionChip(avatar: const Icon(Icons.text_fields, size: 18), label: const Text('Alt başlık'), onPressed: () => setState(() => _blocks.add(_B('h2', '')))),
                    ActionChip(avatar: const Icon(Icons.notes, size: 18), label: const Text('Paragraf'), onPressed: () => setState(() => _blocks.add(_B('p', '')))),
                    ActionChip(avatar: const Icon(Icons.format_list_bulleted, size: 18), label: const Text('Madde'), onPressed: () => setState(() => _blocks.add(_B('b', '')))),
                    ActionChip(avatar: const Icon(Icons.image_outlined, size: 18), label: const Text('Resim'), onPressed: _addImage),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
