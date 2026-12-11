import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';

// Hızlı İşlemler seçimlerini saklar (Ana Sayfa ve Araçlar ayrı anahtarlarla).
class QuickStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/quick_actions.json');
  }

  static Future<Map<String, dynamic>> _all() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      final data = jsonDecode(await f.readAsString());
      return data is Map<String, dynamic> ? data : {};
    } catch (_) {
      return {};
    }
  }

  static Future<List<String>?> load(String key) async {
    final m = await _all();
    final v = m[key];
    if (v is List) return v.whereType<String>().toList();
    return null;
  }

  static Future<void> save(String key, List<String> ids) async {
    try {
      final m = await _all();
      m[key] = ids;
      await (await _file()).writeAsString(jsonEncode(m));
    } catch (_) {}
  }
}

typedef QuickOption = (String id, IconData icon, String label);

String _fold(String s) => s
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('̇', '')
    .replaceAll('ç', 'c')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ö', 'o')
    .replaceAll('ü', 'u');

// Alttan açılan seçim listesi (aramalı): seçilen kimliği döndürür.
Future<String?> pickQuick(
  BuildContext context,
  List<QuickOption> options,
  String current,
) {
  var q = '';
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final f = _fold(q.trim());
        final list = f.isEmpty ? options : options.where((o) => _fold(o.$3).contains(f)).toList();
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.75,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('Hızlı işlemi değiştir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.text(ctx))),
                      ),
                      IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: TextField(
                    onChanged: (v) => set(() => q = v),
                    decoration: InputDecoration(
                      hintText: 'Araç ara',
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                      filled: true,
                      fillColor: AppTheme.fill(ctx),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                Expanded(
                  child: list.isEmpty
                      ? Center(child: Text('Sonuç yok.', style: TextStyle(color: AppTheme.sub(ctx))))
                      : ListView(
                          children: [
                            for (final o in list)
                              ListTile(
                                leading: Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(color: AppTheme.accentSoft(ctx), borderRadius: BorderRadius.circular(12)),
                                  child: Icon(o.$2, color: AppTheme.accent(ctx), size: 22),
                                ),
                                title: Text(o.$3, style: const TextStyle(fontWeight: FontWeight.w600)),
                                trailing: o.$1 == current ? Icon(Icons.check_circle_rounded, color: AppTheme.accent(ctx)) : null,
                                onTap: () => Navigator.pop(ctx, o.$1),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
