  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.sub(context))),
      );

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
        Row(
          children: [
            _toggle(Icons.horizontal_rule_rounded, 'Tüm çizgiyi sil', widget.eraseMode == 0, () {
              _em = widget.eraseMode == 0 ? 1 : 0;
              widget.onToolChanged?.call('SilgiMod:$_em');
              _persist();
            }),
            const SizedBox(width: 8),
            _toggle(Icons.border_color, 'Sadece fosforluyu sil', widget.eraseMode == 2, () {
              _em = widget.eraseMode == 2 ? 0 : 2;
              widget.onToolChanged?.call('SilgiMod:$_em');
              _persist();
            }),
          ],
        ),
      ],
    );
  }

  Widget _penPanelBody() {
    final isPen = _vk == 'pen';
    const types = [0, 2, 3];
    const tn = {0: 'Dolma', 2: 'Tükenmez', 3: 'Fırça'};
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
        const SizedBox(height: 4),
        _label('Renk'),
        _colorRow(),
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
      ],
    );
  }

