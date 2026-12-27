import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

// PowerPoint tarzi renk paleti: tema renkleri + tonlar, standart renkler, son kullanilanlar, ozel renk.
class PaletteStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/recent_colors.json');
  }

  static Future<List<int>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return [];
      return [for (final e in data) if (e is num) e.toInt()];
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(int argb) async {
    try {
      final l = await load();
      l.remove(argb);
      l.insert(0, argb);
      if (l.length > 10) l.removeRange(10, l.length);
      final f = await _file();
      await f.writeAsString(jsonEncode(l));
    } catch (_) {}
  }
}

Future<Color?> showColorPalette(BuildContext context, Color current) {
  return showModalBottomSheet<Color>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF16102E),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (_) => _PaletteSheet(current: current),
  );
}

class _PaletteSheet extends StatefulWidget {
  final Color current;
  const _PaletteSheet({required this.current});

  @override
  State<_PaletteSheet> createState() => _PaletteSheetState();
}

class _PaletteSheetState extends State<_PaletteSheet> {
  List<int> _recent = [];
  bool _custom = false;
  late HSVColor _hsv = HSVColor.fromColor(widget.current);
  late final TextEditingController _hex = TextEditingController(text: _hexOf(widget.current));

  static const List<int> _base = [
    0xFFFFFFFF, 0xFF000000, 0xFFE7E6E6, 0xFF44546A, 0xFF4472C4,
    0xFFED7D31, 0xFFA5A5A5, 0xFFFFC000, 0xFF5B9BD5, 0xFF70AD47,
  ];
  static const List<int> _standard = [
    0xFFC00000, 0xFFFF0000, 0xFFFFC000, 0xFFFFFF00, 0xFF92D050,
    0xFF00B050, 0xFF00B0F0, 0xFF0070C0, 0xFF002060, 0xFF7030A0,
  ];

  @override
  void initState() {
    super.initState();
    PaletteStore.load().then((l) {
      if (mounted) setState(() => _recent = l);
    });
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  static String _hexOf(Color c) =>
      (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  List<Color> _shades(int argb, int col) {
    final c = Color(argb);
    Color mix(Color to, double t) => Color.lerp(c, to, t) ?? c;
    if (col == 0) {
      return [for (final t in const [0.05, 0.15, 0.25, 0.35, 0.5]) mix(Colors.black, t)];
    }
    if (col == 1) {
      return [for (final t in const [0.5, 0.35, 0.25, 0.15, 0.05]) mix(Colors.white, t)];
    }
    return [
      mix(Colors.white, 0.8),
      mix(Colors.white, 0.6),
      mix(Colors.white, 0.4),
      mix(Colors.black, 0.25),
      mix(Colors.black, 0.5),
    ];
  }

  void _pick(Color c) {
    PaletteStore.add(c.toARGB32());
    Navigator.pop(context, c);
  }

  Widget _cell(Color c, double size) {
    final sel = c.toARGB32() == widget.current.toARGB32();
    return GestureDetector(
      onTap: () => _pick(c),
      child: Container(
        width: size,
        height: size,
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: sel ? const Color(0xFFB388FF) : Colors.white24,
            width: sel ? 2.5 : 0.8,
          ),
        ),
      ),
    );
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 12, 2, 4),
        child: Text(t, style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w600)),
      );

  void _applyHex(String t) {
    final s = t.replaceAll('#', '').trim();
    if (s.length != 6) return;
    final v = int.tryParse(s, radix: 16);
    if (v == null) return;
    setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | v)));
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final cell = ((mq.size.width - 32 - 30) / 10).clamp(22.0, 40.0).toDouble();
    final cur = _hsv.toColor();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Renkler', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
                const Spacer(),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: widget.current,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white54, width: 1.5),
                  ),
                ),
                IconButton(
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            _title('Tema renkleri'),
            Row(children: [for (final b in _base) _cell(Color(b), cell)]),
            const SizedBox(height: 3),
            for (var r = 0; r < 5; r++)
              Row(children: [
                for (var c = 0; c < _base.length; c++) _cell(_shades(_base[c], c)[r], cell),
              ]),
            _title('Standart renkler'),
            Row(children: [for (final s in _standard) _cell(Color(s), cell)]),
            if (_recent.isNotEmpty) ...[
              _title('Son kullanılanlar'),
              Wrap(children: [for (final r in _recent) _cell(Color(r), cell)]),
            ],
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => setState(() => _custom = !_custom),
              icon: Icon(_custom ? Icons.expand_less : Icons.tune, size: 18),
              label: const Text('Diğer renkler (özel renk)'),
            ),
            if (_custom) ...[
              Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: cur,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white54),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 120,
                  child: TextField(
                    controller: _hex,
                    maxLength: 7,
                    style: const TextStyle(color: Colors.white),
                    decoration: const InputDecoration(prefixText: '#', prefixStyle: TextStyle(color: Colors.white), counterText: '', isDense: true, fillColor: Color(0x1FFFFFFF)),
                    onChanged: _applyHex,
                  ),
                ),
                const Spacer(),
                FilledButton(onPressed: () => _pick(cur), child: const Text('Seç')),
              ]),
              _slider('Ton', _hsv.hue, 0, 360, (v) => setState(() {
                    _hsv = _hsv.withHue(v);
                    _hex.text = _hexOf(_hsv.toColor());
                  })),
              _slider('Doygunluk', _hsv.saturation, 0, 1, (v) => setState(() {
                    _hsv = _hsv.withSaturation(v);
                    _hex.text = _hexOf(_hsv.toColor());
                  })),
              _slider('Parlaklık', _hsv.value, 0, 1, (v) => setState(() {
                    _hsv = _hsv.withValue(v);
                    _hex.text = _hexOf(_hsv.toColor());
                  })),
            ],
          ],
        ),
      ),
    );
  }

  Widget _slider(String label, double v, double min, double max, ValueChanged<double> on) {
    return Row(children: [
      SizedBox(width: 78, child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12))),
      Expanded(child: Slider(value: v.clamp(min, max).toDouble(), min: min, max: max, onChanged: on)),
    ]);
  }
}
