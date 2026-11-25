import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// PDF icindeki vurgu, altini cizme, not ve yorumlari tek listede toplar.
class NotesList {
  static Future<void> pick(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    await show(context, bytes, picked.name);
  }

  static Future<void> showFile(BuildContext context, File f, String title) async {
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    await show(context, bytes, title);
  }

  static Future<void> show(BuildContext context, Uint8List bytes, String title) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _NotesScreen(bytes: bytes, title: title)),
    );
  }
}

class _Note {
  final int page;
  final String kind;
  final String text;
  _Note(this.page, this.kind, this.text);
}

class _NotesScreen extends StatefulWidget {
  final Uint8List bytes;
  final String title;
  const _NotesScreen({required this.bytes, required this.title});

  @override
  State<_NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<_NotesScreen> {
  bool _loading = true;
  String? _error;
  final List<_Note> _items = [];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 100), _load);
  }

  String _kind(dynamic a) {
    final t = a.runtimeType.toString();
    if (t.contains('TextMarkup')) {
      var s = '';
      try {
        s = '${a.textMarkupAnnotationType}'.toLowerCase();
      } catch (_) {}
      if (s.contains('underline')) return 'Altı çizili';
      if (s.contains('strike')) return 'Üstü çizili';
      if (s.contains('squiggly')) return 'Dalgalı çizgi';
      return 'Vurgu';
    }
    if (t.contains('Ink')) return 'Çizim';
    if (t.contains('Popup')) return 'Not';
    if (t.contains('Rubber') || t.contains('Free')) return 'Yazı';
    if (t.contains('Link')) return '';
    if (t.contains('Widget') || t.contains('Field')) return '';
    return 'Not';
  }

  // Vurgunun kapsadigi kelimeleri sayfa metninden bulur (surume bagli olmayan yol).
  String _markedText(dynamic lines, dynamic annBounds) {
    try {
      final Rect ab = annBounds as Rect;
      final words = <String>[];
      for (final dynamic line in lines as List) {
        final dynamic wc = line.wordCollection;
        for (final dynamic w in wc as List) {
          final Rect wb = w.bounds as Rect;
          if (ab.contains(wb.center)) words.add('${w.text}');
        }
      }
      return words.join(' ').trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _load() async {
    try {
      final doc = sf.PdfDocument(inputBytes: widget.bytes);
      try {
        final ext = sf.PdfTextExtractor(doc);
        for (var i = 0; i < doc.pages.count; i++) {
          final dynamic anns = doc.pages[i].annotations;
          final int n = anns.count as int;
          dynamic lines;
          for (var j = 0; j < n; j++) {
            final dynamic a = anns[j];
            final k = _kind(a);
            if (k.isEmpty) continue;
            var text = '';
            try {
              text = '${a.text}'.trim();
            } catch (_) {}
            var marked = '';
            if (k == 'Vurgu' || k == 'Altı çizili' || k == 'Üstü çizili' || k == 'Dalgalı çizgi') {
              try {
                lines ??= ext.extractTextLines(startPageIndex: i, endPageIndex: i);
                marked = _markedText(lines, a.bounds);
              } catch (_) {}
            }
            final shown = [marked, text].where((e) => e.isNotEmpty).join('\nNot: ');
            _items.add(_Note(i + 1, k, shown));
          }
        }
      } finally {
        doc.dispose();
      }
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  String get _all => _items
      .map((e) => 'Sayfa ${e.page} (${e.kind})${e.text.isEmpty ? '' : ': ${e.text}'}')
      .join('\n\n');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vurgu ve Notlar'),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'Hepsini kopyala',
              icon: const Icon(Icons.copy_all),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _all));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Liste kopyalandı.')),
                );
              },
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Okunamadı: $_error')))
              : _items.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Bu PDF\'te vurgu veya not bulunamadı.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final e = _items[i];
                        return ListTile(
                          leading: CircleAvatar(
                            radius: 16,
                            child: Text('${e.page}', style: const TextStyle(fontSize: 12)),
                          ),
                          title: Text(e.kind),
                          subtitle: e.text.isEmpty ? null : Text(e.text),
                        );
                      },
                    ),
    );
  }
}
