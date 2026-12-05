import 'dart:math' as math;
import 'package:flutter/material.dart';

// Kalem çubuğu: PDF ekranının üstünde.
class PdfPenToolbar extends StatefulWidget {
  final ValueChanged<Color>? onColorChanged;
  final ValueChanged<double>? onWidthChanged;
  final ValueChanged<double>? onOpacityChanged;
  final ValueChanged<String>? onToolChanged;
  final VoidCallback? onSave;
  final bool dirty;
  final bool canUndo;
  final bool canRedo;
  final String activeName;

  const PdfPenToolbar({
    super.key,
    this.onColorChanged,
    this.onWidthChanged,
    this.onOpacityChanged,
    this.onToolChanged,
    this.onSave,
    this.dirty = false,
    this.canUndo = true,
    this.canRedo = true,
    this.activeName = 'Kalem',
  });

  @override
  State<PdfPenToolbar> createState() => _PdfPenToolbarState();
}

class _PdfPenToolbarState extends State<PdfPenToolbar> {
  bool settingsOpen = false;
  bool pressure = true;
  bool smoothing = true;

  int selectedPen = 0;
  int selectedColor = 0;

  double strokeWidth = 4.4;
  double opacity = 1;

  static const Color _purple = Color(0xFF8068E8);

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
    Icons.edit_rounded,
    Icons.brush_outlined,
    Icons.highlight_alt,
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
      children: [
        _toolbar(),
        if (settingsOpen) ...[
          const SizedBox(height: 10),
          _settingsPanel(),
        ],
      ],
    );
  }

  Widget _toolbar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFBFF),
        borderRadius: BorderRadius.circular(35),
        border: Border.all(color: const Color(0xFFE8E5F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .09),
            blurRadius: 20,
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
            _toolButton(Icons.auto_fix_normal, 'Silgi'),
            _toolButton(Icons.highlight_alt, 'Fosforlu'),
            _toolButton(Icons.select_all, 'Seçim'),
            _toolButton(Icons.category_outlined, 'Şekiller'),
            _toolButton(Icons.text_fields, 'Metin'),
            _toolButton(Icons.image_outlined, 'Resim'),
            _toolButton(Icons.mic_none_rounded, 'Ses'),
            _separator(),
            _toolButton(Icons.straighten, 'Cetvel'),
            _separator(),
            _toolButton(Icons.more_horiz, 'Diğer'),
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
      borderRadius: BorderRadius.circular(17),
      onTap: () {
        widget.onToolChanged?.call(penNames[selectedPen]);
        setState(() => settingsOpen = !settingsOpen);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFE6E0FF) : const Color(0xFFF1EEFB),
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            Icon(penIcons[selectedPen], size: 26, color: Colors.black),
            const SizedBox(width: 6),
            const Icon(Icons.keyboard_arrow_down, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(IconData icon, String name, {bool enabled = true}) {
    final on = widget.activeName == name;
    return Container(
      decoration: on
          ? BoxDecoration(color: const Color(0xFFE6E0FF), borderRadius: BorderRadius.circular(14))
          : null,
      child: IconButton(
        tooltip: name,
        onPressed: enabled ? () => widget.onToolChanged?.call(name) : null,
        icon: Icon(
          icon,
          size: 25,
          color: enabled ? const Color(0xFF25232D) : Colors.black26,
        ),
      ),
    );
  }

  Widget _separator() {
    return Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.black.withValues(alpha: .12),
    );
  }

  Widget _settingsPanel() {
    return Container(
      width: math.min(480.0, MediaQuery.of(context).size.width - 16),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFBFF),
        borderRadius: BorderRadius.circular(29),
        border: Border.all(color: const Color(0xFFE9E6F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .10),
            blurRadius: 25,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _penTypes(),
          const SizedBox(height: 17),
          const Divider(height: 1),
          const SizedBox(height: 17),
          _colorPicker(),
          const SizedBox(height: 17),
          const Divider(height: 1),
          const SizedBox(height: 17),
          _sliderRow(
            icon: Icons.gesture,
            value: strokeWidth,
            min: 0.5,
            max: 20,
            label: '${strokeWidth.toStringAsFixed(1)} px',
            onChanged: (v) {
              setState(() => strokeWidth = v);
              widget.onWidthChanged?.call(v);
            },
          ),
          const SizedBox(height: 13),
          _sliderRow(
            icon: Icons.opacity,
            value: opacity,
            min: 0.05,
            max: 1,
            label: '${(opacity * 100).round()}%',
            onChanged: (v) {
              setState(() => opacity = v);
              widget.onOpacityChanged?.call(v);
            },
          ),
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: _switchOption(
                  Icons.gesture,
                  'Basınç Hassasiyeti',
                  pressure,
                  (v) => setState(() => pressure = v),
                ),
              ),
              Container(width: 1, height: 35, color: Colors.black12),
              const SizedBox(width: 10),
              Expanded(
                child: _switchOption(
                  Icons.waves,
                  'Çizgi Yumuşatma',
                  smoothing,
                  (v) => setState(() => smoothing = v),
                ),
              ),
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
            borderRadius: BorderRadius.circular(17),
            onTap: () {
              setState(() => selectedPen = index);
              widget.onToolChanged?.call(penNames[index]);
            },
            child: Container(
              height: 76,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFE6E0FF) : Colors.transparent,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(penIcons[index], size: 29, color: Colors.black87),
                  if (selected)
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 24,
                      height: 2,
                      decoration: BoxDecoration(
                        color: const Color(0xFF7964DC),
                        borderRadius: BorderRadius.circular(4),
                      ),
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
                  width: 31,
                  height: 31,
                  decoration: BoxDecoration(
                    color: colors[index],
                    shape: BoxShape.circle,
                    border: selected ? Border.all(color: const Color(0xFF7964DC), width: 2.5) : null,
                  ),
                  padding: const EdgeInsets.all(3),
                  child: selected
                      ? Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1),
                          ),
                        )
                      : null,
                ),
              ),
            ),
          );
        }),
        IconButton(
          onPressed: () => widget.onToolChanged?.call('Özel Renk'),
          icon: const Icon(Icons.add_circle_outline, size: 30),
        ),
      ],
    );
  }

  Widget _sliderRow({
    required IconData icon,
    required double value,
    required double min,
    required double max,
    required String label,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        Icon(icon, size: 25, color: Colors.black87),
        const SizedBox(width: 15),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              activeTrackColor: _purple,
              inactiveTrackColor: Colors.black12,
              thumbColor: _purple,
              overlayColor: _purple.withValues(alpha: .12),
              trackHeight: 5,
            ),
            child: Slider(value: value, min: min, max: max, onChanged: onChanged),
          ),
        ),
        SizedBox(
          width: 56,
          child: Text(
            label,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _switchOption(IconData icon, String title, bool value, ValueChanged<bool> onChanged) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 6),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 11.5))),
        Switch.adaptive(value: value, activeColor: _purple, onChanged: onChanged),
      ],
    );
  }
}
