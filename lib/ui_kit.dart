import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'app_theme.dart';

// Ortak tasarim parcalari: yumusak kart, renkli ikon kutusu, bolum basligi, hap secici, PDF kucuk resmi.
class Tones {
  static const List<Color> list = [
    Color(0xFF6D4AFF), Color(0xFF2F6FE6), Color(0xFF22A06B), Color(0xFFF08A24),
    Color(0xFFEF5DA8), Color(0xFFF5B301), Color(0xFF1A8FD1),
  ];
  static Color of(int i) => list[i % list.length];
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Gradient? gradient;
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 22,
    this.onTap,
    this.onLongPress,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? AppTheme.card(context) : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: dark ? AppTheme.line(context) : Colors.white, width: 1.2),
        boxShadow: dark ? null : const [AppTheme.shadow],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class TintIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final double radius;
  const TintIcon(this.icon, this.color, {super.key, this.size = 46, this.iconSize = 23, this.radius = 15});

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: color.withValues(alpha: dark ? 0.22 : 0.13),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;
  const SectionHeader(this.title, this.icon, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 19, color: AppTheme.accent(context)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text('$action →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),
            ),
          ),
      ],
    );
  }
}

class PillChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  const PillChip(this.label, this.selected, this.onTap, {super.key, this.icon});

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final fg = selected ? AppTheme.onAccent(context) : AppTheme.text2(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: selected ? accent : AppTheme.card(context),
            border: Border.all(color: selected ? accent : AppTheme.line(context)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
              Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

// El cizimi gibi dalgali alt cizgi.
class SketchUnderline extends StatelessWidget {
  final Color color;
  const SketchUnderline(this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size(double.infinity, 10), painter: _SketchPainter(color));
  }
}

class _SketchPainter extends CustomPainter {
  final Color color;
  _SketchPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()..moveTo(2, size.height * 0.6);
    final w = size.width;
    p.cubicTo(w * 0.25, 0, w * 0.5, size.height, w * 0.75, size.height * 0.3);
    p.quadraticBezierTo(w * 0.9, size.height * 0.05, w - 2, size.height * 0.45);
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SketchPainter old) => old.color != color;
}

// PDF ilk sayfa kucuk resmi (sirayla uretilir, bellekte onbellek).
class PdfThumb extends StatefulWidget {
  final File file;
  final double? width;
  final double? height;
  final double radius;
  const PdfThumb(this.file, {super.key, this.width, this.height, this.radius = 12});

  static final Map<String, Uint8List?> _cache = {};
  static Future<void> _chain = Future.value();

  static Future<Uint8List?> make(File f) {
    final key = f.path;
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    final c = _chain.then((_) async {
      if (_cache.containsKey(key)) return _cache[key];
      Uint8List? out;
      try {
        if (await f.length() <= 20 * 1024 * 1024) {
          final b = await f.readAsBytes();
          await for (final p in Printing.raster(b, pages: [0], dpi: 48)) {
            out = await p.toPng();
            break;
          }
        }
      } catch (_) {}
      _cache[key] = out;
      return out;
    });
    _chain = c.then((_) {}, onError: (_) {});
    return c;
  }

  @override
  State<PdfThumb> createState() => _PdfThumbState();
}

class _PdfThumbState extends State<PdfThumb> {
  Uint8List? _bytes;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    PdfThumb.make(widget.file).then((b) {
      if (mounted) setState(() {
        _bytes = b;
        _done = true;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(widget.radius);
    return ClipRRect(
      borderRadius: r,
      child: Container(
        width: widget.width,
        height: widget.height,
        color: AppTheme.accentSoft(context),
        child: _bytes != null
            ? Image.memory(_bytes!, fit: BoxFit.cover, alignment: Alignment.topCenter)
            : Center(
                child: Icon(
                  Icons.picture_as_pdf_rounded,
                  color: _done ? const Color(0xFFE5484D) : AppTheme.sub(context),
                  size: math.min(30, (widget.width ?? 40) * 0.5),
                ),
              ),
      ),
    );
  }
}

String fmtSize(int b) {
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

String fmtAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'az önce';
  if (d.inMinutes < 60) return '${d.inMinutes} dk önce';
  if (d.inHours < 24) return '${d.inHours} saat önce';
  if (d.inDays < 30) return '${d.inDays} gün önce';
  return '${t.day}.${t.month}.${t.year}';
}
