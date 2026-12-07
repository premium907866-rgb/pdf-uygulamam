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
// klavye + parmak/kalem ile el yazisi; kalici (dosya basina kaydedilir).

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

const List<int> kInk = [
  0xFF1B1B1B,
  0xFF1E56D9,
  0xFFD32F2F,
  0xFF2E7D32,
  0xFFEF6C00,
  0xFF7B1FA2,
  0xFFFFFFFF,
];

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
  List<PStroke> strokes;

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
    List<PStroke>? strokes,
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
        'strokes': strokes.map((e) => e.toJson()).toList(),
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
      strokes: sl,
    );
  }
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

  PNote copyOf(PNote n) {
    final c = PNote(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      page: n.page,
      fx: n.fx + 0.04,
      fy: n.fy + 0.03,
      s: n.s,
      rot: n.rot,
      ci: n.ci,
      text: n.text,
      locked: false,
      strokes: List<PStroke>.of(n.strokes),
    );
    notes.add(c);
    changed();
    return c;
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
  final void Function(PNote) onEdit;
  final void Function(PNote) onMenu;
  final int total;
  final VoidCallback? onFix;

  const PostItLayer({
    super.key,
    required this.controller,
    required this.page,
    required this.pageSize,
    required this.zoom,
    required this.onEdit,
    required this.onMenu,
    this.total = 99999,
    this.onFix,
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
                onEdit: onEdit,
                onMenu: onMenu,
                total: total,
                onFix: onFix,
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
  final void Function(PNote) onEdit;
  final void Function(PNote) onMenu;
  final int total;
  final VoidCallback? onFix;

  const _NoteView({
    super.key,
    required this.c,
    required this.n,
    required this.pageSize,
    required this.zoom,
    required this.onEdit,
    required this.onMenu,
    required this.total,
    this.onFix,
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

  double _z() {
    final z = widget.zoom();
    return z <= 0 ? 1.0 : z;
  }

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
    final z = _z();
    if (_pp.length == 1) {
      n.fx += e.delta.dx / z / w;
      n.fy += e.delta.dy / z / h;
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
      n.fx += e.delta.dx / 2 / z / w;
      n.fy += e.delta.dy / 2 / z / h;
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
            onTap: () => widget.onEdit(n),
            onLongPress: () => widget.onMenu(n),
            onScaleStart: (_) {},
            onScaleUpdate: (_) {},
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _PaperPainter(kPaper[n.ci])),
                ),
                Positioned.fill(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(side * 0.07, side * 0.12, side * 0.07, side * 0.08),
                    child: ClipRect(
                      child: Text(
                        n.text,
                        style: TextStyle(
                          fontSize: side * 0.085,
                          height: 1.2,
                          color: const Color(0xFF2B2B2B),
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
                if (n.locked)
                  Positioned(
                    top: side * 0.02,
                    right: side * 0.04,
                    child: Icon(Icons.lock, size: side * 0.09, color: Colors.black45),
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
                        final dd = (e.delta.dx + e.delta.dy) / 2 / _z() / w;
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

// ---------------- Duzenleme penceresi (ayni pencerede alt panel) ----------------

class _Snap {
  final String text;
  final List<PStroke> strokes;
  _Snap(this.text, this.strokes);
}

class _Editor extends StatefulWidget {
  final PostItController c;
  final PNote n;
  final bool isNew;
  const _Editor({required this.c, required this.n, required this.isNew});

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final TextEditingController _tc = TextEditingController(text: widget.n.text);
  final FocusNode _fn = FocusNode();
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  final List<_Snap> _hist = [];
  int _hi = -1;
  Timer? _ht;
  int _mode = 1; // 0 klavye, 1 kalem, 2 kursun, 3 fosforlu, 4 silgi
  int _ci = 0;
  double _tw = 4;
  List<Offset>? _cur;
  bool _erased = false;

  @override
  void initState() {
    super.initState();
    _push();
  }

  @override
  void dispose() {
    _ht?.cancel();
    _tc.dispose();
    _fn.dispose();
    _tick.dispose();
    if (widget.isNew && widget.n.text.trim().isEmpty && widget.n.strokes.isEmpty) {
      widget.c.remove(widget.n);
    }
    super.dispose();
  }

  void _push() {
    if (_hi < _hist.length - 1) _hist.removeRange(_hi + 1, _hist.length);
    _hist.add(_Snap(widget.n.text, List<PStroke>.of(widget.n.strokes)));
    _hi = _hist.length - 1;
  }

  void _apply(_Snap s) {
    widget.n.text = s.text;
    _tc.text = s.text;
    widget.n.strokes
      ..clear()
      ..addAll(s.strokes);
    widget.c.changed();
    setState(() {});
  }

  void _undo() {
    if (_hi > 0) {
      _hi--;
      _apply(_hist[_hi]);
    }
  }

  void _redo() {
    if (_hi < _hist.length - 1) {
      _hi++;
      _apply(_hist[_hi]);
    }
  }

  void _clear() {
    widget.n.text = '';
    _tc.text = '';
    widget.n.strokes.clear();
    _push();
    widget.c.changed();
    setState(() {});
  }

  Offset _norm(PointerEvent e, double side) => Offset(
        (e.localPosition.dx / side).clamp(0.0, 1.0).toDouble(),
        (e.localPosition.dy / side).clamp(0.0, 1.0).toDouble(),
      );

  void _erase(Offset p) {
    const r = 0.045;
    final before = widget.n.strokes.length;
    widget.n.strokes.removeWhere(
      (s) => s.pts.any((q) => (q - p).distance < r + s.w / 2),
    );
    if (widget.n.strokes.length != before) {
      _erased = true;
      _tick.value++;
      widget.c.changed();
    }
  }

  void _down(PointerDownEvent e, double side) {
    final p = _norm(e, side);
    if (_mode == 4) {
      _erased = false;
      _erase(p);
      return;
    }
    _cur = [p];
    _tick.value++;
  }

  void _move(PointerMoveEvent e, double side) {
    final p = _norm(e, side);
    if (_mode == 4) {
      _erase(p);
      return;
    }
    final c = _cur;
    if (c == null) return;
    if ((p - c.last).distance < 0.0025) return;
    c.add(p);
    _tick.value++;
  }

  void _up() {
    if (_mode == 4) {
      if (_erased) {
        _push();
        widget.c.changed();
      }
      _erased = false;
      return;
    }
    final c = _cur;
    _cur = null;
    if (c != null && c.isNotEmpty) {
      widget.n.strokes.add(PStroke(kInk[_ci], _tw / 340, _mode == 3 ? 2 : (_mode == 2 ? 1 : 0), c));
      _push();
      widget.c.changed();
      setState(() {});
    }
    _tick.value++;
  }

  PStroke? _live() {
    final c = _cur;
    if (c == null) return null;
    return PStroke(kInk[_ci], _tw / 340, _mode == 3 ? 2 : (_mode == 2 ? 1 : 0), c);
  }

  Widget _dot(Color c, bool sel, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutBack,
        width: sel ? 36 : 30,
        height: sel ? 36 : 30,
        margin: EdgeInsets.only(right: 8, top: sel ? 0 : 3, bottom: sel ? 0 : 3),
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(
            color: sel ? const Color(0xFFB388FF) : Colors.white24,
            width: sel ? 3 : 1,
          ),
        ),
        child: sel
            ? Icon(
                Icons.check_rounded,
                size: 17,
                color: c.computeLuminance() > 0.6 ? Colors.black87 : Colors.white,
              )
            : null,
      ),
    );
  }

  Widget _toolPill(int id, IconData icon, String label) {
    final on = _mode == id;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _mode = id);
        if (id == 0) {
          _fn.requestFocus();
        } else {
          _fn.unfocus();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: on ? const Color(0xFF6D4AFF) : Colors.white10,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: on ? Colors.white : Colors.white70),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: on
                  ? Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.n;
    final mq = MediaQuery.of(context);
    final side = (mq.size.width - 32).clamp(240.0, 360.0).toDouble();
    final inkMode = _mode >= 1 && _mode <= 3;
    return Padding(
      padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  const Text(
                    'Post-it',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Geri al',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: _hi > 0 ? _undo : null,
                  ),
                  IconButton(
                    tooltip: 'Yinele',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.redo_rounded),
                    onPressed: _hi < _hist.length - 1 ? _redo : null,
                  ),
                  IconButton(
                    tooltip: 'Temizle',
                    color: Colors.white,
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_sweep_rounded),
                    onPressed: _clear,
                  ),
                  const SizedBox(width: 4),
                  FilledButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Navigator.pop(context);
                    },
                    child: const Text('Kaydet'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _toolPill(0, Icons.keyboard_rounded, 'Klavye'),
                    _toolPill(1, Icons.edit_rounded, 'Kalem'),
                    _toolPill(2, Icons.create_rounded, 'Kurşun'),
                    _toolPill(3, Icons.highlight_rounded, 'Fosforlu'),
                    _toolPill(4, Icons.cleaning_services_rounded, 'Silgi'),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: inkMode
                    ? Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (var i = 0; i < kInk.length; i++)
                                _dot(Color(kInk[i]), _ci == i, () => setState(() => _ci = i)),
                              SizedBox(
                                width: 150,
                                child: Slider(
                                  value: _tw,
                                  min: 1,
                                  max: 16,
                                  onChanged: (v) => setState(() => _tw = v),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: side,
                height: side,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _PaperPainter(kPaper[n.ci])),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(side * 0.07, side * 0.12, side * 0.07, side * 0.1),
                        child: _mode == 0
                            ? TextField(
                                controller: _tc,
                                focusNode: _fn,
                                maxLines: null,
                                expands: true,
                                textAlignVertical: TextAlignVertical.top,
                                style: TextStyle(
                                  fontSize: side * 0.085,
                                  height: 1.2,
                                  color: const Color(0xFF2B2B2B),
                                ),
                                cursorColor: const Color(0xFF2B2B2B),
                                decoration: const InputDecoration.collapsed(
                                  hintText: 'Notunu yaz…',
                                ),
                                onChanged: (t) {
                                  n.text = t;
                                  widget.c.changed();
                                  _ht?.cancel();
                                  _ht = Timer(const Duration(milliseconds: 700), () {
                                    if (_hist[_hi].text != n.text) _push();
                                    if (mounted) setState(() {});
                                  });
                                },
                              )
                            : IgnorePointer(
                                child: ClipRect(
                                  child: Text(
                                    n.text,
                                    style: TextStyle(
                                      fontSize: side * 0.085,
                                      height: 1.2,
                                      color: const Color(0xFF2B2B2B),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _InkPainter(n.strokes, _live, repaint: _tick),
                        ),
                      ),
                    ),
                    if (_mode != 0)
                      Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (e) => _down(e, side),
                          onPointerMove: (e) => _move(e, side),
                          onPointerUp: (_) => _up(),
                          onPointerCancel: (_) => _up(),
                          child: const SizedBox.expand(),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    const Text('Kâğıt', style: TextStyle(color: Colors.white70)),
                    const SizedBox(width: 10),
                    for (var i = 0; i < kPaper.length; i++)
                      _dot(kPaper[i], n.ci == i, () {
                        n.ci = i;
                        widget.c.changed();
                        setState(() {});
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------- Disaridan kullanilan islemler ----------------

class PostItUi {
  static Future<void> edit(BuildContext context, PostItController c, PNote n, {bool isNew = false}) {
    return showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: const Color(0xFF16102E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _Editor(c: c, n: n, isNew: isNew),
    );
  }

  // Yeni post-it'i bulunulan sayfaya koyar ve ayni pencerede duzenleme panelini acar.
  static Future<void> addNew(BuildContext context, PostItController c, int page) async {
    final k = c.notes.length % 5;
    final n = PNote(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      page: page,
      fx: 0.29 + k * 0.03,
      fy: 0.30 + k * 0.03,
      s: 0.42,
    );
    c.add(n);
    await edit(context, c, n, isNew: true);
  }

  static Future<void> menu(BuildContext context, PostItController c, PNote n) {
    return showModalBottomSheet<void>(
sheetAnimationStyle: const AnimationStyle(curve: Curves.easeOutCubic, reverseCurve: Curves.easeIn, duration: Duration(milliseconds: 340), reverseDuration: Duration(milliseconds: 220)),
      context: context,
      backgroundColor: const Color(0xFF16102E),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined, color: Colors.white),
              title: const Text('Klavyeyle yaz', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                edit(context, c, n);
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const Text('Renk', style: TextStyle(color: Colors.white70)),
                  const SizedBox(width: 12),
                  for (var i = 0; i < kPaper.length; i++)
                    GestureDetector(
                      onTap: () {
                        n.ci = i;
                        c.changed();
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: kPaper[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: n.ci == i ? const Color(0xFFB388FF) : Colors.white24,
                            width: n.ci == i ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_downward_rounded, color: Colors.white),
              title: const Text('Sonraki sayfaya taşı', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                if (n.page < PostItHub.total) {
                  n.page += 1;
                  n.fy = 0.1;
                  c.changed();
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
              title: const Text('Önceki sayfaya taşı', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                if (n.page > 1) {
                  n.page -= 1;
                  n.fy = 0.1;
                  c.changed();
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy, color: Colors.white),
              title: const Text('Kopyala', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                c.copyOf(n);
              },
            ),
            ListTile(
              leading: Icon(n.locked ? Icons.lock_open : Icons.lock_outline, color: Colors.white),
              title: Text(n.locked ? 'Kilidi aç' : 'Kilitle', style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                n.locked = !n.locked;
                c.changed();
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: const Text('Sil', style: TextStyle(color: Colors.redAccent)),
              onTap: () {
                Navigator.pop(ctx);
                c.remove(n);
              },
            ),
          ],
        ),
      ),
    );
  }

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
          final pw = pg.size.width;
          final ph = pg.size.height;
          final side = n.s * pw;
          final cx = n.fx * pw + side / 2;
          final cy = n.fy * ph + side / 2;
          final half = side / 2;
          final f = side * 0.16;
          final dynamic g = pg.graphics;
          g.save();
          g.translateTransform(cx, cy);
          g.rotateTransform(n.rot * 180 / math.pi);
          g.save();
          g.setTransparency(0.2);
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
            bounds: Rect.fromLTWH(-half + 3, -half + 3, side, side),
          );
          g.restore();
          final col = kPaper[n.ci];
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
            final fs = side * 0.085;
            final dynamic font = (fb != null && fb.isNotEmpty)
                ? sf.PdfTrueTypeFont(fb, fs)
                : sf.PdfStandardFont(sf.PdfFontFamily.helvetica, fs);
            g.drawString(
              n.text,
              font,
              brush: sf.PdfSolidBrush(sf.PdfColor(43, 43, 43)),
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
