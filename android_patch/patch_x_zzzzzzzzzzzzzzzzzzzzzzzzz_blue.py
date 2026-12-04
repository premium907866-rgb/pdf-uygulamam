# Yeni tasarim: mavi/lacivert tema + 4 sekmeli alt menu + yeni ana sayfa + arac listesi.
# Tolerant: her dosya kendi icinde hep-ya-hic. En son calisir (z sayisi en fazla).
import glob
import os
import sys

ROOT = sys.argv[1]


def rd(name):
    return open(os.path.join(ROOT, name), encoding='utf-8').read()


def wr(name, s):
    open(os.path.join(ROOT, name), 'w', encoding='utf-8').write(s)


def patch(name, steps):
    try:
        s = rd(name)
        for old, new in steps:
            if s.count(old) != 1:
                print(name, ': bulunamadi ->', old[:50].replace('\n', ' '))
                return
            s = s.replace(old, new)
        wr(name, s)
        print(name, ': tamam')
    except Exception as e:
        print(name, 'atlandi:', e)


# ---------- 1) ui_kit + app_theme ----------
patch('ui_kit.dart', [
    ('        border: Border.all(color: dark ? AppTheme.line(context) : Colors.white, width: 1.2),\n        boxShadow: dark ? null : const [AppTheme.shadow],',
     '        border: Border.all(color: AppTheme.line(context), width: 1),'),
    ('            color: selected ? accent : AppTheme.card(context),\n            border: Border.all(color: selected ? accent : AppTheme.line(context)),',
     '            color: selected ? accent : (AppTheme.isDark(context) ? AppTheme.card(context) : const Color(0xFFECEEFA)),\n            border: Border.all(color: selected ? accent : Colors.transparent),'),
    ('        Icon(icon, size: 19, color: AppTheme.accent(context)),\n        const SizedBox(width: 8),\n        Expanded(\n          child: Text(title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context))),',
     '        Expanded(\n          child: Text(title, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppTheme.text(context))),'),
    ("              child: Text('$action →', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.accent(context))),",
     "              child: Row(\n                mainAxisSize: MainAxisSize.min,\n                children: [\n                  Text('$action', style: TextStyle(fontSize: 13, color: AppTheme.text(context))),\n                  Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.text(context)),\n                ],\n              ),"),
])

patch('app_theme.dart', [
    ('        fillColor: cardc,\n        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: linec)),\n        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: linec)),',
     '        fillColor: dark ? cardc : const Color(0xFFECEEFA),\n        border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),\n        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),'),
])

# ---------- 2) alt menu (4 sekme) ----------
NAV = '''  Widget _navItem(IconData icon, IconData sel, String label, int tab) {
    final on = _index == tab;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: InkWell(
        onTap: () {
          if (_index == tab) return;
          HapticFeedback.selectionClick();
          setState(() {
            _version++;
            _index = tab;
          });
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: on ? 1.1 : 1.0,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              child: Icon(on ? sel : icon, size: 25, color: color),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 200),
              style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w700 : FontWeight.w400, color: color),
              child: Text(label, maxLines: 1),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: on ? 38 : 0,
              height: 2.5,
              decoration: BoxDecoration(
                color: AppTheme.accent(context),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        border: Border(top: BorderSide(color: AppTheme.line(context), width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              _navItem(Icons.home_outlined, Icons.home_rounded, 'Ana Sayfa', 0),
              _navItem(Icons.folder_outlined, Icons.folder_rounded, 'Dosyalar', 1),
              _navItem(Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar', 2),
              _navItem(Icons.settings_outlined, Icons.settings_rounded, 'Ayarlar', 3),
            ],
          ),
        ),
      ),
    );
  }

'''
try:
    s = rd('app_main.dart')
    m1 = '  Widget _navItem(IconData icon, IconData sel, String label, int tab) {'
    m2 = '  @override\n  Widget build(BuildContext context) {\n    final dark = AppTheme.isDark(context);\n    return AnnotatedRegion'
    if s.count(m1) == 1 and s.count(m2) == 1 and s.find(m1) < s.find(m2):
        a = s.find(m1)
        b = s.find(m2)
        wr('app_main.dart', s[:a] + NAV + s[b:])
        print('app_main.dart: tamam')
    else:
        print('app_main.dart: isaret bulunamadi')
except Exception as e:
    print('app_main.dart atlandi:', e)

# ---------- 3) ana sayfa ----------
HOME_TAIL = r'''  int _libCount = 0;
  int _libBytes = 0;

  Future<void> _loadStats() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      var n = 0;
      var b = 0;
      await for (final e in root.list(recursive: true)) {
        if (e is File && e.path.toLowerCase().endsWith('.pdf')) {
          n++;
          b += await e.length();
        }
      }
      if (mounted) {
        setState(() {
          _libCount = n;
          _libBytes = b;
        });
      }
    } catch (_) {}
  }

  String _homeSz(int b) {
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    if (b < 1024 * 1024 * 1024) return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    return '${(b / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
  }

  Widget _roundAct(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.isDark(context) ? AppTheme.card(context) : const Color(0xFFECEEFA),
          ),
          child: Icon(icon, size: 22, color: AppTheme.text(context)),
        ),
      ),
    );
  }

  Widget _head(String t, {String? action, VoidCallback? onAction}) {
    return Row(
      children: [
        Expanded(
          child: Text(t, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        ),
        if (action != null)
          InkWell(
            onTap: onAction,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                children: [
                  Text(action, style: TextStyle(fontSize: 13, color: AppTheme.text(context))),
                  Icon(Icons.chevron_right_rounded, size: 18, color: AppTheme.text(context)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _qa(IconData icon, String label, Color bg, Color fg, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 7),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 2),
              child: Column(
                children: [
                  Icon(icon, color: fg, size: 32),
                  const SizedBox(height: 10),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _recentRow(RecentEntry r) {
    final f = File(r.path);
    var sz = '';
    try {
      sz = _homeSz(f.lengthSync());
    } catch (_) {}
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return InkWell(
      onTap: () => _openFile(f, r.name),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
        ),
        child: Row(
          children: [
            PdfThumb(f, width: 47, height: 53, radius: 9),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.text(context)),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    sz.isEmpty ? ago : '$ago  •  $sz',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert_rounded, size: 20, color: AppTheme.text(context)),
              onSelected: (v) async {
                if (v == 'rm') {
                  await RecentStore.remove(r.path);
                  await _loadRecent();
                }
              },
              itemBuilder: (_) => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
            ),
          ],
        ),
      ),
    );
  }

  Widget _storage(BuildContext context) {
    final accent = AppTheme.accent(context);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: widget.onFiles,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: AppTheme.isDark(context) ? AppTheme.card(context) : const Color(0xFFF0F1FA),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.line(context)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 66,
              height: 66,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 62,
                    height: 62,
                    child: CircularProgressIndicator(
                      value: 1.0,
                      strokeWidth: 5,
                      backgroundColor: Colors.white,
                      valueColor: AlwaysStoppedAnimation<Color>(accent),
                    ),
                  ),
                  Text('$_libCount', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.text(context))),
                ],
              ),
            ),
            const SizedBox(width: 15),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kütüphane', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.text(context))),
                  const SizedBox(height: 5),
                  Text('$_libCount PDF  •  ${_homeSz(_libBytes)}', style: TextStyle(fontSize: 13, color: AppTheme.sub(context))),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.text(context)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent(context);
    final dark = AppTheme.isDark(context);
    final txt = AppTheme.text(context);
    final recents = _recent.length > 5 ? _recent.sublist(0, 5) : _recent;
    Color tone(Color c) => dark ? c.withValues(alpha: 0.18) : Color.alphaBlend(c.withValues(alpha: 0.12), Colors.white);
    const blue = Color(0xFF1558E8);
    const purple = Color(0xFF8064E9);
    const teal = Color(0xFF168A7C);
    const orange = Color(0xFFF18428);
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
        await _loadStats();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('PDF Master', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: txt)),
              ),
              _roundAct(Icons.search_rounded, widget.onFiles),
              _roundAct(dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded, () => AppSettingsHolder.set(dark ? 1 : 2)),
              _roundAct(Icons.settings_rounded, widget.onSettings),
            ],
          ),
          const SizedBox(height: 26),
          _head('Hızlı Erişim', action: 'Tümünü Gör', onAction: widget.onTools),
          const SizedBox(height: 16),
          Row(
            children: [
              _qa(Icons.folder_open_rounded, 'Dosya Aç', tone(blue), blue, _pickFile),
              _qa(Icons.note_add_rounded, 'Yeni Not', tone(purple), purple, () async {
                await CreateHub.show(context);
                widget.onDone();
              }),
              _qa(Icons.document_scanner_rounded, 'Tara', tone(teal), teal, _scan),
              _qa(Icons.star_rounded, 'Favoriler', tone(orange), orange, () {
                if (_cols.isNotEmpty && _cols.first.fav) {
                  _showCol(_cols.first);
                } else {
                  widget.onFiles();
                }
              }),
            ],
          ),
          const SizedBox(height: 34),
          _head('Son Çalışmalar', action: 'Tümünü Gör', onAction: widget.onFiles),
          const SizedBox(height: 4),
          if (recents.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('Henüz dosya açmadın. Dosya Aç ile başla.', style: TextStyle(color: AppTheme.sub(context))),
            )
          else
            for (final r in recents) _recentRow(r),
          const SizedBox(height: 18),
          _storage(context),
          const SizedBox(height: 30),
          _head('Hızlı Araçlar', action: 'Tümünü Gör', onAction: widget.onTools),
          const SizedBox(height: 4),
          Text('Değiştirmek için kutuya uzun bas.', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 3.0,
            children: [for (var i = 0; i < 6; i++) _quick(i)],
          ),
          const SizedBox(height: 30),
          _head('Koleksiyonlar', action: 'Dosyalar', onAction: widget.onFiles),
          const SizedBox(height: 12),
          SizedBox(
            height: 110,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < _cols.length; i++) _colCard(_cols[i], i),
                SizedBox(
                  width: 112,
                  child: SoftCard(
                    radius: 20,
                    onTap: _newCol,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_rounded, color: accent, size: 28),
                        const SizedBox(height: 4),
                        Text('Yeni Koleksiyon', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.text2(context))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
'''
try:
    s = rd('home_hero.dart')
    mark = '  @override\n  Widget build(BuildContext context) {\n    final accent = AppTheme.accent(context);\n    final dark = AppTheme.isDark(context);\n    return RefreshIndicator('
    i1 = "import 'package:flutter/material.dart';"
    i2 = '    _loadCols();\n  }\n\n  Future<File> _cfg() async {'
    if s.count(mark) == 1 and s.count(i1) == 1 and s.count(i2) == 1:
        a = s.find(mark)
        s = s[:a] + HOME_TAIL
        s = s.replace(i1, i1 + "\nimport 'package:flutter/services.dart';")
        s = s.replace(i2, '    _loadCols();\n    _loadStats();\n  }\n\n  Future<File> _cfg() async {')
        wr('home_hero.dart', s)
        print('home_hero.dart: tamam')
    else:
        print('home_hero.dart: isaret bulunamadi')
except Exception as e:
    print('home_hero.dart atlandi:', e)

# ---------- 4) araclar ----------
HUB_TAIL = r'''  Widget _row(RegTool t, bool last) {
    return InkWell(
      onTap: t.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: AppTheme.line(context), width: 0.8)),
        ),
        child: Row(
          children: [
            TintIcon(t.icon, t.color, size: 36, iconSize: 20, radius: 11),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                t.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: AppTheme.text(context)),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.text(context), size: 22),
          ],
        ),
      ),
    );
  }

  Widget _group(_Cat c, List<RegTool> tools) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 0, 10),
            child: Text(c.title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
          ),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.card(context),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.line(context)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [for (var i = 0; i < tools.length; i++) _row(tools[i], i == tools.length - 1)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all();
    final q = _lc(_q.trim());
    final byCat = <String, List<RegTool>>{};
    for (final t in all) {
      if (q.isNotEmpty && !_lc(t.label).contains(q)) continue;
      byCat.putIfAbsent(_catOf(t.label), () => []).add(t);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Text('Araçlar', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
        const SizedBox(height: 20),
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: const InputDecoration(
            hintText: 'Araç ara...',
            prefixIcon: Icon(Icons.search_rounded),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 14),
          ),
        ),
        const SizedBox(height: 24),
        if (byCat.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: Center(child: Text('Araç bulunamadı.', style: TextStyle(color: AppTheme.sub(context)))),
          )
        else
          for (final c in _cats)
            if ((byCat[c.id] ?? const []).isNotEmpty) _group(c, byCat[c.id]!),
      ],
    );
  }
}
'''
try:
    s = rd('tools_hub.dart')
    mk = '  Widget _toolBtn(RegTool t) {'
    if s.count(mk) == 1:
        wr('tools_hub.dart', s[:s.find(mk)] + HUB_TAIL)
        print('tools_hub.dart: tamam')
    else:
        print('tools_hub.dart: isaret bulunamadi')
except Exception as e:
    print('tools_hub.dart atlandi:', e)

# ---------- 5) renk paleti: tum dosyalarda ----------
COLORS = {
    '0xFF6D4AFF': '0xFF1558E8', '0xFFA78BFF': '0xFF6C9BFF', '0xFF8266FF': '0xFF3B7BFF',
    '0xFF8C6DFF': '0xFF5B8DFF', '0xFF7E57C2': '0xFF1558E8', '0xFF9575CD': '0xFF6C9BFF',
    '0xFFB69CFF': '0xFF8FB0FF', '0xFFF4F2FD': '0xFFF4F5FC', '0xFFE7E3F6': '0xFFE9EAF3',
    '0xFFE9E4FF': '0xFFE4ECFF', '0xFF1F1B3D': '0xFF101D43', '0xFF4B476B': '0xFF3A4668',
    '0xFF7D7A99': '0xFF78839F', '0xFF0F0D1F': '0xFF0B1226', '0xFF1A1733': '0xFF141C36',
    '0xFF2A2650': '0xFF222C4D', '0xFF2B2552': '0xFF1B2A55', '0xFFF1EFFF': '0xFFEEF2FF',
    '0xFFC9C5EA': '0xFFB9C3E6', '0xFFA09CC4': '0xFF8E9AC0', '0xFF150F33': '0xFF0A1433',
    '0xFF221E48': '0xFF1A2342', '0xFFF8F6FF': '0xFFF4F6FF', '0xFF2C2757': '0xFF1E2750',
    '0x47402E96': '0x1A101D43', '0x40402E96': '0x1A101D43', '0x33402E96': '0x1A101D43',
}
n = 0
for p in glob.glob(os.path.join(ROOT, '*.dart')):
    try:
        s = open(p, encoding='utf-8').read()
        o = s
        for k, v in COLORS.items():
            if k in s:
                s = s.replace(k, v)
        if s != o:
            open(p, 'w', encoding='utf-8').write(s)
            n += 1
    except Exception as e:
        print('renk atlandi', p, e)
print('renk paleti degisen dosya:', n)
