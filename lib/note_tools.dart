// Defter araclari: el yazisini duzlestirme acisi ve tablo resmi (big_viewer kullanir).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Yaziyi yatay yapacak dondurme acisi (radyan). Zaten duzse 0.
/// Her aci icin noktalar yatay seritlere dagitilir; satirlar duzken yigilma en yuksek olur.
double straightenAngle(List<Offset> pts) {
  if (pts.length < 8) return 0;
  double score(double a) {
    final sn = math.sin(a);
    final cs = math.cos(a);
    final bins = <int, int>{};
    for (final p in pts) {
      final k = ((p.dx * sn + p.dy * cs) / 3).floor();
      bins[k] = (bins[k] ?? 0) + 1;
    }
    var sum = 0.0;
    for (final n in bins.values) {
      sum += n * n;
    }
    return sum;
  }

  var best = 0.0;
  var bestScore = score(0);
  // Yarim derecelik adimlarla +-20 derece; esitlikte sifira yakin olan kalir.
  for (var i = 1; i <= 40; i++) {
    for (final a in [i * math.pi / 360, -i * math.pi / 360]) {
      final s = score(a);
      if (s > bestScore) {
        bestScore = s;
        best = a;
      }
    }
  }
  return best;
}

/// Seffaf zeminli bos tablo (PNG). ar = en / boy.
Future<({Uint8List png, double ar})?> tablePng(int rows, int cols) async {
  const w = 1600.0;
  const rowH = 100.0;
  const line = 3.0;
  final h = rows * rowH;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec);
  final pen = Paint()
    ..color = const Color(0xFF3A3F4B)
    ..strokeWidth = line;
  for (var r = 0; r <= rows; r++) {
    final y = (r * rowH).clamp(line / 2, h - line / 2).toDouble();
    canvas.drawLine(Offset(0, y), Offset(w, y), pen);
  }
  for (var c = 0; c <= cols; c++) {
    final x = (c * w / cols).clamp(line / 2, w - line / 2).toDouble();
    canvas.drawLine(Offset(x, 0), Offset(x, h), pen);
  }
  final picture = rec.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (data == null) return null;
  return (png: data.buffer.asUint8List(), ar: w / h);
}

/// Satir ve sutun sayisini sorar.
Future<({int rows, int cols})?> askTableSize(BuildContext context) {
  var rows = 4;
  var cols = 3;
  return showDialog<({int rows, int cols})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        Widget step(String label, int v, int max, ValueChanged<int> put) => Row(children: [
              Expanded(child: Text(label)),
              IconButton(icon: const Icon(Icons.remove), onPressed: v > 1 ? () => setS(() => put(v - 1)) : null),
              SizedBox(width: 28, child: Text('$v', textAlign: TextAlign.center)),
              IconButton(icon: const Icon(Icons.add), onPressed: v < max ? () => setS(() => put(v + 1)) : null),
            ]);
        return AlertDialog(
          title: const Text('Tablo ekle'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            step('Satır', rows, 20, (v) => rows = v),
            step('Sütun', cols, 8, (v) => cols = v),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, (rows: rows, cols: cols)), child: const Text('Ekle')),
          ],
        );
      },
    ),
  );
}
