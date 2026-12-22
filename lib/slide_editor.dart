import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'app_theme.dart';
import 'color_palette.dart' show showColorPalette;
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'studio_export.dart';
import 'studio_models.dart';

// Slayt görünümü (editör, küçük resim ve sunum modunda ortak).
class SlideView extends StatelessWidget {
  final Slide slide;
  const SlideView(this.slide, {super.key});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: LayoutBuilder(
        builder: (ctx, bc) {
          final w = bc.maxWidth;
          final h = bc.maxHeight;
          return ClipRect(
            child: Container(
              color: slide.bg,
              child: Stack(
                children: [
                  for (final e in slide.els)
                    Positioned(
                      left: e.r.left * w,
                      top: e.r.top * h,
                      width: e.r.width * w,
                      height: e.r.height * h,
                      child: _elem(e, h),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _elem(SElem e, double h) {
    if (e.type == 'i' && e.img != null) {
      return Image.memory(e.img!, fit: BoxFit.fill);
    }
    if (e.type == 's') {
      return DecoratedBox(
        decoration: BoxDecoration(color: e.fill, shape: e.shape == 1 ? BoxShape.circle : BoxShape.rectangle),
      );
    }
    return Text(
      e.text,
      textAlign: e.align == 1 ? TextAlign.center : (e.align == 2 ? TextAlign.right : TextAlign.left),
      style: TextStyle(
        fontSize: e.fs * h,
        color: e.color,
        fontWeight: e.bold ? FontWeight.w700 : FontWeight.w400,
        height: 1.15,
      ),
    );
  }
}

class SlideEditorScreen extends StatefulWidget {
  const SlideEditorScreen({super.key});

  @override
  State<SlideEditorScreen> createState() => _SlideEditorScreenState();
}

class _SlideEditorScreenState extends State<SlideEditorScreen> {
  int _theme = 0;
  String _title = 'Sunum';
  final List<Slide> _slides = [];
  int _cur = 0;
  int _sel = -1;
  Size _box = const Size(1, 1);
  Rect? _r0;
  Offset? _f0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _slides.add(_newSlide(0));
  }

  Slide _newSlide(int layout) {
    final t = kThemes[_theme];
    return Slide(t.bg, buildLayout(layout, t));
  }

  Slide get _s => _slides[_cur];
  SElem? get _e => (_sel >= 0 && _sel < _s.els.length) ? _s.els[_sel] : null;

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  void _hit(Offset p) {
    final n = Offset(p.dx / _box.width, p.dy / _box.height);
    var found = -1;
    for (var i = _s.els.length - 1; i >= 0; i--) {
      if (_s.els[i].r.inflate(0.01).contains(n)) {
        found = i;
        break;
      }
    }
    setState(() => _sel = found);
  }

  Future<String?> _ask(String title, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLines: 8, minLines: 1),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Tamam')),
        ],
      ),
    );
  }

  Future<void> _editText() async {
    final e = _e;
    if (e == null || e.type != 't') return;
    final t = await _ask('Metni düzenle', e.text);
    if (t != null) setState(() => e.text = t);
  }

  void _addText() {
    final t = kThemes[_theme];
    setState(() {
      _s.els.add(SElem(type: 't', r: const Rect.fromLTWH(0.2, 0.4, 0.6, 0.15), text: 'Yeni metin', fs: 0.05, color: t.body, role: 'b', align: 1));
      _sel = _s.els.length - 1;
    });
    _editText();
  }

  Future<void> _addImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 90);
    if (x == null) return;
    final b = await x.readAsBytes();
    final fr = await (await ui.instantiateImageCodec(b)).getNextFrame();
    final ar = fr.image.width / fr.image.height;
    var w = 0.4;
    var h = w * (16 / 9) / ar;
    if (h > 0.8) {
      h = 0.8;
      w = h * ar * 9 / 16;
    }
    if (!mounted) return;
    setState(() {
      _s.els.add(SElem(type: 'i', r: Rect.fromCenter(center: const Offset(0.5, 0.5), width: w, height: h), img: b));
      _sel = _s.els.length - 1;
    });
  }

  void _addShape(int shape) {
    setState(() {
      _s.els.add(SElem(type: 's', r: const Rect.fromLTWH(0.35, 0.35, 0.3, 0.3), shape: shape, fill: kThemes[_theme].accent, role: 'a'));
      _sel = _s.els.length - 1;
    });
  }

  Future<void> _pickColor(bool fill) async {
    final e = _e;
    if (e == null) return;
    final c = await showColorPalette(context, fill ? e.fill : e.color);
    if (c == null) return;
    setState(() {
      if (fill) {
        e.fill = c;
      } else {
        e.color = c;
      }
      e.role = '';
    });
  }

  Future<void> _addSlide() async {
    final i = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Slayt düzeni'),
        children: [
          for (var i = 0; i < kLayoutNames.length; i++) SimpleDialogOption(onPressed: () => Navigator.pop(ctx, i), child: Text(kLayoutNames[i])),
        ],
      ),
    );
    if (i == null) return;
    setState(() {
      _slides.insert(_cur + 1, _newSlide(i));
      _cur++;
      _sel = -1;
    });
  }

  Future<void> _pickTheme() async {
    final i = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Tema'),
        children: [
          for (var i = 0; i < kThemes.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, i),
              child: Row(
                children: [
                  Container(width: 26, height: 26, decoration: BoxDecoration(color: kThemes[i].bg, shape: BoxShape.circle, border: Border.all(color: kThemes[i].accent, width: 3))),
                  const SizedBox(width: 12),
                  Text(kThemes[i].name),
                ],
              ),
            ),
        ],
      ),
    );
    if (i == null) return;
    setState(() {
      _theme = i;
      for (final s in _slides) {
        applyTheme(s, kThemes[i]);
      }
    });
  }

  String get _safeName {
    const m = {'ç': 'c', 'Ç': 'C', 'ı': 'i', 'İ': 'I', 'ş': 's', 'Ş': 'S', 'ğ': 'g', 'Ğ': 'G', 'ö': 'o', 'Ö': 'O', 'ü': 'u', 'Ü': 'U'};
    var o = _title.trim().isEmpty ? 'Sunum' : _title.trim();
    m.forEach((k, v) => o = o.replaceAll(k, v));
    return o.replaceAll(RegExp(r'[^A-Za-z0-9_\- ]'), '').trim().replaceAll(' ', '_');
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
            ListTile(leading: const Icon(Icons.slideshow), title: const Text('PowerPoint (.pptx) olarak paylaş / kaydet'), onTap: () => Navigator.pop(ctx, 'pptx')),
          ],
        ),
      ),
    );
    if (c == null) return;
    setState(() => _busy = true);
    try {
      if (c == 'pdf') {
        final bytes = await StudioExport.slidesToPdf(_slides);
        final name = '$_safeName.pdf';
        final f = await PdfService.saveBytesToLibrary(bytes, name);
        if (!mounted) return;
        setState(() => _busy = false);
        await Navigator.push(context, MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: bytes, title: name, sourceFile: f)));
      } else {
        final bytes = StudioExport.slidesToPptx(_slides);
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}/$_safeName.pptx');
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

  Widget _tb(IconData i, String t, VoidCallback? f, {bool on = false}) {
    final col = f == null
        ? AppTheme.sub(context).withValues(alpha: 0.4)
        : (on ? AppTheme.accent(context) : AppTheme.text2(context));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: f == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              f();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: on ? 1.12 : 1.0,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutBack,
              child: Icon(i, size: 22, color: col),
            ),
            Text(
              t,
              style: TextStyle(
                fontSize: 10.5,
                color: col,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = _e;
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: () async {
            final t = await _ask('Sunum adı', _title);
            if (t != null && t.trim().isNotEmpty) setState(() => _title = t.trim());
          },
          child: Text(_title, overflow: TextOverflow.ellipsis),
        ),
        actions: [
          IconButton(tooltip: 'Tema', icon: const Icon(Icons.palette_outlined), onPressed: _pickTheme),
          IconButton(
            tooltip: 'Sunum modu',
            icon: const Icon(Icons.slideshow),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _PresentScreen(_slides, _cur))),
          ),
          IconButton(tooltip: 'Dışa aktar', icon: const Icon(Icons.ios_share), onPressed: _busy ? null : _export),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: LayoutBuilder(
                    builder: (ctx, c) {
                      _box = Size(c.maxWidth, c.maxHeight);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) => _hit(d.localPosition),
                        onLongPress: _editText,
                        onScaleStart: (d) {
                          _r0 = _e?.r;
                          _f0 = d.localFocalPoint;
                        },
                        onScaleUpdate: (d) {
                          final el = _e;
                          final r0 = _r0;
                          final f0 = _f0;
                          if (el == null || r0 == null || f0 == null) return;
                          setState(() {
                            if (d.pointerCount >= 2) {
                              final k = d.scale.clamp(0.2, 5.0).toDouble();
                              el.r = Rect.fromCenter(
                                center: r0.center,
                                width: (r0.width * k).clamp(0.03, 1.0).toDouble(),
                                height: (r0.height * k).clamp(0.015, 1.0).toDouble(),
                              );
                            } else {
                              el.r = r0.shift(Offset((d.localFocalPoint.dx - f0.dx) / _box.width, (d.localFocalPoint.dy - f0.dy) / _box.height));
                            }
                          });
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            SlideView(_s),
                            if (e != null)
                              Positioned(
                                left: e.r.left * _box.width,
                                top: e.r.top * _box.height,
                                width: e.r.width * _box.width,
                                height: e.r.height * _box.height,
                                child: IgnorePointer(
                                  child: Container(decoration: BoxDecoration(border: Border.all(color: AppTheme.accent(context), width: 2))),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 70,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (var i = 0; i < _slides.length; i++)
                  GestureDetector(
                    onTap: () => setState(() {
                      _cur = i;
                      _sel = -1;
                    }),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      width: 108,
                      margin: EdgeInsets.symmetric(horizontal: 5, vertical: i == _cur ? 2 : 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: i == _cur ? AppTheme.accent(context) : AppTheme.line(context),
                          width: i == _cur ? 2.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: IgnorePointer(child: SlideView(_slides[i])),
                    ),
                  ),
                IconButton(tooltip: 'Slayt ekle', icon: const Icon(Icons.add_box_outlined), onPressed: _addSlide),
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
              child: SizedBox(
                height: 64,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _tb(Icons.title, 'Metin', _addText),
                    _tb(Icons.image_outlined, 'Resim', _addImage),
                    PopupMenuButton<int>(
popUpAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 300), reverseDuration: Duration(milliseconds: 160)),
                      tooltip: 'Şekil',
                      onSelected: _addShape,
                      itemBuilder: (_) => const [PopupMenuItem(value: 0, child: Text('Dikdörtgen')), PopupMenuItem(value: 1, child: Text('Daire / elips'))],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: const [Icon(Icons.category_outlined, size: 22), Text('Şekil', style: TextStyle(fontSize: 11))]),
                      ),
                    ),
                    if (e != null && e.type == 't') ...[
                      _tb(Icons.edit, 'Düzenle', _editText),
                      _tb(Icons.text_increase, 'A+', () => setState(() => e.fs = (e.fs * 1.12).clamp(0.015, 0.3).toDouble())),
                      _tb(Icons.text_decrease, 'A-', () => setState(() => e.fs = (e.fs / 1.12).clamp(0.015, 0.3).toDouble())),
                      _tb(Icons.format_bold, 'Kalın', () => setState(() => e.bold = !e.bold), on: e.bold),
                      _tb(e.align == 0 ? Icons.format_align_left : (e.align == 1 ? Icons.format_align_center : Icons.format_align_right), 'Hizala', () => setState(() => e.align = (e.align + 1) % 3)),
                      _tb(Icons.format_color_text, 'Renk', () => _pickColor(false)),
                    ],
                    if (e != null && e.type == 's') _tb(Icons.format_color_fill, 'Dolgu', () => _pickColor(true)),
                    if (e != null) ...[
                      _tb(Icons.flip_to_front, 'Öne', () => setState(() {
                            final x = _s.els.removeAt(_sel);
                            _s.els.add(x);
                            _sel = _s.els.length - 1;
                          })),
                      _tb(Icons.copy, 'Kopyala', () => setState(() {
                            final x = e.copy();
                            x.r = x.r.shift(const Offset(0.03, 0.03));
                            _s.els.add(x);
                            _sel = _s.els.length - 1;
                          })),
                      _tb(Icons.delete_outline, 'Sil', () => setState(() {
                            _s.els.removeAt(_sel);
                            _sel = -1;
                          })),
                    ],
                    _tb(Icons.content_copy_outlined, 'Slaytı çoğalt', () => setState(() {
                          _slides.insert(_cur + 1, _s.copy());
                          _cur++;
                          _sel = -1;
                        })),
                    _tb(Icons.delete_sweep_outlined, 'Slaytı sil', _slides.length > 1
                        ? () => setState(() {
                              _slides.removeAt(_cur);
                              _cur = _cur.clamp(0, _slides.length - 1).toInt();
                              _sel = -1;
                            })
                        : null),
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

class _PresentScreen extends StatefulWidget {
  final List<Slide> slides;
  final int start;
  const _PresentScreen(this.slides, this.start);

  @override
  State<_PresentScreen> createState() => _PresentScreenState();
}

class _PresentScreenState extends State<_PresentScreen> {
  late final PageController _pc = PageController(initialPage: widget.start);

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () {
          if (_pc.page != null && _pc.page!.round() < widget.slides.length - 1) {
            _pc.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
          } else {
            Navigator.pop(context);
          }
        },
        child: PageView(
          controller: _pc,
          children: [for (final s in widget.slides) Center(child: SlideView(s))],
        ),
      ),
    );
  }
}
