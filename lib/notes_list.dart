import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData, HapticFeedback;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'app_theme.dart';

// PDF icindeki vurgu, altini cizme, not ve yorumlari tek listede toplar.
class NotesList {
  static Future<void> pick(BuildContext context) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!context.mounted) return;
    await show(context, bytes, picked.name);
  }

  static Future<void> showFile(BuildContext context, File f, String title, {void Function(int)? onGo}) async {
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    await show(context, bytes, title, onGo: onGo);
  }

  static Future<void> show(BuildContext context, Uint8List bytes, String title, {void Function(int)? onGo}) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _NotesScreen(bytes: bytes, title: title, onGo: onGo)),
    );
  }
}

class _Note {
  final int page;
  final String kind;
  final String text;
  _Note(this.page, this.kind, this.text);
}

// Notlar arka planda okunur: buyuk belgede ekran donmaz.
Future<List<_Note>> _readNotes(Uint8List bytes) => Isolate.run(() {
      final out = <_Note>[];
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        final ext = sf.PdfTextExtractor(doc);
        for (var i = 0; i < doc.pages.count; i++) {
          final dynamic anns = doc.pages[i].annotations;
          final int n = anns.count as int;
          dynamic lines;
          for (var j = 0; j < n; j++) {
            final dynamic a = anns[j];
            final k = _NotesScreenState._kind(a);
            if (k.isEmpty) continue;
            var text = '';
            try {
              text = '${a.text}'.trim();
            } catch (_) {}
            var marked = '';
            if (k == 'Vurgu' || k == 'Altı çizili' || k == 'Üstü çizili' || k == 'Dalgalı çizgi') {
              try {
                lines ??= ext.extractTextLines(startPageIndex: i, endPageIndex: i);
                marked = _NotesScreenState._markedText(lines, a.bounds);
              } catch (_) {}
            }
            final shown = [marked, text].where((e) => e.isNotEmpty).join('\nNot: ');
            out.add(_Note(i + 1, k, shown));
          }
        }
      } finally {
        doc.dispose();
      }
      return out;
    });

class _NotesScreen extends StatefulWidget {
  final Uint8List bytes;
  final String title;
  final void Function(int)? onGo;
  const _NotesScreen({required this.bytes, required this.title, this.onGo});

  @override
  State<_NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<_NotesScreen> {
  bool _loading = true;
  String? _error;
  String? _filter;
  final List<_Note> _items = [];

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 100), _load);
  }

  static String _kind(dynamic a) {
    final t = a.runtimeType.toString();
    if (t.contains('TextMarkup')) {
      var s = '';
      try {
        s = '${a.textMarkupAnnotationType}'.toLowerCase();
      } catch (_) {}
      if (s.contains('underline')) return 'Altı çizili';
      if (s.contains('strike')) return 'Üstü çizili';
      if (s.contains('squiggly')) return 'Dalgalı çizgi';
      return 'Vurgu';
    }
    if (t.contains('Ink')) return 'Çizim';
    if (t.contains('Popup')) return 'Not';
    if (t.contains('Rubber') || t.contains('Free')) return 'Yazı';
    if (t.contains('Link')) return '';
    if (t.contains('Widget') || t.contains('Field')) return '';
    return 'Not';
  }

  // Vurgunun kapsadigi kelimeleri sayfa metninden bulur (surume bagli olmayan yol).
  static String _markedText(dynamic lines, dynamic annBounds) {
    try {
      final Rect ab = annBounds as Rect;
      final words = <String>[];
      for (final dynamic line in lines as List) {
        final dynamic wc = line.wordCollection;
        for (final dynamic w in wc as List) {
          final Rect wb = w.bounds as Rect;
          if (ab.contains(wb.center)) words.add('${w.text}');
        }
      }
      return words.join(' ').trim();
    } catch (_) {
      return '';
    }
  }

  Future<void> _load() async {
    try {
      _items.addAll(await _readNotes(widget.bytes));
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

  String get _all => _items
      .map((e) => 'Sayfa ${e.page} (${e.kind})${e.text.isEmpty ? '' : ': ${e.text}'}')
      .join('\n\n');

  IconData _icon(String k) {
    switch (k) {
      case 'Vurgu':
        return Icons.highlight_rounded;
      case 'Altı çizili':
        return Icons.format_underlined_rounded;
      case 'Üstü çizili':
        return Icons.strikethrough_s_rounded;
      case 'Dalgalı çizgi':
        return Icons.waves_rounded;
      case 'Çizim':
        return Icons.draw_rounded;
      case 'Yazı':
        return Icons.text_fields_rounded;
      default:
        return Icons.sticky_note_2_rounded;
    }
  }

  Color _color(String k) {
    switch (k) {
      case 'Vurgu':
        return const Color(0xFFF2B600);
      case 'Altı çizili':
        return const Color(0xFF1E88E5);
      case 'Üstü çizili':
        return const Color(0xFFE53935);
      case 'Dalgalı çizgi':
        return const Color(0xFF8E24AA);
      case 'Çizim':
        return const Color(0xFF43A047);
      case 'Yazı':
        return const Color(0xFF00ACC1);
      default:
        return const Color(0xFFFB8C00);
    }
  }

  Widget _chip(BuildContext context, String? k, int count) {
    final on = _filter == k;
    final accent = AppTheme.accent(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _filter = k);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8, top: 6, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
          border: Border.all(color: on ? accent : AppTheme.line(context)),
        ),
        child: Row(
          children: [
            if (k != null) ...[
              Icon(_icon(k), size: 16, color: on ? accent : _color(k)),
              const SizedBox(width: 6),
            ],
            Text(
              k == null ? 'Tümü ($count)' : '$k ($count)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? accent : AppTheme.text2(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, _Note e, int i) {
    final c = _color(e.kind);
    const ms = 150;
    return TweenAnimationBuilder<double>(
      key: ValueKey('$i-$_filter'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset.zero, child: child),
      ),
      child: Container(
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        decoration: BoxDecoration(
          color: AppTheme.card(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.line(context)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onLongPress: widget.onGo == null
                ? null
                : () async {
                    HapticFeedback.selectionClick();
                    await Clipboard.setData(ClipboardData(text: e.text.isEmpty ? e.kind : e.text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kopyalandı.')),
                    );
                  },
            onTap: () async {
              if (widget.onGo != null) {
                HapticFeedback.selectionClick();
                Navigator.pop(context);
                widget.onGo!(e.page);
                return;
              }
              HapticFeedback.selectionClick();
              await Clipboard.setData(ClipboardData(text: e.text.isEmpty ? e.kind : e.text));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Kopyalandı.')),
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(_icon(e.kind), color: c, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                e.kind,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.text(context),
                                ),
                              ),
                            ),
                            Text(
                              'Sayfa ${e.page}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.accent(context),
                              ),
                            ),
                          ],
                        ),
                        if (e.text.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            e.text,
                            style: TextStyle(
                              height: 1.35,
                              color: AppTheme.text2(context),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kinds = <String>[];
    for (final e in _items) {
      if (!kinds.contains(e.kind)) kinds.add(e.kind);
    }
    final shown = _filter == null ? _items : _items.where((e) => e.kind == _filter).toList();
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text('Vurgu ve Notlar', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'Paylaş',
              icon: const Icon(Icons.share_rounded),
              onPressed: () => SharePlus.instance.share(ShareParams(text: _all, subject: widget.title)),
            ),
          if (_items.isNotEmpty)
            IconButton(
              tooltip: 'Hepsini kopyala',
              icon: const Icon(Icons.copy_all_rounded),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _all));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Liste kopyalandı.')),
                );
              },
            ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent(context)))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Okunamadı: $_error')))
              : _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_note_rounded, size: 56, color: AppTheme.sub(context)),
                            const SizedBox(height: 10),
                            const Text(
                              'Bu PDF\'te vurgu veya not bulunamadı.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        SizedBox(
                          height: 52,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            children: [
                              _chip(context, null, _items.length),
                              for (final k in kinds)
                                _chip(context, k, _items.where((e) => e.kind == k).length),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.only(top: 6, bottom: 20),
                            itemCount: shown.length,
                            itemBuilder: (_, i) => _card(context, shown[i], i),
                          ),
                        ),
                      ],
                    ),
    );
  }
}
