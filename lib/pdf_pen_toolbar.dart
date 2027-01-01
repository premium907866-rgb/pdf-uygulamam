import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'color_palette.dart' show PaletteStore, showColorPalette;
import 'pen_more_sheet.dart';

// Kalem çubuğu (Paperline): koyu lacivert araç çubuğu + açılır ayar paneli (kalem / fosforlu / silgi).
class PdfPenToolbar extends StatefulWidget {
  final ValueChanged<Color>? onColorChanged;
  final ValueChanged<double>? onWidthChanged;
  final ValueChanged<double>? onOpacityChanged;
  final ValueChanged<String>? onToolChanged;
  final bool dirty;
  final bool canUndo;
  final bool canRedo;
  final bool stylusOnly;
  final bool snapHl;
  final bool scribbleOn;
  final bool rulerOn;
  final bool navOn;
  final int eraseMode;
  final String activeName;

  const PdfPenToolbar({
    super.key,
    this.onColorChanged,
    this.onWidthChanged,
    this.onOpacityChanged,
    this.onToolChanged,
    this.dirty = false,
    this.canUndo = true,
    this.canRedo = true,
    this.stylusOnly = false,
    this.snapHl = true,
    this.scribbleOn = true,
    this.rulerOn = false,
    this.navOn = false,
    this.eraseMode = 0,
    this.activeName = 'Kalem',
  });

  @override
  State<PdfPenToolbar> createState() => _PdfPenToolbarState();
}

class _Dashed extends CustomPainter {
  final Color color;
  _Dashed(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final path = Path()..addOval(Rect.fromLTWH(2, 2, size.width - 4, size.height - 4));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
        d += 8;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Dashed old) => old.color != color;
}

class _DashedPill extends CustomPainter {
  final Color color;
  _DashedPill(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(1.75, .75, size.width - 3.5, size.height - 1.5), const Radius.circular(23)));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 4, m.length)), p);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPill old) => old.color != color;
}

class _Wave extends CustomPainter {
  final double w;
  final Color color;
  _Wave(this.w, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (w / 3.0 * 2.4).clamp(1.2, 7.0);
    final path = Path()
      ..moveTo(0, size.height * 0.72)
      ..cubicTo(size.width * 0.3, size.height * 0.05, size.width * 0.62, size.height * 1.0, size.width, size.height * 0.32);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _Wave old) => old.w != w || old.color != color;
}

class _PdfPenToolbarState extends State<PdfPenToolbar> {
  // Uygulama açık kaldığı sürece ayarlar bellekte, ayrıca dosyada saklanır.
  static Map<String, dynamic>? _mem;

  bool settingsOpen = false;
  bool collapsed = false;
  double eraseSize = 1.0;
  bool _sty = false;
  bool _eBack = false;
  bool _bottom = false;
  bool _adv = false;
  int _dash = 0;
  int _tip = 0;
  Set<String> _hide = {};
  int _em = 0;
  int _sharp = 5;
  bool _hlStraight = false;
  bool _ruleOn = false;
  int _ruleAngle = -1;
  int _ruleUnit = 0;
  final Map<String, List<int>> _pals = {};

  int selectedPen = 0;
  int selectedColor = 0;
  Color _cur = Colors.black;
  double strokeWidth = 3.0;
  double opacity = 1;

  // _k: geçerli araç türü (pen / hl / er). _vk: renk-kalınlık-opaklık değerlerinin sahibi (pen / hl).
  String _k = 'pen';
  String _vk = 'pen';
  final Map<String, Map<String, double>> _v = {
    'pen': {'c': 4278190080.0, 'w': 3.0, 'o': 1.0, 'i': 0.0},
    'hl': {'c': 4294635889.0, 'w': 3.0, 'o': 0.4, 'i': 0.0},
    'tape': {'c': 4294963574.0, 'w': 6.0, 'o': 1.0, 'i': 0.0},
  };

  List<Color> _recent = [];

  static const Color _bar = Color(0xFF1A2347);

  final List<Color> colors = const [
    Colors.black,
    Color(0xFF2878E8),
    Color(0xFFE04444),
    Color(0xFFF18B32),
    Color(0xFFF3C440),
    Color(0xFF48A467),
    Color(0xFF8548B8),
    Color(0xFFE46B9F),
  ];

  // Fosforlu için pastel renkler.
  final List<Color> hlColors = const [
    Color(0xFFFFF176),
    Color(0xFFFFB74D),
    Color(0xFFF48FB1),
    Color(0xFFCE93D8),
    Color(0xFF90CAF9),
    Color(0xFF80DEEA),
    Color(0xFFA5D6A7),
    Color(0xFFE6EE9C),
  ];

  final List<IconData> penIcons = const [
    Icons.edit,
    Icons.create_outlined,
    Icons.edit_outlined,
    Icons.brush,
    Icons.border_color,
  ];

  final List<String> penNames = const [
    'Dolma Kalem',
    'Kurşun Kalem',
    'Tükenmez Kalem',
    'Fırça',
    'Fosforlu Kalem',
  ];

  static const List<double> _presets = [1.5, 3.0, 6.0];

  List<int> _palOf(String k) {
    final l = _pals[k];
    if (l != null && l.isNotEmpty) return l;
    final d = k == 'pen' ? colors : hlColors;
    return [for (final c in d) c.toARGB32()];
  }

  List<Color> get _pal => [for (final a in _palOf(_vk)) Color(a)];

  bool _isSel(Color c) => (c.toARGB32() & 0xFFFFFF) == (_cur.toARGB32() & 0xFFFFFF);

  String _kindOf(String n) => n == 'Fosforlu'
      ? 'hl'
      : (n == 'Bant' ? 'tape' : (n == 'Silgi' ? 'er' : ((n == 'Seçim' || n == 'Lazer' || n == 'Metin') ? 'none' : 'pen')));

  void _post(VoidCallback f) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) f();
    });
  }

  @override
  void initState() {
    super.initState();
    _k = _kindOf(widget.activeName);
    _vk = (_k == 'hl' || _k == 'tape') ? _k : 'pen';
    final m = _mem;
    if (m != null) {
      _apply(m);
      _post(_emitAll);
    } else {
      _loadAll();
    }
    _loadExtras();
  }

  Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/pen_settings.json');
  }

  Future<void> _loadAll() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is Map<String, dynamic>) _mem = j;
      }
    } catch (_) {}
    if (!mounted) return;
    final m = _mem;
    if (m != null) setState(() => _apply(m));
    _emitAll();
  }

  void _apply(Map<String, dynamic> m) {
    selectedPen = ((m['pen'] as num?) ?? 0).toInt().clamp(0, 4).toInt();
    eraseSize = ((m['erase'] as num?) ?? 1.0).toDouble().clamp(0.5, 3.0).toDouble();
    _sty = m['stylus'] == true;
    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 3).toInt();
    if (_em == 2) _em = 1;
    _sharp = ((m['sharp'] as num?) ?? 5).toInt().clamp(0, 10).toInt();
    _hlStraight = m['hstraight'] == true;
    _ruleAngle = ((m['ruleangle'] as num?) ?? -1).toInt().clamp(-1, 179).toInt();
    _ruleUnit = ((m['ruleunit'] as num?) ?? 0).toInt().clamp(0, 1).toInt();
    final pl = m['pals'];
    if (pl is Map) {
      for (final k in const ['pen', 'hl', 'tape']) {
        final e = pl[k];
        if (e is List) {
          final l = [for (final x in e) if (x is num) x.toInt()];
          if (l.isNotEmpty) _pals[k] = l.take(12).toList();
        }
      }
    }
    _eBack = m['eback'] == true;
    _bottom = m['bottom'] == true;
    _dash = ((m['dash'] as num?) ?? 0).toInt().clamp(0, 2).toInt();
    _tip = ((m['tip'] as num?) ?? 0).toInt().clamp(0, 1).toInt();
    final hd = m['hide'];
    if (hd is List) _hide = hd.whereType<String>().toSet();
    final v = m['v'];
    if (v is Map) {
      for (final k in const ['pen', 'hl', 'tape']) {
        final e = v[k];
        if (e is Map) {
          _v[k] = {
            for (final x in const ['c', 'w', 'o', 'i']) x: ((e[x] as num?) ?? _v[k]![x]!).toDouble(),
          };
        }
      }
    }
    _loadKind(_vk);
  }

  void _loadKind(String k) {
    final m = _v[k]!;
    _cur = Color(m['c']!.toInt());
    strokeWidth = m['w']!;
    opacity = m['o']!;
    selectedColor = m['i']!.toInt();
  }

  Map<String, double> _snap() => {
        'c': _cur.toARGB32().toDouble(),
        'w': strokeWidth,
        'o': opacity,
        'i': selectedColor.toDouble(),
      };

  Future<void> _persist() async {
    try {
      _v[_vk] = _snap();
      final m = <String, dynamic>{
        'pen': selectedPen,
        'erase': eraseSize,
        'stylus': _sty,
        'emode': _em,
        'sharp': _sharp,
        'hstraight': _hlStraight,
        'ruleangle': _ruleAngle,
        'ruleunit': _ruleUnit,
        'pals': _pals,
        'eback': _eBack,
        'bottom': _bottom,
        'dash': _dash,
        'tip': _tip,
        'hide': _hide.toList(),
        'v': _v,
      };
      _mem = m;
      await (await _file()).writeAsString(jsonEncode(m));
    } catch (_) {}
  }

  // Kayıtlı ayarları görüntüleyiciye bildirir.
  void _emitAll() {
    final t = widget.onToolChanged;
    if (t != null) {
      t('SilgiBoyut:${eraseSize.toStringAsFixed(2)}');
      t('SilgiMod:$_em');
      t('Keskinlik:$_sharp');
      t('DuzCizgiFos:${_hlStraight ? 1 : 0}');
      t('CetvelAci:$_ruleAngle');
      t('CetvelBirim:$_ruleUnit');
      t('SilgiGeri:${_eBack ? 1 : 0}');
      t('CizgiStil:$_dash');
      t('UcSekli:$_tip');
      t('CubukKonum:${_bottom ? 1 : 0}');
      t('SadeceKalem:${_sty ? 1 : 0}');
      if (widget.activeName == 'Kalem') t(penNames[selectedPen]);
    }
    if (_k != 'er' && _k != 'none') {
      widget.onColorChanged?.call(_cur);
      if (opacity != 1.0 || _vk == 'hl') widget.onOpacityChanged?.call(opacity);
      widget.onWidthChanged?.call(strokeWidth);
    }
  }

  @override
  void didUpdateWidget(PdfPenToolbar old) {
    super.didUpdateWidget(old);
    final nk = _kindOf(widget.activeName);
    if (nk == _k) return;
    _k = nk;
    if (nk == 'er' || nk == 'none' || nk == _vk) return;
    _v[_vk] = _snap();
    _vk = nk;
    _loadKind(nk);
    _post(() {
      widget.onColorChanged?.call(_cur);
      widget.onOpacityChanged?.call(opacity);
      widget.onWidthChanged?.call(strokeWidth);
    });
  }

  Future<void> _loadExtras() async {
    try {
      final r = await PaletteStore.load();
      if (!mounted) return;
      setState(() {
        _recent = r.take(5).map((e) => Color(e)).toList();
      });
    } catch (_) {}
  }

  void _pickColor(Color c, {int index = -1}) {
    setState(() {
      selectedColor = index;
      _cur = c;
      _recent = [c, ..._recent.where((e) => e.toARGB32() != c.toARGB32())].take(5).toList();
    });
    PaletteStore.add(c.toARGB32());
    widget.onColorChanged?.call(c);
    _persist();
  }

  void _setWidth(double v) {
    final w = v.clamp(0.5, 20.0).toDouble();
    setState(() => strokeWidth = w);
    widget.onWidthChanged?.call(w);
    _persist();
  }

  @override
  Widget build(BuildContext context) {
    if (collapsed) return _collapsedChip();
    // Panel dışına dokunulunca (çizim başlarken de) panel kapanır.
    return TapRegion(
      onTapOutside: (_) {
        if (settingsOpen) setState(() => settingsOpen = false);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(),
        ],
      ),
    );
  }

  // Küçültülmüş çubuk: tek yuvarlak düğme. Dokun: aç.
  Widget _collapsedChip() {
    return SizedBox(
      width: double.infinity,
      child: Align(
        alignment: Alignment.centerRight,
        child: GestureDetector(
          onTap: () => setState(() => collapsed = false),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _bar,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF2E3A66)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 14, offset: const Offset(0, 5))],
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(Icons.edit_rounded, color: Colors.white, size: 24),
                if (widget.dirty)
                  Positioned(
                    right: 12,
                    top: 12,
                    child: Container(width: 9, height: 9, decoration: const BoxDecoration(color: Color(0xFF7FB0FF), shape: BoxShape.circle)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // En sagdaki tus: Tum Araclar.
  void _moreSheet() {
    AllTool ev(IconData? ic, String label, String event, {String? sym, TextDecoration? deco}) =>
        AllTool(label, () => widget.onToolChanged?.call(event), icon: ic, sym: sym, deco: deco);
    showAllTools(
      context,
      sections: [
        ('Ekle', [
          ev(Icons.category_outlined, 'Şekil', 'Şekiller'),
          ev(Icons.image_outlined, 'Görsel', 'Resim'),
          ev(Icons.sticky_note_2_outlined, 'Post-it', 'Yapışkan'),
          ev(Icons.draw_outlined, 'İmza', 'İmza'),
          ev(Icons.table_chart_outlined, 'Tablo', 'Act:table'),
          ev(Icons.emoji_emotions_outlined, 'Çıkartma', 'Act:sticker'),
          AllTool('Cetvel', _rulerSheet, icon: Icons.straighten_rounded),
          ev(Icons.expand_rounded, 'Boşluk Ekle', 'Act:space'),
        ]),
        ('İşaretle', [
          ev(null, 'Alt Çizgi', 'Act:underline', sym: 'U', deco: TextDecoration.underline),
          ev(null, 'Üstü Çizili', 'Act:strike', sym: 'S', deco: TextDecoration.lineThrough),
          ev(Icons.visibility_off_outlined, 'Karartma', 'Act:redact'),
          ev(Icons.highlight_alt_rounded, 'Lazer', 'Lazer'),
          ev(Icons.view_stream_rounded, 'Bant', 'Bant'),
        ]),
        ('Düzenle', [
          ev(Icons.spellcheck, 'Metni Düzelt', 'Act:fixtext'),
          ev(Icons.crop_original_rounded, 'Resmi Düzenle', 'Act:liftimg'),
          ev(Icons.content_cut, 'Parça Kes', 'Act:clip'),
          ev(Icons.layers_outlined, 'Post-it işle', 'Act:postitburn'),
        ]),
      ],
      switches: [
        AllSwitch('Sadece kalemle çiz', Icons.draw_outlined, widget.stylusOnly, (v) {
          _sty = v;
          widget.onToolChanged?.call('SadeceKalem:${v ? 1 : 0}');
          _persist();
        }),
        AllSwitch('Fosforlu kelimeye yapışsın', Icons.text_fields_rounded, widget.snapHl, (v) => widget.onToolChanged?.call('Yapisma:${v ? 1 : 0}')),
        AllSwitch('Karalayarak sil', Icons.gesture_rounded, widget.scribbleOn, (v) => widget.onToolChanged?.call('Karalama:${v ? 1 : 0}')),
      ],
    );
  }

  void _setRule({int? angle, int? unit}) {
    setState(() {
      if (angle != null) _ruleAngle = angle;
      if (unit != null) _ruleUnit = unit;
    });
    if (angle != null) widget.onToolChanged?.call('CetvelAci:$angle');
    if (unit != null) widget.onToolChanged?.call('CetvelBirim:$unit');
    _persist();
  }

  void _rulerSheet() {
    _ruleOn = widget.rulerOn;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget chip(String t, bool on, VoidCallback f) => ChoiceChip(
                label: Text(t),
                selected: on,
                onSelected: (_) {
                  f();
                  set(() {});
                },
              );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Cetvel', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(ctx)))),
                      Switch(
                        value: _ruleOn,
                        onChanged: (v) {
                          setState(() => _ruleOn = v);
                          widget.onToolChanged?.call('CetvelAc:${v ? 1 : 0}');
                          set(() {});
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Açı', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.sub(ctx))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      chip('Serbest', _ruleAngle < 0, () => _setRule(angle: -1)),
                      for (final a in const [0, 45, 90, 135]) chip('$a°', _ruleAngle == a, () => _setRule(angle: a)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Birim', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.sub(ctx))),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      chip('cm', _ruleUnit == 0, () => _setRule(unit: 0)),
                      chip('inç', _ruleUnit == 1, () => _setRule(unit: 1)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Cetvel açıkken çizdiğin çizgi düz çekilir; çizgi bitince uzunluğu gösterilir.', style: TextStyle(fontSize: 12, color: AppTheme.sub(ctx))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _editDock() {
    const names = ['Fosforlu', 'Silgi', 'Seçim'];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Araç çubuğunu düzenle', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text('Göz simgesiyle araçları gizle veya göster.', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
              ),
              for (final n in names)
                ListTile(
                  title: Text(n),
                  trailing: Icon(_hide.contains(n) ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _hide.contains(n) ? AppTheme.sub(ctx) : AppTheme.accent(ctx)),
                  onTap: () {
                    set(() {});
                    setState(() {
                      if (_hide.contains(n)) {
                        _hide.remove(n);
                      } else {
                        _hide.add(n);
                      }
                    });
                    _persist();
                  },
                ),
              ListTile(
                title: const Text('Çubuğu altta göster'),
                trailing: Icon(_bottom ? Icons.toggle_on_rounded : Icons.toggle_off_rounded, size: 36, color: _bottom ? AppTheme.accent(ctx) : AppTheme.sub(ctx)),
                onTap: () {
                  set(() {});
                  setState(() => _bottom = !_bottom);
                  widget.onToolChanged?.call('CubukKonum:${_bottom ? 1 : 0}');
                  _persist();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  static const Color _ink = Color(0xFF26282D);

  // Simge + kucuk ad; secili arac koyu hap, Kaydir kesikli mavi cerceveli.
  Widget _pillBtn(IconData? icon, String label, {String? text, String? call, bool panel = false, bool? active, bool dashed = false}) {
    final on = active ?? widget.activeName == label;
    final mark = dashed && !on;
    final c = on ? Colors.white : _ink;
    final sub = on ? const Color(0xFFCFD3DA) : (mark ? const Color(0xFF1450C8) : const Color(0xFF6B6F77));
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        label: text ?? label,
        excludeSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (panel && on) {
              setState(() => settingsOpen = !settingsOpen);
            } else {
              if (call == 'DahaFazla') {
                _moreSheet();
              } else {
                widget.onToolChanged?.call(call ?? label);
              }
              if (settingsOpen) setState(() => settingsOpen = false);
            }
          },
          child: CustomPaint(
            foregroundPainter: mark ? _DashedPill(const Color(0xFF2F6FED)) : null,
            child: Container(
              height: 52,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: on ? const Color(0xFF151619) : (mark ? const Color(0xFFEEF2F8) : Colors.transparent),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  icon == null ? CustomPaint(size: const Size(20, 20), painter: _Dashed(c)) : Icon(icon, size: 21, color: c),
                  const SizedBox(height: 3),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      text ?? label,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 10, height: 1, color: sub, fontWeight: mark ? FontWeight.w700 : FontWeight.w500),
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

  Widget _toolbar() {
    final pill = Material(
      color: const Color(0xEBFFFFFF),
      elevation: 10,
      shadowColor: Colors.black87,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: const Color(0xF2FFFFFF)),
        ),
        child: GestureDetector(
          onLongPress: _editDock,
          child: Row(
            children: [
              _pillBtn(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
              if (!_hide.contains('Fosforlu')) _pillBtn(Icons.border_color, 'Fosforlu', panel: true),
              if (!_hide.contains('Silgi')) _pillBtn(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
              if (!_hide.contains('Seçim')) _pillBtn(null, 'Seçim'),
              _pillBtn(Icons.text_fields_rounded, 'Metin'),
              _pillBtn(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, 'Kaydır', call: 'Kaydır', active: widget.navOn, dashed: true),
              _pillBtn(Icons.apps_rounded, 'Daha fazla', text: 'Diğer', call: 'DahaFazla', active: const {'Şekiller', 'Bant', 'Lazer'}.contains(widget.activeName)),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 10, right: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: pill)),
          if (settingsOpen) ...[
            const SizedBox(height: 8),
            _settingsPanel(),
          ],
        ],
      ),
    );
  }

  Widget _settingsPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.isDark(context) ? const Color(0xFF4A5A8A) : AppTheme.line(context)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .22), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(_k == 'er' ? 'Silgi' : (_k == 'hl' ? 'Fosforlu kalem' : (_k == 'tape' ? 'Bant' : 'Kalem')), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
              ),
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() {
                  collapsed = true;
                  settingsOpen = false;
                }),
                child: Container(
                  width: 27,
                  height: 27,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
                  child: Icon(Icons.unfold_less_rounded, size: 16, color: AppTheme.text2(context)),
                ),
              ),
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => settingsOpen = false),
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
                  child: Icon(Icons.close_rounded, size: 16, color: AppTheme.text2(context)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
            child: SingleChildScrollView(child: _k == 'er' ? _eraserPanel() : _penPanelBody()),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
      );

  Widget _segRow(List<String> names, List<int> values, int cur, ValueChanged<int> on) {
    return Row(
      children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => on(values[i]),
              child: Container(
                height: 36,
                margin: EdgeInsets.only(right: i == names.length - 1 ? 0 : 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: cur == values[i] ? AppTheme.accentSoft(context) : AppTheme.fill(context),
                  borderRadius: BorderRadius.circular(12),
                  border: cur == values[i] ? Border.all(color: AppTheme.accent(context)) : null,
                ),
                child: Text(
                  names[i],
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cur == values[i] ? AppTheme.accent(context) : AppTheme.text2(context)),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _eraserPanel() {
    const sizes = [0.6, 1.2, 2.4];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Silgi boyutu'),
        Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() => eraseSize = sizes[i]);
                    widget.onToolChanged?.call('SilgiBoyut:${sizes[i].toStringAsFixed(2)}');
                    _persist();
                  },
                  child: Container(
                    height: 44,
                    margin: EdgeInsets.only(right: i == 2 ? 0 : 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: (eraseSize - sizes[i]).abs() < 0.3 ? AppTheme.accentSoft(context) : AppTheme.fill(context),
                      borderRadius: BorderRadius.circular(14),
                      border: (eraseSize - sizes[i]).abs() < 0.3 ? Border.all(color: AppTheme.accent(context)) : null,
                    ),
                    child: Container(
                      width: 10.0 + i * 8.0,
                      height: 10.0 + i * 8.0,
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: AppTheme.text(context), width: 1.6)),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _label('Silgi türü'),
        _segRow(const ['Çizgi', 'Standart', 'Hassas'], const [0, 1, 3], _em, (v) {
          setState(() => _em = v);
          widget.onToolChanged?.call('SilgiMod:$v');
          _persist();
        }),
        const SizedBox(height: 4),
        Text(
          _em == 0 ? 'Dokunduğun çizgiyi tamamen siler.' : (_em == 1 ? 'Çizginin dokunduğun parçasını siler.' : 'Yalnızca silgi dairesinin içindeki kısmı siler.'),
          style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context)),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _toggle(Icons.undo_rounded, 'Silince kaleme dön', _eBack, () {
              setState(() => _eBack = !_eBack);
              widget.onToolChanged?.call('SilgiGeri:${_eBack ? 1 : 0}');
              _persist();
            }),
            const SizedBox(width: 8),
            _toggle(Icons.layers_clear_outlined, 'Sayfayı temizle', false, () {
              widget.onToolChanged?.call('SayfaTemizle');
            }),
          ],
        ),
      ],
    );
  }

  Widget _penPanelBody() {
    final isPen = _vk == 'pen';
    final isHl = _vk == 'hl';
    final isTape = _vk == 'tape';
    const types = [0, 1, 2, 3];
    const tn = {0: 'Dolma', 1: 'Kurşun', 2: 'Tükenmez', 3: 'Fırça'};
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isPen) ...[
          _label('Kalem türü'),
          Row(
            children: [
              for (final i in types)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      setState(() => selectedPen = i);
                      widget.onToolChanged?.call(penNames[i]);
                      _persist();
                    },
                    child: Container(
                      height: 52,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: selectedPen == i ? AppTheme.accentSoft(context) : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(penIcons[i], size: 22, color: selectedPen == i ? AppTheme.accent(context) : AppTheme.text2(context)),
                          const SizedBox(height: 2),
                          Text(tn[i] ?? '', style: TextStyle(fontSize: 11, color: selectedPen == i ? AppTheme.accent(context) : AppTheme.text2(context))),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Container(
          height: 49,
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(10)),
          child: CustomPaint(
            size: const Size(double.infinity, 49),
            painter: _Wave(strokeWidth, _cur.withValues(alpha: isTape ? 1.0 : opacity)),
          ),
        ),
        _label('Kalınlık'),
        Row(
          children: [
            for (final p in _presets) _presetLine(p),
            Expanded(
              child: Slider(
                value: strokeWidth.clamp(0.5, 20.0).toDouble(),
                min: 0.5,
                max: 20,
                onChanged: (v) {
                  setState(() => strokeWidth = v);
                  widget.onWidthChanged?.call(v);
                },
                onChangeEnd: (_) => _persist(),
              ),
            ),
          ],
        ),
        if (isPen && selectedPen == 0) ...[
          _label('Uç keskinliği  ${_sharp * 10}%'),
          Slider(
            value: _sharp.toDouble(),
            min: 0,
            max: 10,
            divisions: 10,
            onChanged: (v) {
              setState(() => _sharp = v.round());
              widget.onToolChanged?.call('Keskinlik:$_sharp');
            },
            onChangeEnd: (_) => _persist(),
          ),
        ],
        const SizedBox(height: 4),
        _label('Renk'),
        _colorRow(),
        if (!isTape) ...[
          const SizedBox(height: 8),
          _label('Opaklık  ${(opacity * 100).round()}%'),
          Slider(
            value: opacity.clamp(0.1, 1.0).toDouble(),
            min: 0.1,
            max: 1.0,
            onChanged: (v) {
              setState(() => opacity = v);
              widget.onOpacityChanged?.call(v);
            },
            onChangeEnd: (_) => _persist(),
          ),
        ],
        if (isTape) ...[
          const SizedBox(height: 8),
          Text('Bantla yazıyı kapat. Bandın üstüne dokununca altı görünür, tekrar dokununca kapanır.', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
          const SizedBox(height: 8),
          Row(
            children: [
              _toggle(Icons.layers_clear_outlined, 'Sayfadaki tüm bandı sil', false, () => widget.onToolChanged?.call('BantTemizle')),
            ],
          ),
        ],
        if (!isTape) _advToggle(),
        // Ayrintilar yumusakca acilip kapanir.
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !(_adv && !isTape)
              ? const SizedBox(width: double.infinity)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
          _optRow(isPen),
          if (isHl) ...[
            Row(
              children: [
                _toggle(Icons.horizontal_rule_rounded, 'Düz çizgi çiz', _hlStraight, () {
                  setState(() => _hlStraight = !_hlStraight);
                  widget.onToolChanged?.call('DuzCizgiFos:${_hlStraight ? 1 : 0}');
                  _persist();
                }),
              ],
            ),
          ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _advToggle() {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _adv = !_adv),
      child: Container(
        height: 44,
        margin: EdgeInsets.only(top: 6, bottom: _adv ? 10 : 0),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            Expanded(child: Text('Ayrıntılar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.text(context)))),
            Icon(_adv ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: AppTheme.sub(context)),
          ],
        ),
      ),
    );
  }

  Widget _optRow(bool isPen) {
    final names = isPen ? const ['Düz', 'Kesikli', 'Noktalı'] : const ['Kare uç', 'Yuvarlak uç'];
    final cur = isPen ? _dash : _tip;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          for (var i = 0; i < names.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (isPen) {
                      _dash = i;
                    } else {
                      _tip = i;
                    }
                  });
                  widget.onToolChanged?.call(isPen ? 'CizgiStil:$i' : 'UcSekli:$i');
                  _persist();
                },
                child: Container(
                  height: 36,
                  margin: EdgeInsets.only(right: i == names.length - 1 ? 0 : 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cur == i ? AppTheme.accentSoft(context) : AppTheme.fill(context),
                    borderRadius: BorderRadius.circular(12),
                    border: cur == i ? Border.all(color: AppTheme.accent(context)) : null,
                  ),
                  child: Text(
                    names[i],
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cur == i ? AppTheme.accent(context) : AppTheme.text2(context)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 38,
          decoration: BoxDecoration(
            color: on ? AppTheme.accentSoft(context) : AppTheme.fill(context),
            borderRadius: BorderRadius.circular(14),
            border: on ? Border.all(color: AppTheme.accent(context)) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: on ? AppTheme.accent(context) : AppTheme.sub(context)),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: on ? AppTheme.accent(context) : AppTheme.text2(context)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _presetLine(double w) {
    final sel = (strokeWidth - w).abs() < 0.01;
    return GestureDetector(
      onTap: () => _setWidth(w),
      child: Container(
        width: 46,
        height: 36,
        margin: const EdgeInsets.only(right: 4),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? AppTheme.accentSoft(context) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Container(
          width: 30,
          height: w.clamp(1.5, 6.0).toDouble(),
          decoration: BoxDecoration(
            color: sel ? AppTheme.accent(context) : AppTheme.text2(context),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  Future<void> _addSlot() async {
    final l = List<int>.of(_palOf(_vk));
    if (l.length >= 12) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('En fazla 12 renk.')));
      return;
    }
    final c = await showColorPalette(context, _cur);
    if (c == null || !mounted) return;
    final v = c.toARGB32();
    if (!l.any((e) => (e & 0xFFFFFF) == (v & 0xFFFFFF))) l.add(v);
    setState(() => _pals[_vk] = l);
    _pickColor(c);
  }

  void _editPal() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final l = _palOf(_vk);
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
                  child: Row(
                    children: [
                      const Expanded(child: Text('Renkleri düzenle', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                      TextButton(
                        onPressed: () {
                          setState(() => _pals.remove(_vk));
                          set(() {});
                          _persist();
                        },
                        child: const Text('Orijinale döndür'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text('Basılı tutup sürükleyerek sırala, çöp kutusuyla sil.', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(ctx))),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 420),
                  child: ReorderableListView(
                    shrinkWrap: true,
                    onReorder: (a, b) {
                      var nb = b;
                      if (nb > a) nb -= 1;
                      final x = List<int>.of(l);
                      final it = x.removeAt(a);
                      x.insert(nb, it);
                      setState(() => _pals[_vk] = x);
                      set(() {});
                      _persist();
                    },
                    children: [
                      for (var i = 0; i < l.length; i++)
                        ListTile(
                          key: ValueKey('pal$i-${l[i]}'),
                          leading: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(color: Color(l[i]), shape: BoxShape.circle, border: Border.all(color: AppTheme.line(ctx))),
                          ),
                          title: Text('#${(l[i] & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: l.length <= 1
                                ? null
                                : () {
                                    final x = List<int>.of(l)..removeAt(i);
                                    setState(() => _pals[_vk] = x);
                                    set(() {});
                                    _persist();
                                  },
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _colorRow() {
    final pal = _pal;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in pal)
          GestureDetector(
            onTap: () => _pickColor(c),
            onLongPress: _editPal,
            child: Container(
              width: 32,
              height: 32,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: _isSel(c) ? Border.all(color: AppTheme.accent(context), width: 2.5) : null,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTheme.line(context)),
                ),
              ),
            ),
          ),
        GestureDetector(
          onTap: _addSlot,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const SweepGradient(colors: [
                Color(0xFFFF4D4D), Color(0xFFFFC94A), Color(0xFF48C774), Color(0xFF3FA9F5), Color(0xFF8548B8), Color(0xFFFF4D4D),
              ]),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: const Icon(Icons.add, size: 18, color: Colors.white),
          ),
        ),
        GestureDetector(
          onTap: _editPal,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.fill(context), border: Border.all(color: AppTheme.line(context))),
            child: Icon(Icons.edit_outlined, size: 16, color: AppTheme.text(context)),
          ),
        ),
      ],
    );
  }

}

