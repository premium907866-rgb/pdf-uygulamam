import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'package:flutter/services.dart' show HapticFeedback;
import 'app_theme.dart';
import 'color_palette.dart' show showColorPalette;
import 'doc_pro_export.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

class _Tpl {
  final String name;
  final IconData icon;
  final String title;
  final List<RBlock> Function() build;
  const _Tpl(this.name, this.icon, this.title, this.build);
}

RBlock _p(String t, {int align = 0, bool bold = false}) {
  final b = RBlock('p', t);
  b.align = align;
  b.bold = bold;
  return b;
}

RBlock _t(List<List<String>> cells) {
  final b = RBlock('table');
  b.cells = cells;
  return b;
}

final List<_Tpl> _templates = [
  _Tpl('Boş belge', Icons.insert_drive_file_outlined, 'Belge', () => [RBlock('h1', 'Başlık'), RBlock('p')]),
  _Tpl('Özgeçmiş (CV)', Icons.badge_outlined, 'Ad Soyad', () => [
        _p('Telefon  •  E-posta  •  Şehir', align: 1),
        RBlock('hr'),
        RBlock('h2', 'Hakkımda'),
        _p('Kendinizi iki cümleyle tanıtın.'),
        RBlock('h2', 'İş Deneyimi'),
        RBlock('b', 'Şirket / Pozisyon (Başlangıç - Bitiş)\nYaptığınız iş ve başarılar'),
        RBlock('h2', 'Eğitim'),
        RBlock('b', 'Üniversite / Bölüm (Yıl)'),
        RBlock('h2', 'Beceriler'),
        RBlock('b', 'Beceri 1\nBeceri 2\nBeceri 3'),
      ]),
  _Tpl('Fatura', Icons.receipt_long_outlined, 'FATURA', () => [
        _p('Fatura No: 0001\nTarih: ${DateTime.now().day}.${DateTime.now().month}.${DateTime.now().year}', align: 2),
        RBlock('h2', 'Bağlı Taraf'),
        _p('Müşteri adı\nAdres'),
        _t([
          ['Açıklama', 'Adet', 'Birim Fiyat', 'Tutar'],
          ['', '', '', ''],
          ['', '', '', ''],
          ['', '', 'Toplam', ''],
        ]),
        _p('Not: Ödeme koşullarını buraya yazın.'),
      ]),
  _Tpl('Dilekçe', Icons.mail_outline, 'DILEKÇE', () => [
        _p('... MAKAMINA', align: 1, bold: true),
        _p('Konu: ...'),
        _p('Yukarıda belirtilen konuyla ilgili olarak gereğini arz ederim.', align: 3),
        _p('${DateTime.now().day}.${DateTime.now().month}.${DateTime.now().year}\nAd Soyad\nİmza', align: 2),
      ]),
  _Tpl('Rapor', Icons.assessment_outlined, 'Rapor Başlığı', () => [
        RBlock('h1', '1. Özet'),
        _p('Raporun amacını ve sonucunu kısaca yazın.', align: 3),
        RBlock('h1', '2. Bulgular'),
        RBlock('n', 'Birinci bulgu\nİkinci bulgu'),
        RBlock('h1', '3. Sonuç ve Öneriler'),
        _p('', align: 3),
      ]),
  _Tpl('Toplantı Notu', Icons.groups_outlined, 'Toplantı Notu', () => [
        _p('Tarih: ${DateTime.now().day}.${DateTime.now().month}.${DateTime.now().year}\nKatılımcılar: '),
        RBlock('h2', 'Gündem'),
        RBlock('n', 'Madde 1\nMadde 2'),
        RBlock('h2', 'Kararlar'),
        RBlock('b', 'Karar 1'),
        RBlock('h2', 'Yapılacaklar'),
        _t([
          ['Görev', 'Sorumlu', 'Tarih'],
          ['', '', ''],
          ['', '', ''],
        ]),
      ]),
  _Tpl('Mektup', Icons.drafts_outlined, 'Mektup', () => [
        _p('${DateTime.now().day}.${DateTime.now().month}.${DateTime.now().year}', align: 2),
        _p('Sayın ...,'),
        _p('Mektubunuzun metni.', align: 3),
        _p('Saygılarımla,\nAd Soyad'),
      ]),
];

// Kayıtlı taslaklar
class DocStore {
  static Future<Directory> dir() async {
    final d = await getApplicationDocumentsDirectory();
    final r = Directory('${d.path}/studio_docs');
    if (!await r.exists()) await r.create(recursive: true);
    return r;
  }

  static Future<void> save(String id, Map<String, dynamic> m) async {
    try {
      final f = File('${(await dir()).path}/$id.json');
      await f.writeAsString(jsonEncode(m));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> load(String id) async {
    try {
      final f = File('${(await dir()).path}/$id.json');
      if (!await f.exists()) return null;
      final m = jsonDecode(await f.readAsString());
      return m is Map<String, dynamic> ? m : null;
    } catch (_) {
      return null;
    }
  }
}

class DocProScreen extends StatefulWidget {
  final String? draftId;
  const DocProScreen({super.key, this.draftId});

  @override
  State<DocProScreen> createState() => _DocProScreenState();
}

class _DocProScreenState extends State<DocProScreen> {
  late String _id;
  final TextEditingController _title = TextEditingController();
  String _header = '';
  String _watermark = '';
  bool _pageNums = true;
  List<RBlock> _blocks = [];
  int _focus = -1;
  Timer? _timer;
  bool _ready = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _id = widget.draftId ?? DateTime.now().millisecondsSinceEpoch.toString();
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    if (widget.draftId != null) {
      final m = await DocStore.load(_id);
      if (m != null) {
        _title.text = (m['title'] as String?) ?? '';
        _header = (m['header'] as String?) ?? '';
        _watermark = (m['watermark'] as String?) ?? '';
        _pageNums = m['pageNums'] != false;
        _blocks = [for (final j in (m['blocks'] as List? ?? [])) RBlock.fromJson(j as Map)];
      }
    } else {
      if (!mounted) return;
      final t = await showModalBottomSheet<_Tpl>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Şablon seç',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                const SizedBox(height: 4),
                Text('Boş bir belgeyle de başlayabilirsin.',
                    style: TextStyle(color: AppTheme.sub(ctx))),
                const SizedBox(height: 14),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.95,
                  children: [
                    for (var i = 0; i < _templates.length; i++)
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: Duration(milliseconds: 300 + i * 60),
                        curve: Curves.easeOutBack,
                        builder: (c, v, ch) => Opacity(
                          opacity: v.clamp(0.0, 1.0).toDouble(),
                          child: Transform.scale(scale: 0.85 + 0.15 * v, child: ch),
                        ),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(ctx, _templates[i]);
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppTheme.card(ctx),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.line(ctx)),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: AppTheme.accentSoft(ctx),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(_templates[i].icon, color: AppTheme.accent(ctx)),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  child: Text(
                                    _templates[i].name,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.text2(ctx),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      final tpl = t ?? _templates.first;
      _title.text = tpl.title;
      _blocks = tpl.build();
    }
    if (_blocks.isEmpty) _blocks = [RBlock('p')];
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_ready) _saveNow();
    _title.dispose();
    super.dispose();
  }

  void _changed() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1200), _saveNow);
  }

  void _sync() {
    for (final b in _blocks) {
      if (b.c != null) b.text = b.c!.text;
      if (b.tc != null) {
        b.cells = [for (final r in b.tc!) [for (final c in r) c.text]];
      }
    }
  }

  Future<void> _saveNow() async {
    _sync();
    await DocStore.save(_id, {
      'title': _title.text,
      'header': _header,
      'watermark': _watermark,
      'pageNums': _pageNums,
      'blocks': [for (final b in _blocks) b.toJson()],
    });
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  String get _safeName {
    const m = {'ç': 'c', 'Ç': 'C', 'ı': 'i', 'İ': 'I', 'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ö': 'o', 'Ö': 'O', 'ü': 'u', 'Ü': 'U'};
    var o = _title.text.trim().isEmpty ? 'Belge' : _title.text.trim();
    m.forEach((k, v) => o = o.replaceAll(k, v));
    final r = o.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '').trim().replaceAll(' ', '_');
    return r.isEmpty ? 'Belge' : r;
  }

  Future<void> _settings() async {
    final h = TextEditingController(text: _header);
    final w = TextEditingController(text: _watermark);
    var pn = _pageNums;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Sayfa ayarları'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: h, decoration: const InputDecoration(labelText: 'Üst bilgi')),
              const SizedBox(height: 8),
              TextField(controller: w, decoration: const InputDecoration(labelText: 'Filigran (yalnız PDF)')),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Sayfa numarası'), value: pn, onChanged: (v) => set(() => pn = v)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tamam')),
          ],
        ),
      ),
    );
    if (ok == true) {
      setState(() {
        _header = h.text;
        _watermark = w.text;
        _pageNums = pn;
      });
      _changed();
    }
  }

  Future<void> _export() async {
    _sync();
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
        final bytes = await DocProExport.toPdf(_title.text, _blocks, header: _header, pageNums: _pageNums, watermark: _watermark);
        final name = '$_safeName.pdf';
        final f = await PdfService.saveBytesToLibrary(bytes, name);
        if (!mounted) return;
        setState(() => _busy = false);
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: f)));
      } else {
        final bytes = DocProExport.toDocx(_title.text, _blocks, header: _header, pageNums: _pageNums);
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

  RBlock? get _fb => (_focus >= 0 && _focus < _blocks.length) ? _blocks[_focus] : null;

  TextStyle _style(RBlock b) {
    final base = kBaseSize(b.type) * 1.3 * b.scale;
    return TextStyle(
      fontSize: base,
      fontWeight: (b.bold || b.type == 'h1' || b.type == 'h2') ? FontWeight.w700 : FontWeight.w400,
      fontStyle: (b.italic || b.type == 'q') ? FontStyle.italic : FontStyle.normal,
      decoration: b.underline ? TextDecoration.underline : TextDecoration.none,
      color: b.color,
      height: 1.35,
    );
  }

  TextAlign _ta(int a) => a == 1 ? TextAlign.center : (a == 2 ? TextAlign.right : (a == 3 ? TextAlign.justify : TextAlign.left));

  Widget _tableBlock(int i, RBlock b) {
    if (b.cells.isEmpty) b.cells = [['', ''], ['', '']];
    b.tc ??= [for (final r in b.cells) [for (final c in r) TextEditingController(text: c)]];
    final tc = b.tc!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var r = 0; r < tc.length; r++)
          Row(
            children: [
              for (var k = 0; k < tc[r].length; k++)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(1),
                    decoration: BoxDecoration(border: Border.all(color: AppTheme.line(context)), color: r == 0 ? AppTheme.accentSoft(context) : null),
                    child: TextField(
                      controller: tc[r][k],
                      maxLines: null,
                      onChanged: (_) => _changed(),
                      style: TextStyle(fontSize: 14, fontWeight: r == 0 ? FontWeight.w700 : FontWeight.w400),
                      decoration: const InputDecoration(isDense: true, border: InputBorder.none, filled: false, contentPadding: EdgeInsets.all(6)),
                    ),
                  ),
                ),
            ],
          ),
        Wrap(
          spacing: 6,
          children: [
            ActionChip(label: const Text('+ Satır'), onPressed: () => setState(() => tc.add([for (var k = 0; k < tc.first.length; k++) TextEditingController()]))),
            ActionChip(label: const Text('+ Sütun'), onPressed: () => setState(() {
                  for (final r in tc) {
                    r.add(TextEditingController());
                  }
                })),
            ActionChip(label: const Text('− Satır'), onPressed: tc.length > 1 ? () => setState(() => tc.removeLast()) : null),
            ActionChip(label: const Text('− Sütun'), onPressed: tc.first.length > 1 ? () => setState(() {
                      for (final r in tc) {
                        r.removeLast();
                      }
                    }) : null),
          ],
        ),
      ],
    );
  }

  Widget _block(int i) {
    final b = _blocks[i];
    Widget content;
    if (b.type == 'img' && b.img != null) {
      content = Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Image.memory(b.img!, height: 170, fit: BoxFit.contain));
    } else if (b.type == 'hr') {
      content = const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1));
    } else if (b.type == 'table') {
      content = _tableBlock(i, b);
    } else {
      b.c ??= TextEditingController(text: b.text);
      content = Focus(
        onFocusChange: (f) {
          if (f && mounted) setState(() => _focus = i);
        },
        child: TextField(
          controller: b.c,
          maxLines: null,
          textAlign: _ta(b.align),
          style: _style(b),
          onChanged: (_) => _changed(),
          decoration: InputDecoration(
            border: InputBorder.none,
            filled: false,
            hintText: b.type == 'h1' ? 'Başlık' : (b.type == 'h2' ? 'Alt başlık' : (b.type == 'b' || b.type == 'n' ? 'Her satır bir madde' : 'Yazınız…')),
            prefixText: b.type == 'b' ? '•  ' : null,
          ),
        ),
      );
    }
    return Card(
      key: ObjectKey(b),
      margin: const EdgeInsets.only(bottom: 8),
      color: _focus == i ? AppTheme.accentSoft(context) : AppTheme.card(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 2, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: content),
            PopupMenuButton<String>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
              icon: const Icon(Icons.more_vert, size: 20),
              onSelected: (v) => setState(() {
                if (v == 'up' && i > 0) {
                  _blocks.insert(i - 1, _blocks.removeAt(i));
                } else if (v == 'down' && i < _blocks.length - 1) {
                  _blocks.insert(i + 1, _blocks.removeAt(i));
                } else if (v == 'del') {
                  _blocks.removeAt(i);
                  _focus = -1;
                } else if (v == 'dup') {
                  _sync();
                  _blocks.insert(i + 1, RBlock.fromJson(b.toJson()));
                } else if (['h1', 'h2', 'p', 'b', 'n', 'q'].contains(v)) {
                  b.type = v;
                }
                _changed();
              }),
              itemBuilder: (_) => [
                if (['h1', 'h2', 'p', 'b', 'n', 'q'].contains(b.type)) ...const [
                  PopupMenuItem(value: 'h1', child: Text('Başlık')),
                  PopupMenuItem(value: 'h2', child: Text('Alt başlık')),
                  PopupMenuItem(value: 'p', child: Text('Paragraf')),
                  PopupMenuItem(value: 'b', child: Text('Madde işareti')),
                  PopupMenuItem(value: 'n', child: Text('Numaralı liste')),
                  PopupMenuItem(value: 'q', child: Text('Alıntı')),
                  PopupMenuDivider(),
                ],
                const PopupMenuItem(value: 'up', child: Text('Yukarı taşı')),
                const PopupMenuItem(value: 'down', child: Text('Aşağı taşı')),
                const PopupMenuItem(value: 'dup', child: Text('Çoğalt')),
                const PopupMenuItem(value: 'del', child: Text('Sil', style: TextStyle(color: Colors.red))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _fmtBar() {
    final b = _fb;
    if (b == null || b.type == 'img' || b.type == 'hr' || b.type == 'table') return const SizedBox.shrink();
    Widget btn(IconData i, bool on, VoidCallback f) => IconButton(
          visualDensity: VisualDensity.compact,
          icon: Icon(i, size: 22, color: on ? AppTheme.accent(context) : AppTheme.text2(context)),
          onPressed: () {
            setState(f);
            _changed();
          },
        );
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          btn(Icons.format_bold, b.bold, () => b.bold = !b.bold),
          btn(Icons.format_italic, b.italic, () => b.italic = !b.italic),
          btn(Icons.format_underlined, b.underline, () => b.underline = !b.underline),
          btn(Icons.format_align_left, b.align == 0, () => b.align = 0),
          btn(Icons.format_align_center, b.align == 1, () => b.align = 1),
          btn(Icons.format_align_right, b.align == 2, () => b.align = 2),
          btn(Icons.format_align_justify, b.align == 3, () => b.align = 3),
          btn(Icons.text_decrease, false, () => b.scale = (b.scale / 1.1).clamp(0.6, 2.5).toDouble()),
          btn(Icons.text_increase, false, () => b.scale = (b.scale * 1.1).clamp(0.6, 2.5).toDouble()),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.format_color_text, size: 22, color: b.color ?? AppTheme.text2(context)),
            onPressed: () async {
              final c = await showColorPalette(context, b.color ?? Colors.black);
              if (c != null) {
                setState(() => b.color = c);
                _changed();
              }
            },
          ),
          btn(Icons.format_color_reset, false, () => b.color = null),
        ],
      ),
    );
  }

  void _add(RBlock b) {
    setState(() {
      _blocks.add(b);
      _focus = -1;
    });
    _changed();
  }

  Future<void> _addImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (x == null) return;
    final b = RBlock('img');
    b.img = await x.readAsBytes();
    if (mounted) _add(b);
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return Scaffold(appBar: AppBar(title: const Text('Belge Yaz')), body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Belge Yaz'),
        actions: [
          IconButton(tooltip: 'Sayfa ayarları', icon: const Icon(Icons.tune), onPressed: _settings),
          IconButton(tooltip: 'Dışa aktar', icon: const Icon(Icons.ios_share), onPressed: _busy ? null : _export),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                TextField(
                  controller: _title,
                  onChanged: (_) => _changed(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(hintText: 'Belge başlığı', border: InputBorder.none, filled: false),
                ),
                const Divider(),
                for (var i = 0; i < _blocks.length; i++) _block(i),
                const SizedBox(height: 40),
              ],
            ),
          ),
          Material(
            color: AppTheme.card(context),
            elevation: 12,
            shadowColor: const Color(0x66402E96),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            ),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _fmtBar(),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        for (final e in <(String, IconData, VoidCallback)>[
                          ('Başlık', Icons.title, () => _add(RBlock('h1'))),
                          ('Alt başlık', Icons.text_fields, () => _add(RBlock('h2'))),
                          ('Paragraf', Icons.notes, () => _add(RBlock('p'))),
                          ('Madde', Icons.format_list_bulleted, () => _add(RBlock('b'))),
                          ('Numara', Icons.format_list_numbered, () => _add(RBlock('n'))),
                          ('Alıntı', Icons.format_quote, () => _add(RBlock('q'))),
                          ('Tablo', Icons.table_chart_outlined, () => _add(RBlock('table')..cells = [['', '', ''], ['', '', ''], ['', '', '']])),
                          ('Resim', Icons.image_outlined, _addImage),
                          ('Çizgi', Icons.horizontal_rule, () => _add(RBlock('hr'))),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ActionChip(avatar: Icon(e.$2, size: 18), label: Text(e.$1), onPressed: e.$3),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Kayıtlı belge taslakları
class DraftsScreen extends StatefulWidget {
  const DraftsScreen({super.key});

  @override
  State<DraftsScreen> createState() => _DraftsScreenState();
}

class _DraftsScreenState extends State<DraftsScreen> {
  List<(String, String, DateTime)> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final out = <(String, String, DateTime)>[];
    try {
      final d = await DocStore.dir();
      await for (final e in d.list()) {
        if (e is File && e.path.endsWith('.json')) {
          final id = e.uri.pathSegments.last.replaceAll('.json', '');
          final m = await DocStore.load(id);
          out.add((id, ((m?['title'] as String?) ?? '').isEmpty ? 'Başlıksız belge' : m!['title'] as String, (await e.stat()).modified));
        }
      }
    } catch (_) {}
    out.sort((a, b) => b.$3.compareTo(a.$3));
    if (mounted) setState(() => _items = out);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Belge Taslaklarım')),
      body: _items.isEmpty
          ? const Center(child: Text('Henüz taslak yok.'))
          : ListView(
              children: [
                for (final it in _items)
                  ListTile(
                    leading: const Icon(Icons.article_outlined),
                    title: Text(it.$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${it.$3.day}.${it.$3.month}.${it.$3.year}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        try {
                          await File('${(await DocStore.dir()).path}/${it.$1}.json').delete();
                        } catch (_) {}
                        _load();
                      },
                    ),
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => DocProScreen(draftId: it.$1)));
                      _load();
                    },
                  ),
              ],
            ),
    );
  }
}
