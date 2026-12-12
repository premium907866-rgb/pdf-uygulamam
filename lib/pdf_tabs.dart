import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'recent_store.dart' show RecentStore;

// Açık PDF sekmeleri (Chrome gibi). Uygulama açık kaldığı sürece bellekte tutulur.
class TabEntry {
  final String path;
  final String title;
  const TabEntry(this.path, this.title);
}

class PdfTabs {
  static final ValueNotifier<List<TabEntry>> tabs = ValueNotifier<List<TabEntry>>([]);

  static String clean(String t) => t.toLowerCase().endsWith('.pdf') ? t.substring(0, t.length - 4) : t;

  // Yapı aşamasında değil, kare sonrasında güncellenir (dinleyiciler güvenle yeniden çizilir).
  static void register(String path, String title) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (tabs.value.any((e) => e.path == path)) return;
      tabs.value = [...tabs.value, TabEntry(path, clean(title))];
    });
  }

  static void remove(String path) {
    tabs.value = tabs.value.where((e) => e.path != path).toList();
  }

  static void removeLater(String path) {
    WidgetsBinding.instance.addPostFrameCallback((_) => remove(path));
  }

  // 2 veya daha fazla sekme varken üst çubuk; yoksa null (görünüm değişmez).
  static PreferredSizeWidget? bar(
    BuildContext context,
    String current,
    ValueChanged<TabEntry> onSwitch,
    ValueChanged<TabEntry> onClose,
    VoidCallback onAdd,
  ) {
    final list = tabs.value;
    if (list.length < 2) return null;
    final top = MediaQuery.of(context).padding.top;
    return PreferredSize(
      preferredSize: Size.fromHeight(top + 46),
      child: Container(
        padding: EdgeInsets.only(top: top),
        color: const Color(0xFF1A2347),
        child: SizedBox(
          height: 46,
          child: Row(
            children: [
              Expanded(
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(6, 6, 0, 0),
                  children: [
                    for (final t in list) _chip(t, t.path == current, onSwitch, onClose),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_rounded, color: Colors.white),
                tooltip: 'Yeni sekme',
                onPressed: onAdd,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _chip(TabEntry t, bool on, ValueChanged<TabEntry> onSwitch, ValueChanged<TabEntry> onClose) {
    return GestureDetector(
      onTap: () => onSwitch(t),
      child: Container(
        width: 150,
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.only(left: 12, right: 2),
        decoration: BoxDecoration(
          color: on ? const Color(0xFF276CEB) : const Color(0xFF2A3560),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onClose(t),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.close_rounded, size: 16, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Cihazdan PDF seçtirir; dosya kütüphaneye alınıp sekme girdisi döner.
  static Future<TabEntry?> _pickDevice() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      final dir = await getTemporaryDirectory();
      final tmp = File('${dir.path}/tab_${DateTime.now().millisecondsSinceEpoch}.pdf');
      await tmp.writeAsBytes(bytes, flush: true);
      final adopted = await RecentStore.adopt(tmp, picked.name);
      return TabEntry(adopted.path, clean(picked.name));
    } catch (_) {
      return null;
    }
  }

  // Son açılan PDF'lerden (zaten açık olmayan) birini ya da cihazdan bir dosyayı seçtirir.
  static Future<TabEntry?> pickRecent(BuildContext context) async {
    final all = await RecentStore.load();
    final open = tabs.value.map((e) => e.path).toSet();
    final list = all.where((e) => !open.contains(e.path) && e.path.toLowerCase().endsWith('.pdf')).toList();
    if (!context.mounted) return null;
    return showModalBottomSheet<TabEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Yeni sekmede aç', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                ],
              ),
            ),
            ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: AppTheme.accentSoft(ctx), borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.folder_open_rounded, color: AppTheme.accent(ctx), size: 22),
              ),
              title: const Text('Cihazdan dosya seç', style: TextStyle(fontWeight: FontWeight.w700)),
              onTap: () async {
                final r = await _pickDevice();
                if (ctx.mounted) Navigator.pop(ctx, r);
              },
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text('Son açılan başka PDF yok.', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.sub(ctx))))
                  : ListView(
                      children: [
                        for (final e in list)
                          ListTile(
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(color: AppTheme.accentSoft(ctx), borderRadius: BorderRadius.circular(12)),
                              child: Icon(Icons.picture_as_pdf_rounded, color: AppTheme.accent(ctx), size: 22),
                            ),
                            title: Text(clean(e.name), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                            onTap: () => Navigator.pop(ctx, TabEntry(e.path, clean(e.name))),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static File fileOf(TabEntry t) => File(t.path);
}
