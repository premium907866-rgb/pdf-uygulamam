#!/bin/bash
python3 - <<'PYEOF'
import re
L='build_proj/lib/'
def apply(fn, edits):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

# ---- tema renkleri (Paperline tasarimi)
t=[('0xFFF6F7FC','0xFFFFFFFF'),('0xFF111522','0xFF131722'),('0xFF1B2232','0xFF1B2130'),
   ('0xFFEEF0FA','0xFFF3F5F9'),('0xFFE4E8F2','0xFFE9EDF4'),('0xFF276CEB','0xFF305BEA'),
   ('0xFF17254A','0xFF18233A'),('0xFF707B9B','0xFF69768E'),('0xFFE6EEFD','0xFFE9EFFF'),
   ('0xFF22304F','0xFF314468'),('0xFF252E42','0xFF202737'),('0xFF39445B','0xFF2B3344'),
   ('0xFFB8C1D5','0xFFA3AEC4'),('0xFF82AFFF','0xFF90AFFF')]
p=L+'app_theme.dart'
s=open(p,encoding='utf-8').read()
for a,b in t: s=s.replace(a,b)
open(p,'w',encoding='utf-8').write(s); print('tema')
p=L+'pdf_pen_toolbar.dart'
s=open(p,encoding='utf-8').read(); s=s.replace('0xFF276CEB','0xFF305BEA'); open(p,'w',encoding='utf-8').write(s)

# ---- alt cubuk: ortada + dugmesi, Ayarlar sekmesi
apply('app_main.dart',[
("      return const ColoredBox(color: Color(0xFFF6F7FC));","      return const ColoredBox(color: Color(0xFFFFFFFF));"),
("""              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
              _navItem(Icons.build_outlined, Icons.build_rounded, 'Araçlar', 2),
""","""              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
              _addNav(),
              _navItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar', 2),
              _navItem(Icons.settings_outlined, Icons.settings_rounded, 'Ayarlar', 3),
"""),
("""  Widget _plusButton() {""","""  Widget _addNav() {
    return Expanded(
      child: Center(
        child: Transform.translate(
          offset: const Offset(0, -6),
          child: GestureDetector(
            onTap: _create,
            onLongPress: _createImport,
            child: Container(
              width: 46,
              height: 38,
              decoration: BoxDecoration(
                color: AppTheme.blue,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: AppTheme.blue.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 4))],
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
            ),
          ),
        ),
      ),
    );
  }

  Widget _plusButton() {"""),
("""                _TabFade(active: _index == 2, child: const ToolsScreen()),
""","""                _TabFade(active: _index == 2, child: const ToolsScreen()),
                _TabFade(active: _index == 3, child: const SettingsPage()),
"""),
])
p=L+'app_main.dart'
s=open(p,encoding='utf-8').read()
a=s.find('          floatingActionButton: _index <= 1')
b=s.find('              : null,\n',a)
if a>0 and b>0:
    s=s[:a]+s[b+len('              : null,\n'):]
    open(p,'w',encoding='utf-8').write(s); print('fab kaldirildi')
else: print('BULUNAMADI fab')

# ---- ana sayfa
qa_new = """  Widget _qa(IconData icon, String label, VoidCallback onTap, VoidCallback onLong, Color c) {
    final tint = Color.alphaBlend(c.withValues(alpha: AppTheme.isDark(context) ? 0.22 : 0.11), AppTheme.bg(context));
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLong,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            children: [
              Container(
                width: 45,
                height: 45,
                decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: c, size: 23),
              ),
              const SizedBox(height: 7),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: AppTheme.text(context))),
            ],
          ),
        ),
      ),
    );
  }

"""
p=L+'home_hero.dart'
s=open(p,encoding='utf-8').read()
a=s.find('  Widget _qa(IconData icon')
b=s.find('  Widget _libRow(',a)
ok = a>0 and b>a
if ok:
    s=s[:a]+qa_new+s[b:]
    open(p,'w',encoding='utf-8').write(s)
else: print('BULUNAMADI qa')
apply('home_hero.dart',[
("return _qa(o.$1, o.$2, o.$3, () => _editSlot(i));","return _qa(o.$1, o.$2, o.$3, () => _editSlot(i), const [Color(0xFF3864EF), Color(0xFF8952D8), Color(0xFFDF414E), Color(0xFF009E87), Color(0xFFD17C0C)][i % 5]);"),
("""        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(22)),""","""        padding: const EdgeInsets.fromLTRB(0, 4, 0, 0),
        decoration: const BoxDecoration(),"""),
("""      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
      const SizedBox(height: 6),""","""      if (recents.isNotEmpty) ...[
        _heading('Kaldığın yerden', action: 'Tümü', onAction: _showRecentAll),
        const SizedBox(height: 10),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: recents.length > 4 ? 4 : recents.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _recentCard(recents[i]),
          ),
        ),
        const SizedBox(height: 22),
      ],
      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
      const SizedBox(height: 6),"""),
("""                  _leadThumb(r),
                  const SizedBox(width: 14),""","""                  _kindBox(r.name, 41, 43),
                  const SizedBox(width: 14),"""),
])

# ---- kalem paneli: Kursun, opaklik, basinc/yumusatma
apply('pdf_pen_toolbar.dart',[
("    const types = [0, 2, 3];\n    const tn = {0: 'Dolma', 2: 'Tükenmez', 3: 'Fırça'};","    const types = [0, 1, 2, 3];\n    const tn = {0: 'Dolma', 1: 'Kurşun', 2: 'Tükenmez', 3: 'Fırça'};"),
("""        _label('Renk'),
        _colorRow(),
        if (isPen) ...[
          const SizedBox(height: 12),""","""        _label('Renk'),
        _colorRow(),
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
        if (isPen)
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
        if (isPen) ...[
          const SizedBox(height: 12),"""),
])
PYEOF
echo yama tamam
