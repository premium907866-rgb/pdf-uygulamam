import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

// Favori kalem: arac (0 kalem, 1 fosforlu, 2 cizgi), renk, boyut sirasi, kalinlik carpani.
class FavPen {
  final int tool;
  final int color;
  final int size;
  final double mul;
  const FavPen(this.tool, this.color, this.size, this.mul);

  Map<String, dynamic> toJson() => {'t': tool, 'c': color, 's': size, 'm': mul};

  static FavPen? fromJson(Object? o) {
    if (o is! Map) return null;
    return FavPen(
      ((o['t'] as num?)?.toInt() ?? 0).clamp(0, 2).toInt(),
      (o['c'] as num?)?.toInt() ?? 0xFF1E56D9,
      ((o['s'] as num?)?.toInt() ?? 1).clamp(0, 2).toInt(),
      ((o['m'] as num?)?.toDouble() ?? 1.0).clamp(0.4, 3.0).toDouble(),
    );
  }
}

class FavStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/fav_pens.json');
  }

  static Future<List<FavPen>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final data = jsonDecode(await f.readAsString());
      if (data is! List) return [];
      return [
        for (final o in data)
          if (FavPen.fromJson(o) != null) FavPen.fromJson(o)!,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<FavPen> list) async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(list.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }
}
