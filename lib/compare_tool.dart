import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Iki PDF'in metnini sayfa sayfa karsilastirir; farkli sayfalari listeler.
class CompareTool {
  static Future<void> run(BuildContext context) async {
    final a = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (a == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Şimdi karşılaştırılacak ikinci PDF\'i seçin.')),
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
  final dynamic bytesA;
  final dynamic bytesB;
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
  final List<_Row> _rows = [];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 100), _run);
  }

  List<String> _lines(String t) => t
      .split(RegExp(r'[\r\n]+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> _run() async {
    try {
      final da = sf.PdfDocument(inputBytes: widget.bytesA);
      final db = sf.PdfDocument(inputBytes: widget.bytesB);
      try {
        _pa = da.pages.count;
        _pb = db.pages.count;
        final ea = sf.PdfTextExtractor(da);
        final eb = sf.PdfTextExtractor(db);
        final n = _pa > _pb ? _pa : _pb;
        for (var i = 0; i < n; i++) {
          final la = i < _pa
              ? _lines(ea.extractText(startPageIndex: i, endPageIndex: i))
              : <String>[];
          final lb = i < _pb
              ? _lines(eb.extractText(startPageIndex: i, endPageIndex: i))
              : <String>[];
          final sa = la.toSet();
          final sb = lb.toSet();
          final oa = la.where((e) => !sb.contains(e)).toList();
          final ob = lb.where((e) => !sa.contains(e)).toList();
          _rows.add(_Row(i + 1, oa.isEmpty && ob.isEmpty, oa, ob));
          if (i % 5 == 4) await Future.delayed(Duration.zero);
        }
      } finally {
        da.dispose();
        db.dispose();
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
              for (final l in r.onlyA.take(60)) Text('• $l'),
              const SizedBox(height: 12),
              Text('Sadece 2. dosyada (${widget.nameB}):',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
              if (r.onlyB.isEmpty) const Text('—'),
              for (final l in r.onlyB.take(60)) Text('• $l'),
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
          ? const Center(child: CircularProgressIndicator())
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
                        diff == 0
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
