import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart' show PdfService;

// Araclarda dosya secerken once uygulamanin kendi kutuphanesi sunulur; istenirse cihaz secicisine gecilir.
// ask(): null = cihazdan sec (sistem secicisine devam), bos liste = vazgecildi, dolu liste = secilen dosyalar.
class LibraryPicker {
  static Future<List<File>?> ask(BuildContext context, {bool multi = false}) async {
    final dir = await PdfService.getSavedPdfsDir();
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.toLowerCase().endsWith('.pdf')) files.add(e);
    }
    files.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    if (files.isEmpty || !context.mounted) return null;
    final sel = <File>[];
    String q = '';
    final res = await showModalBottomSheet<Object>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final shown = files.where((f) => f.uri.pathSegments.last.toLowerCase().contains(q.toLowerCase())).toList();
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SizedBox(
                height: MediaQuery.of(ctx).size.height * 0.7,
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('Dosya seç', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: TextField(
                        decoration: const InputDecoration(hintText: 'Kütüphanede ara…', prefixIcon: Icon(Icons.search), isDense: true),
                        onChanged: (v) => set(() => q = v),
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final f in shown)
                            multi
                                ? CheckboxListTile(
                                    value: sel.contains(f),
                                    title: Text(f.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    onChanged: (v) => set(() {
                                      if (v == true) {
                                        sel.add(f);
                                      } else {
                                        sel.remove(f);
                                      }
                                    }),
                                  )
                                : ListTile(
                                    leading: const Icon(Icons.picture_as_pdf_outlined),
                                    title: Text(f.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    onTap: () => Navigator.pop(ctx, <File>[f]),
                                  ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                      child: Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => Navigator.pop(ctx, 'device'),
                            icon: const Icon(Icons.folder_open),
                            label: const Text('Cihazdan seç'),
                          ),
                          const Spacer(),
                          if (multi)
                            FilledButton(
                              onPressed: sel.isEmpty ? null : () => Navigator.pop(ctx, List<File>.of(sel)),
                              child: Text('Seç (${sel.length})'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (res == null) return <File>[];
    if (res == 'device') return null;
    return res as List<File>;
  }
}
