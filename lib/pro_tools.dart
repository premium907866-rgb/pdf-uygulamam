import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'main.dart';

// ==================== PRO ARACLAR BOLUMU ====================

class ProToolsSection extends StatefulWidget {
  const ProToolsSection({super.key});

  @override
  State<ProToolsSection> createState() => _ProToolsSectionState();
}

class _ProToolsSectionState extends State<ProToolsSection> {
  static Uint8List? _cachedFont;

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<T?> _busy<T>(String message, Future<T> Function() job) async {
    if (!mounted) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const CircularProgressIndicator(),
              const SizedBox(width: 16),
              Expanded(child: Text(message)),
            ],
          ),
        ),
      ),
    );
    try {
      return await job();
    } catch (e) {
      _msg('Hata: $e');
      return null;
    } finally {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  Future<({String name, Uint8List bytes})?> _pickPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return (name: picked.name as String, bytes: bytes);
  }

  Future<void> _saveAndOpen(Uint8List bytes, String name) async {
    final file = await PdfService.saveBytesToLibrary(bytes, name);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PdfViewerScreen(
          initialBytes: bytes,
          title: name,
          sourceFile: file,
        ),
      ),
    );
  }

  Future<Uint8List?> _getFontBytes() async {
    if (_cachedFont != null) return _cachedFont;
    try {
      final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      _cachedFont = data.buffer.asUint8List();
      return _cachedFont;
    } catch (_) {
      return null;
    }
  }

  sfpdf.PdfFont _buildFont(Uint8List? fontBytes, double size) {
    if (fontBytes != null) {
      return sfpdf.PdfTrueTypeFont(fontBytes, size);
    }
    return sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size);
  }

  String _asciiSafe(String s) {
    const map = {
      'ğ': 'g',
      'Ğ': 'G',
      'ü': 'u',
      'Ü': 'U',
      'ş': 's',
      'Ş': 'S',
      'ı': 'i',
      'İ': 'I',
      'ö': 'o',
      'Ö': 'O',
      'ç': 'c',
      'Ç': 'C',
    };
    final sb = StringBuffer();
    for (final ch in s.split('')) {
      sb.write(map[ch] ?? ch);
    }
    return sb.toString();
  }

  void _drawSafeText(
    sfpdf.PdfGraphics graphics,
    String text,
    Uint8List? fontBytes,
    double size, {
    required sfpdf.PdfBrush brush,
    required Rect bounds,
    sfpdf.PdfStringFormat? format,
  }) {
    final font = _buildFont(fontBytes, size);
    final toDraw = fontBytes != null ? text : _asciiSafe(text);
    try {
      graphics.drawString(
        toDraw,
        font,
        brush: brush,
        bounds: bounds,
        format: format,
      );
    } catch (_) {
      graphics.drawString(
        _asciiSafe(text),
        sfpdf.PdfStandardFont(sfpdf.PdfFontFamily.helvetica, size),
        brush: brush,
        bounds: bounds,
        format: format,
      );
    }
  }

  // ---------- 1. FILIGRAN EKLE ----------

  Future<void> _addWatermark() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;

    final textCtrl = TextEditingController(text: 'GİZLİ');
    double opacity = 0.25;
    double angle = -45;
    int colorIndex = 0;
    const colors = [
      (label: 'Kırmızı', ui: Colors.red, r: 210, g: 30, b: 30),
      (label: 'Gri', ui: Colors.grey, r: 100, g: 100, b: 100),
      (label: 'Mavi', ui: Colors.blue, r: 25, g: 95, b: 210),
      (label: 'Siyah', ui: Colors.black, r: 20, g: 20, b: 20),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Filigran Ekle'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: textCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Filigran metni',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: ['GİZLİ', 'TASLAK', 'KOPYA', 'ONAYLI']
                      .map(
                        (preset) => ActionChip(
                          label: Text(preset),
                          onPressed: () => setS(() => textCtrl.text = preset),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 12),
                const Text('Renk'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: List.generate(colors.length, (i) {
                    return ChoiceChip(
                      label: Text(colors[i].label),
                      selected: colorIndex == i,
                      avatar: CircleAvatar(backgroundColor: colors[i].ui),
                      onSelected: (_) => setS(() => colorIndex = i),
                    );
                  }),
                ),
                const SizedBox(height: 10),
                Text('Şeffaflık: ${(opacity * 100).round()}%'),
                Slider(
                  value: opacity,
                  min: 0.1,
                  max: 0.7,
                  divisions: 6,
                  onChanged: (v) => setS(() => opacity = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Çapraz yerleştir (-45°)'),
                  value: angle != 0,
                  onChanged: (v) => setS(() => angle = v ? -45 : 0),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Uygula'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || textCtrl.text.trim().isEmpty) return;

    final label = textCtrl.text.trim();
    final c = colors[colorIndex];

    final out = await _busy('Filigran ekleniyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(c.r, c.g, c.b));
        final format = sfpdf.PdfStringFormat(
          alignment: sfpdf.PdfTextAlignment.center,
          lineAlignment: sfpdf.PdfVerticalAlignment.middle,
        );
        for (int i = 0; i < doc.pages.count; i++) {
          final page = doc.pages[i];
          final sz = page.getClientSize();
          final fontSize = (sz.width / 8).clamp(24.0, 68.0);
          final g = page.graphics;
          final state = g.save();
          g.translateTransform(sz.width / 2, sz.height / 2);
          g.setTransparency(opacity);
          if (angle != 0) g.rotateTransform(angle);
          _drawSafeText(
            g,
            label,
            fontBytes,
            fontSize,
            brush: brush,
            bounds: Rect.fromCenter(
              center: Offset.zero,
              width: sz.width * 1.4,
              height: fontSize * 2,
            ),
            format: format,
          );
          g.restore(state);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'Filigranli_${p.name}');
  }

  // ---------- 2. BUL VE DEGISTIR (METIN DUZENLE) ----------

  String _replaceAll(String source, String find, String rep, bool matchCase) {
    if (matchCase) return source.replaceAll(find, rep);
    final re = RegExp(RegExp.escape(find), caseSensitive: false);
    return source.replaceAll(re, rep);
  }

  bool _containsStr(String source, String find, bool matchCase) {
    if (matchCase) return source.contains(find);
    return source.toLowerCase().contains(find.toLowerCase());
  }

  Future<void> _findAndReplace() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;

    final findCtrl = TextEditingController();
    final repCtrl = TextEditingController();
    bool matchCase = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Bul ve Değiştir'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: findCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Aranacak metin',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: repCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Yeni metin',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Büyük/küçük harf duyarlı'),
                  value: matchCase,
                  onChanged: (v) => setS(() => matchCase = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () {
                if (findCtrl.text.isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Değiştir'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || findCtrl.text.isEmpty) return;

    final find = findCtrl.text;
    final rep = repCtrl.text;

    final res = await _busy('Metin aranıyor ve değiştiriliyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      int count = 0;
      try {
        final extractor = sfpdf.PdfTextExtractor(doc);
        for (int pi = 0; pi < doc.pages.count; pi++) {
          final page = doc.pages[pi];
          final lines = extractor.extractTextLines(
            startPageIndex: pi,
            endPageIndex: pi,
          );
          for (final line in lines) {
            if (!_containsStr(line.text, find, matchCase)) continue;
            final words = line.wordCollection;
            if (!find.contains(' ') && words.isNotEmpty) {
              bool matchedWord = false;
              for (final w in words) {
                if (_containsStr(w.text, find, matchCase)) {
                  matchedWord = true;
                  count++;
                  final updated = _replaceAll(w.text, find, rep, matchCase);
                  final fSize = (w.fontSize > 4 && w.fontSize < 96)
                      ? w.fontSize
                      : (line.fontSize > 4 && line.fontSize < 96
                          ? line.fontSize
                          : 11.0);
                  page.graphics.drawRectangle(
                    brush: sfpdf.PdfBrushes.white,
                    bounds: Rect.fromLTWH(
                      w.bounds.left - 1,
                      w.bounds.top - 1,
                      w.bounds.width + 2,
                      w.bounds.height + 2,
                    ),
                  );
                  if (updated.isNotEmpty) {
                    _drawSafeText(
                      page.graphics,
                      updated,
                      fontBytes,
                      fSize,
                      brush: sfpdf.PdfBrushes.black,
                      bounds: Rect.fromLTWH(w.bounds.left, w.bounds.top, 0, 0),
                    );
                  }
                }
              }
              if (matchedWord) continue;
            }
            count++;
            final updatedLine = _replaceAll(line.text, find, rep, matchCase);
            final fSize = (line.fontSize > 4 && line.fontSize < 96)
                ? line.fontSize
                : 11.0;
            page.graphics.drawRectangle(
              brush: sfpdf.PdfBrushes.white,
              bounds: Rect.fromLTWH(
                line.bounds.left - 1,
                line.bounds.top - 1,
                line.bounds.width + 2,
                line.bounds.height + 2,
              ),
            );
            if (updatedLine.isNotEmpty) {
              _drawSafeText(
                page.graphics,
                updatedLine,
                fontBytes,
                fSize,
                brush: sfpdf.PdfBrushes.black,
                bounds: Rect.fromLTWH(line.bounds.left, line.bounds.top, 0, 0),
              );
            }
          }
        }
        if (count == 0) return (bytes: Uint8List(0), count: 0);
        return (bytes: Uint8List.fromList(await doc.save()), count: count);
      } finally {
        doc.dispose();
      }
    });

    if (res == null) return;
    if (res.count == 0) {
      _msg('"$find" bulunamadı (taranmış/resim tabanlı PDF olabilir).');
      return;
    }
    _msg('${res.count} yerde metin değiştirildi.');
    await _saveAndOpen(res.bytes, 'Duzenlenmis_${p.name}');
  }

  // ---------- 3. SAYFA NUMARASI / BATES ----------

  Future<void> _addPageNumbers() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;

    String pos = 'bottom_center';
    String style = 'slash';
    final prefixCtrl = TextEditingController(text: 'BELGE-');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Sayfa Numarası / Bates'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Konum'),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: pos,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(
                        value: 'bottom_center', child: Text('Alt Orta')),
                    DropdownMenuItem(
                        value: 'bottom_right', child: Text('Alt Sağ')),
                    DropdownMenuItem(value: 'top_right', child: Text('Üst Sağ')),
                  ],
                  onChanged: (v) => setS(() => pos = v ?? 'bottom_center'),
                ),
                const SizedBox(height: 12),
                const Text('Biçim'),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: style,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: const [
                    DropdownMenuItem(value: 'slash', child: Text('1 / 10')),
                    DropdownMenuItem(value: 'sayfa', child: Text('Sayfa 1')),
                    DropdownMenuItem(
                        value: 'bates', child: Text('Bates (BELGE-0001)')),
                  ],
                  onChanged: (v) => setS(() => style = v ?? 'slash'),
                ),
                if (style == 'bates') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: prefixCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Bates Ön Eki',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ekle'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    final out = await _busy('Sayfa numaraları ekleniyor...', () async {
      final fontBytes = await _getFontBytes();
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final total = doc.pages.count;
        final brush = sfpdf.PdfSolidBrush(sfpdf.PdfColor(60, 60, 60));
        for (int i = 0; i < total; i++) {
          final page = doc.pages[i];
          final sz = page.getClientSize();
          final n = i + 1;
          final text = switch (style) {
            'sayfa' => 'Sayfa $n',
            'bates' =>
              '${prefixCtrl.text.trim()}${n.toString().padLeft(4, '0')}',
            _ => '$n / $total',
          };
          final isTop = pos == 'top_right';
          final isCenter = pos == 'bottom_center';
          final bounds = isCenter
              ? Rect.fromLTWH(0, sz.height - 28, sz.width, 20)
              : Rect.fromLTWH(0, isTop ? 12 : sz.height - 28, sz.width - 24, 20);
          final align = isCenter
              ? sfpdf.PdfTextAlignment.center
              : sfpdf.PdfTextAlignment.right;
          _drawSafeText(
            page.graphics,
            text,
            fontBytes,
            10,
            brush: brush,
            bounds: bounds,
            format: sfpdf.PdfStringFormat(alignment: align),
          );
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'Numarali_${p.name}');
  }

  // ---------- 4. PDF DUZLESTIR (FLATTEN) ----------

  Future<void> _flattenPdf() async {
    final p = await _pickPdf();
    if (p == null) return;
    final out = await _busy('Formlar ve notlar düzleştiriliyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        try {
          doc.form.flattenAllFields();
        } catch (_) {}
        for (int i = 0; i < doc.pages.count; i++) {
          try {
            doc.pages[i].annotations.flattenAllAnnotations();
          } catch (_) {}
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    _msg('İmzalar, formlar ve açıklamalar kalıcı olarak sayfaya gömüldü.');
    await _saveAndOpen(out, 'Duzlestirilmis_${p.name}');
  }

  // ---------- 5. PRO IZIN KILIDI (AES-256) ----------

  Future<void> _proPermissionsLock() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;

    final ownerCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    bool blockPrint = true;
    bool blockCopy = true;
    bool blockEdit = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Pro İzin Kilidi (AES-256)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ownerCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Yönetici (İzin) Şifresi *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Açılış Şifresi (isteğe bağlı)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Yazdırmayı engelle'),
                  value: blockPrint,
                  onChanged: (v) => setS(() => blockPrint = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Metin kopyalamayı engelle'),
                  value: blockCopy,
                  onChanged: (v) => setS(() => blockCopy = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Düzenlemeyi / yorumu engelle'),
                  value: blockEdit,
                  onChanged: (v) => setS(() => blockEdit = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () {
                if (ownerCtrl.text.isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: const Text('Korumayı Uygula'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || ownerCtrl.text.isEmpty) return;

    final out = await _busy('AES-256 şifreleme uygulanıyor...', () async {
      final doc = sfpdf.PdfDocument(inputBytes: p.bytes);
      try {
        final sec = doc.security;
        sec.algorithm = sfpdf.PdfEncryptionAlgorithm.aesx256Bit;
        sec.ownerPassword = ownerCtrl.text;
        if (userCtrl.text.isNotEmpty) {
          sec.userPassword = userCtrl.text;
        }
        sec.permissions.clear();
        final perms = <sfpdf.PdfPermissionsFlags>[];
        if (!blockPrint) {
          perms.add(sfpdf.PdfPermissionsFlags.print);
          perms.add(sfpdf.PdfPermissionsFlags.fullQualityPrint);
        }
        if (!blockCopy) {
          perms.add(sfpdf.PdfPermissionsFlags.copyContent);
        }
        if (!blockEdit) {
          perms.add(sfpdf.PdfPermissionsFlags.editContent);
          perms.add(sfpdf.PdfPermissionsFlags.editAnnotations);
          perms.add(sfpdf.PdfPermissionsFlags.fillFields);
        }
        if (perms.isNotEmpty) {
          sec.permissions.addAll(perms);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });
    if (out == null) return;
    await PdfService.saveBytesToLibrary(out, 'Korumali_${p.name}');
    _msg('Korumalı PDF kütüphaneye kaydedildi.');
  }

  // ---------- 6. PRO SAYFA STUDIOSU ----------

  Future<void> _openProPageStudio() async {
    final p = await _pickPdf();
    if (p == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPageOrganizerScreen(bytes: p.bytes, name: p.name),
      ),
    );
  }

  // ---------- 7. A4'E STANDARTLASTIR ----------

  Future<void> _standardizeA4() async {
    final p = await _pickPdf();
    if (p == null) return;
    final out = await _busy('Sayfalar A4 boyutuna uyarlanıyor...', () async {
      final src = sfpdf.PdfDocument(inputBytes: p.bytes);
      final outDoc = sfpdf.PdfDocument();
      try {
        const margin = 16.0;
        for (int i = 0; i < src.pages.count; i++) {
          final sp = src.pages[i];
          final tpl = sp.createTemplate();
          final isLand = tpl.size.width > tpl.size.height;
          final target = isLand
              ? Size(sfpdf.PdfPageSize.a4.height, sfpdf.PdfPageSize.a4.width)
              : sfpdf.PdfPageSize.a4;
          final sec = outDoc.sections!.add();
          sec.pageSettings.size = target;
          sec.pageSettings.margins.all = 0;
          final dp = sec.pages.add();
          final aw = target.width - margin * 2;
          final ah = target.height - margin * 2;
          final sx = aw / tpl.size.width;
          final sy = ah / tpl.size.height;
          final s = sx < sy ? sx : sy;
          final dw = tpl.size.width * s;
          final dh = tpl.size.height * s;
          dp.graphics.drawPdfTemplate(
            tpl,
            Offset((target.width - dw) / 2, (target.height - dh) / 2),
            Size(dw, dh),
          );
          dp.rotation = sp.rotation;
        }
        return Uint8List.fromList(await outDoc.save());
      } finally {
        src.dispose();
        outDoc.dispose();
      }
    });
    if (out == null) return;
    await _saveAndOpen(out, 'A4_${p.name}');
  }

  // ---------- 8. PDF -> METIN (.TXT) ----------

  Future<void> _pdfToTxt() async {
    final p = await _pickPdf();
    if (p == null) return;
    final text = await _busy('Metin çıkarılıyor...', () async {
      return PdfService.extractText(p.bytes);
    });
    if (text == null) return;
    if (text.trim().isEmpty) {
      _msg('Bu PDF içinde seçilebilir metin bulunamadı (taranmış olabilir).');
      return;
    }
    if (!mounted) return;
    final stem = p.name.contains('.')
        ? p.name.substring(0, p.name.lastIndexOf('.'))
        : p.name;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$stem.txt'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: SingleChildScrollView(child: SelectableText(text)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              _msg('Tüm metin panoya kopyalandı.');
            },
            child: const Text('Kopyala'),
          ),
          TextButton(
            onPressed: () async {
              final bytes = Uint8List.fromList(utf8.encode(text));
              final saved = await FilePicker.saveFile(
                dialogTitle: 'Metin Dosyasını Kaydet',
                fileName: '$stem.txt',
                bytes: bytes,
              );
              if (saved != null) _msg('TXT kaydedildi.');
            },
            child: const Text('Kaydet'),
          ),
          FilledButton(
            onPressed: () async {
              final dir = await getTemporaryDirectory();
              final f = File('${dir.path}/$stem.txt');
              await f.writeAsString(text, flush: true);
              await SharePlus.instance.share(
                ShareParams(files: [XFile(f.path)], subject: '$stem.txt'),
              );
            },
            child: const Text('Paylaş'),
          ),
        ],
      ),
    );
  }

  Widget _tile(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Column(
          children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Row(
            children: [
              Text(
                'Pro Araçlar (Ücretsiz)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'PRO',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
          ),
        ),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.72,
          children: [
            _tile(Icons.branding_watermark_outlined, 'Filigran Ekle',
                Colors.redAccent, _addWatermark),
            _tile(Icons.find_replace, 'Bul & Değiştir', Colors.teal,
                _findAndReplace),
            _tile(Icons.format_list_numbered, 'Sayfa No / Bates', Colors.indigo,
                _addPageNumbers),
            _tile(Icons.layers_clear_outlined, 'PDF Düzleştir',
                Colors.deepOrange, _flattenPdf),
            _tile(Icons.enhanced_encryption_outlined, 'Pro İzin Kilidi',
                Colors.purple, _proPermissionsLock),
            _tile(Icons.grid_view_rounded, 'Pro Sayfa Stüdyosu',
                Colors.deepPurple, _openProPageStudio),
            _tile(Icons.crop_free, 'A4 Standartlaştır', Colors.blueGrey,
                _standardizeA4),
            _tile(Icons.text_snippet, 'PDF → Metin', Colors.brown, _pdfToTxt),
          ],
        ),
      ],
    );
  }
}

// ==================== PRO SAYFA STUDIOSU ====================

class _StudioPage {
  final int? srcDocIndex;
  final int srcPageIndex;
  final Uint8List? thumb;
  int turns = 0;
  bool selected = false;

  _StudioPage({
    required this.srcDocIndex,
    required this.srcPageIndex,
    required this.thumb,
  });
}

class ProPageOrganizerScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;

  const ProPageOrganizerScreen({
    super.key,
    required this.bytes,
    required this.name,
  });

  @override
  State<ProPageOrganizerScreen> createState() => _ProPageOrganizerScreenState();
}

class _ProPageOrganizerScreenState extends State<ProPageOrganizerScreen> {
  final List<Uint8List> _sources = [];
  final List<_StudioPage> _pages = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sources.add(widget.bytes);
    _loadSource(0, widget.bytes);
  }

  Future<void> _loadSource(int docIdx, Uint8List bytes) async {
    if (mounted) setState(() => _loadingMore = true);
    try {
      int p = 0;
      await for (final page in Printing.raster(bytes, dpi: 36)) {
        _pages.add(
          _StudioPage(
            srcDocIndex: docIdx,
            srcPageIndex: p,
            thumb: await page.toPng(),
          ),
        );
        p++;
        if (mounted && p % 3 == 0) {
          setState(() => _loading = false);
        }
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (_pages.isEmpty) {
          _error = 'Sayfalar okunamadı. PDF şifreli olabilir.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (_pages.isEmpty) _error = 'Sayfalar okunamadı: $e';
      });
    }
  }

  void _addBlankPage() {
    setState(() {
      _pages.add(_StudioPage(srcDocIndex: null, srcPageIndex: 0, thumb: null));
    });
  }

  Future<void> _addAnotherPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final idx = _sources.length;
    _sources.add(bytes);
    await _loadSource(idx, bytes);
  }

  Future<Uint8List> _compile(List<_StudioPage> list) async {
    final openDocs = <int, sfpdf.PdfDocument>{};
    final out = sfpdf.PdfDocument();
    try {
      for (final item in list) {
        if (item.srcDocIndex == null) {
          final sec = out.sections!.add();
          sec.pageSettings.size = sfpdf.PdfPageSize.a4;
          sec.pageSettings.margins.all = 0;
          final page = sec.pages.add();
          page.rotation = sfpdf.PdfPageRotateAngle.values[item.turns % 4];
        } else {
          final dIdx = item.srcDocIndex!;
          openDocs[dIdx] ??= sfpdf.PdfDocument(inputBytes: _sources[dIdx]);
          final srcPage = openDocs[dIdx]!.pages[item.srcPageIndex];
          final tpl = srcPage.createTemplate();
          final sec = out.sections!.add();
          sec.pageSettings.size = tpl.size;
          sec.pageSettings.margins.all = 0;
          final page = sec.pages.add();
          page.graphics.drawPdfTemplate(tpl, Offset.zero);
          final base = srcPage.rotation.index;
          page.rotation = sfpdf.PdfPageRotateAngle.values[(base + item.turns) % 4];
        }
      }
      return Uint8List.fromList(await out.save());
    } finally {
      for (final d in openDocs.values) {
        d.dispose();
      }
      out.dispose();
    }
  }

  Future<void> _save({required bool onlySelected}) async {
    final targets =
        onlySelected ? _pages.where((e) => e.selected).toList() : _pages;
    if (targets.isEmpty) return;
    setState(() => _saving = true);
    try {
      final outBytes = await _compile(targets);
      var stem = widget.name;
      if (stem.toLowerCase().endsWith('.pdf')) {
        stem = stem.substring(0, stem.length - 4);
      }
      final outName =
          onlySelected ? '${stem}_secili.pdf' : 'Studyo_$stem.pdf';
      final file = await PdfService.saveBytesToLibrary(outBytes, outName);
      if (!mounted) return;
      setState(() => _saving = false);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => PdfViewerScreen(
            initialBytes: outBytes,
            title: outName,
            sourceFile: file,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Kaydetme hatası: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _pages.where((e) => e.selected).length;
    return Scaffold(
      appBar: AppBar(
        title: Text('Sayfa Stüdyosu (${_pages.length})'),
        actions: [
          if (!_loading && _error == null && selectedCount > 0)
            TextButton(
              onPressed: _saving ? null : () => _save(onlySelected: true),
              child: Text('Seçili ($selectedCount)'),
            ),
          if (!_loading && _error == null)
            IconButton(
              tooltip: 'Tümünü Kaydet',
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              onPressed: _saving ? null : () => _save(onlySelected: false),
            ),
        ],
      ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addBlankPage,
                        icon: const Icon(Icons.note_add_outlined),
                        label: const Text('Boş Sayfa'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _addAnotherPdf,
                        icon: const Icon(Icons.library_add_outlined),
                        label: const Text('PDF Ekle'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_error!, textAlign: TextAlign.center),
                  ),
                )
              : Column(
                  children: [
                    if (_loadingMore) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.68,
                        ),
                        itemCount: _pages.length,
                        itemBuilder: (_, i) {
                          final e = _pages[i];
                          final selIcon = e.selected
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked;
                          final selColor = e.selected
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey;
                          return GestureDetector(
                            onTap: () =>
                                setState(() => e.selected = !e.selected),
                            child: Card(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: e.selected
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey.shade300,
                                  width: e.selected ? 2.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    child: Row(
                                      children: [
                                        Text(
                                          'S.${i + 1}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12),
                                        ),
                                        const Spacer(),
                                        Icon(selIcon,
                                            size: 18, color: selColor),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: e.thumb == null
                                          ? Container(
                                              color: Colors.grey.shade100,
                                              child: const Center(
                                                child: Text('Boş A4',
                                                    style: TextStyle(
                                                        color: Colors.grey)),
                                              ),
                                            )
                                          : RotatedBox(
                                              quarterTurns: e.turns,
                                              child: Image.memory(e.thumb!,
                                                  fit: BoxFit.contain),
                                            ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.arrow_back,
                                            size: 18),
                                        onPressed: i > 0
                                            ? () => setState(() {
                                                  final item =
                                                      _pages.removeAt(i);
                                                  _pages.insert(i - 1, item);
                                                })
                                            : null,
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.rotate_right,
                                            size: 18),
                                        onPressed: () => setState(
                                            () => e.turns = (e.turns + 1) % 4),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.delete_outline,
                                            size: 18),
                                        onPressed: _pages.length > 1
                                            ? () => setState(
                                                () => _pages.removeAt(i))
                                            : null,
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.arrow_forward,
                                            size: 18),
                                        onPressed: i < _pages.length - 1
                                            ? () => setState(() {
                                                  final item =
                                                      _pages.removeAt(i);
                                                  _pages.insert(i + 1, item);
                                                })
                                            : null,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
