  // Bölüm sırası (Özelleştir ile değişir): tools, recent, fav.
  List<String> _order = ['tools', 'recent', 'fav'];

  Future<File> _orderFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/home_order.json');
  }

  Future<void> _loadOrder() async {
    try {
      final f = await _orderFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return;
      const all = ['tools', 'recent', 'fav'];
      final l = data.whereType<String>().where((e) => all.contains(e)).toSet().toList();
      for (final k in all) {
        if (!l.contains(k)) l.add(k);
      }
      if (mounted) setState(() => _order = l);
    } catch (_) {}
  }

  Future<void> _saveOrder() async {
    try {
      await (await _orderFile()).writeAsString(jsonEncode(_order));
    } catch (_) {}
  }

  Future<void> _customize() async {
    var list = List<String>.of(_order);
    const names = {'tools': 'Sizin için araçlar', 'recent': 'Son dosyalar', 'fav': 'Favoriler'};
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text('Ana sayfayı özelleştir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Bölümleri sürükleyerek sırala.'),
              ),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                onReorder: (a, b) {
                  var to = b;
                  if (to > a) to -= 1;
                  set(() {
                    final x = list.removeAt(a);
                    list.insert(to, x);
                  });
                  setState(() => _order = List<String>.of(list));
                  _saveOrder();
                },
                children: [
                  for (final k in list)
                    ListTile(
                      key: ValueKey(k),
                      leading: const Icon(Icons.drag_handle_rounded),
                      title: Text(names[k] ?? k),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          backgroundColor: AppTheme.bg(c),
          appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0, toolbarHeight: 44),
          body: const SettingsPage(),
        ),
      ),
    );
  }

  Widget _favCard(File f) {
    final name = _base(f.path);
    final nb = _isNb(name);
    final shown = name.toLowerCase().endsWith('.pdf') ? name.substring(0, name.length - 4) : name;
    String ago = '';
    try {
      ago = fmtAgo(f.lastModifiedSync());
    } catch (_) {}
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => _openFile(f, name),
            child: Container(
              height: 142,
              decoration: BoxDecoration(
                color: AppTheme.card(context),
                borderRadius: BorderRadius.circular(nb ? 12 : 15),
                border: Border.all(color: AppTheme.line(context)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  Positioned.fill(child: PdfThumb(f, radius: 0)),
                  if (nb) const Positioned(left: 0, top: 0, bottom: 0, child: _Spine(width: 18)),
                  const Positioned(right: 6, top: 6, child: Icon(Icons.star_rounded, color: AppTheme.amber, size: 20)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(shown, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
          const SizedBox(height: 2),
          Text(ago, style: TextStyle(fontSize: 11.5, color: AppTheme.sub(context))),
        ],
      ),
    );
  }

  List<Widget> _sectionTools(Color txt) {
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
        decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(22)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('Sizin için araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: txt)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('değiştirmek için basılı tut', style: TextStyle(fontSize: 11, color: AppTheme.sub(context))),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < _quick.length; i++)
                  Builder(builder: (_) {
                    final o = _resolve(_quick[i]);
                    return _qa(o.$1, o.$2, o.$3, () => _editSlot(i));
                  }),
              ],
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _sectionRecent() {
    final recents = _recent.length > 8 ? _recent.sublist(0, 8) : _recent;
    return [
      _heading('Son dosyalar', action: 'Tümünü gör', onAction: _showRecentAll),
      const SizedBox(height: 10),
      if (recents.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context))),
        )
      else
        SizedBox(
          height: 218,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: recents.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _recentCard(recents[i]),
          ),
        ),
    ];
  }

  List<Widget> _sectionFav() {
    final favs = _cols.isNotEmpty && _cols.first.fav ? _cols.first.files : <File>[];
    return [
      _heading('Favoriler', action: favs.isEmpty ? null : 'Tümünü gör', onAction: () {
        if (_cols.isNotEmpty && _cols.first.fav) _showCol(_cols.first);
      }),
      const SizedBox(height: 10),
      if (favs.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text('Dosyalar ekranında bir dosyanın ⋮ menüsünden favorilere ekleyebilirsin.', style: TextStyle(color: AppTheme.sub(context))),
        )
      else
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: favs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _favCard(favs[i]),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final txt = AppTheme.text(context);
    return RefreshIndicator(
      onRefresh: () async {
        await _loadRecent();
        await _loadCols();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Row(
            children: [
              Icon(Icons.menu_book_rounded, color: AppTheme.accent(context), size: 32),
              const SizedBox(width: 9),
              Expanded(
                child: Text('Paperline', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: txt)),
              ),
              TextButton(onPressed: _customize, child: const Text('Özelleştir')),
              IconButton(
                tooltip: 'Ayarlar',
                icon: Icon(Icons.account_circle_outlined, color: txt, size: 30),
                onPressed: _openSettings,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: AppTheme.fill(context),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: widget.onFiles,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: AppTheme.sub(context)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('Belge veya klasör ara', style: TextStyle(color: AppTheme.sub(context), fontSize: 14.5))),
                  ],
                ),
              ),
            ),
          ),
          for (final k in _order) ...[
            const SizedBox(height: 22),
            ...(k == 'tools' ? _sectionTools(txt) : (k == 'recent' ? _sectionRecent() : _sectionFav())),
          ],
        ],
      ),
    );
  }

