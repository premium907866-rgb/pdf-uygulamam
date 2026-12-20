import sys
src = open(sys.argv[1], encoding='utf-8').read()
# eski indirme artigi
cut = src.rfind('successfully downloaded')
if cut > 0:
    src = src[:cut].rstrip() + '\n'
s = src
ok = True


def rep(a, b, n=1):
    global s, ok
    if s.count(a) != n:
        print('BULUNAMADI', s.count(a), a[:80].replace('\n', '|'))
        ok = False
        return
    s = s.replace(a, b)


def between(a, b, new):
    global s, ok
    if s.count(a) != 1 or s.count(b) != 1:
        print('BULUNAMADI ARALIK', s.count(a), s.count(b), a[:60], '..', b[:60])
        ok = False
        return
    i = s.index(a)
    j = s.index(b)
    if j < i:
        print('SIRA HATASI', a[:50])
        ok = False
        return
    s = s[:i] + new + s[j:]


# ---- importlar ----
rep("import 'color_palette.dart' show PaletteStore;", "import 'color_palette.dart' show PaletteStore, showColorPalette;")

# ---- durum alanlari ----
rep("  int _em = 0;\n", """  int _em = 0;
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
""")

rep("""    'hl': {'c': 4294635889.0, 'w': 3.0, 'o': 0.4, 'i': 0.0},
  };""", """    'hl': {'c': 4294635889.0, 'w': 3.0, 'o': 0.4, 'i': 0.0},
    'tape': {'c': 4294963574.0, 'w': 6.0, 'o': 1.0, 'i': 0.0},
  };""")

rep("  List<Color> get _pal => _vk == 'hl' ? hlColors : colors;\n\n  String _kindOf(String n) => n == 'Fosforlu' ? 'hl' : (n == 'Silgi' ? 'er' : 'pen');\n",
"""  List<int> _palOf(String k) {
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
""")

rep("    _vk = _k == 'hl' ? 'hl' : 'pen';\n", "    _vk = (_k == 'hl' || _k == 'tape') ? _k : 'pen';\n")

# ---- kayit ----
rep("    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n",
"""    _em = ((m['emode'] as num?) ?? 0).toInt().clamp(0, 3).toInt();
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
""")
rep("      for (final k in const ['pen', 'hl']) {\n        final e = v[k];", "      for (final k in const ['pen', 'hl', 'tape']) {\n        final e = v[k];")
rep("        'emode': _em,\n", """        'emode': _em,
        'ekinds': _eKinds,
        'sharp': _sharp,
        'hold': _holdShape,
        'sfill': _shapeFill,
        'hstraight': _hlStraight,
        'hstab': _hlStab,
        'ruleangle': _ruleAngle,
        'ruleunit': _ruleUnit,
        'pals': _pals,
""")

rep("      t('SilgiMod:$_em');\n", """      t('SilgiMod:$_em');
      t('SilgiFiltre:$_eKinds');
      t('Keskinlik:$_sharp');
      t('TutSekil:${_holdShape ? 1 : 0}');
      t('SekilDolgu:${_shapeFill ? 1 : 0}');
      t('DuzCizgiFos:${_hlStraight ? 1 : 0}');
      t('FosSabit:$_hlStab');
      t('CetvelAci:$_ruleAngle');
      t('CetvelBirim:$_ruleUnit');
""")
rep("    if (_k != 'er') {\n      widget.onColorChanged?.call(_cur);", "    if (_k != 'er' && _k != 'none') {\n      widget.onColorChanged?.call(_cur);")
rep("    if (nk == 'er' || nk == _vk) return;", "    if (nk == 'er' || nk == 'none' || nk == _vk) return;")

# ---- panel basligi ----
rep("child: Text(_k == 'er' ? 'Silgi' : (_k == 'hl' ? 'Fosforlu kalem' : 'Kalem'),", "child: Text(_k == 'er' ? 'Silgi' : (_k == 'hl' ? 'Fosforlu kalem' : (_k == 'tape' ? 'Bant' : 'Kalem')),")

# ---- dock sekmesi ----
between("  Widget _dockTab(", "  void _moreSheet() {", r"""  Widget _dockTab(IconData? icon, String label, {String? call, bool panel = false, bool? active}) {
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

""")

# ---- daha fazla sayfasi ----
between("  void _moreSheet() {", "  void _editDock() {", r"""  void _moreSheet() {
    showModalBottomSheet<void>(
      context: context,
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
          child: Padding(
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
                    tile(Icons.sticky_note_2_outlined, 'Yapışkan', 'Yapışkan'),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    tile(Icons.highlight_alt_rounded, 'Lazer', 'Lazer'),
                    tile(Icons.view_stream_rounded, 'Bant', 'Bant'),
                    tile(Icons.straighten_rounded, 'Cetvel', 'Cetvel', onTap: _rulerSheet),
                    const Expanded(child: SizedBox()),
                  ],
                ),
                const SizedBox(height: 6),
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

""")

# ---- hizli cubuk ----
between("  Widget _quickBar() {", "  Widget _toolbar() {", r"""  Widget _quickBar() {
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
      left.add(TextButton(
        onPressed: () {
          final nx = _em == 0 ? 1 : (_em == 1 ? 3 : 0);
          setState(() => _em = nx);
          widget.onToolChanged?.call('SilgiMod:$nx');
          _persist();
        },
        child: Text('${_eName(_em)} silgi', style: const TextStyle(fontSize: 12)),
      ));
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
          if (paneled)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onToolChanged?.call('Kaydır'),
              child: SizedBox(width: 34, height: 30, child: Icon(widget.navOn ? Icons.edit_outlined : Icons.pan_tool_alt_outlined, size: 20, color: widget.navOn ? accent : AppTheme.text(context))),
            ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() {
              collapsed = true;
              settingsOpen = false;
            }),
            child: SizedBox(width: 34, height: 30, child: Icon(Icons.unfold_less_rounded, size: 20, color: AppTheme.sub(context))),
          ),
          if (paneled)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => settingsOpen = !settingsOpen),
              child: SizedBox(width: 34, height: 30, child: Icon(Icons.tune_rounded, size: 20, color: settingsOpen ? accent : AppTheme.text(context))),
            ),
        ],
      ),
    );
  }

  String _eName(int m) => m == 1 ? 'Standart' : (m == 3 ? 'Hassas' : 'Çizgi');

""")

# ---- dock ----
rep("""                  _dockTab(Icons.apps_rounded, 'Daha fazla', call: 'DahaFazla', active: widget.activeName == 'Metin' || widget.activeName == 'Şekiller'),""",
    """                  _dockTab(Icons.apps_rounded, 'Daha fazla', call: 'DahaFazla', active: const {'Metin', 'Şekiller', 'Bant', 'Lazer'}.contains(widget.activeName)),""")

# ---- silgi paneli ----
between("  Widget _eraserPanel() {", "  Widget _penPanelBody() {", r"""  Widget _segRow(List<String> names, List<int> values, int cur, ValueChanged<int> on) {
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

""")

# ---- kalem / fosforlu / bant paneli ----
between("  Widget _penPanelBody() {", "  Widget _advToggle() {", r"""  Widget _penPanelBody() {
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
        if (_adv && !isTape) ...[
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
      ],
    );
  }

""")

# ---- renk satiri (arac basina palet, en fazla 12) ----
between("  Widget _colorRow() {", "  Widget _stepBtn(", r"""  Future<void> _addSlot() async {
    final l = List<int>.of(_palOf(_vk));
    if (l.length >= 12) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('En fazla 12 renk.')));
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

""")

if not ok:
    print('HATA: dosya yazilmadi')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s)
print('OK', len(s.splitlines()), 'satir')

