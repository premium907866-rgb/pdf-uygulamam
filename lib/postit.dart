import 'resume_store.dart';
import 'page_copy.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Gercek dijital post-it: sayfa uzerinde canli durur, tasinir, boyutlanir, doner;
// parmak/kalem ile uzerine el yazisi; kalici (dosya basina kaydedilir).

class PostItHub {
  // Post-it'e dokunuldugunda okuyucunun "tek dokunus = tam ekran" davranisini susturur.
  static bool busy = false;
  static int total = 99999;
}

const List<Color> kPaper = [
  Color(0xFFFFE86B), // sari
  Color(0xFFFFF1D0), // krem
  Color(0xFFFFC1D5), // pembe
  Color(0xFFB7E0FF), // mavi
  Color(0xFFC4EFBE), // yesil
  Color(0xFFDAC6FF), // mor
];
const List<String> kPaperNames = ['Sarı', 'Krem', 'Pembe', 'Mavi', 'Yeşil', 'Mor'];

class PStroke {
  final int color;
  final double w; // kalinlik / not kenari
  final int kind; // 0 kalem, 1 kursun, 2 fosforlu
  final List<Offset> pts; // 0..1
  PStroke(this.color, this.w, this.kind, this.pts);

  Map<String, dynamic> toJson() => {
        'c': color,
        'w': w,
        'k': kind,
        'p': pts.expand((p) => [p.dx, p.dy]).toList(),
      };

  static PStroke? fromJson(Object? o) {
    if (o is! Map) return null;
    final p = o['p'];
    if (p is! List) return null;
    final pts = <Offset>[];
    for (var i = 0; i + 1 < p.length; i += 2) {
      pts.add(Offset((p[i] as num).toDouble(), (p[i + 1] as num).toDouble()));
    }
    return PStroke(
      (o['c'] as num?)?.toInt() ?? 0xFF1B1B1B,
      (o['w'] as num?)?.toDouble() ?? 0.012,
      (o['k'] as num?)?.toInt() ?? 0,
      pts,
    );
  }
}

class PNote {
  String id;
  int page; // 1'den baslar
  double fx; // sol / sayfa genisligi
  double fy; // ust / sayfa yuksekligi
  double s; // kenar / sayfa genisligi
  double rot;
  int ci;
  String text;
  bool locked;
  int? color; // paletten secilen ozel kagit rengi
  List<PStroke> strokes;
  int? src; // alintinin alindigi sayfa

  Color get paper => color != null ? Color(color!) : kPaper[ci];
  Color get textColor => paper.computeLuminance() < 0.3 ? Colors.white : const Color(0xFF2B2B2B);

  PNote({
    required this.id,
    required this.page,
    required this.fx,
    required this.fy,
    required this.s,
    this.rot = 0,
    this.ci = 0,
    this.text = '',
    this.locked = false,
    this.color,
    List<PStroke>? strokes,
    this.src,
  }) : strokes = strokes ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'page': page,
        'fx': fx,
        'fy': fy,
        's': s,
        'rot': rot,
        'ci': ci,
        'text': text,
        'locked': locked,
        'color': color,
        'strokes': strokes.map((e) => e.toJson()).toList(),
        'src': src,
      };

  static PNote? fromJson(Object? o) {
    if (o is! Map) return null;
    final sl = <PStroke>[];
    final raw = o['strokes'];
    if (raw is List) {
      for (final e in raw) {
        final s = PStroke.fromJson(e);
        if (s != null) sl.add(s);
      }
    }
    return PNote(
      id: '${o['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      page: (o['page'] as num?)?.toInt() ?? 1,
      fx: (o['fx'] as num?)?.toDouble() ?? 0.3,
      fy: (o['fy'] as num?)?.toDouble() ?? 0.3,
      s: (o['s'] as num?)?.toDouble() ?? 0.4,
      rot: (o['rot'] as num?)?.toDouble() ?? 0,
      ci: (((o['ci'] as num?)?.toInt() ?? 0)).clamp(0, kPaper.length - 1).toInt(),
      text: '${o['text'] ?? ''}',
      locked: o['locked'] == true,
      color: (o['color'] as num?)?.toInt(),
      strokes: sl,
      src: (o['src'] as num?)?.toInt(),
    );
  }
}

// Ad degisince post-it'ler ve kaydedilmemis taslak yeni dosyaya tasinir.
Future<void> movePostIts(String oldPath, String newPath) async {
  if (oldPath == newPath) return;
  try {
    await ResumeStore.move(oldPath, newPath);
  } catch (_) {}
  try {
    // Favori isareti de yeni ada tasinir.
    final d = await getApplicationDocumentsDirectory();
    final f = File('${d.path}/favorites.json');
    if (await f.exists()) {
      final data = jsonDecode(await f.readAsString());
      if (data is List && data.contains(oldPath)) {
        await f.writeAsString(jsonEncode([for (final e in data) e == oldPath ? newPath : e]));
      }
    }
  } catch (_) {}
  try {
    final d = await getApplicationDocumentsDirectory();
    String h(String p) => p.hashCode.toUnsigned(32).toRadixString(16);
    final f = File('${d.path}/postits/${h(oldPath)}.json');
    if (await f.exists()) await f.rename('${d.path}/postits/${h(newPath)}.json');
  } catch (_) {}
  try {
    final draft = File('$oldPath.draft.json');
    if (await draft.exists()) await draft.rename('$newPath.draft.json');
  } catch (_) {}
}

// Cogaltilan dosya post-it'lerini, yer imlerini ve taslagini da alir.
Future<void> copyPostIts(String from, String to) async {
  try {
    await ResumeStore.copy(from, to);
  } catch (_) {}
  try {
    final d = await getApplicationDocumentsDirectory();
    String h(String p) => p.hashCode.toUnsigned(32).toRadixString(16);
    final f = File('${d.path}/postits/${h(from)}.json');
    final t = File('${d.path}/postits/${h(to)}.json');
    if (await f.exists()) {
      await f.copy(t.path);
    } else if (await t.exists()) {
      await t.delete(); // ayni adli eski dosyadan kalan
    }
  } catch (_) {}
  try {
    final draft = File('$from.draft.json');
    if (await draft.exists()) await draft.copy('$to.draft.json');
  } catch (_) {}
}

class PostItController extends ChangeNotifier {
  final String path;
  PostItController(this.path);

  final List<PNote> notes = [];
  Timer? _t;
  bool _dead = false;

  Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    final dir = Directory('${d.path}/postits');
    if (!await dir.exists()) await dir.create(recursive: true);
    final h = path.hashCode.toUnsigned(32).toRadixString(16);
    return File('${dir.path}/$h.json');
  }

  Future<void> load() async {
    try {
      final f = await _file();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString());
        if (data is List) {
          notes.clear();
          for (final o in data) {
            final n = PNote.fromJson(o);
            if (n != null) notes.add(n);
          }
        }
      }
    } catch (_) {}
    if (!_dead) notifyListeners();
  }

  Future<void> _writeNow() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(notes.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  List<PNote> forPage(int p) => notes.where((n) => n.page == p).toList();

  void changed() {
    if (_dead) return;
    notifyListeners();
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 400), _writeNow);
  }

  void add(PNote n) {
    notes.add(n);
    changed();
  }

  void remove(PNote n) {
    notes.remove(n);
    changed();
  }

  void clearAll() {
    notes.clear();
    changed();
  }

  @override
  void dispose() {
    _dead = true;
    _t?.cancel();
    _writeNow();
    super.dispose();
  }
}

// ---------------- Cizim ----------------

class _PaperPainter extends CustomPainter {
  final Color base;
  _PaperPainter(this.base);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final f = w * 0.16;
    final body = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - f)
      ..lineTo(w - f, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawShadow(body, Colors.black, 4, true);
    final hsl = HSLColor.fromColor(base);
    final light = hsl.withLightness((hsl.lightness + 0.05).clamp(0.0, 1.0).toDouble()).toColor();
    final dark = hsl.withLightness((hsl.lightness - 0.07).clamp(0.0, 1.0).toDouble()).toColor();
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, base, dark],
        ).createShader(Offset.zero & size),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, h * 0.09),
      Paint()..color = Colors.black.withValues(alpha: 0.06),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, h * 0.09, w, 1.2),
      Paint()..color = Colors.black.withValues(alpha: 0.05),
    );
    canvas.restore();
    final fold = Path()
      ..moveTo(w - f, h)
      ..lineTo(w, h - f)
      ..lineTo(w - f, h - f)
      ..close();
    canvas.drawShadow(fold, Colors.black, 2, false);
    canvas.drawPath(
      fold,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [dark, Color.lerp(dark, Colors.black, 0.2) ?? dark],
        ).createShader(Rect.fromLTWH(w - f, h - f, f, f)),
    );
  }

  @override
  bool shouldRepaint(covariant _PaperPainter old) => old.base != base;
}

class _InkPainter extends CustomPainter {
  final List<PStroke> strokes;
  final PStroke? Function()? live;
  _InkPainter(this.strokes, this.live, {Listenable? repaint}) : super(repaint: repaint);

  void _draw(Canvas canvas, double side, PStroke s) {
    if (s.pts.isEmpty) return;
    final k = s.kind;
    final paint = Paint()
      ..color = Color(s.color).withValues(alpha: k == 2 ? 0.35 : (k == 1 ? 0.78 : 1.0))
      ..style = PaintingStyle.stroke
      ..strokeCap = k == 2 ? StrokeCap.square : StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = s.w * side * (k == 2 ? 3.0 : (k == 1 ? 0.75 : 1.0))
      ..isAntiAlias = true;
    Offset sc(Offset p) => Offset(p.dx * side, p.dy * side);
    if (s.pts.length == 1) {
      canvas.drawCircle(sc(s.pts.first), paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(sc(s.pts.first).dx, sc(s.pts.first).dy);
    for (var i = 1; i < s.pts.length - 1; i++) {
      final a = sc(s.pts[i]);
      final b = sc(s.pts[i + 1]);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      path.quadraticBezierTo(a.dx, a.dy, mid.dx, mid.dy);
    }
    final last = sc(s.pts.last);
    path.lineTo(last.dx, last.dy);
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width;
    for (final s in strokes) {
      _draw(canvas, side, s);
    }
    final l = live?.call();
    if (l != null) _draw(canvas, side, l);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

// ---------------- Sayfa uzerindeki katman ----------------

class PostItLayer extends StatelessWidget {
  final PostItController controller;
  final int page;
  final Size pageSize;
  final double Function() zoom;
  final int total;
  final VoidCallback? onFix;
  final void Function(int page)? onGo;

  const PostItLayer({
    super.key,
    required this.controller,
    required this.page,
    required this.pageSize,
    required this.zoom,
    this.total = 99999,
    this.onFix,
    this.onGo,
  });

  @override
  Widget build(BuildContext context) {
    PostItHub.total = total;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final list = controller.forPage(page);
        if (list.isEmpty) return const SizedBox.shrink();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final n in list)
              _NoteView(
                key: ValueKey(n.id),
                c: controller,
                n: n,
                pageSize: pageSize,
                zoom: zoom,
                total: total,
                onFix: onFix,
                onGo: onGo,
              ),
          ],
        );
      },
    );
  }
}

class _NoteView extends StatefulWidget {
  final PostItController c;
  final PNote n;
  final Size pageSize;
  final double Function() zoom;
  final int total;
  final VoidCallback? onFix;
  final void Function(int page)? onGo;

  const _NoteView({
    super.key,
    required this.c,
    required this.n,
    required this.pageSize,
    required this.zoom,
    required this.total,
    this.onFix,
    this.onGo,
  });

  @override
  State<_NoteView> createState() => _NoteViewState();
}

class _NoteViewState extends State<_NoteView> {
  final Map<int, Offset> _pp = {};
  int _hp = -1; // koseden boyutlandiran parmak
  double _s0 = 0.4;
  double _r0 = 0;
  double _d0 = 1;
  double _a0 = 0;

  PNote get n => widget.n;

  void _start2() {
    final l = _pp.values.take(2).toList();
    _d0 = math.max((l[0] - l[1]).distance, 1.0);
    _a0 = (l[1] - l[0]).direction;
    _s0 = n.s;
    _r0 = n.rot;
  }

  void _down(PointerDownEvent e) {
    PostItHub.busy = true;
    if (e.pointer == _hp) return;
    _pp[e.pointer] = e.position;
    if (_pp.length == 2) _start2();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer == _hp || n.locked) return;
    if (!_pp.containsKey(e.pointer)) return;
    _pp[e.pointer] = e.position;
    final w = widget.pageSize.width;
    final h = widget.pageSize.height;
    if (_pp.length == 1) {
      n.fx += e.delta.dx / w;
      n.fy += e.delta.dy / h;
    } else {
      final l = _pp.values.take(2).toList();
      final d = (l[0] - l[1]).distance;
      final old = n.s;
      n.s = (_s0 * d / _d0).clamp(0.1, 0.9).toDouble();
      var da = (l[1] - l[0]).direction - _a0;
      while (da > math.pi) {
        da -= 2 * math.pi;
      }
      while (da < -math.pi) {
        da += 2 * math.pi;
      }
      n.rot = _r0 + da;
      n.fx -= (n.s - old) / 2;
      n.fy -= (n.s - old) * w / h / 2;
      n.fx += e.delta.dx / 2 / w;
      n.fy += e.delta.dy / 2 / h;
    }
    widget.c.changed();
  }

  void _up(PointerEvent e) {
    if (e.pointer == _hp) _hp = -1;
    _pp.remove(e.pointer);
    if (_pp.isEmpty && _hp < 0) {
      if (!n.locked) {
        final pw = widget.pageSize.width;
        final ph = widget.pageSize.height;
        final cy = n.fy + n.s * pw / ph / 2;
        if (cy > 1.0 && n.page < widget.total) {
          n.page += 1;
          n.fy = 0.04;
          widget.c.changed();
        } else if (cy < 0.0 && n.page > 1) {
          n.page -= 1;
          n.fy = 0.96 - n.s * pw / ph;
          widget.c.changed();
        }
      }
      Future.microtask(() {
        PostItHub.busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.pageSize.width;
    final h = widget.pageSize.height;
    final side = n.s * w;
    final hs = (side * 0.16).clamp(18.0, 60.0).toDouble();
    return Positioned(
      left: n.fx * w,
      top: n.fy * h,
      width: side,
      height: side,
      child: Transform.rotate(
        angle: n.rot,
        child: Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) {},
            onScaleUpdate: (_) {},
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _PaperPainter(n.paper)),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side * 0.07, side * 0.12, side * 0.07, side * 0.08),
                    child: ClipRect(
                      child: Text(
                        n.text,
                        style: TextStyle(
                          fontSize: side * (n.src == null ? 0.085 : 0.062),
                          height: 1.2,
                          color: n.textColor,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _InkPainter(n.strokes, null)),
                  ),
                ),
                if (n.src != null)
                  Positioned(
                    left: side * 0.04,
                    bottom: side * 0.03,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.onGo?.call(n.src!);
                      },
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: side * 0.04, vertical: side * 0.015),
                        decoration: BoxDecoration(
                          color: n.textColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(side * 0.1),
                        ),
                        child: Text('\u21a9 s. ${n.src}', style: TextStyle(fontSize: side * 0.07, color: n.textColor)),
                      ),
                    ),
                  ),
                if (n.locked)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        n.locked = false;
                        widget.c.changed();
                      },
                      child: Padding(
                        padding: EdgeInsets.all(side * 0.04),
                        child: Icon(Icons.lock, size: side * 0.1, color: n.textColor.withValues(alpha: 0.55)),
                      ),
                    ),
                  ),
                if (!n.locked)
                  Positioned(
                    top: side * 0.02,
                    left: side * 0.02,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        widget.c.remove(n);
                      },
                      child: Container(
                        width: hs * 1.15,
                        height: hs * 1.15,
                        decoration: const BoxDecoration(color: Color(0xFFD32F2F), shape: BoxShape.circle),
                        child: Icon(Icons.close_rounded, size: hs * 0.8, color: Colors.white),
                      ),
                    ),
                  ),
                if (!n.locked)
                  Positioned(
                    top: side * 0.02,
                    right: side * 0.02,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        n.locked = true;
                        widget.c.changed();
                        widget.onFix?.call();
                      },
                      child: Container(
                        width: hs * 1.15,
                        height: hs * 1.15,
                        decoration: const BoxDecoration(color: Color(0xFF2E7D32), shape: BoxShape.circle),
                        child: Icon(Icons.check_rounded, size: hs * 0.8, color: Colors.white),
                      ),
                    ),
                  ),
                if (!n.locked)
                  Positioned(
                    right: -hs * 0.25,
                    bottom: -hs * 0.25,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        _hp = e.pointer;
                        PostItHub.busy = true;
                      },
                      onPointerMove: (e) {
                        if (e.pointer != _hp) return;
                        final dd = (e.delta.dx + e.delta.dy) / 2 / w;
                        n.s = (n.s + dd).clamp(0.1, 0.9).toDouble();
                        widget.c.changed();
                      },
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: Container(
                        width: hs,
                        height: hs,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black26),
                        ),
                        child: Icon(Icons.open_in_full, size: hs * 0.55, color: Colors.black54),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Disaridan kullanilan islemler ----------------

class PostItUi {
  // Tum post-it'leri PDF sayfalarina kalici olarak isler (baska uygulamalarda da gorunur).
  static Future<Uint8List?> burn(File file, PostItController c, {List<PNote>? done}) async {
    if (c.notes.isEmpty) return null;
    final bytes = await file.readAsBytes();
    Uint8List? fb;
    try {
      final d = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      fb = d.buffer.asUint8List();
    } catch (_) {}
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      for (final n in c.notes) {
        try {
          final idx = n.page - 1;
          if (idx < 0 || idx >= doc.pages.count) continue;
          final pg = doc.pages[idx];
          final rot = pg.rotation.index;
          final view = rot.isOdd ? Size(pg.size.height, pg.size.width) : pg.size;
          final pw = view.width;
          final ph = view.height;
          final side = n.s * pw;
          final cx = n.fx * pw + side / 2;
          final cy = n.fy * ph + side / 2;
          final half = side / 2;
          final f = side * 0.16;
          final dynamic g = pg.graphics;
          g.save();
          uprightGraphics(pg.graphics, pg.size, rot);
          g.translateTransform(cx, cy);
          g.rotateTransform(n.rot * 180 / math.pi);
          g.save();
          g.setTransparency(0.2);
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
            bounds: Rect.fromLTWH(-half + 3, -half + 3, side, side),
          );
          g.restore();
          final col = n.paper;
          final r = (col.r * 255).round();
          final gg = (col.g * 255).round();
          final b = (col.b * 255).round();
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(r, gg, b)),
            pen: sf.PdfPen(sf.PdfColor(170, 170, 170), width: 0.4),
            bounds: Rect.fromLTWH(-half, -half, side, side),
          );
          try {
            g.drawPolygon(
              [Offset(half - f, half), Offset(half, half - f), Offset(half - f, half - f)],
              brush: sf.PdfSolidBrush(sf.PdfColor((r * 0.85).round(), (gg * 0.85).round(), (b * 0.85).round())),
            );
          } catch (_) {}
          if (n.text.trim().isNotEmpty) {
            final fs = side * (n.src == null ? 0.085 : 0.062);
            final dynamic font = (fb != null && fb.isNotEmpty)
                ? sf.PdfTrueTypeFont(fb, fs)
                : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fs);
            g.drawString(
              n.text,
              font,
              brush: sf.PdfSolidBrush(n.paper.computeLuminance() < 0.3 ? sf.PdfColor(255, 255, 255) : sf.PdfColor(43, 43, 43)),
              bounds: Rect.fromLTWH(-half + side * 0.07, -half + side * 0.12, side * 0.86, side * 0.8),
            );
          }
          for (final s in n.strokes) {
            if (s.pts.length < 2) continue;
            final k = s.kind;
            final c0 = Color(s.color);
            final dynamic pen = sf.PdfPen(
              sf.PdfColor((c0.r * 255).round(), (c0.g * 255).round(), (c0.b * 255).round()),
              width: s.w * side * (k == 2 ? 3.0 : (k == 1 ? 0.75 : 1.0)),
            );
            try {
              pen.lineCap = sf.PdfLineCap.round;
            } catch (_) {}
            g.save();
            if (k == 2) g.setTransparency(0.35);
            if (k == 1) g.setTransparency(0.78);
            for (var i = 1; i < s.pts.length; i++) {
              g.drawLine(
                pen,
                Offset(-half + s.pts[i - 1].dx * side, -half + s.pts[i - 1].dy * side),
                Offset(-half + s.pts[i].dx * side, -half + s.pts[i].dy * side),
              );
            }
            g.restore();
          }
          g.restore();
          done?.add(n);
        } catch (_) {}
      }
      return Uint8List.fromList(await doc.save());
    } finally {
      doc.dispose();
    }
  }
}
