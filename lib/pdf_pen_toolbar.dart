import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'color_palette.dart' show PaletteStore, showColorPalette;
import 'fav_pens.dart';

// Kalem çubuğu (Paperline): koyu lacivert araç çubuğu + açılır ayar paneli (kalem / fosforlu / silgi).
class PenExtra {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const PenExtra(this.icon, this.label, this.onTap);
}

class PdfPenToolbar extends StatefulWidget {
  final ValueChanged<Color>? onColorChanged;
  final ValueChanged<double>? onWidthChanged;
  final ValueChanged<double>? onOpacityChanged;
  final ValueChanged<String>? onToolChanged;
  final ValueChanged<bool>? onPressureChanged;
  final ValueChanged<bool>? onSmoothingChanged;
  final VoidCallback? onSave;
  final bool dirty;
  final bool canUndo;
  final bool canRedo;
  final bool stylusOnly;
  final bool snapHl;
  final bool rulerOn;
  final bool navOn;
  final int eraseMode;
  final String activeName;
  final List<PenExtra> extras;

  const PdfPenToolbar({
    super.key,
    this.onColorChanged,
    this.onWidthChanged,
    this.onOpacityChanged,
    this.onToolChanged,
    this.onPressureChanged,
    this.onSmoothingChanged,
    this.onSave,
    this.dirty = false,
    this.canUndo = true,
    this.canRedo = true,
    this.stylusOnly = false,
    this.snapHl = true,
    this.rulerOn = false,
    this.navOn = false,
    this.eraseMode = 0,
    this.activeName = 'Kalem',
    this.extras = const [],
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

class _Checker extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.width / 2)));
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final g = Paint()..color = const Color(0xFFBDBDC4);
    const n = 5;
    final c = size.width / n;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        if ((i + j) % 2 == 0) canvas.drawRect(Rect.fromLTWH(i * c, j * c, c, c), g);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Checker old) => false;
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
  bool fine = false;
  bool pressure = true;
  bool smoothing = true;
  bool ruler = false;
  bool collapsed = false;
  bool leftHand = false;
  int smoothLevel = 2;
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
  bool _holdShape = true;
  bool _shapeFill = false;
  bool _hlStraight = false;
  int _hlStab = 0;
  int _eKinds = 31;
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
  List<FavPen> _favs = [];

  static const Color _bar = Color(0xFF1A2347);
  static const Color _hi = Color(0xFF305BEA);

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
    pressure = m['pressure'] != false;
    smoothing = m['smoothing'] != false;
    smoothLevel = ((m['level'] as num?) ?? 2).toInt().clamp(1, 4).toInt();
    leftHand = m['left'] == true;
    eraseSize = ((m['erase'] as num?) ?? 1.0).toDouble().clamp(0.5, 3.0).toDouble();
    _sty = m['stylus'] == true;
    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 3).toInt();
    _eKinds = ((m['ekinds'] as num?) ?? 31).toInt().clamp(1, 31).toInt();
    if (m['ekinds'] == null && _em == 2) {
      _em = 0;
      _eKinds = 2;
    }
    if (_em == 2) _em = 1;
    _sharp = ((m['sharp'] as num?) ?? 5).toInt().clamp(0, 10).toInt();
    _holdShape = m['hold'] != false;
    _shapeFill = m['sfill'] == true;
    _hlStraight = m['hstraight'] == true;
    _hlStab = ((m['hstab'] as num?) ?? 0).toInt().clamp(0, 4).toInt();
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
        'pressure': pressure,
        'smoothing': smoothing,
        'level': smoothLevel,
        'left': leftHand,
        'erase': eraseSize,
        'stylus': _sty,
        'emode': _em,
        'ekinds': _eKinds,
        'sharp': _sharp,
        'hold': _holdShape,
        'sfill': _shapeFill,
        'hstraight': _hlStraight,
        'hstab': _hlStab,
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
    widget.onPressureChanged?.call(pressure);
    widget.onSmoothingChanged?.call(smoothing);
    final t = widget.onToolChanged;
    if (t != null) {
      t('Yumusatma:$smoothLevel');
      t('SilgiBoyut:${eraseSize.toStringAsFixed(2)}');
      t('SilgiMod:$_em');
      t('SilgiFiltre:$_eKinds');
      t('Keskinlik:$_sharp');
      t('TutSekil:${_holdShape ? 1 : 0}');
      t('SekilDolgu:${_shapeFill ? 1 : 0}');
      t('DuzCizgiFos:${_hlStraight ? 1 : 0}');
      t('FosSabit:$_hlStab');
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
      final f = await FavStore.load();
      if (!mounted) return;
      setState(() {
        _recent = r.take(5).map((e) => Color(e)).toList();
        _favs = f;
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

  void _setOpacity(double v) {
    final o = v.clamp(0.05, 1.0).toDouble();
    setState(() => opacity = o);
    widget.onOpacityChanged?.call(o);
    _persist();
  }

  Future<void> _addFav() async {
    if (_favs.length >= 3) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('En fazla 3 kayıtlı kalem.')));
      return;
    }
    final f = FavPen(selectedPen == 4 ? 1 : 0, _cur.toARGB32(), 1, strokeWidth / 3.0);
    setState(() => _favs = [..._favs, f]);
    await FavStore.save(_favs);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text('Favorilere eklendi.')));
    }
  }

  void _applyFav(FavPen f) {
    final c = Color(f.color);
    final pen = f.tool == 1 ? 4 : (selectedPen == 4 ? 0 : selectedPen);
    setState(() {
      selectedPen = pen;
      selectedColor = -1;
      _cur = c;
      strokeWidth = (f.mul * 3.0).clamp(0.5, 20.0).toDouble();
    });
    widget.onToolChanged?.call(penNames[pen]);
    widget.onColorChanged?.call(c);
    widget.onWidthChanged?.call(strokeWidth);
    _persist();
  }

  Future<void> _removeFav(FavPen f) async {
    setState(() => _favs = _favs.where((e) => e != f).toList());
    await FavStore.save(_favs);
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

  // Küçültülmüş çubuk: tek yuvarlak düğme. Dokun: aç; uzun bas: sol/sağ.
  Widget _collapsedChip() {
    return SizedBox(
      width: double.infinity,
      child: Align(
        alignment: leftHand ? Alignment.centerLeft : Alignment.centerRight,
        child: GestureDetector(
          onTap: () => setState(() => collapsed = false),
          onLongPress: () {
            setState(() => leftHand = !leftHand);
            _persist();
          },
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

  Widget _dockTab(IconData? icon, String label, {String? call, bool panel = false, bool? active}) {
    final on = active ?? widget.activeName == label;
    final accent = AppTheme.accent(context);
    final c = on ? accent : AppTheme.sub(context);
    return Expanded(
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
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            color: on ? Color.alphaBlend(accent.withValues(alpha: 0.10), AppTheme.bg(context)) : Colors.transparent,
            border: on ? Border(bottom: BorderSide(color: accent, width: 2)) : null,
          ),
          child: Stack(
            children: [
              Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon == null ? CustomPaint(size: const Size(22, 22), painter: _Dashed(c)) : Icon(icon, size: 22, color: c),
                    const SizedBox(height: 3),
                    Text(label, maxLines: 1, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: c)),
                  ],
                ),
              ),
              if (panel)
                Positioned(
                  right: 3,
                  top: 3,
                  child: Icon(settingsOpen && on ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 14, color: c),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _moreSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        Widget tile(IconData ic, String label, String ev, {VoidCallback? onTap}) => Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.pop(ctx);
                  if (onTap != null) {
                    onTap();
                  } else {
                    widget.onToolChanged?.call(ev);
                  }
                },
                child: Container(
                  height: 84,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: AppTheme.fill(ctx), borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(ic, size: 26, color: AppTheme.accent(ctx)),
                      const SizedBox(height: 6),
                      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text(ctx))),
                    ],
                  ),
                ),
              ),
            );
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daha fazla', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(ctx))),
                const SizedBox(height: 12),
                Row(
                  children: [
                    tile(Icons.text_fields_rounded, 'Yazı', 'Metin'),
                    tile(Icons.category_outlined, 'Şekil', 'Şekiller'),
                    tile(Icons.image_outlined, 'Görsel', 'Resim'),
                    tile(Icons.sticky_note_2_outlined, 'Post-it', 'Yapışkan'),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    tile(Icons.highlight_alt_rounded, 'Lazer', 'Lazer'),
                    tile(Icons.view_stream_rounded, 'Bant', 'Bant'),
                    tile(Icons.straighten_rounded, 'Cetvel', 'Cetvel', onTap: _rulerSheet),
                    tile(Icons.draw_outlined, 'İmza', 'İmza'),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.draw_outlined, color: AppTheme.accent(ctx)),
                  title: const Text('Sadece kalemle çiz'),
                  value: widget.stylusOnly,
                  onChanged: (v) {
                    Navigator.pop(ctx);
                    _sty = v;
                    widget.onToolChanged?.call('SadeceKalem:${v ? 1 : 0}');
                    _persist();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.text_fields_rounded, color: AppTheme.accent(ctx)),
                  title: const Text('Fosforlu kelimeye yapışsın'),
                  value: widget.snapHl,
                  onChanged: (v) {
                    Navigator.pop(ctx);
                    widget.onToolChanged?.call('Yapisma:${v ? 1 : 0}');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.tune_rounded, color: AppTheme.accent(ctx)),
                  title: const Text('Tüm işaretleme araçları'),
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onToolChanged?.call('Diğer');
                  },
                ),
              ],
            ),
          ),
        );
      },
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

  Widget _qDot(Color c, bool picked, VoidCallback tap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: tap,
      child: Container(
        width: 31,
        height: 30,
        alignment: Alignment.center,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(shape: BoxShape.circle, border: picked ? Border.all(color: AppTheme.accent(context), width: 1.6) : null),
          child: Container(
            width: 17,
            height: 17,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: AppTheme.line(context))),
          ),
        ),
      ),
    );
  }

  Widget _qSep() => Container(width: 1, height: 19, margin: const EdgeInsets.symmetric(horizontal: 7), color: AppTheme.line(context));

  Widget _quickBar() {
    final accent = AppTheme.accent(context);
    final tool = widget.activeName;
    final colorTool = tool == 'Kalem' || tool == 'Fosforlu' || tool == 'Bant';
    final left = <Widget>[];
    if (colorTool) {
      final pal = _pal;
      for (var i = 0; i < pal.length && i < 5; i++) {
        left.add(_qDot(pal[i], _isSel(pal[i]), () => _pickColor(pal[i], index: i)));
      }
      left.add(_qSep());
      for (var i = 0; i < _presets.length; i++) {
        final w = _presets[i];
        final sel = (strokeWidth - w).abs() < 0.01;
        left.add(GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _setWidth(w),
          child: Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: sel ? AppTheme.accentSoft(context) : Colors.transparent, borderRadius: BorderRadius.circular(8)),
            child: Container(
              width: 4.0 + i * 4,
              height: 4.0 + i * 4,
              decoration: BoxDecoration(color: sel ? accent : AppTheme.text2(context), shape: BoxShape.circle),
            ),
          ),
        ));
      }
      if (tool == 'Kalem' && _favs.isNotEmpty) {
        left.add(_qSep());
        for (final f in _favs) {
          left.add(GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _applyFav(f),
            child: SizedBox(width: 30, height: 30, child: Icon(f.tool == 1 ? Icons.border_color : Icons.edit, size: 18, color: Color(f.color))),
          ));
        }
      }
      if (tool == 'Bant') {
        left.add(_qSep());
        left.add(GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onToolChanged?.call('BantTemizle'),
          child: SizedBox(width: 34, height: 30, child: Icon(Icons.layers_clear_outlined, size: 20, color: AppTheme.text(context))),
        ));
      }
    } else if (tool == 'Silgi') {
      left.add(Text('${_eName(_em)} silgi · ayar için silgiye tekrar dokun', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))));
    } else {
      final hint = tool == 'Seçim'
          ? 'Çizimin çevresini işaretle'
          : (tool == 'Metin' ? 'Sayfaya dokunarak yerleştir' : (tool == 'Lazer' ? 'Parmağınla sayfada işaret et' : 'Şekil çiz'));
      left.add(Text(hint, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))));
    }
    for (final e in widget.extras) {
      left.add(GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: e.onTap,
        child: SizedBox(width: 34, height: 30, child: Icon(e.icon, size: 20, color: AppTheme.text(context))),
      ));
    }
    final paneled = tool == 'Kalem' || tool == 'Fosforlu' || tool == 'Silgi' || tool == 'Bant';
    return Container(
      height: 43,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      color: AppTheme.bg(context),
      child: Row(
        children: [
          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: left))),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              collapsed = true;
              settingsOpen = false;
            }),
            child: SizedBox(width: 34, height: 30, child: Icon(Icons.unfold_less_rounded, size: 20, color: AppTheme.sub(context))),
          ),
        ],
      ),
    );
  }

  String _eName(int m) => m == 1 ? 'Standart' : (m == 3 ? 'Hassas' : 'Çizgi');

  double _pdx = 0;
  double _pdy = 0;

  Widget _pillBtn(IconData? icon, String label, {String? call, bool panel = false, bool? active}) {
    final on = active ?? widget.activeName == label;
    final accent = AppTheme.accent(context);
    final c = on ? accent : AppTheme.text2(context);
    return GestureDetector(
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
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: on ? accent.withValues(alpha: 0.14) : Colors.transparent, shape: BoxShape.circle),
        child: Stack(
          alignment: Alignment.center,
          children: [
            icon == null ? CustomPaint(size: const Size(22, 22), painter: _Dashed(c)) : Icon(icon, size: 23, color: c),
            if (panel && on)
              Positioned(
                bottom: 1,
                child: Icon(settingsOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 12, color: accent),
              ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar() {
    final pill = Material(
      color: AppTheme.card(context),
      elevation: 10,
      shadowColor: Colors.black87,
      borderRadius: BorderRadius.circular(34),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onLongPress: _editDock,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _pillBtn(penIcons[selectedPen], 'Kalem', call: penNames[selectedPen], panel: true),
                  if (!_hide.contains('Fosforlu')) _pillBtn(Icons.border_color, 'Fosforlu', panel: true),
                  if (!_hide.contains('Silgi')) _pillBtn(Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
                  if (!_hide.contains('Seçim')) _pillBtn(null, 'Seçim'),
                  _pillBtn(Icons.text_fields_rounded, 'Metin'),
                  _pillBtn(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, 'Kaydır', call: 'Kaydır', active: widget.navOn),
                  _pillBtn(Icons.apps_rounded, 'Daha fazla', call: 'DahaFazla', active: const {'Şekiller', 'Bant', 'Lazer'}.contains(widget.activeName)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 9, right: 9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: pill),
          if (settingsOpen) ...[
            const SizedBox(height: 8),
            _settingsPanel(),
          ],
        ],
      ),
    );
  }

  Widget _plain(double w, IconData icon, String tip, VoidCallback onTap, {Color? color}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: w,
        height: 44,
        child: Icon(icon, size: 24, color: color ?? AppTheme.text(context)),
      ),
    );
  }

  Widget _penButton(double w) {
    final on = widget.activeName == 'Kalem';
    return GestureDetector(
      onTap: () {
        if (on) {
          setState(() => settingsOpen = !settingsOpen);
        } else {
          widget.onToolChanged?.call(penNames[selectedPen]);
          setState(() => settingsOpen = false);
        }
      },
      child: Container(
        width: w,
        height: 44,
        decoration: BoxDecoration(
          color: on ? _hi : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(penIcons[selectedPen], size: 24, color: on ? Colors.white : AppTheme.text(context)),
      ),
    );
  }

  // panel: true ise araç zaten seçiliyken ikinci dokunuş ayar panelini açar.
  Widget _btn(double w, IconData? icon, String name, {bool enabled = true, bool? active, Color? tint, bool panel = false}) {
    final on = active ?? widget.activeName == name;
    final c = !enabled ? const Color(0xFF9AA3BD) : (on ? Colors.white : (tint ?? AppTheme.text(context)));
    return GestureDetector(
      onTap: enabled
          ? () {
              if (panel && on) {
                setState(() => settingsOpen = !settingsOpen);
              } else {
                widget.onToolChanged?.call(name);
                if (settingsOpen) setState(() => settingsOpen = false);
              }
            }
          : null,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: w,
        height: 44,
        decoration: BoxDecoration(
          color: on ? _hi : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: icon == null
            ? Center(child: CustomPaint(size: const Size(24, 24), painter: _Dashed(c)))
            : Icon(icon, size: 24, color: c),
      ),
    );
  }

  Widget _vDivider() => Container(
        width: 1,
        height: 30,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        color: AppTheme.line(context),
      );

  Widget _hDivider() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Divider(height: 1, color: AppTheme.line(context)),
      );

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

  // Çubuk seçenekleri: sol el.
  Widget _barRow() {
    return Row(
      children: [
        _toggle(Icons.front_hand_outlined, 'Sol el', leftHand, () {
          setState(() => leftHand = !leftHand);
          _persist();
        }),
      ],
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
    const kinds = [(1, 'Kalem'), (2, 'Fosforlu'), (4, 'Bant'), (8, 'Alt çizgi'), (16, 'Yazı ve çıkartma')];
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
        _label('Neleri sil'),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final k in kinds)
              FilterChip(
                label: Text(k.$2, style: const TextStyle(fontSize: 12)),
                selected: (_eKinds & k.$1) != 0,
                visualDensity: VisualDensity.compact,
                onSelected: (v) {
                  var nk = v ? (_eKinds | k.$1) : (_eKinds & ~k.$1);
                  if (nk == 0) nk = k.$1;
                  setState(() => _eKinds = nk);
                  widget.onToolChanged?.call('SilgiFiltre:$nk');
                  _persist();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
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
          if (isPen) ...[
            Row(
              children: [
                _toggle(Icons.touch_app_outlined, 'Basınç duyarlılığı', pressure, () {
                  setState(() => pressure = !pressure);
                  widget.onPressureChanged?.call(pressure);
                  _persist();
                }),
                const SizedBox(width: 8),
                _toggle(Icons.gesture_rounded, 'Yumuşatma', smoothing, () {
                  setState(() => smoothing = !smoothing);
                  widget.onSmoothingChanged?.call(smoothing);
                  _persist();
                }),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _toggle(Icons.pan_tool_alt_outlined, 'Tut ve şekle çevir', _holdShape, () {
                  setState(() => _holdShape = !_holdShape);
                  widget.onToolChanged?.call('TutSekil:${_holdShape ? 1 : 0}');
                  _persist();
                }),
                const SizedBox(width: 8),
                _toggle(Icons.format_color_fill_rounded, 'Şekil dolgusu', _shapeFill, () {
                  setState(() => _shapeFill = !_shapeFill);
                  widget.onToolChanged?.call('SekilDolgu:${_shapeFill ? 1 : 0}');
                  _persist();
                }),
              ],
            ),
          ],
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
            const SizedBox(height: 6),
            _label('Çizgi sabitleme  ${_hlStab == 0 ? 'kapalı' : _hlStab}'),
            Slider(
              value: _hlStab.toDouble(),
              min: 0,
              max: 4,
              divisions: 4,
              onChanged: (v) {
                setState(() => _hlStab = v.round());
                widget.onToolChanged?.call('FosSabit:$_hlStab');
              },
              onChangeEnd: (_) => _persist(),
            ),
          ],
          if (isPen) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text('Kayıtlı kalemler', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
                const SizedBox(width: 10),
                for (final f in _favs)
                  GestureDetector(
                    onTap: () => _applyFav(f),
                    onLongPress: () => _removeFav(f),
                    child: Container(
                      width: 34,
                      height: 34,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
                      child: Icon(f.tool == 1 ? Icons.border_color : Icons.edit, size: 18, color: Color(f.color)),
                    ),
                  ),
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _addFav,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(color: AppTheme.accentSoft(context), shape: BoxShape.circle),
                    child: Icon(Icons.add, size: 20, color: AppTheme.accent(context)),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          _barRow(),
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
        margin: const EdgeInsets.only(top: 6),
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

  Widget _bittiBtn() {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppTheme.accent(context), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        onPressed: () => setState(() => settingsOpen = false),
        child: const Text('Bitti', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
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

  Widget _penTypes() {
    return Row(
      children: List.generate(penIcons.length, (i) {
        final sel = selectedPen == i;
        return Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() => selectedPen = i);
              widget.onToolChanged?.call(penNames[i]);
              _persist();
            },
            child: Container(
              height: 46,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: sel ? AppTheme.accentSoft(context) : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                penIcons[i],
                size: 24,
                color: sel
                    ? AppTheme.accent(context)
                    : (i == 4 ? const Color(0xFFE8A200) : AppTheme.text2(context)),
              ),
            ),
          ),
        );
      }),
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

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: AppTheme.accentSoft(context), shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: AppTheme.accent(context)),
      ),
    );
  }

  Widget _sliderRow(String label, double value, double min, double max, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(width: 70, child: Text(label, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)))),
        Expanded(
          child: Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: onChanged),
        ),
      ],
    );
  }
}

