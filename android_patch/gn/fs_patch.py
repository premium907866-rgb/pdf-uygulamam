import sys
R=sys.argv[1] if len(sys.argv)>1 else 'build_proj/lib'
P=R+'/files_screen.dart'
s=open(P,encoding='utf-8').read()
def sub(old,new):
    global s
    if s.count(old)!=1:
        print('BULUNAMADI',old[:50].replace('\n',' ')); return
    s=s.replace(old,new); print('TAMAM',old[:30].replace('\n',' '))

sub("  bool _grid = true;\n","  bool _grid = false;\n")
sub("  static bool _sGrid = true;\n","  static bool _sGrid = false;\n")

# yuvarlak buton + chip yardimcilari
sub("  Widget _pill(String label, {IconData? icon}) {","""  Widget _roundBtn(IconData ic, Color c) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(color: AppTheme.fill(context), shape: BoxShape.circle),
        child: Icon(ic, color: c, size: 22),
      );

  Widget _chip(String label, IconData ic, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: tap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            decoration: BoxDecoration(
              color: on ? AppTheme.accent(context) : AppTheme.fill(context),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(ic, size: 18, color: on ? Colors.white : AppTheme.text(context)),
                const SizedBox(width: 7),
                Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: on ? Colors.white : AppTheme.text(context))),
              ],
            ),
          ),
        ),
      );

  void _setChip(String f, int v) => setState(() {
        _filter = f;
        _view = v;
        _folder = null;
      });

  Widget _chipRow() => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _chip(_selMode ? 'Bitti' : 'Seç', Icons.check_circle_outline_rounded, _selMode, () => setState(() {
                  _selMode = !_selMode;
                  if (!_selMode) _selSet.clear();
                })),
            _chip('Tümü', Icons.grid_view_rounded, _filter == 'Tümü', () => _setChip('Tümü', 0)),
            _chip('PDF', Icons.picture_as_pdf_outlined, _filter == 'PDF', () => _setChip('PDF', 1)),
            _chip('Defterler', Icons.menu_book_outlined, _filter == 'Defter', () => _setChip('Defter', 1)),
            _chip('Word', Icons.description_outlined, _filter == 'Word', () => _setChip('Word', 1)),
            _chip('Excel', Icons.table_chart_outlined, _filter == 'Excel', () => _setChip('Excel', 1)),
            _chip('Sunum', Icons.slideshow_rounded, _filter == 'PowerPoint', () => _setChip('PowerPoint', 1)),
            _chip('Yıldızlılar', Icons.star_outline_rounded, _filter == 'Favoriler', () => _setChip('Favoriler', 1)),
            _chip('Çöp Kutusu', Icons.delete_outline_rounded, false, () {
              Trash.open(context).then((_) => _load());
            }),
          ],
        ),
      );

  Widget _pill(String label, {IconData? icon}) {""")

sub("style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: txt),","style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: txt),")
sub("icon: Icon(Icons.add_circle_outline_rounded, color: txt, size: 26),","icon: _roundBtn(Icons.create_new_folder_outlined, AppTheme.accent(context)),")
sub("icon: Icon(Icons.more_horiz_rounded, color: txt, size: 26),","icon: _roundBtn(Icons.more_horiz_rounded, txt),")

# Seç / Sırala pill satiri kaldir
a=s.find("            const SizedBox(height: 10),\n            Row(\n              children: [\n                GestureDetector(\n                  onTap: () => setState(() {\n                    _selMode = !_selMode;")
b=s.find("            TextField(\n              controller: _qc,")
if a<0 or b<0 or b<a: print('BULUNAMADI pill satiri')
else:
    s=s[:a]+"            const SizedBox(height: 12),\n"+s[b:]; print('TAMAM pill satiri')

sub("""              decoration: const InputDecoration(
                hintText: 'Dosya ara...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 15),
              ),
            ),
            if (_folder == null) ...[
              const SizedBox(height: 12),
              _groupRows(),
            ],
            if (_filter != 'Tümü')
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: InputChip(
                    label: Text('Filtre: $_filter'),
                    onDeleted: () => setState(() => _filter = 'Tümü'),
                  ),
                ),
              ),""","""              decoration: InputDecoration(
                hintText: 'Dosya, klasör veya içerikte ara...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: PopupMenuButton<String>(
                  tooltip: 'Sırala',
                  icon: Icon(Icons.tune_rounded, color: AppTheme.text(context)),
                  onSelected: (v) => setState(() => _sort = v),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'Yeni', child: Text('Son Eklenen')),
                    PopupMenuItem(value: 'Eski', child: Text('En Eski')),
                    PopupMenuItem(value: 'Ad', child: Text('Ada Göre')),
                    PopupMenuItem(value: 'Boyut', child: Text('Boyuta Göre')),
                    PopupMenuItem(value: 'Tür', child: Text('Türe Göre')),
                  ],
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
            const SizedBox(height: 12),
            _chipRow(),""")

# Klasorler: 2 sutunlu kart
a=s.find("                _sectionTitle('Klasörler'),\n                for (final f in subFolders)")
b=s.find("              if (list.isNotEmpty) _sectionTitle(")
if a<0 or b<0: print('BULUNAMADI klasor blogu')
else:
    new="""                Container(
                  margin: const EdgeInsets.only(top: 18),
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  decoration: BoxDecoration(
                    color: AppTheme.card(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppTheme.line(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 0, 12),
                        child: Text('Klasörlerim', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: txt)),
                      ),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final f in subFolders)
                            Builder(builder: (_) {
                              final inF = _docs.where((d) => _inFolder(d, f)).toList();
                              final fc = _fcol[f] == null ? AppTheme.accent(context) : Color(_fcol[f]!);
                              final w = (MediaQuery.of(context).size.width - 36 - 28 - 10) / 2;
                              return _folderDrop(
                                f,
                                SizedBox(
                                  width: w,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () => setState(() => _folder = f),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(10, 12, 0, 12),
                                      decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(16)),
                                      child: Row(
                                        children: [
                                          Icon(_iconOf(f), color: fc, size: 36),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(_lastOf(f), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: txt)),
                                                const SizedBox(height: 2),
                                                Text('${inF.length} öğe', style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
                                              ],
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            padding: EdgeInsets.zero,
                                            icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 20),
                                            onSelected: (v) {
                                              if (v == 'open') {
                                                setState(() => _folder = f);
                                              } else if (v == 'icon') {
                                                _pickFolderIcon(f);
                                              } else if (v == 'color') {
                                                _pickFolderColor(f);
                                              } else if (v == 'delete') {
                                                _deleteFolder(f);
                                              } else {
                                                _renameFolder(f);
                                              }
                                            },
                                            itemBuilder: (_) => const [
                                              PopupMenuItem(value: 'open', child: Text('Aç')),
                                              PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                                              PopupMenuItem(value: 'color', child: Text('Renk')),
                                              PopupMenuItem(value: 'icon', child: Text('Simge')),
                                              PopupMenuItem(value: 'delete', child: Text('Sil', style: TextStyle(color: Colors.red))),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
"""
    s=s[:a]+new+s[b:]; print('TAMAM klasor blogu')
# thumbnail biraz buyuk
sub("PdfThumb(thumb!, width: 52, height: 56, radius: 11)","PdfThumb(thumb!, width: 56, height: 64, radius: 10)")
open(P,'w',encoding='utf-8').write(s)
