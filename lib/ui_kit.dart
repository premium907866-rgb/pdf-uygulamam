import 'package:pdfrx/pdfrx.dart' show PdfDocument, pdfrxFlutterInitialize;
import 'page_render.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

// Dokununca hafifçe küçülür (yay gibi), titreşim verir; ekrana ilk gelişinde yumuşakça belirir.
class SoftCard extends StatefulWidget {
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
  State<SoftCard> createState() => _SoftCardState();
}

class _SoftCardState extends State<SoftCard> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.isDark(context);
    final w = widget;
    final r = BorderRadius.circular(w.radius);
    Widget card = Container(
      decoration: BoxDecoration(
        color: w.gradient == null ? AppTheme.card(context) : null,
        gradient: w.gradient,
        borderRadius: r,
        border: Border.all(color: AppTheme.line(context), width: 1.2),
        boxShadow: dark ? null : const [AppTheme.shadow],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: w.padding, child: w.child),
      ),
    );
    if (w.onTap != null || w.onLongPress != null) {
      card = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: w.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                w.onTap!();
              },
        onLongPress: w.onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                w.onLongPress!();
              },
        child: AnimatedScale(
          scale: _down ? 0.98 : 1.0,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
          child: card,
        ),
      );
    }
    return card;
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
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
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

// PDF ilk sayfa kucuk resmi (sirayla uretilir, bellekte onbellek, yumusak belirir).
class PdfThumb extends StatefulWidget {
  final File file;
  final double? width;
  final double? height;
  final double radius;
  const PdfThumb(this.file, {super.key, this.width, this.height, this.radius = 12});

  static final Map<String, Uint8List?> _cache = {};
  static Future<void> _chain = Future.value();

  // Dosya degisince kucuk resim de yenilenir.
  static String keyOf(File f) {
    try {
      final s = f.statSync();
      return '${f.path}|${s.size}|${s.modified.millisecondsSinceEpoch}';
    } catch (_) {
      return f.path;
    }
  }

  static Future<Uint8List?> make(File f) {
    final key = keyOf(f);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);
    final c = _chain.then((_) async {
      if (_cache.containsKey(key)) return _cache[key];
      Uint8List? out;
      try {
        pdfrxFlutterInitialize();
        final doc = await PdfDocument.openFile(f.path);
        try {
          out = await renderPagePng(doc.pages.first, 48 / 72);
        } finally {
          await doc.dispose();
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
  String _key = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PdfThumb old) {
    super.didUpdateWidget(old);
    if (PdfThumb.keyOf(widget.file) != _key) {
      _bytes = null;
      _done = false;
      _load();
    }
  }

  void _load() {
    final key = PdfThumb.keyOf(widget.file);
    _key = key;
    PdfThumb.make(widget.file).then((b) {
      if (mounted && key == _key) {
        setState(() {
          _bytes = b;
          _done = true;
        });
      }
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
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOut,
          child: _bytes != null
              ? ColoredBox(key: const ValueKey('img'), color: Colors.white, child: Image.memory(_bytes!, width: double.infinity, height: double.infinity, fit: BoxFit.cover, alignment: Alignment.topCenter))
              : Center(
                  key: const ValueKey('ph'),
                  child: Icon(
                    Icons.picture_as_pdf_rounded,
                    color: _done ? const Color(0xFFE5484D) : AppTheme.sub(context),
                    size: math.min(30, (widget.width ?? 40) * 0.5),
                  ),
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
