import 'dart:math' as math;
import 'package:flutter/material.dart';

// Kalem çubuğu: PDF ekranının üstünde.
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
    final path = Path()..addOval(Rect.fromLTWH(2, 4, size.width - 4, size.height - 8));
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
  _Wave(this.w);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFF2F4F8)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (w / 3.0 * 2.2).clamp(1.0, 7.0);
    final path = Path()
      ..moveTo(0, size.height * 0.7)
      ..cubicTo(size.width * 0.3, size.height * 0.1, size.width * 0.6, size.height * 0.95, size.width, size.height * 0.4);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _Wave old) => old.w != w;
}

class _PdfPenToolbarState extends State<PdfPenToolbar> {
  bool settingsOpen = false;
  bool pressure = true;
  bool smoothing = true;

  int selectedPen = 0;
  int selectedColor = 0;

  double strokeWidth = 3.0;
  double opacity = 1;

  static const Color _purple = Color(0xFF2F7BFF);
  static const Color _lilac = Color(0xFF1B2740);
  static const Color _ink = Color(0xFFF2F4F8);

  final List<Color> colors = [
    Colors.black,
    const Color(0xFF2878E8),
    const Color(0xFFE04444),
    const Color(0xFFF18B32),
    const Color(0xFFF3C440),
    const Color(0xFF48A467),
    const Color(0xFF8548B8),
    const Color(0xFFE46B9F),
  ];

  final List<IconData> penIcons = [
    Icons.edit,
    Icons.create_outlined,
    Icons.edit_outlined,
    Icons.brush,
    Icons.border_color,
  ];

  final List<Color> penTints = const [
    Color(0xFFF2F4F8),
    Color(0xFFF2F4F8),
    Color(0xFFF2F4F8),
    Color(0xFFC3C8D2),
    Color(0xFFF0B429),
  ];

  final List<String> penNames = [
    'Dolma Kalem',
    'Kurşun Kalem',
    'Tükenmez Kalem',
    'Fırça',
    'Fosforlu Kalem',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _toolbar(),
        if (settingsOpen) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: _settingsPanel(),
          ),
        ],
      ],
    );
  }

  Widget _toolbar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF16181F),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _toolButton(Icons.undo_rounded, 'Geri Al', enabled: widget.canUndo),
            _toolButton(Icons.redo_rounded, 'Yinele', enabled: widget.canRedo),
            _separator(),
            _penSelector(),
            ...widget.extras.map((e) => IconButton(
                  tooltip: e.label,
                  onPressed: e.onTap,
                  icon: Icon(e.icon, size: 24, color: const Color(0xFFF2F4F8)),
                )),
            _toolButton(Icons.auto_fix_normal_outlined, 'Silgi'),
            _toolButton(Icons.border_color_outlined, 'Fosforlu'),
            _toolButton(null, 'Seçim'),
            _toolButton(Icons.category_outlined, 'Şekiller'),
            _toolButton(Icons.text_fields_rounded, 'Metin'),
            _separator(),
            _toolButton(Icons.straighten, 'Cetvel'),
            _separator(),
            _toolButton(Icons.more_horiz_rounded, 'Diğer'),
            IconButton(
              tooltip: 'Çizimi kapat',
              onPressed: () => widget.onToolChanged?.call('Çizimi kapat'),
              icon: const Icon(Icons.close_rounded, size: 24, color: Color(0xFFF2F4F8)),
            ),
            if (widget.dirty)
              IconButton(
                tooltip: 'Kaydet',
                onPressed: widget.onSave,
                icon: const Icon(Icons.check_circle_rounded, size: 28, color: _purple),
              ),
          ],
        ),
      ),
    );
  }

  Widget _penSelector() {
    final on = widget.activeName == 'Kalem';
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () {
        widget.onToolChanged?.call(penNames[selectedPen]);
        setState(() => settingsOpen = !settingsOpen);
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: on ? _lilac : const Color(0xFF262A33),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Icon(penIcons[selectedPen], size: 26, color: penTints[selectedPen]),
            const SizedBox(width: 10),
            const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: _ink),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(IconData? icon, String name, {bool enabled = true}) {
    final on = widget.activeName == name;
    final c = enabled ? _ink : const Color(0xFF4A505C);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: on ? BoxDecoration(color: _lilac, borderRadius: BorderRadius.circular(16)) : null,
      child: IconButton(
        tooltip: name,
        onPressed: enabled ? () => widget.onToolChanged?.call(name) : null,
        icon: icon == null
            ? CustomPaint(size: const Size(28, 26), painter: _Dashed(c))
            : Icon(icon, size: 26, color: c),
      ),
    );
  }

  Widget _separator() {
    return Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: const Color(0xFF262A33),
    );
  }

  Widget _settingsPanel() {
    return Container(
      width: math.min(264.0, MediaQuery.of(context).size.width - 28),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: const Color(0xFF16181F),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _penTypes(),
          const SizedBox(height: 4),
          const Divider(height: 1),
          const SizedBox(height: 6),
          _colorPicker(),
          const SizedBox(height: 6),
          const Divider(height: 1),
          const SizedBox(height: 6),
          _sliderRow(
            leading: SizedBox(width: 30, height: 22, child: CustomPaint(painter: _Wave(strokeWidth))),
            value: strokeWidth,
            min: 0.5,
            max: 20,
            step: 0.5,
            label: '${strokeWidth.toStringAsFixed(1)} px',
            onChanged: (v) {
              setState(() => strokeWidth = v);
              widget.onWidthChanged?.call(v);
            },
          ),
          const SizedBox(height: 10),
          _sliderRow(
            leading: SizedBox(width: 30, height: 22, child: Align(alignment: Alignment.centerLeft, child: CustomPaint(size: const Size(28, 28), painter: _Checker()))),
            value: opacity,
            min: 0.05,
            max: 1,
            step: 0.05,
            label: '${(opacity * 100).round()}%',
            onChanged: (v) {
              setState(() => opacity = v);
              widget.onOpacityChanged?.call(v);
            },
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _switchOption(Icons.gesture, 'Basınç Hassasiyeti', pressure, (v) {
                setState(() => pressure = v);
                widget.onPressureChanged?.call(v);
              })),
              Container(width: 1, height: 32, color: const Color(0xFF262A33)),
              Expanded(child: _switchOption(Icons.waves, 'Çizgi Yumuşatma', smoothing, (v) {
                setState(() => smoothing = v);
                widget.onSmoothingChanged?.call(v);
              })),
            ],
          ),
        ],
      ),
    );
  }

  Widget _penTypes() {
    return Row(
      children: List.generate(penIcons.length, (index) {
        final selected = selectedPen == index;
        return Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              setState(() => selectedPen = index);
              widget.onToolChanged?.call(penNames[index]);
            },
            child: Container(
              height: 38,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: selected ? _lilac : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(penIcons[index], size: 21, color: penTints[index]),
                  if (selected)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      width: 26,
                      height: 2,
                      decoration: BoxDecoration(color: _purple, borderRadius: BorderRadius.circular(4)),
                    ),
                ],
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _colorPicker() {
    return Row(
      children: [
        ...List.generate(colors.length, (index) {
          final selected = selectedColor == index;
          return Expanded(
            child: GestureDetector(
              onTap: () {
                setState(() => selectedColor = index);
                widget.onColorChanged?.call(colors[index]);
              },
              child: Center(
                child: Container(
                  width: 22,
                  height: 22,
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: selected ? Border.all(color: _purple, width: 2.5) : null,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: colors[index],
                      shape: BoxShape.circle,
                      border: selected ? Border.all(color: Colors.white, width: 1.5) : null,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
        Container(width: 1, height: 36, margin: const EdgeInsets.symmetric(horizontal: 6), color: const Color(0xFF262A33)),
        InkWell(
          customBorder: const CircleBorder(),
          onTap: () => widget.onToolChanged?.call('Özel Renk'),
          child: Container(
            width: 34,
            height: 34,
            decoration: const BoxDecoration(color: Color(0xFF262A33), shape: BoxShape.circle),
            child: const Icon(Icons.add, size: 22, color: _ink),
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
        width: 28,
        height: 28,
        decoration: const BoxDecoration(color: Color(0xFF262A33), shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: _ink),
      ),
    );
  }

  Widget _sliderRow({
    required Widget leading,
    required double value,
    required double min,
    required double max,
    required double step,
    required String label,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        leading,
        const SizedBox(width: 4),
        _stepBtn(Icons.remove, () => onChanged((value - step).clamp(min, max).toDouble())),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              activeTrackColor: _purple,
              inactiveTrackColor: const Color(0xFF262A33),
              thumbColor: Colors.white,
              overlayColor: _purple.withValues(alpha: .12),
              trackHeight: 5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 12, elevation: 3),
            ),
            child: Slider(value: value, min: min, max: max, onChanged: onChanged),
          ),
        ),
        _stepBtn(Icons.add, () => onChanged((value + step).clamp(min, max).toDouble())),
        SizedBox(
          width: 48,
          child: Text(
            label,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    );
  }

  Widget _switchOption(IconData icon, String title, bool value, ValueChanged<bool> onChanged) {
    return Row(
      children: [
        const SizedBox(width: 4),
        Icon(icon, size: 22, color: _ink),
        const SizedBox(width: 6),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 11.5))),
        Transform.scale(
          scale: 0.85,
          child: Switch(
            value: value,
            activeColor: Colors.white,
            activeTrackColor: _purple,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
