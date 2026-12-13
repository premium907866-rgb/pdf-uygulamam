import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'color_palette.dart' show PaletteStore;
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
  int _em = 0;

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
  };

  List<Color> _recent = [];
  List<FavPen> _favs = [];

  static const Color _bar = Color(0xFF1A2347);
  static const Color _hi = Color(0xFF276CEB);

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

  List<Color> get _pal => _vk == 'hl' ? hlColors : colors;

  String _kindOf(String n) => n == 'Fosforlu' ? 'hl' : (n == 'Silgi' ? 'er' : 'pen');

  void _post(VoidCallback f) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) f();
    });
  }

  @override
  void initState() {
    super.initState();
    _k = _kindOf(widget.activeName);
    _vk = _k == 'hl' ? 'hl' : 'pen';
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
    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();
    final v = m['v'];
    if (v is Map) {
      for (final k in const ['pen', 'hl']) {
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
      t('SadeceKalem:${_sty ? 1 : 0}');
      if (widget.activeName == 'Kalem') t(penNames[selectedPen]);
    }
    if (_k != 'er') {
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
    if (nk == 'er' || nk == _vk) return;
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
    if (_favs.length >= 8) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('En fazla 8 favori kalem.')));
      return;
    }
    final f = FavPen(selectedPen == 4 ? 1 : 0, _cur.toARGB32(), 1, strokeWidth / 3.0);
    setState(() => _favs = [..._favs, f]);
    await FavStore.save(_favs);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Favorilere eklendi.')));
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
          if (settingsOpen) ...[
            const SizedBox(height: 10),
            _settingsPanel(),
          ],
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

  Widget _toolbar() {
    final items = <Widget Function(double)>[
      (w) => _btn(w, Icons.undo_rounded, 'Geri Al', enabled: widget.canUndo, active: false),
      (w) => _btn(w, Icons.redo_rounded, 'Yinele', enabled: widget.canRedo, active: false),
      (w) => _penButton(w),
      (w) => _btn(w, Icons.auto_fix_normal_rounded, 'Silgi', panel: true),
      (w) => _btn(w, Icons.border_color, 'Fosforlu', tint: const Color(0xFFFFD84D), panel: true),
      (w) => _btn(w, Icons.category_outlined, 'Şekiller'),
      (w) => _btn(w, Icons.text_fields_rounded, 'Metin'),
      (w) => _btn(w, null, 'Seçim'),
      for (final e in widget.extras)
        (w) => _plain(w, e.icon, e.label, e.onTap),
      (w) => _btn(w, Icons.more_horiz_rounded, 'Diğer', active: false),
      (w) => _plain(w, Icons.close_rounded, 'Çizimi kapat', () => widget.onToolChanged?.call('Çizimi kapat')),
      if (widget.dirty)
        (w) => _plain(w, Icons.check_circle_rounded, 'Kaydet', widget.onSave ?? () {}, color: const Color(0xFF7FB0FF)),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.line(context)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: LayoutBuilder(builder: (ctx, c) {
        final w = (c.maxWidth / items.length).clamp(34.0, 48.0).toDouble();
        final total = math.max(c.maxWidth, w * items.length);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: total,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [for (final b in items) b(w)],
            ),
          ),
        );
      }),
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
      child: _k == 'er' ? _eraserPanel() : _penPanelBody(),
    );
  }

  // Çubuk seçenekleri: sadece kalem, küçült, sol el.
  Widget _barRow() {
    return Row(
      children: [
        _toggle(Icons.draw_outlined, 'Sadece kalem', widget.stylusOnly, () {
          final nv = !widget.stylusOnly;
          _sty = nv;
          widget.onToolChanged?.call('SadeceKalem:${nv ? 1 : 0}');
          _persist();
        }),
        const SizedBox(width: 8),
        _toggle(Icons.minimize_rounded, 'Küçült', false, () {
          setState(() {
            collapsed = true;
            settingsOpen = false;
          });
        }),
        const SizedBox(width: 8),
        _toggle(Icons.front_hand_outlined, 'Sol el', leftHand, () {
          setState(() => leftHand = !leftHand);
          _persist();
        }),
      ],
    );
  }

  Widget _eraserPanel() {
    final txt = AppTheme.text(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _toggle(Icons.horizontal_rule_rounded, 'Çizgi sil', widget.eraseMode == 0, () {
              _em = 0;
              widget.onToolChanged?.call('SilgiMod:0');
              _persist();
            }),
            const SizedBox(width: 8),
            _toggle(Icons.circle_outlined, 'Alan sil', widget.eraseMode == 1, () {
              _em = 1;
              widget.onToolChanged?.call('SilgiMod:1');
              _persist();
            }),
            const SizedBox(width: 8),
            _toggle(Icons.border_color, 'Sadece fosforlu', widget.eraseMode == 2, () {
              _em = 2;
              widget.onToolChanged?.call('SilgiMod:2');
              _persist();
            }),
          ],
        ),
        _hDivider(),
        Row(
          children: [
            SizedBox(width: 50, child: Text('Boyut', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)))),
            Expanded(
              child: Slider(
                value: eraseSize,
                min: 0.5,
                max: 3.0,
                divisions: 10,
                onChanged: (v) {
                  setState(() => eraseSize = v);
                  widget.onToolChanged?.call('SilgiBoyut:${v.toStringAsFixed(2)}');
                },
                onChangeEnd: (_) => _persist(),
              ),
            ),
            SizedBox(width: 40, child: Text('${eraseSize.toStringAsFixed(1)}x', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: txt))),
          ],
        ),
        _hDivider(),
        _barRow(),
      ],
    );
  }

  Widget _penPanelBody() {
    final txt = AppTheme.text(context);
    final isPen = _vk == 'pen';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (isPen)
              Expanded(child: _penTypes())
            else
              Expanded(child: Text('Fosforlu', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: txt))),
            _vDivider(),
            SizedBox(
              width: 78,
              height: 30,
              child: CustomPaint(painter: _Wave(strokeWidth, _cur.withValues(alpha: opacity))),
            ),
          ],
        ),
        _hDivider(),
        Row(
          children: [
            for (final p in _presets) _presetLine(p),
            _vDivider(),
            _stepBtn(Icons.remove, () => _setWidth(strokeWidth - 0.5)),
            GestureDetector(
              onTap: () => setState(() => fine = !fine),
              child: Container(
                constraints: const BoxConstraints(minWidth: 52),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('${strokeWidth.toStringAsFixed(1)} pt', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: txt)),
              ),
            ),
            _stepBtn(Icons.add, () => _setWidth(strokeWidth + 0.5)),
            _vDivider(),
            GestureDetector(
              onTap: () => setState(() => fine = !fine),
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  SizedBox(width: 24, height: 24, child: CustomPaint(painter: _Checker())),
                  const SizedBox(width: 6),
                  Text('${(opacity * 100).round()}%', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: txt)),
                ],
              ),
            ),
          ],
        ),
        if (fine) ...[
          const SizedBox(height: 4),
          _sliderRow('Kalınlık', strokeWidth, 0.5, 20, _setWidth),
          _sliderRow('Saydamlık', opacity, 0.05, 1, _setOpacity),
        ],
        _hDivider(),
        _colorRow(),
        _hDivider(),
        Row(
          children: [
            Text('Son kullanılanlar', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
            const SizedBox(width: 10),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final c in _recent)
                      GestureDetector(
                        onTap: () => _pickColor(c),
                        child: Container(
                          width: 24,
                          height: 24,
                          margin: const EdgeInsets.only(right: 9),
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.line(context)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (isPen)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _addFav,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.star_rounded, size: 20, color: AppTheme.accent(context)),
                      const SizedBox(width: 4),
                      Text('Favorilere Ekle', style: TextStyle(fontSize: 12.5, color: txt)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (isPen && _favs.isNotEmpty) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in _favs)
                  GestureDetector(
                    onTap: () => _applyFav(f),
                    onLongPress: () => _removeFav(f),
                    child: Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.fill(context),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(f.tool == 1 ? Icons.border_color : Icons.edit, size: 18, color: Color(f.color)),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text('Silmek için basılı tut', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
                ),
              ],
            ),
          ),
        ],
        _hDivider(),
        if (isPen)
          Row(
            children: [
              _toggle(Icons.gesture, 'Basınç', pressure, () {
                setState(() => pressure = !pressure);
                widget.onPressureChanged?.call(pressure);
                _persist();
              }),
              const SizedBox(width: 8),
              _toggle(Icons.waves, 'Yumuşatma', smoothing, () {
                setState(() => smoothing = !smoothing);
                widget.onSmoothingChanged?.call(smoothing);
                _persist();
              }),
              const SizedBox(width: 8),
              _toggle(Icons.straighten, 'Cetvel', ruler, () {
                setState(() => ruler = !ruler);
                widget.onToolChanged?.call('Cetvel');
              }),
            ],
          ),
        if (isPen && smoothing)
          Row(
            children: [
              SizedBox(width: 78, child: Text('Düzgünlük', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)))),
              Expanded(
                child: Slider(
                  value: smoothLevel.toDouble(),
                  min: 1,
                  max: 4,
                  divisions: 3,
                  label: '$smoothLevel',
                  onChanged: (v) {
                    setState(() => smoothLevel = v.round());
                    widget.onToolChanged?.call('Yumusatma:$smoothLevel');
                  },
                  onChangeEnd: (_) => _persist(),
                ),
              ),
            ],
          ),
        if (isPen) _hDivider(),
        _barRow(),
      ],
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

  Widget _colorRow() {
    final pal = _pal;
    return Row(
      children: [
        GestureDetector(
          onTap: () => widget.onToolChanged?.call('Özel Renk'),
          child: Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(colors: [
                Color(0xFFFF4D4D), Color(0xFFFFC94A), Color(0xFF48C774), Color(0xFF3FA9F5), Color(0xFF8548B8), Color(0xFFFF4D4D),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 6),
        ...List.generate(pal.length, (i) {
          final sel = selectedColor == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => _pickColor(pal[i], index: i),
              child: Center(
                child: Container(
                  width: 28,
                  height: 28,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: sel ? Border.all(color: AppTheme.accent(context), width: 2.5) : null,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: pal[i],
                      shape: BoxShape.circle,
                      border: sel ? Border.all(color: AppTheme.card(context), width: 1.5) : Border.all(color: AppTheme.line(context)),
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
        GestureDetector(
          onTap: () => widget.onToolChanged?.call('Özel Renk'),
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.fill(context),
              border: Border.all(color: AppTheme.line(context)),
            ),
            child: Icon(Icons.add, size: 20, color: AppTheme.text(context)),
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
