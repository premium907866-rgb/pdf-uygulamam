import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Iki PDF'in metnini sayfa sayfa karsilastirir; farkli sayfalari listeler.
// Agir is arka planda (isolate) yapilir, ekran donmaz.
class CompareTool {
  static Future<void> run(BuildContext context) async {
    final a = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (a == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Şimdi karşılaştırılacak ikinci PDF\'i seçin.')),
    );
    final b = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (b == null || !context.mounted) return;
    final ba = await a.readAsBytes();
    final bb = await b.readAsBytes();
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _CompareScreen(
          nameA: a.name,
          nameB: b.name,
          bytesA: ba,
          bytesB: bb,
        ),
      ),
    );
  }
}

List<String> _lines(String t) => t
    .split(RegExp(r'[\r\n]+'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();

// Arka plan isi: [sayfaSayisiA, sayfaSayisiB, satirlar]
// satir = [sayfa, sadeceA(List<String>), sadeceB(List<String>)]
List<Object> _job(Uint8List a, Uint8List b) {
  final da = sf.PdfDocument(inputBytes: a);
  final db = sf.PdfDocument(inputBytes: b);
  try {
    final pa = da.pages.count;
    final pb = db.pages.count;
    final ea = sf.PdfTextExtractor(da);
    final eb = sf.PdfTextExtractor(db);
    final rows = <List<Object>>[];
    var anyText = false;
    final n = pa > pb ? pa : pb;
    for (var i = 0; i < n; i++) {
      List<String> la = <String>[];
      List<String> lb = <String>[];
      try {
        if (i < pa) {
          la = _lines(ea.extractText(startPageIndex: i, endPageIndex: i));
        }
      } catch (_) {}
      try {
        if (i < pb) {
          lb = _lines(eb.extractText(startPageIndex: i, endPageIndex: i));
        }
      } catch (_) {}
      if (la.isNotEmpty || lb.isNotEmpty) anyText = true;
      final sa = la.toSet();
      final sb = lb.toSet();
      final oa = la.where((e) => !sb.contains(e)).toList();
      final ob = lb.where((e) => !sa.contains(e)).toList();
      rows.add(<Object>[i + 1, oa, ob]);
    }
    return <Object>[pa, pb, rows, anyText];
  } finally {
    da.dispose();
    db.dispose();
  }
}

Future<List<Object>> _spawn(Uint8List a, Uint8List b) =>
    Isolate.run(() => _job(a, b));

class _Row {
  final int page;
  final bool same;
  final List<String> onlyA;
  final List<String> onlyB;
  _Row(this.page, this.same, this.onlyA, this.onlyB);
}

class _CompareScreen extends StatefulWidget {
  final String nameA;
  final String nameB;
  final Uint8List bytesA;
  final Uint8List bytesB;
  const _CompareScreen({
    required this.nameA,
    required this.nameB,
    required this.bytesA,
    required this.bytesB,
  });

  @override
  State<_CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<_CompareScreen> {
  bool _loading = true;
  String? _error;
  int _pa = 0;
  int _pb = 0;
  bool _hasText = true;
  final List<_Row> _rows = [];

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    try {
      final res = await _spawn(widget.bytesA, widget.bytesB);
      _pa = res[0] as int;
      _pb = res[1] as int;
      _hasText = res[3] as bool;
      for (final dynamic r in res[2] as List) {
        final oa = List<String>.from(r[1] as List);
        final ob = List<String>.from(r[2] as List);
        _rows.add(_Row(r[0] as int, oa.isEmpty && ob.isEmpty, oa, ob));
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

  void _detail(_Row r) {
    showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.75,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Sayfa ${r.page}', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('Sadece 1. dosyada (${widget.nameA}):',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
              if (r.onlyA.isEmpty) const Text('—'),
              for (final l in r.onlyA) Text('• $l'),
              const SizedBox(height: 12),
              Text('Sadece 2. dosyada (${widget.nameB}):',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
              if (r.onlyB.isEmpty) const Text('—'),
              for (final l in r.onlyB) Text('• $l'),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final diff = _rows.where((r) => !r.same).length;
    return Scaffold(
      appBar: AppBar(title: const Text('PDF Karşılaştır')),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Karşılaştırılıyor… büyük dosyalarda biraz sürebilir.'),
                ],
              ),
            )
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Karşılaştırılamadı: $_error')))
              : ListView(
                  children: [
                    ListTile(
                      title: Text('1: ${widget.nameA} ($_pa sayfa)'),
                      subtitle: Text('2: ${widget.nameB} ($_pb sayfa)'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Text(
 !_hasText
                            ? 'Bu dosyalarda seçilebilir metin yok (taranmış olabilir), bu yüzden karşılaştırılamaz.'
                            : diff == 0
                            ? 'Metin olarak iki dosya aynı görünüyor.'
                            : '$diff sayfada fark var. Ayrıntı için sayfaya dokun.',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    const Divider(),
                    for (final r in _rows)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          r.same ? Icons.check_circle : Icons.difference,
                          color: r.same ? Colors.green : Colors.orange,
                        ),
                        title: Text('Sayfa ${r.page}'),
                        subtitle: Text(r.same
                            ? 'Aynı'
                            : '${r.onlyA.length} satır sadece 1. dosyada, ${r.onlyB.length} satır sadece 2. dosyada'),
                        onTap: r.same ? null : () => _detail(r),
                      ),
                  ],
                ),
    );
  }
}
