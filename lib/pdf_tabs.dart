import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'recent_store.dart';

// Acik belgeler (basit sekme mantigi): liste bellekte tutulur, kullanici kapatana kadar kalir.
class OpenDoc {
  final String path;
  final String title;
  const OpenDoc(this.path, this.title);
}

class OpenDocs {
  static final ValueNotifier<List<OpenDoc>> list = ValueNotifier<List<OpenDoc>>([]);

  static String clean(String t) => t.toLowerCase().endsWith('.pdf') ? t.substring(0, t.length - 4) : t;

  // Yapi asamasinda degil, kare sonrasinda eklenir.
  static void register(String path, String title) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (list.value.any((e) => e.path == path)) return;
      list.value = [...list.value, OpenDoc(path, clean(title))];
    });
  }

  static void remove(String path) {
    list.value = list.value.where((e) => e.path != path).toList();
  }

  // Cihazdan PDF sectirir.
  static Future<OpenDoc?> _pickDevice() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
      if (picked == null) return null;
      final path = picked.path;
      File f;
      if (path != null && path.isNotEmpty && await File(path).exists()) {
        f = await RecentStore.adopt(File(path), picked.name);
      } else {
        f = await RecentStore.materialize(picked, (_) {});
      }
      return OpenDoc(f.path, clean(picked.name));
    } catch (_) {
      return null;
    }
  }

  // Acik belgeler listesi. Sonuc: ('go', belge) = o belgeye gec, ('close', belge) = su anki belgeyi kapat.
  static Future<(String, OpenDoc?)?> sheet(BuildContext context, String current, String currentTitle) async {
    final recent = await RecentStore.load();
    if (!context.mounted) return null;
    return showModalBottomSheet<(String, OpenDoc?)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => ValueListenableBuilder<List<OpenDoc>>(
        valueListenable: list,
        builder: (ctx, added, _) {
          final docs = added.any((e) => e.path == current) ? added : [OpenDoc(current, clean(currentTitle)), ...added];
          final open = docs.map((e) => e.path).toSet();
          final more = recent
              .where((e) => !open.contains(e.path) && e.path.toLowerCase().endsWith('.pdf'))
              .take(8)
              .toList();
          Widget head(String t) => Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 4),
                child: Text(t, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.sub(ctx))),
              );
          return SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                    child: Text('Açık belgeler (${docs.length})', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                  ),
                  for (final d in docs)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                      leading: Icon(Icons.picture_as_pdf_rounded, color: AppTheme.accent(ctx)),
                      title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: d.path == current ? FontWeight.w800 : FontWeight.w500)),
                      subtitle: d.path == current ? const Text('Şu an açık') : null,
                      trailing: IconButton(
                        tooltip: 'Kapat',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          if (d.path == current) {
                            Navigator.pop<(String, OpenDoc?)>(ctx, ('close', d));
                          } else {
                            remove(d.path);
                          }
                        },
                      ),
                      onTap: () {
                        if (d.path == current) {
                          Navigator.pop(ctx);
                        } else {
                          Navigator.pop<(String, OpenDoc?)>(ctx, ('go', d));
                        }
                      },
                    ),
                  head('Belge ekle'),
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    leading: Icon(Icons.folder_open_rounded, color: AppTheme.accent(ctx)),
                    title: const Text('Cihazdan seç'),
                    onTap: () async {
                      final r = await _pickDevice();
                      if (r != null && ctx.mounted) Navigator.pop<(String, OpenDoc?)>(ctx, ('go', r));
                    },
                  ),
                  for (final e in more)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                      leading: Icon(Icons.history_rounded, color: AppTheme.sub(ctx)),
                      title: Text(clean(e.name), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () => Navigator.pop<(String, OpenDoc?)>(ctx, ('go', OpenDoc(e.path, clean(e.name)))),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
