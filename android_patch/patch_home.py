# Ana sayfa (maket) + alt menu (4 sekme, mavi cizgi). Tolerant, hep-ya-hic.
import os
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


HOME_TAIL = r'''  int _libBytes = 0;

  String _homeSz(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  Future<void> _loadStats() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      var t = 0;
      await for (final e in root.list(recursive: true)) {
        if (e is File) t += await e.length();
      }
      if (mounted) setState(() => _libBytes = t);
    } catch (_) {}
  }

  Widget _roundAction(IconData icon) {
    return Container(
      width: 42,
      height: 42,
      decoration: const BoxDecoration(
        color: Color(0xFFECEEFA),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: AppTheme.text(context), size: 23),
    );
  }

  Widget _secHead(String t, {Widget? trailing}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(t, style: TextStyle(color: AppTheme.text(context), fontSize: 21, fontWeight: FontWeight.bold)),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _qaTile(IconData icon, String label, Color bg, Color fg, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 7),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: onTap,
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
                    style: TextStyle(fontSize: 11, color: AppTheme.text(context), fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _moreHome(String v) async {
    if (v == 'open') {
      await _pickFile();
    } else if (v == 'note') {
      await CreateHub.show(context);
      widget.onDone();
    } else if (v == 'scan') {
      await _scan();
    }
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    final recents = _recent.length > 4 ? _recent.sublist(0, 4) : _recent;
    final pct = (_libBytes / (500 * 1024 * 1024)).clamp(0.0, 1.0).toDouble();
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
        await _loadStats();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onFiles,
                child: _roundAction(Icons.search_rounded),
              ),
              const SizedBox(width: 10),
              PopupMenuButton<String>(
                offset: const Offset(0, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                onSelected: _moreHome,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'open', child: Text('Dosya Aç')),
                  PopupMenuItem(value: 'note', child: Text('Yeni Not')),
                  PopupMenuItem(value: 'scan', child: Text('Tara')),
                ],
                child: _roundAction(Icons.more_horiz_rounded),
              ),
            ],
          ),
          const SizedBox(height: 28),
          _secHead(
            'Hızlı Erişim',
            trailing: InkWell(
              onTap: widget.onFiles,
              child: Row(
                children: [
                  Text('Tümünü Gör', style: TextStyle(color: txt, fontSize: 13)),
                  Icon(Icons.chevron_right, size: 18, color: txt),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _qaTile(Icons.folder_rounded, 'Dosyalar', const Color(0xFFE4ECFF), const Color(0xFF1558E8), widget.onFiles),
              _qaTile(Icons.star_rounded, 'Favoriler', const Color(0xFFECE9FF), const Color(0xFF8064E9), () {
                if (_cols.isNotEmpty && _cols.first.fav) {
                  _showCol(_cols.first);
                } else {
                  widget.onFiles();
                }
              }),
              _qaTile(Icons.access_time_filled_rounded, 'Geçmiş', const Color(0xFFE3F1EF), const Color(0xFF168A7C), widget.onFiles),
              _qaTile(Icons.download_rounded, 'İndirilenler', const Color(0xFFFFEEE3), const Color(0xFFF18428), _pickFile),
            ],
          ),
          const SizedBox(height: 34),
          _secHead(
            'Son Çalışmalar',
            trailing: IconButton(
              onPressed: widget.onFiles,
              icon: Icon(Icons.filter_list_rounded, color: txt),
            ),
          ),
          const SizedBox(height: 4),
          if (recents.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context))),
            )
          else
            for (var i = 0; i < recents.length; i++)
              DocumentRow(
                name: recents[i].name,
                details: _recentDetails(recents[i]),
                thumb: i == 3 ? File(recents[i].path) : null,
                onTap: () => _openFile(File(recents[i].path), recents[i].name),
                menuItems: () => const [PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır'))],
                onMenu: (v) async {
                  await RecentStore.remove(recents[i].path);
                  await _loadRecent();
                },
              ),
          const SizedBox(height: 18),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: widget.onFiles,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F1FA),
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
                            value: pct,
                            strokeWidth: 5,
                            backgroundColor: Colors.white,
                            valueColor: const AlwaysStoppedAnimation(Color(0xFF1558E8)),
                          ),
                        ),
                        Text('${(pct * 100).round()}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: txt)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Depolama Alanı', style: TextStyle(fontSize: 15, color: txt, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 5),
                        Text('${_homeSz(_libBytes)} / 500 MB', style: TextStyle(color: AppTheme.sub(context), fontSize: 13)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: txt),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _recentDetails(RecentEntry r) {
    var sz = '';
    try {
      sz = _homeSz(File(r.path).lengthSync());
    } catch (_) {}
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return sz.isEmpty ? ago : '$ago  •  $sz';
  }
}
'''

NAV = r'''  Widget _navItem(IconData icon, IconData sel, String label, int tab) {
    final on = _index == tab;
    final color = on ? AppTheme.accent(context) : AppTheme.sub(context);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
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
            Icon(on ? sel : icon, color: color, size: 26),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(fontSize: 12, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: color),
            ),
            const SizedBox(height: 5),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: on ? 28 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: AppTheme.accent(context),
                borderRadius: BorderRadius.circular(2),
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
        border: Border(top: BorderSide(color: AppTheme.line(context))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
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

# ---- Ana sayfa ----
try:
    s = rd('home_hero.dart')
    mk = '  Widget _circleBtn(IconData icon, VoidCallback onTap) {'
    ini = '    _loadCols();\n  }\n\n  Future<File> _cfg() async {'
    imp = "import 'create_hub.dart';"
    if 'DocumentRow' in s:
        print('home: zaten yapilmis')
    elif s.count(mk) == 1 and s.count(ini) == 1 and s.count(imp) == 1:
        s = s[:s.find(mk)] + HOME_TAIL
        s = s.replace(ini, '    _loadCols();\n    _loadStats();\n  }\n\n  Future<File> _cfg() async {', 1)
        s = s.replace(imp, imp + "\nimport 'files_screen.dart' show DocumentRow;", 1)
        wr('home_hero.dart', s)
        print('home: tamam')
    else:
        print('home: isaret yok, atlandi')
except Exception as e:
    print('home: atlandi', e)

# ---- Alt menu ----
try:
    s = rd('app_main.dart')
    a = s.find('  Widget _navItem(IconData icon, IconData sel, String label, int tab) {')
    z = s.find('  @override\n  Widget build(BuildContext context) {\n    return AnnotatedRegion')
    if "'Ayarlar', 3" in s:
        print('nav: zaten yapilmis')
    elif 0 <= a < z:
        s = s[:a] + NAV + s[z:]
        wr('app_main.dart', s)
        print('nav: tamam')
    else:
        print('nav: isaret yok, atlandi')
except Exception as e:
    print('nav: atlandi', e)
