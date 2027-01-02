// Ek PDF araclari: onarma, ust/alt bilgi, form alani ekleme, adresten PDF.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'html_pdf.dart';
import 'main.dart' show PdfService;
import 'page_copy.dart' show uprightGraphics;
import 'pro_viewer.dart' show ProPdfViewerScreen;

typedef _Picked = ({String stem, Uint8List bytes});

void _msg(BuildContext context, String text) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), persist: false));
}

Future<_Picked?> _pick() async {
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
  if (f == null) return null;
  return (stem: f.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''), bytes: await f.readAsBytes());
}

/// Is surerken kapatilamayan bekleme penceresi gosterir; hata olursa mesaj verip null doner.
Future<T?> _busy<T>(BuildContext context, String text, Future<T> Function() job) async {
  final nav = Navigator.of(context, rootNavigator: true);
  unawaited(showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: Text(text)),
        ]),
      ),
    ),
  ));
  try {
    final out = await job();
    nav.pop();
    return out;
  } catch (_) {
    nav.pop();
    if (context.mounted) _msg(context, 'İşlem yapılamadı.');
    return null;
  }
}

Future<void> _saveOpen(BuildContext context, Uint8List bytes, String name) async {
  final file = await PdfService.saveBytesToLibrary(bytes, name);
  if (!context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ProPdfViewerScreen(
        initialBytes: bytes,
        title: file.uri.pathSegments.last,
        sourceFile: file,
        displayFile: file,
      ),
    ),
  );
}

Future<Uint8List> _resave(Uint8List bytes) => Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

Future<Uint8List> _stamp(
    Uint8List bytes, Uint8List fontData, String head, String foot, int align, double pt, String date) {
  return Isolate.run(() async {
    final doc = sf.PdfDocument(inputBytes: bytes);
    final font = sf.PdfTrueTypeFont(fontData, pt);
    final brush = sf.PdfSolidBrush(sf.PdfColor(60, 60, 60));
    final format = sf.PdfStringFormat(
      alignment: align == 0
          ? sf.PdfTextAlignment.left
          : align == 2
              ? sf.PdfTextAlignment.right
              : sf.PdfTextAlignment.center,
    );
    final total = doc.pages.count;
    for (var i = 0; i < total; i++) {
      final page = doc.pages[i];
      final g = page.graphics;
      final state = g.save();
      final size = uprightGraphics(g, page.size, page.rotation.index);
      String fill(String s) =>
          s.replaceAll('{sayfa}', '${i + 1}').replaceAll('{toplam}', '$total').replaceAll('{tarih}', date);
      void line(String s, double y) {
        if (s.trim().isEmpty) return;
        g.drawString(fill(s), font,
            brush: brush, bounds: Rect.fromLTWH(30, y, size.width - 60, pt * 1.6), format: format);
      }

      line(head, 18);
      line(foot, size.height - 18 - pt * 1.6);
      g.restore(state);
    }
    final out = await doc.save();
    doc.dispose();
    return Uint8List.fromList(out);
  });
}

/// Ekrandaki (dondurulmus) sayfa noktasini PDF sayfa koordinatina cevirir.
Offset _toPage(Offset v, int rot, Size s) => switch (rot % 4) {
      1 => Offset(v.dy, s.height - v.dx),
      2 => Offset(s.width - v.dx, s.height - v.dy),
      3 => Offset(s.width - v.dy, v.dx),
      _ => v,
    };

class FormSpot {
  FormSpot(this.page, this.r, this.check);

  final int page;

  /// Gorunen sayfaya gore 0..1 araliginda.
  final Rect r;
  final bool check;
}

Future<Uint8List> _addFields(Uint8List bytes, List<FormSpot> spots, int stamp) {
  return Isolate.run(() async {
    final doc = sf.PdfDocument(inputBytes: bytes);
    for (var i = 0; i < spots.length; i++) {
      final s = spots[i];
      final page = doc.pages[s.page];
      final rot = page.rotation.index;
      final size = page.size;
      final vis = rot.isOdd ? Size(size.height, size.width) : size;
      final a = _toPage(Offset(s.r.left * vis.width, s.r.top * vis.height), rot, size);
      final b = _toPage(Offset(s.r.right * vis.width, s.r.bottom * vis.height), rot, size);
      final bounds = Rect.fromPoints(a, b);
      final name = 'alan_${stamp}_$i';
      doc.form.fields.add(
          s.check ? sf.PdfCheckBoxField(page, name, bounds) : sf.PdfTextBoxField(page, name, bounds));
    }
    doc.form.setDefaultAppearance(false);
    final out = await doc.save();
    doc.dispose();
    return Uint8List.fromList(out);
  });
}

class _FieldScreen extends StatefulWidget {
  const _FieldScreen(this.doc);

  final rx.PdfDocument doc;

  @override
  State<_FieldScreen> createState() => _FieldScreenState();
}

class _FieldScreenState extends State<_FieldScreen> {
  final _spots = <FormSpot>[];
  int _page = 0;
  bool _check = false;
  ui.Image? _image;
  Offset? _from;
  Offset? _to;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final n = _page;
    final p = widget.doc.pages[n];
    final img = await p.render(fullWidth: 1200, fullHeight: 1200 * p.height / p.width);
    if (img == null) return;
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(img.pixels, img.width, img.height, ui.PixelFormat.bgra8888, done.complete);
    final image = await done.future;
    img.dispose();
    if (!mounted || n != _page) {
      image.dispose();
      return;
    }
    setState(() {
      _image?.dispose();
      _image = image;
    });
  }

  void _go(int d) {
    setState(() {
      _page += d;
      _image?.dispose();
      _image = null;
      _from = _to = null;
    });
    _load();
  }

  Rect _norm(Offset a, Offset b, Size box) {
    final r = Rect.fromPoints(a, b);
    return Rect.fromLTRB(
      (r.left / box.width).clamp(0.0, 1.0),
      (r.top / box.height).clamp(0.0, 1.0),
      (r.right / box.width).clamp(0.0, 1.0),
      (r.bottom / box.height).clamp(0.0, 1.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Form alanı ekle'),
        actions: [
          IconButton(
            tooltip: 'Geri al',
            icon: const Icon(Icons.undo),
            onPressed: _spots.isEmpty ? null : () => setState(() => _spots.removeLast()),
          ),
          TextButton(
            onPressed: _spots.isEmpty ? null : () => Navigator.pop(context, _spots),
            child: const Text('Kaydet'),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Metin kutusu'), icon: Icon(Icons.text_fields)),
                ButtonSegment(value: true, label: Text('Onay kutusu'), icon: Icon(Icons.check_box_outlined)),
              ],
              selected: {_check},
              onSelectionChanged: (s) => setState(() => _check = s.first),
            ),
          ),
          Expanded(
            child: image == null
                ? const Center(child: CircularProgressIndicator())
                : Center(
                    child: AspectRatio(
                      aspectRatio: image.width / image.height,
                      child: LayoutBuilder(builder: (context, c) {
                        final box = Size(c.maxWidth, c.maxHeight);
                        final drag = _from == null || _to == null ? null : _norm(_from!, _to!, box);
                        return GestureDetector(
                          onTapUp: _check
                              ? (d) {
                                  final o = d.localPosition;
                                  final r = _norm(o - const Offset(9, 9), o + const Offset(9, 9), box);
                                  setState(() => _spots.add(FormSpot(_page, r, true)));
                                }
                              : null,
                          onPanStart: _check ? null : (d) => setState(() => _from = _to = d.localPosition),
                          onPanUpdate: _check ? null : (d) => setState(() => _to = d.localPosition),
                          onPanEnd: _check
                              ? null
                              : (_) => setState(() {
                                    if (_from != null && _to != null) {
                                      final r = _norm(_from!, _to!, box);
                                      if (r.width > 0.03 && r.height > 0.008) {
                                        _spots.add(FormSpot(_page, r, false));
                                      }
                                    }
                                    _from = _to = null;
                                  }),
                          child: Stack(fit: StackFit.expand, children: [
                            RawImage(image: image, fit: BoxFit.fill),
                            for (final s in _spots.where((s) => s.page == _page)) _mark(s.r, box, s.check),
                            if (drag != null) _mark(drag, box, false),
                          ]),
                        );
                      }),
                    ),
                  ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(icon: const Icon(Icons.chevron_left), onPressed: _page > 0 ? () => _go(-1) : null),
            Text('${_page + 1} / ${widget.doc.pages.length}'),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: _page < widget.doc.pages.length - 1 ? () => _go(1) : null,
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _mark(Rect r, Size box, bool check) => Positioned(
        left: r.left * box.width,
        top: r.top * box.height,
        width: r.width * box.width,
        height: r.height * box.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.18),
            border: Border.all(color: Colors.blue, width: 1.5),
            borderRadius: BorderRadius.circular(check ? 3 : 4),
          ),
        ),
      );
}

class _HeadDialog extends StatefulWidget {
  const _HeadDialog();

  @override
  State<_HeadDialog> createState() => _HeadDialogState();
}

class _HeadDialogState extends State<_HeadDialog> {
  final _head = TextEditingController();
  final _foot = TextEditingController();
  late TextEditingController _last = _foot;
  int _align = 1;
  double _pt = 10;

  @override
  void dispose() {
    _head.dispose();
    _foot.dispose();
    super.dispose();
  }

  Widget _field(TextEditingController c, String label) => TextField(
        controller: c,
        onTap: () => _last = c,
        decoration: InputDecoration(labelText: label),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Üst / alt bilgi'),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(_head, 'Üst bilgi'),
          _field(_foot, 'Alt bilgi'),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final t in const ['{sayfa}', '{toplam}', '{tarih}'])
              ActionChip(label: Text(t), onPressed: () => _last.text += t),
          ]),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Sol')),
              ButtonSegment(value: 1, label: Text('Orta')),
              ButtonSegment(value: 2, label: Text('Sağ')),
            ],
            selected: {_align},
            onSelectionChanged: (s) => setState(() => _align = s.first),
          ),
          Row(children: [
            Text('Boyut ${_pt.round()}'),
            Expanded(
              child: Slider(value: _pt, min: 7, max: 18, divisions: 11, onChanged: (v) => setState(() => _pt = v)),
            ),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              if (_head.text.trim().isEmpty && _foot.text.trim().isEmpty) return;
              Navigator.pop(context, (head: _head.text, foot: _foot.text, align: _align, pt: _pt));
            },
            child: const Text('Uygula'),
          ),
        ],
      );
}

class _UrlDialog extends StatefulWidget {
  const _UrlDialog();

  @override
  State<_UrlDialog> createState() => _UrlDialogState();
}

class _UrlDialogState extends State<_UrlDialog> {
  final _url = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  void _ok() => Navigator.pop(context, _url.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text("Web sayfasından PDF"),
        content: TextField(
          controller: _url,
          autofocus: true,
          keyboardType: TextInputType.url,
          onSubmitted: (_) => _ok(),
          decoration: const InputDecoration(
            labelText: 'Adres',
            helperText: 'Sayfanın yazıları aktarılır, tasarımı aktarılmaz.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          FilledButton(onPressed: _ok, child: const Text('Dönüştür')),
        ],
      );
}

Future<String> _fetch(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw const HttpException('durum');
    final data = BytesBuilder(copy: false);
    await for (final chunk in res.timeout(const Duration(seconds: 20))) {
      data.add(chunk);
      if (data.length > 4 * 1024 * 1024) throw const HttpException('buyuk');
    }
    final bytes = data.takeBytes();
    final charset = res.headers.contentType?.charset?.toLowerCase();
    return charset == 'iso-8859-1' ? latin1.decode(bytes) : utf8.decode(bytes, allowMalformed: true);
  } finally {
    client.close(force: true);
  }
}

class ExtraTools {
  static Future<void> repair(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final out = await _busy<Uint8List>(context, 'Onarılıyor…', () async {
      try {
        // PDFium bozuk capraz basvuru tablosunu kendisi yeniden kurar.
        final doc = await rx.PdfDocument.openData(
          Uint8List.fromList(p.bytes),
          sourceName: 'onar_${DateTime.now().microsecondsSinceEpoch}',
        );
        try {
          await doc.loadPagesProgressively();
          if (doc.pages.isEmpty) throw StateError('bos');
          return await doc.encodePdf();
        } finally {
          await doc.dispose();
        }
      } catch (_) {
        return await _resave(p.bytes);
      }
    });
    if (out == null || !context.mounted) return;
    await _saveOpen(context, out, '${p.stem} (onarıldı).pdf');
  }

  static Future<void> headerFooter(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final o = await showDialog<({String head, String foot, int align, double pt})>(
      context: context,
      builder: (_) => const _HeadDialog(),
    );
    if (o == null || !context.mounted) return;
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final date = '${two(now.day)}.${two(now.month)}.${now.year}';
    final out = await _busy<Uint8List>(context, 'Ekleniyor…', () async {
      final font = await rootBundle.load('assets/fonts/LiberationSans-Regular.ttf');
      return _stamp(p.bytes, font.buffer.asUint8List(), o.head, o.foot, o.align, o.pt, date);
    });
    if (out == null || !context.mounted) return;
    await _saveOpen(context, out, '${p.stem} (bilgili).pdf');
  }

  static Future<void> formFields(BuildContext context) async {
    final p = await _pick();
    if (p == null || !context.mounted) return;
    final doc = await _busy<rx.PdfDocument>(context, 'Açılıyor…', () async {
      final d = await rx.PdfDocument.openData(
        Uint8List.fromList(p.bytes),
        sourceName: 'form_${DateTime.now().microsecondsSinceEpoch}',
      );
      await d.loadPagesProgressively();
      return d;
    });
    if (doc == null) return;
    List<FormSpot>? spots;
    if (context.mounted) {
      spots = await Navigator.push<List<FormSpot>>(
        context,
        MaterialPageRoute(builder: (_) => _FieldScreen(doc)),
      );
    }
    await doc.dispose();
    final list = spots;
    if (list == null || list.isEmpty || !context.mounted) return;
    final out = await _busy<Uint8List>(
        context, 'Kaydediliyor…', () => _addFields(p.bytes, list, DateTime.now().millisecondsSinceEpoch));
    if (out == null || !context.mounted) return;
    await _saveOpen(context, out, '${p.stem} (form).pdf');
  }

  static Future<void> webToPdf(BuildContext context) async {
    var text = await showDialog<String>(context: context, builder: (_) => const _UrlDialog());
    if (text == null || text.isEmpty || !context.mounted) return;
    if (!text.contains('://')) text = 'https://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https') || uri.host.isEmpty) {
      _msg(context, 'Adres geçersiz.');
      return;
    }
    var title = uri.host;
    final out = await _busy<Uint8List>(context, 'Sayfa alınıyor…', () async {
      var raw = await _fetch(uri);
      final t = RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false).firstMatch(raw)?.group(1)?.trim();
      if (t != null && t.isNotEmpty) title = t;
      for (final tag in const ['head', 'script', 'style', 'noscript', 'svg', 'nav', 'header', 'footer']) {
        raw = raw.replaceAll(RegExp('<$tag\\b[\\s\\S]*?</$tag\\s*>', caseSensitive: false), ' ');
      }
      if (raw.replaceAll(RegExp(r'<[^>]*>|&nbsp;|\s'), '').isEmpty) return Uint8List(0);
      if (!context.mounted) throw StateError('kapandi');
      return htmlMdToPdf(context, raw, 'sayfa.html');
    });
    if (out == null || !context.mounted) return;
    if (out.isEmpty) {
      _msg(context, 'Bu sayfada aktarılacak yazı bulunamadı.');
      return;
    }
    var name = title.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]+'), ' ').trim();
    if (name.length > 60) name = name.substring(0, 60).trim();
    if (name.isEmpty) name = 'web sayfasi';
    await _saveOpen(context, out, '$name.pdf');
  }
}
