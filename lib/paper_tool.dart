import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show HapticFeedback;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'package:path_provider/path_provider.dart';

import 'main.dart' show PdfService;
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'app_theme.dart';
import 'package:file_picker/file_picker.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'page_render.dart' show renderPagePng;
import 'page_copy.dart' show pageOrientation;

const paperKinds = <int, String>{
  0: 'Çizgili', 1: 'Kareli', 2: 'Noktalı', 3: 'Boş', 4: 'Cornell', 5: 'Milimetrik', 6: 'Porte (müzik)',
  7: 'Dar çizgili', 8: 'Haftalık plan', 9: 'Günlük plan', 10: 'Yapılacaklar', 11: 'İki sütun', 13: 'Toplantı notu',
};

// Kullanicinin kendi resmi/PDF sayfasi: kagit turu 12; resim uygulama klasorunde saklanir.
const customKind = 12;
const paperToneNames = ['Beyaz', 'Krem', 'Açık sarı'];

Future<File> _customFile(String id) async => File('${(await getApplicationDocumentsDirectory()).path}/paper_custom/$id');

String? _customId(Uint8List bytes) {
  final doc = sf.PdfDocument(inputBytes: bytes);
  try {
    return RegExp(r'^pm-paper:12,\d+,\d,(\d+)').firstMatch(doc.documentInformation.subject)?.group(1);
  } finally {
    doc.dispose();
  }
}

// Defter kendi sablonunu kullaniyorsa resmini dondurur.
Future<Uint8List?> customPaper(Uint8List pdf) async {
  final id = await Isolate.run(() => _customId(pdf));
  if (id == null) return null;
  final f = await _customFile(id);
  return await f.exists() ? f.readAsBytes() : null;
}

// Plan sablonlari (8-11): cizgiler (x1, y1, x2, y2, koyu) ve yazilar. PDF ve onizleme ayni veriyi cizer.
// Yazilar PDF standart fontunda bulunan harflerle secildi.
(List<(double, double, double, double, bool)>, List<(String, double, double)>) planParts(int kind, double w, double h) {
  final l = <(double, double, double, double, bool)>[];
  final t = <(String, double, double)>[];
  void line(double x1, double y1, double x2, double y2, [bool dark = false]) => l.add((x1, y1, x2, y2, dark));
  if (kind == 8) {
    const days = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz', 'Not'];
    t.add(('Hafta:', 24, 30));
    final rh = (h - 76) / days.length;
    for (var i = 0; i < days.length; i++) {
      final y = 52 + i * rh;
      line(24, y, w - 24, y, true);
      t.add((days[i], 28, y + 6));
      for (var v = y + 24; v < y + rh - 6; v += 22) {
        line(62, v, w - 24, v);
      }
    }
    line(24, h - 24, w - 24, h - 24, true);
  } else if (kind == 9) {
    t.add(('Tarih:', 24, 30));
    final sx = w * 0.62;
    t.add(('Notlar', sx + 10, 56));
    line(24, 50, w - 24, 50, true);
    line(sx, 50, sx, h - 24, true);
    final rh = (h - 84) / 16;
    for (var i = 0; i <= 16; i++) {
      final y = 60 + i * rh;
      line(24, y, sx - 10, y);
      if (i < 16) t.add(('${(7 + i).toString().padLeft(2, '0')}:00', 26, y + 3));
    }
    for (var v = 92.0; v < h - 24; v += 24) {
      line(sx + 10, v, w - 24, v);
    }
  } else if (kind == 10) {
    t.add(('Tarih:', 24, 30));
    line(24, 50, w - 24, 50, true);
    for (var y = 66.0; y < h - 36; y += 28) {
      line(30, y, 42, y, true);
      line(42, y, 42, y + 12, true);
      line(42, y + 12, 30, y + 12, true);
      line(30, y + 12, 30, y, true);
      line(52, y + 14, w - 24, y + 14);
    }
  } else if (kind == 13) {
    t.add(('Konu:', 24, 30));
    line(24, 50, w - 24, 50, true);
    t.add(('Tarih:', 24, 58));
    line(24, 78, w - 24, 78);
    final a = 86 + (h - 110) * 0.55;
    final b = 86 + (h - 110) * 0.76;
    t.add(('Notlar', 24, 86));
    for (var y = 124.0; y < a - 8; y += 24) {
      line(24, y, w - 24, y);
    }
    line(24, a, w - 24, a, true);
    t.add(('Kararlar', 24, a + 6));
    for (var y = a + 44; y < b - 8; y += 24) {
      line(24, y, w - 24, y);
    }
    line(24, b, w - 24, b, true);
    t.add(('Görevler', 24, b + 6));
    for (var y = b + 30; y < h - 30; y += 24) {
      line(30, y, 40, y, true);
      line(40, y, 40, y + 10, true);
      line(40, y + 10, 30, y + 10, true);
      line(30, y + 10, 30, y, true);
      line(50, y + 12, w - 24, y + 12);
    }
  } else if (kind == 11) {
    line(w / 2, 36, w / 2, h - 24, true);
    for (var y = 60.0; y < h - 20; y += 24) {
      line(24, y, w / 2 - 12, y);
      line(w / 2 + 12, y, w - 24, y);
    }
  }
  return (l, t);
}

const coverColors = [
  [183, 28, 28],
  [21, 101, 192],
  [46, 125, 50],
  [69, 39, 160],
  [38, 50, 56],
  [239, 108, 0],
  [173, 20, 87],
  [0, 105, 92],
  [211, 47, 47],
  [233, 30, 99],
  [156, 39, 176],
  [103, 58, 183],
  [48, 63, 159],
  [2, 136, 209],
  [0, 151, 167],
  [0, 137, 123],
  [85, 139, 47],
  [175, 180, 43],
  [249, 168, 37],
  [255, 143, 0],
  [216, 67, 21],
  [93, 64, 55],
  [84, 110, 122],
  [33, 33, 33],
  [26, 35, 126],
  [136, 14, 79],
  [27, 94, 32],
  [141, 110, 99],
];

String _foldTr(String s) => s
    .replaceAll('ç', 'c')
    .replaceAll('Ç', 'C')
    .replaceAll('ı', 'i')
    .replaceAll('İ', 'I')
    .replaceAll('ş', 's')
    .replaceAll('Ş', 'S')
    .replaceAll('ğ', 'g')
    .replaceAll('Ğ', 'G')
    .replaceAll('ö', 'o')
    .replaceAll('Ö', 'O')
    .replaceAll('ü', 'u')
    .replaceAll('Ü', 'U');

void drawCoverOn(sf.PdfPage page, List<int> c, String name, String date, {sf.PdfBitmap? image}) {
  final w = page.size.width;
  final h = page.size.height;
  page.graphics.drawRectangle(
    brush: sf.PdfSolidBrush(sf.PdfColor(c[0], c[1], c[2])),
    bounds: Rect.fromLTWH(0, 0, w, h),
  );
  if (image != null) {
    // Kendi resmi sayfayi doldurur; tasan kenar kirpilir.
    final k = math.max(w / image.width, h / image.height);
    final iw = image.width * k;
    final ih = image.height * k;
    page.graphics.drawImage(image, Rect.fromLTWH((w - iw) / 2, (h - ih) / 2, iw, ih));
    return;
  }
  page.graphics.drawRectangle(
    brush: sf.PdfSolidBrush(sf.PdfColor((c[0] * 0.7).round(), (c[1] * 0.7).round(), (c[2] * 0.7).round())),
    bounds: Rect.fromLTWH(0, 0, w * 0.07, h),
  );
  final lx = w * 0.18;
  final lw = w * 0.68;
  final ly = h * 0.30;
  final lh = h * 0.16;
  page.graphics.drawRectangle(
    brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)),
    bounds: Rect.fromLTWH(lx, ly, lw, lh),
  );
  page.graphics.drawRectangle(
    pen: sf.PdfPen(sf.PdfColor(c[0], c[1], c[2]), width: 1.5),
    bounds: Rect.fromLTWH(lx + 6, ly + 6, lw - 12, lh - 12),
  );
  final title = _foldTr(name.trim().isEmpty ? 'Defter' : name.trim());
  page.graphics.drawString(
    title,
    sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 28, style: sf.PdfFontStyle.bold),
    brush: sf.PdfSolidBrush(sf.PdfColor(30, 30, 40)),
    bounds: Rect.fromLTWH(lx + 10, ly + 8, lw - 20, lh - 16),
    format: sf.PdfStringFormat(
      alignment: sf.PdfTextAlignment.center,
      lineAlignment: sf.PdfVerticalAlignment.middle,
    ),
  );
  page.graphics.drawString(
    date,
    sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 12),
    brush: sf.PdfSolidBrush(sf.PdfColor(255, 255, 255)),
    bounds: Rect.fromLTWH(0, h * 0.88, w, 24),
    format: sf.PdfStringFormat(alignment: sf.PdfTextAlignment.center),
  );
}

// Kapak sayfasini yeniden cizer; eski tarih korunur.
Future<Uint8List> redrawCover(Uint8List bytes, int color, String title, [Uint8List? image]) {
  return Isolate.run(() async {
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      final old = sf.PdfTextExtractor(doc).extractText(startPageIndex: 0, endPageIndex: 0);
      final m = RegExp(r'\d{1,2}\.\d{1,2}\.\d{4}').allMatches(old);
      final now = DateTime.now();
      final date = m.isEmpty ? '${now.day}.${now.month}.${now.year}' : m.last.group(0)!;
      drawCoverOn(doc.pages[0], coverColors[color], title, date, image: image == null ? null : sf.PdfBitmap(image));
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  });
}

// Telefon fotografinin yonu duzeltilir ve kapak icin kucultulur.
Future<Uint8List?> _pickCoverImage() async {
  final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['png', 'jpg', 'jpeg']);
  if (f == null) return null;
  final codec = await ui.instantiateImageCodec(await f.readAsBytes(), targetWidth: 1200, allowUpscaling: false);
  final img = (await codec.getNextFrame()).image;
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  codec.dispose();
  return data?.buffer.asUint8List();
}

Future<(int, String, Uint8List?)?> askCover(BuildContext context) async {
  final name = TextEditingController(text: 'Defterim');
  var color = 0;
  Uint8List? image;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Kapağı değiştir'),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Defter adı')),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (var i = 0; i < coverColors.length; i++)
                      GestureDetector(
                        onTap: () => set(() => color = i),
                        child: CircleAvatar(
                          radius: 17,
                          backgroundColor: Color.fromARGB(255, coverColors[i][0], coverColors[i][1], coverColors[i][2]),
                          child: color == i ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                if (image != null) ...[
                  Image.memory(image!, height: 110, fit: BoxFit.contain),
                  TextButton(onPressed: () => set(() => image = null), child: const Text('Resmi kaldır')),
                ],
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      final data = await _pickCoverImage();
                      if (data != null && ctx.mounted) set(() => image = data);
                    } catch (_) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('Bu resim açılamadı.')));
                      }
                    }
                  },
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('Kendi resmimi seç'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Uygula')),
        ],
      ),
    ),
  );
  return ok == true ? (color, name.text, image) : null;
}

// Defter kagidi bilgisi: (kagit, renk, ilk sayfa kapak mi). Defter degilse null.
(int, int, bool)? paperOfDoc(sf.PdfDocument doc) {
  final m = RegExp(r'^pm-paper:(\d+),(\d+)(?:,(\d))?').firstMatch(doc.documentInformation.subject);
  if (m == null || doc.pages.count == 0) return null;
  var cover = m.group(3) == '1';
  if (m.group(3) == null) {
    // Eski defterler: kapakta tarih yazisi bulunur.
    final t = sf.PdfTextExtractor(doc).extractText(startPageIndex: 0, endPageIndex: 0);
    cover = RegExp(r'\d{1,2}\.\d{1,2}\.\d{4}').hasMatch(t);
  }
  return (int.parse(m.group(1)!).clamp(0, 13).toInt(), int.parse(m.group(2)!).clamp(0, 2).toInt(), cover);
}

Future<(int, int, bool)?> paperInfo(Uint8List bytes) {
  return Isolate.run(() {
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      return paperOfDoc(doc);
    } finally {
      doc.dispose();
    }
  });
}

// Studyo ciktisinda defter bilgisini korur, bos sayfalara ayni kagidi cizer.
Future<Uint8List> keepPaper(Uint8List source, Uint8List out, List<int> blanks, bool keepsFirst) async {
  final info = await paperInfo(source);
  if (info == null) return out;
  final id = await Isolate.run(() => _customId(source));
  final img = await customPaper(source);
  return Isolate.run(() async {
    final doc = sf.PdfDocument(inputBytes: out);
    try {
      final bmp = img == null ? null : sf.PdfBitmap(img);
      for (final i in blanks) {
        if (i < doc.pages.count) drawPaperOn(doc.pages[i], info.$1, info.$2, image: bmp);
      }
      doc.documentInformation.subject = 'pm-paper:${info.$1},${info.$2},${info.$3 && keepsFirst ? 1 : 0}${id == null ? '' : ',$id'}';
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  });
}

// Defterin kendi kagidiyla bir sayfa ekler; kagit bilgisi yoksa null doner.
Future<Uint8List?> paperInsert(Uint8List bytes, int afterIdx) async {
  final img = await customPaper(bytes);
  return Isolate.run(() async {
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      final m = RegExp(r'^pm-paper:(\d+),(\d+)').firstMatch(doc.documentInformation.subject);
      if (m == null) return null;
      final at = afterIdx.clamp(0, doc.pages.count - 1).toInt();
      final s = doc.pages[at].size;
      final size = doc.pages[at].rotation.index.isOdd ? Size(s.height, s.width) : s;
      final page = doc.pages.insert(at + 1, size, sf.PdfMargins()..all = 0, sf.PdfPageRotateAngle.rotateAngle0, pageOrientation(size));
      drawPaperOn(page, int.parse(m.group(1)!), int.parse(m.group(2)!).clamp(0, 2).toInt(), image: img == null ? null : sf.PdfBitmap(img));
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  });
}

// Bos defter: cesitli sayfa sablonlari (cizgili, kareli, noktali, Cornell, milimetrik, porte) ve istege bagli kapak.
class PaperTool {
  static Future<void> run(BuildContext context) async {
    final out = await Navigator.push<_PaperResult>(
      context,
      MaterialPageRoute(builder: (_) => const _PaperScreen()),
    );
    if (out == null) return;
    final saved = await PdfService.saveBytesToLibrary(out.bytes, out.name);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BigPdfViewerScreen(file: saved!, title: out.name)),
    );
  }
}

class _PaperResult {
  final Uint8List bytes;
  final String name;
  _PaperResult(this.bytes, this.name);
}

class _PaperScreen extends StatefulWidget {
  const _PaperScreen();

  @override
  State<_PaperScreen> createState() => _PaperScreenState();
}

class _PaperScreenState extends State<_PaperScreen> {
  int _kind = 0;
  int _tone = 0;
  bool _landscape = false;
  int _size = 0;
  static const _sizes = [('A4', Size(595, 842)), ('A5', Size(420, 595)), ('Letter', Size(612, 792)), ('Kare', Size(595, 595))];
  int _pages = 5;
  bool _busy = false;
  bool _cover = true;
  int _coverColor = 0;
  Uint8List? _coverImage;
  Uint8List? _custom;

  Future<void> _pickCustom() async {
    try {
      final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg']);
      if (f == null) return;
      final raw = await f.readAsBytes();
      Uint8List? data = raw;
      if (raw.length > 4 && raw[0] == 0x25 && raw[1] == 0x50 && raw[2] == 0x44 && raw[3] == 0x46) {
        rx.pdfrxFlutterInitialize();
        final doc = await rx.PdfDocument.openData(raw, sourceName: 'paper_${DateTime.now().microsecondsSinceEpoch}');
        try {
          data = await renderPagePng(doc.pages.first, 2);
        } finally {
          await doc.dispose();
        }
      }
      if (data == null || !mounted) return;
      sf.PdfBitmap(data); // desteklenmeyen resim burada hata verir
      setState(() {
        _custom = data;
        _kind = customKind;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('Bu dosya şablon olarak açılamadı.')));
      }
    }
  }

  Widget _customThumb(BuildContext context) {
    final on = _kind == customKind;
    return GestureDetector(
      onTap: _pickCustom,
      child: Column(
        children: [
          Container(
            width: 76,
            height: 100,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: on ? AppTheme.accent(context) : Colors.grey.shade400, width: on ? 2.5 : 1),
            ),
            child: _custom == null ? const Icon(Icons.add_photo_alternate_outlined, color: Colors.black45) : Image.memory(_custom!, fit: BoxFit.contain),
          ),
          const SizedBox(height: 6),
          SizedBox(width: 76, child: Text('Kendi dosyam', maxLines: 1, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.text(context)))),
        ],
      ),
    );
  }
  final TextEditingController _coverTitle = TextEditingController(text: 'Defterim');

  static const _kinds = paperKinds;
  static const _tones = ['Beyaz', 'Krem', 'Açık sarı'];
  static const _toneColors = [
    [255, 255, 255],
    [250, 244, 227],
    [255, 249, 196],
  ];
  static const _covers = coverColors;

  void _drawCover(sf.PdfDocument doc) {
    final now = DateTime.now();
    final img = _coverImage;
    drawCoverOn(doc.pages.add(), _covers[_coverColor], _coverTitle.text, '${now.day}.${now.month}.${now.year}',
        image: img == null ? null : sf.PdfBitmap(img));
  }

  Future<void> _chooseCoverImage() async {
    try {
      final data = await _pickCoverImage();
      if (data != null && mounted) setState(() => _coverImage = data);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: Duration(milliseconds: 4000), content: Text('Bu resim açılamadı.')));
      }
    }
  }

  Future<void> _make() async {
    setState(() => _busy = true);
    _saveDefault();
    try {
      final doc = sf.PdfDocument();
      try {
        doc.pageSettings.size = _sizes[_size].$2;
        doc.pageSettings.margins.all = 0;
        if (_landscape && _size != 3) {
          doc.pageSettings.orientation = sf.PdfPageOrientation.landscape;
        }
        if (_cover) _drawCover(doc);
        String? customId;
        sf.PdfBitmap? bmp;
        if (_kind == customKind && _custom != null) {
          customId = '${DateTime.now().millisecondsSinceEpoch}';
          final f = await _customFile(customId);
          await f.parent.create(recursive: true);
          await f.writeAsBytes(_custom!, flush: true);
          bmp = sf.PdfBitmap(_custom!);
        }
        for (var i = 0; i < _pages; i++) {
          drawPaperOn(doc.pages.add(), _kind, _tone, image: bmp);
        }
        // Sonradan "sayfa ekle" ayni kagidi cizebilsin.
        doc.documentInformation.subject = 'pm-paper:$_kind,$_tone,${_cover ? 1 : 0}${customId == null ? '' : ',$customId'}';
        final bytes = Uint8List.fromList(await doc.save());
        if (!mounted) return;
        final stamp = DateTime.now();
        const mons = ['Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz', 'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara'];
        final ct = _coverTitle.text.trim();
        final nm = (_cover && ct.isNotEmpty && ct != 'Defterim') ? ct : (_kinds[_kind]?.split(' (').first ?? 'Şablonum');
        final hm = '${stamp.hour.toString().padLeft(2, '0')}.${stamp.minute.toString().padLeft(2, '0')}';
        final name = 'Defter ${nm.replaceAll(RegExp(r'[/:*?"<>|]'), '_')} ${stamp.day} ${mons[stamp.month - 1]} $hm.pdf';
        Navigator.pop(context, _PaperResult(bytes, name));
      } finally {
        doc.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Oluşturulamadı: $e')));
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDefault();
  }

  Future<File> _defFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/paper_default.json');
  }

  Future<void> _loadDefault() async {
    try {
      final f = await _defFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        final k = ((m['kind'] as num?) ?? 0).toInt();
        _kind = _kinds.containsKey(k) ? k : 0;
        final sz = ((m['size'] as num?) ?? 0).toInt();
        _size = sz >= 0 && sz < _sizes.length ? sz : 0;
        _tone = ((m['tone'] as num?) ?? 0).toInt().clamp(0, _tones.length - 1).toInt();
        _landscape = m['land'] == true;
        _pages = ((m['pages'] as num?) ?? 5).toInt().clamp(1, 100).toInt();
        _cover = m['cover'] != false;
        _coverColor = ((m['cc'] as num?) ?? 0).toInt().clamp(0, _covers.length - 1).toInt();
      });
    } catch (_) {}
  }

  Future<void> _saveDefault() async {
    try {
      final f = await _defFile();
      await f.writeAsString(jsonEncode({
        'kind': _kind == customKind ? 0 : _kind,
        'tone': _tone,
        'land': _landscape,
        'size': _size,
        'pages': _pages,
        'cover': _cover,
        'cc': _coverColor,
      }));
    } catch (_) {}
  }

  @override
  void dispose() {
    _coverTitle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Yeni Defter', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
              shape: const StadiumBorder(),
            ),
            onPressed: _busy
                ? null
                : () {
                    HapticFeedback.mediumImpact();
                    _make();
                  },
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.note_add_rounded),
            label: Text(_busy ? 'Hazırlanıyor' : 'Defteri Oluştur'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          _previewBox(context),
          _label(context, 'ŞABLON'),
          SizedBox(
            height: 128,
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [for (final i in _kinds.keys) _thumb(context, i), _customThumb(context)],
            ),
          ),
          _label(context, 'KÂĞIT RENGİ'),
          Row(
            children: [for (var i = 0; i < _tones.length; i++) _toneDot(context, i)],
          ),
          _label(context, 'SAYFA BOYUTU'),
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < _sizes.length; i++)
                ChoiceChip(label: Text(_sizes[i].$1), selected: _size == i, onSelected: (_) => setState(() => _size = i)),
            ],
          ),
          _label(context, 'SEÇENEKLER'),
          _card(
            context,
            Column(
              children: [
                _switchRow(context, Icons.crop_landscape_rounded, 'Yatay sayfa', _landscape,
                    (v) => setState(() => _landscape = v)),
                Divider(height: 1, color: AppTheme.line(context)),
                _switchRow(context, Icons.menu_book_rounded, 'Kapak ekle', _cover,
                    (v) => setState(() => _cover = v)),
                AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _cover
                      ? Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _coverTitle,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(labelText: 'Kapak başlığı'),
                              ),
                              const SizedBox(height: 12),
                              GridView.count(
                                crossAxisCount: 7,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 4,
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                physics: const NeverScrollableScrollPhysics(),
                                children: [for (var i = 0; i < _covers.length; i++) Center(child: _coverDot(context, i))],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Flexible(
                                    child: OutlinedButton.icon(
                                      onPressed: _chooseCoverImage,
                                      icon: const Icon(Icons.image_outlined),
                                      label: const Text('Kendi resmimi seç'),
                                    ),
                                  ),
                                  if (_coverImage != null)
                                    TextButton(onPressed: () => setState(() => _coverImage = null), child: const Text('Kaldır')),
                                ],
                              ),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
            ),
          ),
          _label(context, 'SAYFA SAYISI'),
          _card(
            context,
            Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      onPressed: _pages > 1
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _pages--);
                            }
                          : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 120,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                        child: Text(
                          '$_pages',
                          key: ValueKey(_pages),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: _pages < 100
                          ? () {
                              HapticFeedback.selectionClick();
                              setState(() => _pages++);
                            }
                          : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                Slider(
                  value: _pages.toDouble(),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  onChanged: (v) => setState(() => _pages = v.round()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Text(
          t,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppTheme.sub(context),
          ),
        ),
      );

  Widget _card(BuildContext context, Widget child) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: child,
      );

  Widget _switchRow(BuildContext context, IconData icon, String t, bool v, ValueChanged<bool> on) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.accent(context)),
          const SizedBox(width: 12),
          Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600))),
          Switch(
            value: v,
            onChanged: (x) {
              HapticFeedback.selectionClick();
              on(x);
            },
          ),
        ],
      ),
    );
  }

  Widget _previewBox(BuildContext context) {
    final sq = _size == 3;
    final pw = sq ? 214.0 : (_landscape ? 250.0 : 178.0);
    final ph = sq ? 214.0 : (_landscape ? 178.0 : 250.0);
    final c = _covers[_coverColor];
    final Widget paper = _kind == customKind && _custom != null
        ? Container(width: pw, height: ph, color: Colors.white, child: Image.memory(_custom!, fit: BoxFit.contain))
        : CustomPaint(size: Size(pw, ph), painter: _PaperPreview(_kind, _toneColors[_tone], _landscape, sq));
    final photo = _coverImage;
    final face = photo != null
        ? Image.memory(photo, width: pw, height: ph, fit: BoxFit.cover)
        : Container(
      width: pw,
      height: ph,
      color: Color.fromARGB(255, c[0], c[1], c[2]),
      alignment: const Alignment(0.1, -0.3),
      child: Container(
        width: pw * 0.68,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        color: Colors.white,
        child: Text(
          _coverTitle.text.trim().isEmpty ? 'Defter' : _coverTitle.text.trim(),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF1E1E28), fontWeight: FontWeight.w800, fontSize: 16),
        ),
      ),
    );
    Widget sheet(Widget child) => Container(
          width: pw,
          height: ph,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
    return SizedBox(
      height: 290,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_cover)
            Transform(
              transform: Matrix4.translationValues(-16, 10, 0)..rotateZ(-0.07),
              alignment: Alignment.center,
              child: sheet(paper),
            ),
          sheet(_cover ? face : paper),
        ],
      ),
    );
  }

  Widget _thumb(BuildContext context, int i) {
    final on = _kind == i;
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _kind = i);
      },
      child: AnimatedScale(
        scale: on ? 1.0 : 0.93,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Column(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: 76,
                height: 100,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: on ? accent : AppTheme.line(context),
                    width: on ? 2.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: CustomPaint(
                  painter: _PaperPreview(i, _toneColors[_tone], false),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: 76,
                child: Text(
                  _kinds[i]!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                    color: on ? accent : AppTheme.text2(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toneDot(BuildContext context, int i) {
    final on = _tone == i;
    final t = _toneColors[i];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _tone = i);
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 16),
        child: Column(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: on ? 50 : 44,
              height: on ? 50 : 44,
              margin: EdgeInsets.symmetric(vertical: on ? 0 : 3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.fromARGB(255, t[0], t[1], t[2]),
                border: Border.all(
                  color: on ? AppTheme.accent(context) : AppTheme.line(context),
                  width: on ? 3 : 1,
                ),
              ),
              child: on
                  ? Icon(Icons.check_rounded, color: AppTheme.accent(context))
                  : null,
            ),
            const SizedBox(height: 4),
            Text(_tones[i], style: TextStyle(fontSize: 11.5, color: AppTheme.text2(context))),
          ],
        ),
      ),
    );
  }

  Widget _coverDot(BuildContext context, int i) {
    final on = _coverColor == i;
    final c = _covers[i];
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _coverColor = i);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        width: on ? 40 : 34,
        height: on ? 40 : 34,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.fromARGB(255, c[0], c[1], c[2]),
          border: Border.all(
            color: on ? AppTheme.text(context) : Colors.transparent,
            width: 3,
          ),
        ),
        child: on ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
      ),
    );
  }
}

class _PaperPreview extends CustomPainter {
  final int kind;
  final List<int> tone;
  final bool land;
  final bool square;
  const _PaperPreview(this.kind, this.tone, this.land, [this.square = false]);

  @override
  void paint(Canvas canvas, Size size) {
    final pw = !square && land ? 842.0 : 595.0;
    final ph = square || land ? 595.0 : 842.0;
    final sc = size.width / pw;
    canvas.save();
    canvas.scale(sc);
    canvas.clipRect(Rect.fromLTWH(0, 0, pw, ph));
    final minW = 0.9 / sc;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, pw, ph),
      Paint()..color = Color.fromARGB(255, tone[0], tone[1], tone[2]),
    );
    void ln(double x1, double y1, double x2, double y2, Color c, double w) {
      canvas.drawLine(
        Offset(x1, y1),
        Offset(x2, y2),
        Paint()
          ..color = c
          ..strokeWidth = math.max(w, minW),
      );
    }

    const light = Color(0xFFAABED7);
    const dark = Color(0xFF7887A0);
    switch (kind) {
      case 0:
        for (var y = 60.0; y < ph - 20; y += 24) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 7:
        for (var y = 50.0; y < ph - 20; y += 18) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 1:
        for (var y = 24.0; y < ph - 10; y += 18) {
          ln(18, y, pw - 18, y, light, 0.5);
        }
        for (var x = 18.0; x < pw - 10; x += 18) {
          ln(x, 24, x, ph - 24, light, 0.5);
        }
      case 2:
        final dp = Paint()..color = const Color(0xFF96A0AF);
        for (var y = 30.0; y < ph - 20; y += 20) {
          for (var x = 30.0; x < pw - 20; x += 20) {
            canvas.drawCircle(Offset(x, y), math.max(1.0, minW), dp);
          }
        }
      case 4:
        ln(24, 70, pw - 24, 70, dark, 0.9);
        final cx = pw * 0.30;
        final sy = ph - 130;
        ln(cx, 70, cx, sy, dark, 0.9);
        ln(24, sy, pw - 24, sy, dark, 0.9);
        for (var y = 94.0; y < sy - 8; y += 24) {
          ln(cx + 6, y, pw - 24, y, light, 0.5);
        }
        for (var y = sy + 24; y < ph - 24; y += 24) {
          ln(24, y, pw - 24, y, light, 0.5);
        }
      case 5:
        const g1 = Color(0xFFD7E4D7);
        const g2 = Color(0xFF6EA06E);
        var n = 0;
        for (var x = 14.0; x < pw - 10; x += 14.173) {
          ln(x, 14, x, ph - 14, n % 2 == 0 ? g2 : g1, 0.4);
          n++;
        }
        n = 0;
        for (var y = 14.0; y < ph - 10; y += 14.173) {
          ln(14, y, pw - 14, y, n % 2 == 0 ? g2 : g1, 0.4);
          n++;
        }
      case 6:
        const sp = Color(0xFF5A5F6E);
        for (var y = 56.0; y < ph - 70; y += 78) {
          for (var k = 0; k < 5; k++) {
            ln(26, y + k * 8, pw - 26, y + k * 8, sp, 0.7);
          }
          ln(26, y, 26, y + 32, sp, 0.7);
          ln(pw - 26, y, pw - 26, y + 32, sp, 0.7);
        }
      default:
        final parts = planParts(kind, pw, ph);
        for (final e in parts.$1) {
          ln(e.$1, e.$2, e.$3, e.$4, e.$5 ? dark : light, e.$5 ? 0.9 : 0.5);
        }
        for (final e in parts.$2) {
          final tp = TextPainter(
            text: TextSpan(text: e.$1, style: const TextStyle(color: dark, fontSize: 10)),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(e.$2, e.$3));
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PaperPreview old) =>
      old.kind != kind || old.land != land || old.square != square || old.tone[0] != tone[0] || old.tone[1] != tone[1] || old.tone[2] != tone[2];
}

void drawPaperOn(sf.PdfPage page, int kind, int tone, {Size? size, bool fill = true, sf.PdfBitmap? image}) {
  final w = size?.width ?? page.getClientSize().width;
  final h = size?.height ?? page.getClientSize().height;
  final tc = _PaperScreenState._toneColors[tone];
  final pen = sf.PdfPen(sf.PdfColor(170, 190, 215), width: 0.5);
  final dark = sf.PdfPen(sf.PdfColor(120, 135, 160), width: 0.9);
  final dot = sf.PdfSolidBrush(sf.PdfColor(150, 160, 175));
  if (fill) {
    page.graphics.drawRectangle(
      brush: sf.PdfSolidBrush(sf.PdfColor(tc[0], tc[1], tc[2])),
      bounds: Rect.fromLTWH(0, 0, w, h),
    );
  }
  if (kind == customKind && image != null) {
    // Oran korunarak sayfaya sigdirilir.
    final k = math.min(w / image.width, h / image.height);
    final iw = image.width * k;
    final ih = image.height * k;
    page.graphics.drawImage(image, Rect.fromLTWH((w - iw) / 2, (h - ih) / 2, iw, ih));
    return;
  }
  switch (kind) {
    case 0:
      for (var y = 60.0; y < h - 20; y += 24) {
        page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
      }
    case 7:
      for (var y = 50.0; y < h - 20; y += 18) {
        page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
      }
    case 1:
      for (var y = 24.0; y < h - 10; y += 18) {
        page.graphics.drawLine(pen, Offset(18, y), Offset(w - 18, y));
      }
      for (var x = 18.0; x < w - 10; x += 18) {
        page.graphics.drawLine(pen, Offset(x, 24), Offset(x, h - 24));
      }
    case 2:
      for (var y = 30.0; y < h - 20; y += 20) {
        for (var x = 30.0; x < w - 20; x += 20) {
          page.graphics.drawEllipse(Rect.fromLTWH(x - 0.8, y - 0.8, 1.6, 1.6), brush: dot);
        }
      }
    case 4:
      // Cornell: baslik, ipucu sutunu, ozet alani
      page.graphics.drawLine(dark, const Offset(24, 70), Offset(w - 24, 70));
      final cx = w * 0.30;
      final sy = h - 130;
      page.graphics.drawLine(dark, Offset(cx, 70), Offset(cx, sy));
      page.graphics.drawLine(dark, Offset(24, sy), Offset(w - 24, sy));
      for (var y = 94.0; y < sy - 8; y += 24) {
        page.graphics.drawLine(pen, Offset(cx + 6, y), Offset(w - 24, y));
      }
      for (var y = sy + 24; y < h - 24; y += 24) {
        page.graphics.drawLine(pen, Offset(24, y), Offset(w - 24, y));
      }
    case 5:
      // Milimetrik: 1 mm, 5 mm, 10 mm cizgileri
      const mm = 2.8346;
      final p1 = sf.PdfPen(sf.PdfColor(215, 228, 215), width: 0.2);
      final p5 = sf.PdfPen(sf.PdfColor(170, 200, 170), width: 0.4);
      final p10 = sf.PdfPen(sf.PdfColor(110, 160, 110), width: 0.7);
      var n = 0;
      for (var x = 14.0; x < w - 10; x += mm) {
        page.graphics.drawLine(n % 10 == 0 ? p10 : (n % 5 == 0 ? p5 : p1), Offset(x, 14), Offset(x, h - 14));
        n++;
      }
      n = 0;
      for (var y = 14.0; y < h - 10; y += mm) {
        page.graphics.drawLine(n % 10 == 0 ? p10 : (n % 5 == 0 ? p5 : p1), Offset(14, y), Offset(w - 14, y));
        n++;
      }
    case 6:
      // Porte: 5 cizgili dizek
      final sp = sf.PdfPen(sf.PdfColor(90, 95, 110), width: 0.7);
      for (var y = 56.0; y < h - 70; y += 78) {
        for (var k = 0; k < 5; k++) {
          page.graphics.drawLine(sp, Offset(26, y + k * 8), Offset(w - 26, y + k * 8));
        }
        page.graphics.drawLine(sp, Offset(26, y), Offset(26, y + 32));
        page.graphics.drawLine(sp, Offset(w - 26, y), Offset(w - 26, y + 32));
      }
    default:
      final parts = planParts(kind, w, h);
      for (final e in parts.$1) {
        page.graphics.drawLine(e.$5 ? dark : pen, Offset(e.$1, e.$2), Offset(e.$3, e.$4));
      }
      if (parts.$2.isNotEmpty) {
        final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 10);
        final brush = sf.PdfSolidBrush(sf.PdfColor(120, 135, 160));
        for (final e in parts.$2) {
          page.graphics.drawString(e.$1, font, brush: brush, bounds: Rect.fromLTWH(e.$2, e.$3, 90, 14));
        }
      }
  }
}
