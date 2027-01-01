import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'ui_kit.dart' show PdfThumb;

// Yeni tasarimin ortak parcalari: renkler, gri baslik, arama kutusu, belge kapagi.
class Ds {
  static Color surface(BuildContext c) => AppTheme.isDark(c) ? const Color(0xFF000000) : Colors.white;
  static Color panel(BuildContext c) => AppTheme.isDark(c) ? const Color(0xFF17171A) : const Color(0xFFF2F4F8);
  static Color field(BuildContext c) => AppTheme.isDark(c) ? const Color(0xFF26262B) : Colors.white;
  static Color hair(BuildContext c) => AppTheme.isDark(c) ? const Color(0xFF2A2A2F) : const Color(0xFFE4E7EE);
}

class DsHeader extends StatelessWidget {
  final List<Widget> children;
  const DsHeader({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Ds.panel(context),
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class DsTitle extends StatelessWidget {
  final String text;
  const DsTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: AppTheme.text(context)),
      );
}

class DsSearch extends StatelessWidget {
  final String hint;
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onTap;
  const DsSearch({super.key, required this.hint, this.controller, this.focusNode, this.onChanged, this.onTap});

  @override
  Widget build(BuildContext context) {
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return TextField(
      controller: controller,
      focusNode: focusNode,
      onChanged: onChanged,
      onTap: onTap,
      readOnly: onTap != null,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
        fillColor: Ds.field(context),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: none,
        enabledBorder: none,
        focusedBorder: none,
      ),
    );
  }
}

bool dsIsNotebook(String name) => name.startsWith('Defter_') || name.startsWith('Defter ');

String dsExt(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 ? '' : name.substring(i + 1).toLowerCase();
}

// Kapak altinda gorunen ad: uzanti ve otomatik on ekler atilir.
String dsTitleOf(String name) {
  final i = name.lastIndexOf('.');
  var s = i > 0 ? name.substring(0, i) : name;
  if (s.startsWith('Defter Hızlı Not') || RegExp(r'^Not_\d+$').hasMatch(s)) return 'Hızlı Not';
  if (dsIsNotebook(s)) {
    s = s.substring(7).trim();
    if (s.isEmpty || RegExp(r'^\d+$').hasMatch(s)) return 'Defter';
  }
  return s;
}

const double dsCoverHeight = 104;

// Belge kapagi: defter cildi, PDF sayfasi, Word/Excel/Sunum karosu, kare hizli not.
class DocCover extends StatefulWidget {
  final File file;
  final String name;
  final bool thumb;
  const DocCover({super.key, required this.file, required this.name, this.thumb = true});

  @override
  State<DocCover> createState() => _DocCoverState();
}

class _DocCoverState extends State<DocCover> {
  Uint8List? _bytes;
  String _key = '';
  Color? _tone; // defterin ilk sayfasindaki gercek renk
  bool _photo = false; // kapak kullanicinin kendi resmi

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DocCover old) {
    super.didUpdateWidget(old);
    if (PdfThumb.keyOf(widget.file) != _key) {
      _bytes = null;
      _tone = null;
      _photo = false;
      _load();
    }
  }

  void _load() {
    final key = PdfThumb.keyOf(widget.file);
    _key = key;
    if (dsExt(widget.name) != 'pdf') return;
    if (!widget.thumb && !dsIsNotebook(widget.name)) return;
    PdfThumb.make(widget.file).then((b) async {
      Color? tone;
      var photo = false;
      if (b != null && dsIsNotebook(widget.name)) {
        (tone, photo) = await _pageColor(b);
      }
      if (mounted && key == _key) {
        setState(() {
          _bytes = b;
          _tone = tone;
          _photo = photo;
        });
      }
    });
  }

  // Sayfanin ust ortasindaki renk: kapakli defterde secilen kapak rengi.
  static Future<(Color?, bool)> _pageColor(Uint8List png) async {
    try {
      final codec = await ui.instantiateImageCodec(png);
      final img = (await codec.getNextFrame()).image;
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = img.width, h = img.height;
      img.dispose();
      codec.dispose();
      if (data == null) return (null, false);
      Color at(double fx, double fy) {
        final i = ((h * fy).floor() * w + (w * fx).floor()) * 4;
        return Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
      }

      final top = at(0.5, 0.008);
      // Duz renk kapakta bu noktalar ayni renktir; farkliysa kapak bir resimdir.
      final photo = [at(0.5, 0.62), at(0.9, 0.75), at(0.3, 0.97)]
          .any((c) => (c.r - top.r).abs() + (c.g - top.g).abs() + (c.b - top.b).abs() > 0.12);
      return (top, photo);
    } catch (_) {
      return (null, false);
    }
  }

  // Acik renk = kapaksiz defter (kagit).
  static bool _isPaper(Color c) => c.r > 0.92 && c.g > 0.88;

  bool get _square {
    final b = _bytes;
    if (b == null || b.length < 24) return false;
    final d = ByteData.sublistView(b, 16, 24);
    final w = d.getUint32(0), h = d.getUint32(4);
    return w > 0 && h > 0 && (w - h).abs() <= math.max(w, h) * 0.03;
  }

  static const BoxShadow _shadow = BoxShadow(color: Color(0x2417181C), blurRadius: 12, offset: Offset(0, 6));

  Widget _letter(String t, Color bg, Color fg) => Container(
        width: 82,
        height: dsCoverHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: fg)),
      );

  Widget _notebook() {
    final tone = _tone;
    final paper = _photo || (tone != null && _isPaper(tone));
    final c = tone ?? const Color(0xFF9097A6);
    const shape = BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(10));
    return Container(
      width: 82,
      height: dsCoverHeight,
      decoration: const BoxDecoration(borderRadius: shape, boxShadow: [_shadow]),
      child: ClipRRect(
        borderRadius: shape,
        child: ColoredBox(
          color: c,
          child: Stack(
            children: [
              if (paper && _bytes != null)
                Positioned.fill(child: Image.memory(_bytes!, fit: BoxFit.cover, alignment: Alignment.topLeft, gaplessPlayback: true)),
              const Positioned(left: 0, top: 0, bottom: 0, width: 8, child: ColoredBox(color: Color(0x38000000))),
              if (!paper)
              Positioned(
                left: 15,
                right: 8,
                top: 22,
                child: Container(
                  height: 20,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(color: const Color(0xFFF4EFE3), borderRadius: BorderRadius.circular(2)),
                  child: Text(
                    dsTitleOf(widget.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF1E1E28)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _postit() {
    const yellow = Color(0xFFFDF3B4);
    return Container(
      width: dsCoverHeight,
      height: dsCoverHeight,
      decoration: const BoxDecoration(color: yellow, boxShadow: [_shadow]),
      child: _bytes == null
          ? null
          : Image.memory(_bytes!, fit: BoxFit.contain, color: yellow, colorBlendMode: BlendMode.multiply, gaplessPlayback: true),
    );
  }

  // Yatay sayfa kirpilmadan, yatay gorunur.
  double get _ratio {
    final b = _bytes;
    if (b == null || b.length < 24) return 0;
    final d = ByteData.sublistView(b, 16, 24);
    final w = d.getUint32(0), h = d.getUint32(4);
    return (w > 0 && h > 0) ? w / h : 0;
  }

  Widget _page() => Container(
        width: _ratio > 1.05 ? dsCoverHeight : 82,
        height: _ratio > 1.05 ? dsCoverHeight / _ratio : dsCoverHeight,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFE3E1DC)),
          boxShadow: const [_shadow],
        ),
        clipBehavior: Clip.antiAlias,
        child: _bytes == null
            ? const Icon(Icons.picture_as_pdf_rounded, color: AppTheme.red, size: 30)
            : Image.memory(_bytes!, fit: BoxFit.cover, alignment: Alignment.topCenter, gaplessPlayback: true),
      );

  Widget _cover() {
    switch (dsExt(widget.name)) {
      case 'pdf':
        if (widget.name.startsWith('Defter Hızlı Not')) return _postit();
        if (dsIsNotebook(widget.name)) return _notebook();
        return _square ? _postit() : _page();
      case 'doc':
      case 'docx':
        return _letter('W', const Color(0xFFE8EEFC), const Color(0xFF1F4FA8));
      case 'xls':
      case 'xlsx':
        return _letter('X', const Color(0xFFE5F4EC), const Color(0xFF1E7A4A));
      case 'ppt':
      case 'pptx':
        return _letter('P', const Color(0xFFFDEFE3), const Color(0xFFB45A16));
      default:
        return _letter('T', const Color(0xFFF2F4F8), const Color(0xFF444A57));
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: dsCoverHeight,
        child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _cover())),
      );
}

// Kapak + ad + alt yazi.
class DocTile extends StatelessWidget {
  final File file;
  final String name;
  final String details;
  final bool thumb;
  const DocTile({super.key, required this.file, required this.name, required this.details, this.thumb = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        DocCover(file: file, name: name, thumb: thumb),
        const SizedBox(height: 8),
        Text(
          dsTitleOf(name),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.text(context)),
        ),
        Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
      ],
    );
  }
}

const SliverGridDelegate dsDocGrid = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 3,
  mainAxisSpacing: 18,
  crossAxisSpacing: 16,
  mainAxisExtent: 158,
);
