import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'design.dart';
import 'files_screen.dart' show FilesScreen;
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'open_handler.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'resume_store.dart';
import 'ui_kit.dart' show fmtAgo;

String _ext(String name) => dsExt(name);
bool _isNb(String name) => dsIsNotebook(name);

// Ana sayfa: arama, kaldigin yerden, favoriler, son acilanlar (izgara/liste).
class HomeDash extends StatefulWidget {
  final VoidCallback onFiles;
  final VoidCallback onDone;
  const HomeDash({super.key, required this.onFiles, required this.onDone});

  @override
  State<HomeDash> createState() => _HomeDashState();
}

class _HomeDashState extends State<HomeDash> {
  List<RecentEntry> _recent = [];
  List<RecentEntry> _favs = [];
  List<int>? _page; // en son belgede [sayfa, toplam]
  static bool _list = false;

  @override
  void initState() {
    super.initState();
    _loadView();
    _loadRecent();
    // Okuyucu kapanirken son sayfayi biraz gec yazabilir.
    Future.delayed(const Duration(milliseconds: 700), _loadPage);
  }

  Future<File> _viewFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/home_view.json');
  }

  Future<void> _loadView() async {
    try {
      final f = await _viewFile();
      if (!await f.exists()) return;
      final v = jsonDecode(await f.readAsString());
      if (mounted && v is Map) setState(() => _list = v['list'] == true);
    } catch (_) {}
  }

  Future<void> _toggleView() async {
    setState(() => _list = !_list);
    try {
      await (await _viewFile()).writeAsString(jsonEncode({'list': _list}));
    } catch (_) {}
  }

  Future<void> _loadPage() async {
    if (!mounted || _recent.isEmpty) return;
    final p = await ResumeStore.page(_recent.first.path);
    if (mounted) setState(() => _page = p);
  }

  Future<void> _loadFavs() async {
    try {
      final d = await getApplicationDocumentsDirectory();
      final f = File('${d.path}/favorites.json');
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return;
      final out = <RecentEntry>[];
      for (final k in data.whereType<String>()) {
        if (await File(k).exists()) {
          out.add(RecentEntry(k, k.split('/').last, 0, 0));
        } else {
          for (final r in _recent) {
            if (r.name == k) {
              out.add(r);
              break;
            }
          }
        }
        if (out.length >= 10) break;
      }
      if (mounted) setState(() => _favs = out);
    } catch (_) {}
  }

  Future<void> _loadRecent() async {
    try {
      await RecentStore.syncEdited();
      final r = await RecentStore.load();
      if (mounted) setState(() => _recent = r);
      await _loadFavs();
      await _loadPage();
    } catch (_) {}
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
  }

  static const List<PopupMenuEntry<String>> _recentItems = [
    PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
    PopupMenuItem(value: 'lib', child: Text('Dosyalar\'a ekle')),
    PopupMenuItem(value: 'rm', child: Text('Geçmişten kaldır')),
  ];

  Future<void> _recentAction(String v, RecentEntry r) async {
    try {
      if (v == 'rm') {
        if (!await _confirmRemove()) return;
        await RecentStore.remove(r.path);
      } else if (v == 'lib') {
        await RecentStore.addToLibrary(r);
        _msg('Dosyalar\'a eklendi.');
      } else {
        final dot = r.name.lastIndexOf('.');
        final c = TextEditingController(text: dot > 0 ? r.name.substring(0, dot) : r.name);
        final n = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: const Text('Yeniden adlandır'),
            content: TextField(controller: c, autofocus: true),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
              FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Kaydet')),
            ],
          ),
        );
        if (n == null || n.trim().isEmpty) return;
        await RecentStore.rename(r, n);
      }
      await _loadRecent();
    } catch (e) {
      _msg('İşlem yapılamadı: $e');
    }
  }

  Future<void> _openRecent(RecentEntry r) async {
    final f = File(r.path);
    if (!await f.exists()) {
      _msg('Dosya bulunamadı.');
      return;
    }
    if (!mounted) return;
    if (_ext(r.name) == 'pdf') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _isNb(r.name) ? BigPdfViewerScreen(file: f, title: r.name) : ProPdfViewerScreen(title: r.name, sourceFile: f, displayFile: f)),
      );
    } else {
      await OpenHandler.open(context, f.path, r.name);
    }
    widget.onDone();
  }

  Future<bool> _confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Geçmişten kaldır'),
        content: const Text('Dosya silinmez, yalnızca son dosyalar listesinden kalkar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaldır')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _showRecentAll() async {
    var list = List<RecentEntry>.of(_recent);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> refresh() async {
            await _loadRecent();
            set(() => list = List<RecentEntry>.of(_recent));
          }

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.92,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 6, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Son Kullanılanlar (${list.length})', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      ),
                      if (list.isNotEmpty)
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                title: const Text('Geçmişi temizle'),
                                content: const Text('Tüm geçmiş kayıtları kaldırılsın mı?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('İptal')),
                                  FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Temizle')),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await RecentStore.clearAll();
                              await refresh();
                            }
                          },
                          icon: const Icon(Icons.delete_sweep_rounded),
                          label: const Text('Tümünü temizle'),
                        ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? const Center(child: Text('Geçmiş boş.'))
                      : ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final r = list[i];
                            return ListTile(
                              leading: SizedBox(width: 44, child: FittedBox(child: DocCover(file: File(r.path), name: r.name))),
                              title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(_recentDetails(r)),
                              trailing: IconButton(
                                tooltip: 'Geçmişten kaldır',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () async {
                                  await RecentStore.remove(r.path);
                                  await refresh();
                                },
                              ),
                              onTap: () {
                                Navigator.pop(ctx);
                                _openRecent(r);
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _holdMenu(RecentEntry r, Offset at) async {
    final size = MediaQuery.sizeOf(context);
    final v = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, size.width - at.dx, size.height - at.dy),
      items: _recentItems,
    );
    if (v != null && mounted) await _recentAction(v, r);
  }

  String _kind(String name) {
    final ext = _ext(name);
    if (ext == 'pdf') return _isNb(name) ? 'Defter' : 'PDF';
    if (ext == 'doc' || ext == 'docx') return 'Word';
    if (ext == 'xls' || ext == 'xlsx') return 'Excel';
    if (ext == 'ppt' || ext == 'pptx') return 'Sunum';
    return ext.toUpperCase();
  }

  // 0 bugun, 1 dun, 2 daha once
  int _dayOf(RecentEntry r) {
    final t = DateTime.fromMillisecondsSinceEpoch(r.ms);
    final n = DateTime.now();
    final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
    return days <= 0 ? 0 : (days == 1 ? 1 : 2);
  }

  String _clock(RecentEntry r) {
    final t = DateTime.fromMillisecondsSinceEpoch(r.ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return _dayOf(r) < 2 ? '${two(t.hour)}.${two(t.minute)}' : '${two(t.day)}.${two(t.month)}';
  }

  Widget _title(String t, List<Widget> actions) => Row(
        children: [
          Expanded(child: Text(t, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppTheme.text(context)))),
          ...actions,
        ],
      );

  Widget _hero(RecentEntry r) {
    final p = _ext(r.name) == 'pdf' ? _page : null;
    return GestureDetector(
      onTap: () => _openRecent(r),
      onLongPressStart: (d) => _holdMenu(r, d.globalPosition),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Ds.panel(context), borderRadius: BorderRadius.circular(18)),
        child: Row(
          children: [
            SizedBox(width: 92, height: 120, child: FittedBox(child: DocCover(file: File(r.path), name: r.name))),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Kaldığın yerden', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.accent(context))),
                  const SizedBox(height: 6),
                  Text(dsTitleOf(r.name), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
                  const SizedBox(height: 6),
                  Text(p != null ? 'Sayfa ${p[0]} / ${p[1]}' : '${_kind(r.name)} · ${fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms))}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.sub(context))),
                  if (p != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: (p[0] / p[1]).clamp(0.0, 1.0).toDouble(),
                        minHeight: 6,
                        backgroundColor: Ds.hair(context),
                        color: AppTheme.accent(context),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                    decoration: BoxDecoration(color: AppTheme.blue, borderRadius: BorderRadius.circular(18)),
                    child: const Text('Devam et', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _favRow() => SizedBox(
        height: 108,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _favs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemBuilder: (_, i) {
            final r = _favs[i];
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openRecent(r),
              child: SizedBox(
                width: 76,
                child: Column(
                  children: [
                    SizedBox(width: 76, height: 78, child: FittedBox(child: DocCover(file: File(r.path), name: r.name))),
                    const SizedBox(height: 6),
                    Text(dsTitleOf(r.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                  ],
                ),
              ),
            );
          },
        ),
      );

  Widget _cell(RecentEntry r) {
    final kind = _isNb(r.name) ? '' : ' · ${_kind(r.name)}';
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRecent(r),
      onLongPressStart: (d) => _holdMenu(r, d.globalPosition),
      child: DocTile(file: File(r.path), name: r.name, details: '$ago$kind'),
    );
  }

  Widget _row(RecentEntry r) {
    return InkWell(
      onTap: () => _openRecent(r),
      child: SizedBox(
        height: 66,
        child: Row(
          children: [
            SizedBox(width: 46, height: 54, child: FittedBox(child: DocCover(file: File(r.path), name: r.name))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dsTitleOf(r.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.text(context))),
                  Text('${_clock(r)} · ${_kind(r.name)}', maxLines: 1, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.sub(context))),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context), size: 20),
              onSelected: (v) => _recentAction(v, r),
              itemBuilder: (_) => _recentItems,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _listRows(List<RecentEntry> items) {
    const names = ['Bugün', 'Dün', 'Daha önce'];
    final out = <Widget>[];
    var last = -1;
    for (final r in items) {
      final d = _dayOf(r);
      if (d != last) {
        last = d;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 2),
          child: Text(names[d], style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppTheme.sub(context))),
        ));
      }
      out.add(_row(r));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final rest = _recent.length > 1 ? _recent.sublist(1, _recent.length > 13 ? 13 : _recent.length) : <RecentEntry>[];
    return ColoredBox(
      color: Ds.surface(context),
      child: Column(
        children: [
          DsHeader(children: [DsSearch(hint: 'Belge veya klasör ara', onTap: widget.onFiles)]),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadRecent,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
                children: [
                  if (_recent.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context)))),
                    )
                  else
                    _hero(_recent.first),
                  if (_favs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _title('Favoriler', [
                      TextButton(
                        onPressed: () {
                          FilesScreen.showFavorites();
                          widget.onFiles();
                        },
                        child: const Text('Tümü'),
                      ),
                    ]),
                    _favRow(),
                  ],
                  if (rest.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _title('Son açılanlar', [
                      IconButton(
                        tooltip: _list ? 'Izgara görünümü' : 'Liste görünümü',
                        icon: Icon(_list ? Icons.grid_view_rounded : Icons.view_list_rounded, color: AppTheme.text(context)),
                        onPressed: _toggleView,
                      ),
                      TextButton(onPressed: _showRecentAll, child: const Text('Tümü')),
                    ]),
                    const SizedBox(height: 6),
                    if (_list)
                      ..._listRows(rest)
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: dsDocGrid,
                        itemCount: rest.length,
                        itemBuilder: (_, i) => _cell(rest[i]),
                      ),
                  ],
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
      final b = File(r.path).lengthSync();
      sz = b < 1024 * 1024 ? '${(b / 1024).toStringAsFixed(0)} KB' : '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
    } catch (_) {}
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return sz.isEmpty ? ago : '$ago  •  $sz';
  }
}
