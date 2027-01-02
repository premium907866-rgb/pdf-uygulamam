import 'page_copy.dart';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'main.dart' show PdfService;

// Gelismis sayfa numarasi: baslangic numarasi, sayfa araligi, konum, bicim, yazi boyutu.
class PageNumberTool {
  static Future<void> run(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    final out = await Navigator.push<Uint8List>(
      context,
      MaterialPageRoute(builder: (_) => _PageNumberScreen(bytes: bytes)),
    );
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out, 'Numarali_${picked.name}');
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Sayfa numaralı PDF kütüphaneye kaydedildi.')),
    );
  }
}

String _numberText(int fmt, int n, int total) {
  switch (fmt) {
    case 1:
      return 'Sayfa $n';
    case 2:
      return '$n / $total';
    case 3:
      return 'Sayfa $n / $total';
    case 4:
      return '- $n -';
    default:
      return '$n';
  }
}

// Numaralar arka planda basilir: buyuk belgede ekran donmaz.
Future<Uint8List> _stamp(Uint8List bytes, Uint8List? fontBytes, double fontSize, int pos, int fmt, int start, int from, int to) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final sf.PdfFont font = (fontBytes != null && fontBytes.isNotEmpty)
            ? sf.PdfTrueTypeFont(fontBytes, fontSize)
            : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fontSize);
        final brush = sf.PdfSolidBrush(sf.PdfColor(30, 30, 30));
        final last = start + (to - from);
        for (var i = from - 1; i < to; i++) {
          final page = doc.pages[i];
          final g = page.graphics;
          final state = g.save();
          final size = uprightGraphics(g, page.size, page.rotation.index);
          final n = start + (i - (from - 1));
          const m = 24.0;
          final top = pos < 3;
          final col = pos % 3;
          final align = col == 0
              ? sf.PdfTextAlignment.left
              : (col == 1 ? sf.PdfTextAlignment.center : sf.PdfTextAlignment.right);
          final y = top ? m : size.height - m - fontSize - 4;
          g.drawString(
            _numberText(fmt, n, last),
            font,
            brush: brush,
            bounds: Rect.fromLTWH(m, y, size.width - 2 * m, fontSize + 6),
            format: sf.PdfStringFormat(alignment: align),
          );
          g.restore(state);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

class _PageNumberScreen extends StatefulWidget {
  final Uint8List bytes;
  const _PageNumberScreen({required this.bytes});

  @override
  State<_PageNumberScreen> createState() => _PageNumberScreenState();
}

class _PageNumberScreenState extends State<_PageNumberScreen> {
  int _total = 0;
  final _start = TextEditingController(text: '1');
  final _from = TextEditingController(text: '1');
  final _to = TextEditingController();
  int _pos = 4; // 0-2 ust (sol,orta,sag), 3-5 alt
  int _fmt = 0;
  double _size = 11;
  bool _busy = false;

  static const _posNames = [
    'Üst sol', 'Üst orta', 'Üst sağ', 'Alt sol', 'Alt orta', 'Alt sağ'
  ];
  static const _fmtNames = ['1', 'Sayfa 1', '1 / N', 'Sayfa 1 / N', '- 1 -'];

  @override
  void initState() {
    super.initState();
    try {
      final d = sf.PdfDocument(inputBytes: widget.bytes);
      _total = d.pages.count;
      d.dispose();
    } catch (_) {}
    _to.text = '$_total';
  }

  @override
  void dispose() {
    _start.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_total < 1) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('PDF açılamadı.')));
      return;
    }
    final start = int.tryParse(_start.text.trim()) ?? 1;
    var from = int.tryParse(_from.text.trim()) ?? 1;
    var to = int.tryParse(_to.text.trim()) ?? _total;
    from = from.clamp(1, _total);
    to = to.clamp(from, _total);
    setState(() => _busy = true);
    try {
      Uint8List? fontBytes;
      try {
        final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        fontBytes = d.buffer.asUint8List();
      } catch (_) {}
      final out = await _stamp(widget.bytes, fontBytes, _size, _pos, _fmt, start, from, to);
      if (!mounted) return;
      Navigator.pop(context, out);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Eklenemedi: $e')),
      );
    }
  }

  Widget _num(String label, TextEditingController c) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sayfa Numarası Ekle')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Toplam $_total sayfa'),
          const SizedBox(height: 12),
          Row(children: [
            _num('İlk numara', _start),
            const SizedBox(width: 8),
            _num('Şu sayfadan', _from),
            const SizedBox(width: 8),
            _num('Şu sayfaya', _to),
          ]),
          const SizedBox(height: 16),
          const Text('Konum'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < 6; i++)
                ChoiceChip(
                  label: Text(_posNames[i]),
                  selected: _pos == i,
                  onSelected: (_) => setState(() => _pos = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Biçim'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _fmtNames.length; i++)
                ChoiceChip(
                  label: Text(_fmtNames[i]),
                  selected: _fmt == i,
                  onSelected: (_) => setState(() => _fmt = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Yazı boyutu: ${_size.round()}'),
          Slider(
            value: _size,
            min: 8,
            max: 24,
            divisions: 16,
            onChanged: (v) => setState(() => _size = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _apply,
            icon: const Icon(Icons.format_list_numbered),
            label: Text(_busy ? 'Ekleniyor…' : 'Numaraları Ekle'),
          ),
        ],
      ),
    );
  }
}
