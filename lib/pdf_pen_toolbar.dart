import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'color_palette.dart' show PaletteStore;
import 'fav_pens.dart';

// Kalem çubuğu (Paperline): koyu lacivert araç çubuğu + açılır kalem paneli.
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
  bool settingsOpen = false;
  bool fine = false;
  bool pressure = true;
  bool smoothing = true;
  bool ruler = false;

  int selectedPen = 0;
  int selectedColor = 0;
  Color _cur = Colors.black;

  double strokeWidth = 3.0;
  double opacity = 1;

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

  @override
  void initState() {
    super.initState();
    _loadExtras();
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
  }

  void _setWidth(double v) {
    final w = v.clamp(0.5, 20.0).toDouble();
    setState(() => strokeWidth = w);
    widget.onWidthChanged?.call(w);
  }

  void _setOpacity(double v) {
    final o = v.clamp(0.05, 1.0).toDouble();
    setState(() => opacity = o);
    widget.onOpacityChanged?.call(o);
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
  }

  Future<void> _removeFav(FavPen f) async {
    setState(() => _favs = _favs.where((e) => e != f).toList());
    await FavStore.save(_favs);
  }

  @override
  Widget build(BuildContext context) {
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

  Widget _toolbar() {
    final items = <Widget Function(double)>[
      (w) => _btn(w, Icons.undo_rounded, 'Geri Al', enabled: widget.canUndo, active: false),
      (w) => _btn(w, Icons.redo_rounded, 'Yinele', enabled: widget.canRedo, active: false),
      (w) => _penButton(w),
      (w) => _btn(w, Icons.border_color, 'Fosforlu', tint: const Color(0xFFFFD84D)),
      (w) => _btn(w, Icons.auto_fix_normal_rounded, 'Silgi'),
      (w) => _btn(w, null, 'Seçim'),
      (w) => _btn(w, Icons.category_outlined, 'Şekiller'),
      (w) => _btn(w, Icons.text_fields_rounded, 'Metin'),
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
        color: _bar,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFF2E3A66)),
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

  Widget _plain(double w, IconData icon, String tip, VoidCallback onTap, {Color color = Colors.white}) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: w,
        height: 44,
        child: Icon(icon, size: 24, color: color),
      ),
    );
  }

  Widget _penButton(double w) {
    final on = widget.activeName == 'Kalem';
    return GestureDetector(
      onTap: () {
        widget.onToolChanged?.call(penNames[selectedPen]);
        setState(() => settingsOpen = !settingsOpen);
      },
      child: Container(
        width: w,
        height: 44,
        decoration: BoxDecoration(
          color: on ? _hi : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(penIcons[selectedPen], size: 24, color: Colors.white),
      ),
    );
  }

  Widget _btn(double w, IconData? icon, String name, {bool enabled = true, bool? active, Color? tint}) {
    final on = active ?? widget.activeName == name;
    final c = !enabled ? const Color(0xFF5A6384) : (on ? Colors.white : (tint ?? Colors.white));
    return GestureDetector(
      onTap: enabled ? () => widget.onToolChanged?.call(name) : null,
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
    final txt = AppTheme.text(context);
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _penTypes()),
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
          if (_favs.isNotEmpty) ...[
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
          Row(
            children: [
              _toggle(Icons.gesture, 'Basınç', pressure, () {
                setState(() => pressure = !pressure);
                widget.onPressureChanged?.call(pressure);
              }),
              const SizedBox(width: 8),
              _toggle(Icons.waves, 'Yumuşatma', smoothing, () {
                setState(() => smoothing = !smoothing);
                widget.onSmoothingChanged?.call(smoothing);
              }),
              const SizedBox(width: 8),
              _toggle(Icons.straighten, 'Cetvel', ruler, () {
                setState(() => ruler = !ruler);
                widget.onToolChanged?.call('Cetvel');
              }),
            ],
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
              Icon(icon, size: 18, color: on ? AppTheme.accent(context) : AppTheme.sub(context)),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: on ? AppTheme.accent(context) : AppTheme.text2(context))),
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
        ...List.generate(colors.length, (i) {
          final sel = selectedColor == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => _pickColor(colors[i], index: i),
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
                      color: colors[i],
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
