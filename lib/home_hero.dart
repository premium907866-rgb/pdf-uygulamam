import 'dart:io';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'design.dart';
import 'big_viewer.dart' show BigPdfViewerScreen;
import 'open_handler.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'ui_kit.dart' show fmtAgo;

String _ext(String name) => dsExt(name);
bool _isNb(String name) => dsIsNotebook(name);

// Ana sayfa: arama ve son acilanlar rafi.
class HomeDash extends StatefulWidget {
  final VoidCallback onFiles;
  final VoidCallback onDone;
  const HomeDash({super.key, required this.onFiles, required this.onDone});

  @override
  State<HomeDash> createState() => _HomeDashState();
}

class _HomeDashState extends State<HomeDash> {
  List<RecentEntry> _recent = [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    try {
      await RecentStore.syncEdited();
      final r = await RecentStore.load();
      if (mounted) setState(() => _recent = r);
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

  Widget _cell(RecentEntry r) {
    final ext = _ext(r.name);
    final kind = ext == 'pdf' ? (_isNb(r.name) ? '' : ' · PDF') : (ext == 'doc' || ext == 'docx' ? ' · Word' : ' · ${ext.toUpperCase()}');
    final ago = fmtAgo(DateTime.fromMillisecondsSinceEpoch(r.ms));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openRecent(r),
      onLongPressStart: (d) => _holdMenu(r, d.globalPosition),
      child: DocTile(file: File(r.path), name: r.name, details: '$ago$kind'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final recents = _recent.length > 12 ? _recent.sublist(0, 12) : _recent;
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Son açılanlar', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(context)))),
                      TextButton(onPressed: _showRecentAll, child: const Text('Tümü')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (recents.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: Center(child: Text('Henüz dosya açmadın.', style: TextStyle(color: AppTheme.sub(context)))),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: dsDocGrid,
                      itemCount: recents.length,
                      itemBuilder: (_, i) => _cell(recents[i]),
                    ),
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
