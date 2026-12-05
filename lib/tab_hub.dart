import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

class _Tab {
  final File file;
  final String title;
  _Tab(this.file, this.title);
}

// Sekmeler: ayni anda birden cok PDF acik tutup aralarinda gecis.
class TabHub {
  static final List<_Tab> _tabs = [];
  static bool switching = false;

  static void register(File f, String title) {
    switching = false;
    if (_tabs.indexWhere((t) => t.file.path == f.path) < 0) {
      _tabs.add(_Tab(f, title));
      if (_tabs.length > 6) _tabs.removeAt(0);
    }
  }

  static void unregister(File f) {
    if (switching) return;
    _tabs.removeWhere((t) => t.file.path == f.path);
  }

  static void _open(BuildContext context, File f, String title) {
    switching = true;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => ProPdfViewerScreen(title: title, sourceFile: f, displayFile: f)),
    );
  }

  static Future<void> show(BuildContext context, File current, String title) async {
    final dir = await PdfService.getSavedPdfsDir();
    final lib = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.toLowerCase().endsWith('.pdf')) lib.add(e);
    }
    lib.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.65,
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                const Text('Açık sekmeler', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final t in List<_Tab>.of(_tabs))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    selected: t.file.path == current.path,
                    leading: const Icon(Icons.tab),
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: t.file.path == current.path
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => set(() => _tabs.remove(t)),
                          ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (t.file.path != current.path) _open(context, t.file, t.title);
                    },
                  ),
                const Divider(),
                const Text('Yeni sekmede aç (kütüphane)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                for (final f in lib.take(30))
                  if (f.path != current.path)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.picture_as_pdf_outlined),
                      title: Text(f.uri.pathSegments.last, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onTap: () {
                        Navigator.pop(ctx);
                        _open(context, f, f.uri.pathSegments.last);
                      },
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
