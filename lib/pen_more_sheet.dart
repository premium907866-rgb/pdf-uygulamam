import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';

typedef PenAct = (String, IconData, String, VoidCallback);

// Belge/sayfa/disa aktarma islemleri 3 nokta menusunde; burada yalnizca isaretleme araclari gorunur.
const Set<String> _hidden = {
  'studio', 'imgplace', 'search', 'jump', 'marks', 'notes', 'form', 'crop', 'rotate', 'delete',
  'compress', 'word', 'print', 'saveas', 'share', 'addpage', 'pdfinfo', 'toimg', 'zoomwin', 'newtab',
  'tpl', 'stylusonly', 'flatten', 'watermark', 'split', 'exttext', 'clearpage',
  'kaydir', 'postit', 'laser', 'tape',
  'exporthl', 'snaphl', 'hideink', 'inklock', 'thumbs',
};

// Varsayılan sıra (kayıtlı sıra varsa o kullanılır).
const List<String> _pref = [
  'postit', 'redact', 'studio', 'laser', 'imgplace', 'underline', 'tape', 'erasemode',
  'fixtext', 'search', 'jump', 'clip', 'marks', 'notes', 'editink', 'form', 'crop',
  'rotate', 'delete', 'compress', 'word', 'print', 'saveas', 'share', 'sticker',
  'postitburn', 'kaydir',
];

// "Diğer Araçlar" sayfası: araçları ızgarada gösterir. Düzenle modunda sürükleyerek sıralanır,
// raptiye ile üst kalem çubuğuna eklenir/çıkarılır.
Future<void> showPenMoreSheet(
  BuildContext context, {
  required List<PenAct> acts,
  required List<String> pins,
  required VoidCallback onPinsChanged,
  required VoidCallback onReset,
  required VoidCallback onCloseDrawing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MoreSheet(
      acts: acts,
      pins: pins,
      onPinsChanged: onPinsChanged,
      onReset: onReset,
      onCloseDrawing: onCloseDrawing,
    ),
  );
}

class _MoreSheet extends StatefulWidget {
  final List<PenAct> acts;
  final List<String> pins;
  final VoidCallback onPinsChanged;
  final VoidCallback onReset;
  final VoidCallback onCloseDrawing;
  const _MoreSheet({
    required this.acts,
    required this.pins,
    required this.onPinsChanged,
    required this.onReset,
    required this.onCloseDrawing,
  });

  @override
  State<_MoreSheet> createState() => _MoreSheetState();
}

class _MoreSheetState extends State<_MoreSheet> {
  bool _edit = false;
  List<String> _order = [];

  @override
  void initState() {
    super.initState();
    _order = _defaultOrder();
    _loadOrder();
  }

  List<String> _defaultOrder() {
    final keys = widget.acts.map((a) => a.$1).toList();
    final out = <String>[for (final k in _pref) if (keys.contains(k)) k];
    for (final k in keys) {
      if (!out.contains(k)) out.add(k);
    }
    return out;
  }

  Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/pen_more_order.json');
  }

  Future<void> _loadOrder() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return;
      final keys = widget.acts.map((a) => a.$1).toList();
      final saved = data.whereType<String>().where(keys.contains).toList();
      for (final k in _defaultOrder()) {
        if (!saved.contains(k)) saved.add(k);
      }
      if (mounted) setState(() => _order = saved);
    } catch (_) {}
  }

  Future<void> _saveOrder() async {
    try {
      await (await _file()).writeAsString(jsonEncode(_order));
    } catch (_) {}
  }

  PenAct? _act(String k) {
    for (final a in widget.acts) {
      if (a.$1 == k) return a;
    }
    return null;
  }

  void _move(String from, String before) {
    if (from == before) return;
    setState(() {
      _order.remove(from);
      final i = _order.indexOf(before);
      _order.insert(i < 0 ? _order.length : i, from);
    });
    _saveOrder();
  }

  void _togglePin(String k) {
    setState(() {
      if (!widget.pins.remove(k)) widget.pins.add(k);
    });
    widget.onPinsChanged();
  }

  Widget _body(PenAct a, {bool dim = false}) {
    final txt = AppTheme.text(context);
    return Opacity(
      opacity: dim ? 0.3 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 62,
            height: 52,
            decoration: BoxDecoration(
              color: AppTheme.accentSoft(context),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Icon(a.$2, size: 26, color: txt),
          ),
          const SizedBox(height: 6),
          Text(
            a.$3,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, height: 1.15, color: txt),
          ),
        ],
      ),
    );
  }

  Widget _cell(String k) {
    final a = _act(k);
    if (a == null) return const SizedBox.shrink();
    if (!_edit) {
      return InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.pop(context);
          a.$4();
        },
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: _body(a)),
      );
    }
    final pinned = widget.pins.contains(k);
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != k,
      onAcceptWithDetails: (d) => _move(d.data, k),
      builder: (ctx, cand, rej) => LongPressDraggable<String>(
        data: k,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(width: 74, child: _body(a)),
        ),
        childWhenDragging: _body(a, dim: true),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Center(child: _body(a))),
            Positioned(
              right: 2,
              top: 0,
              child: GestureDetector(
                onTap: () => _togglePin(k),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: pinned ? AppTheme.accent(context) : AppTheme.card(context),
                    shape: BoxShape.circle,
                    border: Border.all(color: pinned ? AppTheme.accent(context) : AppTheme.line(context)),
                  ),
                  child: Icon(
                    pinned ? Icons.push_pin : Icons.push_pin_outlined,
                    size: 15,
                    color: pinned ? AppTheme.onAccent(context) : AppTheme.sub(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.62,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 8, 2),
            child: Row(
              children: [
                Icon(Icons.grid_view_rounded, color: txt, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('\u0130\u015faretleme Ara\u00e7lar\u0131', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: txt)),
                ),
                TextButton(
                  onPressed: () => setState(() => _edit = !_edit),
                  child: Text(_edit ? 'Bitti' : 'Düzenle'),
                ),
                IconButton(icon: Icon(Icons.close_rounded, color: txt), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          if (_edit)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Basılı tutup sürükleyerek sırala. Raptiye ile üst çubuğa ekle.',
                      style: TextStyle(fontSize: 12, color: AppTheme.sub(context)),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      widget.onReset();
                      setState(() {});
                    },
                    child: const Text('Çubuğu sıfırla'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: GridView.count(
              crossAxisCount: 5,
              childAspectRatio: 0.68,
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
              children: [
                for (final k in _order)
                  if (!_hidden.contains(k)) _cell(k),
                if (false)
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () {
                      Navigator.pop(context);
                      widget.onCloseDrawing();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: _body((
                        'close',
                        Icons.close_rounded,
                        'Çizimi kapat',
                        () {},
                      )),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
