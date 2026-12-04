  Widget _roundAction(IconData icon) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: AppTheme.isDark(context) ? AppTheme.card(context) : const Color(0xFFECEEFA),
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
    final dark = AppTheme.isDark(context);
    final txt = AppTheme.text(context);
    final recents = _recent.length > 4 ? _recent.sublist(0, 4) : _recent;
    Color tone(Color c, Color light) => dark ? c.withValues(alpha: 0.18) : light;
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
              _qaTile(Icons.folder_rounded, 'Dosyalar', tone(const Color(0xFF1558E8), const Color(0xFFE4ECFF)), const Color(0xFF1558E8), widget.onFiles),
              _qaTile(Icons.star_rounded, 'Favoriler', tone(const Color(0xFF8064E9), const Color(0xFFECE9FF)), const Color(0xFF8064E9), () {
                if (_cols.isNotEmpty && _cols.first.fav) {
                  _showCol(_cols.first);
                } else {
                  widget.onFiles();
                }
              }),
              _qaTile(Icons.access_time_filled_rounded, 'Geçmiş', tone(const Color(0xFF168A7C), const Color(0xFFE3F1EF)), const Color(0xFF168A7C), widget.onFiles),
              _qaTile(Icons.download_rounded, 'İndirilenler', tone(const Color(0xFFF18428), const Color(0xFFFFEEE3)), const Color(0xFFF18428), _pickFile),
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
                color: dark ? AppTheme.card(context) : const Color(0xFFF0F1FA),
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
                            backgroundColor: dark ? Colors.white12 : Colors.white,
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
