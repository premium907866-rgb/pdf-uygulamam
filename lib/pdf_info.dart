import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'app_theme.dart';

const List<(String, String)> _fields = [
  ('title', 'Başlık'),
  ('author', 'Yazar'),
  ('subject', 'Konu'),
  ('keywords', 'Anahtar kelimeler'),
  ('creator', 'Oluşturan uygulama'),
  ('producer', 'PDF üretici'),
];

Future<Map<String, String>> _readInfo(Uint8List bytes) => Isolate.run(() {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final dynamic di = doc.documentInformation;
        String g(String k) {
          try {
            switch (k) {
              case 'title':
                return '${di.title}';
              case 'author':
                return '${di.author}';
              case 'subject':
                return '${di.subject}';
              case 'keywords':
                return '${di.keywords}';
              case 'creator':
                return '${di.creator}';
              case 'producer':
                return '${di.producer}';
              case 'created':
                return '${di.creationDate}'.split('.').first;
              case 'modified':
                return '${di.modificationDate}'.split('.').first;
            }
          } catch (_) {}
          return '';
        }

        return {
          for (final f in _fields) f.$1: g(f.$1),
          'created': g('created'),
          'modified': g('modified'),
          'pages': '${doc.pages.count}',
        };
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> _writeInfo(Uint8List bytes, Map<String, String> v) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final dynamic di = doc.documentInformation;
        void s(void Function() f) {
          try {
            f();
          } catch (_) {}
        }

        s(() => di.title = v['title'] ?? '');
        s(() => di.author = v['author'] ?? '');
        s(() => di.subject = v['subject'] ?? '');
        s(() => di.keywords = v['keywords'] ?? '');
        s(() => di.creator = v['creator'] ?? '');
        s(() => di.producer = v['producer'] ?? '');
        doc.fileStructure.incrementalUpdate = false;
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

// PDF bilgilerini (başlık, yazar...) gösterir, düzenler veya temizler. Kaydedince yeni baytları döndürür.
class PdfInfoScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  const PdfInfoScreen({super.key, required this.bytes, required this.name});

  @override
  State<PdfInfoScreen> createState() => _PdfInfoScreenState();
}

class _PdfInfoScreenState extends State<PdfInfoScreen> {
  final Map<String, TextEditingController> _c = {for (final f in _fields) f.$1: TextEditingController()};
  Map<String, String> _info = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final m = await _readInfo(widget.bytes);
      if (!mounted) return;
      for (final f in _fields) {
        _c[f.$1]!.text = m[f.$1] ?? '';
      }
      setState(() {
        _info = m;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final out = await _writeInfo(widget.bytes, {for (final e in _c.entries) e.key: e.value.text.trim()});
      if (mounted) Navigator.pop(context, out);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kaydedilemedi: $e')));
      }
    }
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 120, child: Text(k, style: TextStyle(color: AppTheme.sub(context), fontSize: 13))),
            Expanded(child: Text(v.isEmpty ? '-' : v, style: TextStyle(color: AppTheme.text(context), fontWeight: FontWeight.w600, fontSize: 13))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final mb = widget.bytes.length / 1048576;
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('PDF Bilgisi', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent(context)))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Okunamadı: $_error')))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.card(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.line(context)),
                      ),
                      child: Column(
                        children: [
                          _row('Dosya', widget.name),
                          _row('Boyut', '${mb.toStringAsFixed(mb < 10 ? 2 : 1)} MB'),
                          _row('Sayfa sayısı', _info['pages'] ?? ''),
                          _row('Oluşturulma', _info['created'] ?? ''),
                          _row('Son değişiklik', _info['modified'] ?? ''),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    for (final f in _fields)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: _c[f.$1],
                          decoration: InputDecoration(
                            labelText: f.$2,
                            filled: true,
                            fillColor: AppTheme.fill(context),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                          ),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Paylaşmadan önce yazar ve program bilgilerini silmek istersen "Hepsini temizle"ye bas, sonra Kaydet.',
                      style: TextStyle(color: AppTheme.sub(context), fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () {
                                    for (final c in _c.values) {
                                      c.clear();
                                    }
                                    setState(() {});
                                  },
                            icon: const Icon(Icons.cleaning_services_outlined),
                            label: const Text('Hepsini temizle'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.check_rounded),
                            label: const Text('Kaydet'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }
}
