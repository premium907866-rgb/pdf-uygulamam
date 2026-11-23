import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

// Bu boyuttan buyuk PDF'ler hizli goruntuleyicide acilir (bayt). 0 = hepsi.
const int kBigPdfBytes = 0;
// Hizli goruntuleyiciden Duzenle ile editore gecis ve cizimi PDF'e isleme siniri (bayt).
const int kEditMaxBytes = 80 * 1024 * 1024;

enum _Ink { off, pen, hl }

class _BStroke {
  final List<Offset> pts; // sayfaya gore 0..1
  final Color color; // opak taban renk
  final double widthFrac; // sayfa genisligine oran
  final bool hl;
  _BStroke(this.pts, this.color, this.widthFrac, this.hl);
}

void _paintBStroke(Canvas canvas, Size size, _BStroke s) {
  if (s.pts.isEmpty) return;
  final color = s.hl ? s.color.withValues(alpha: 0.35) : s.color;
  if (s.pts.length == 1) {
    final p = Offset(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = color);
    return;
  }
  final paint = Paint()
    ..color = color
    ..strokeWidth = s.widthFrac * size.width
    ..strokeCap = s.hl ? StrokeCap.butt : StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final path = Path()..moveTo(s.pts[0].dx * size.width, s.pts[0].dy * size.height);
  for (int i = 1; i < s.pts.length; i++) {
    path.lineTo(s.pts[i].dx * size.width, s.pts[i].dy * size.height);
  }
  canvas.drawPath(path, paint);
}

class _BInkPainter extends CustomPainter {
  final List<_BStroke> strokes;
  final int version;
  _BInkPainter(this.strokes, this.version);

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      _paintBStroke(canvas, size, s);
    }
  }

  @override
  bool shouldRepaint(covariant _BInkPainter old) => old.version != version;
}

class _BLivePainter extends CustomPainter {
  final _BStroke? Function() current;
  _BLivePainter(this.current, Listenable repaint) : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final s = current();
    if (s != null) _paintBStroke(canvas, size, s);
  }

  @override
  bool shouldRepaint(covariant _BLivePainter old) => true;
}

// (sayfa no, [x0,y0,x1,y1...], renk, genislik orani, vurgu mu)
typedef _InkRec = (int, List<double>, int, double, bool);

// Cizimleri PDF'e isleme: arka planda (arayuz donmaz).
Future<Uint8List> _burnInk(Uint8List bytes, List<_InkRec> data) =>
    Isolate.run(() async {
      final doc = sf.PdfDocument(inputBytes: bytes);
      try {
        for (final d in data) {
          final pIdx = d.$1 - 1;
          final flat = d.$2;
          final argb = d.$3;
          final wf = d.$4;
          final hl = d.$5;
          if (pIdx < 0 || pIdx >= doc.pages.count || flat.length < 2) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final pen = sf.PdfPen(
            sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            width: wf * pw,
          );
          pen.lineCap = hl ? sf.PdfLineCap.flat : sf.PdfLineCap.round;
          pen.lineJoin = sf.PdfLineJoin.round;
          final st = g.save();
          if (hl) g.setTransparency(0.35);
          final n = flat.length ~/ 2;
          if (n == 1) {
            final a = Offset(flat[0] * pw, flat[1] * ph);
            g.drawLine(pen, a, a.translate(0.1, 0));
          } else {
            for (int i = 1; i < n; i++) {
              g.drawLine(
                pen,
                Offset(flat[(i - 1) * 2] * pw, flat[(i - 1) * 2 + 1] * ph),
                Offset(flat[i * 2] * pw, flat[i * 2 + 1] * ph),
              );
            }
          }
          g.restore(st);
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

// Akici goruntuleyici (PDFium): sadece ekrandaki sayfalar cizilir.
// Tek dokunusla ust/alt cubuklar gizlenir. Cubuklar goruntuleyicinin ustunde
// durur ve sadece kayar + solar; PDF alani yeniden olculmez (takilma olmaz).
// Kalem ve vurgu: cizgiler sayfanin ustunde cizilir, Kaydet ile PDF'e islenir.
class BigPdfViewerScreen extends StatefulWidget {
  final File file;
  final String title;
  final VoidCallback? onEdit;

  const BigPdfViewerScreen({
    super.key,
    required this.file,
    required this.title,
    this.onEdit,
  });

  @override
  State<BigPdfViewerScreen> createState() => _BigPdfViewerScreenState();
}

class _BigPdfViewerScreenState extends State<BigPdfViewerScreen> {
  static const double _thumbExtent = 72;
  static const double _penW = 0.0035;
  static const double _hlW = 0.03;
  static const List<Color> _penColors = [
    Color(0xFF111111),
    Color(0xFF1565C0),
    Color(0xFFC62828),
    Color(0xFF2E7D32),
  ];
  static const List<Color> _hlColors = [
    Color(0xFFFFEB3B),
    Color(0xFF69F0AE),
    Color(0xFFFF80AB),
    Color(0xFF40C4FF),
  ];

  final PdfViewerController _controller = PdfViewerController();
  final ScrollController _strip = ScrollController();
  final ValueNotifier<int> _page = ValueNotifier<int>(1);
  final ValueNotifier<int> _total = ValueNotifier<int>(0);
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  bool _showStrip = false;
  bool _fs = false;
  Offset? _down;
  int _downMs = 0;
  int _pointers = 0;

  _Ink _ink = _Ink.off;
  bool _nav = false; // arac secili ama kaydirma/yakinlastirma modu
  Color _penColor = _penColors[2];
  Color _hlColor = _hlColors[0];
  final Map<int, List<_BStroke>> _strokes = {};
  _BStroke? _live;
  int _livePage = 0;
  int? _ptr;
  Offset? _lastPx;
  int _ver = 0;
  bool _busy = false;

  bool get _drawing => _ink != _Ink.off && !_nav;
  bool get _hasInk => _strokes.values.any((l) => l.isNotEmpty);

  @override
  void initState() {
    super.initState();
    // Kaydirma ve Sayfa Git sonrasi sayac her zaman ekrandaki sayfayla esitlenir.
    _controller.addListener(_syncPage);
  }

  @override
  void dispose() {
    _controller.removeListener(_syncPage);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _strip.dispose();
    _page.dispose();
    _total.dispose();
    _tick.dispose();
    super.dispose();
  }

  void _syncPage() {
    try {
      final p = _controller.pageNumber;
      if (p != null && p != _page.value) _setPage(p);
      if (_total.value == 0) {
        final c = _controller.pageCount;
        if (c > 0) _total.value = c;
      }
    } catch (_) {}
  }

  void _setPage(int p) {
    _page.value = p;
    if (_showStrip && _strip.hasClients) {
      final target = ((p - 1) * _thumbExtent - 100)
          .clamp(0.0, _strip.position.maxScrollExtent);
      _strip.jumpTo(target);
    }
  }

  void _toggleFs() {
    setState(() => _fs = !_fs);
    SystemChrome.setEnabledSystemUIMode(
      _fs ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _go(int n) async {
    var page = n;
    if (_total.value > 0) page = page.clamp(1, _total.value);
    if (page < 1) page = 1;
    await _controller.goToPage(pageNumber: page);
    _page.value = page;
  }

  void _onPage(int? p) {
    if (p == null || !mounted) return;
    _setPage(p);
    _syncPage();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // ---- Kalem / Vurgu ----

  void _setInk(_Ink v) {
    setState(() {
      _ink = v;
      _nav = false;
      _live = null;
      _ptr = null;
    });
    _tick.value++;
  }

  void _toggleNav() {
    setState(() {
      _nav = !_nav;
      _live = null;
      _ptr = null;
    });
    _tick.value++;
  }

  void _pickColor(Color c) {
    setState(() {
      if (_ink == _Ink.hl) {
        _hlColor = c;
      } else {
        _penColor = c;
      }
    });
  }

  void _undo() {
    // Son cizilen cizgiyi (en son dokunulan sayfadan) geri al.
    final p = _livePage != 0 && (_strokes[_livePage]?.isNotEmpty ?? false)
        ? _livePage
        : _page.value;
    final list = _strokes[p];
    if (list != null && list.isNotEmpty) {
      setState(() {
        list.removeLast();
        _ver++;
      });
      _tick.value++;
    } else {
      for (final e in _strokes.entries) {
        if (e.value.isNotEmpty) {
          setState(() {
            e.value.removeLast();
            _ver++;
          });
          _tick.value++;
          break;
        }
      }
    }
  }

  void _pDown(PointerDownEvent e, int pn, Size size) {
    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {
      // Ikinci parmak: cizimi iptal et.
      _ptr = null;
      _live = null;
      _tick.value++;
      return;
    }
    _ptr = e.pointer;
    _livePage = pn;
    _lastPx = e.localPosition;
    final hl = _ink == _Ink.hl;
    _live = _BStroke(
      [_normPt(e.localPosition, size)],
      hl ? _hlColor : _penColor,
      hl ? _hlW : _penW,
      hl,
    );
    _tick.value++;
  }

  Offset _normPt(Offset p, Size size) => Offset(
        (p.dx / size.width).clamp(0.0, 1.0),
        (p.dy / size.height).clamp(0.0, 1.0),
      );

  void _pMove(PointerMoveEvent e, Size size) {
    final s = _live;
    if (e.pointer != _ptr || s == null) return;
    final last = _lastPx;
    // Yakin noktalar atlanir (sayfa koordinatinda): hafif ve akici cizim.
    if (last != null && (e.localPosition - last).distanceSquared < 2.0) return;
    _lastPx = e.localPosition;
    s.pts.add(_normPt(e.localPosition, size));
    _tick.value++;
  }

  void _pUp(PointerUpEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    final s = _live;
    _live = null;
    if (s != null) {
      _strokes.putIfAbsent(_livePage, () => []).add(s);
    }
    setState(() => _ver++);
    _tick.value++;
  }

  void _pCancel(PointerCancelEvent e) {
    if (e.pointer != _ptr) return;
    _ptr = null;
    _live = null;
    _tick.value++;
  }

  List<Widget> _pageOverlays(BuildContext context, Rect pageRect, PdfPage page) {
    final pn = page.pageNumber;
    return [
      Positioned.fill(
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, __) {
            final strokes = _strokes[pn] ?? const <_BStroke>[];
            final size = pageRect.size;
            final ink = Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _BInkPainter(strokes, _ver)),
                ),
                CustomPaint(
                  painter: _BLivePainter(
                    () => _livePage == pn ? _live : null,
                    _tick,
                  ),
                ),
              ],
            );
            if (!_drawing) return IgnorePointer(child: ink);
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _pDown(e, pn, size),
              onPointerMove: (e) => _pMove(e, size),
              onPointerUp: _pUp,
              onPointerCancel: _pCancel,
              child: ink,
            );
          },
        ),
      ),
    ];
  }

  Future<void> _saveInk() async {
    if (!_hasInk) {
      _snack('Kaydedilecek çizim yok.');
      return;
    }
    final len = await widget.file.length();
    if (len > kEditMaxBytes) {
      _snack(
        'Dosya ${(len / 1048576).toStringAsFixed(0)} MB. Çizimler 80 MB üstü '
        'dosyalara işlenemiyor.',
      );
      return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final bytes = await widget.file.readAsBytes();
      final data = <_InkRec>[];
      _strokes.forEach((pn, list) {
        for (final s in list) {
          final flat = <double>[];
          for (final o in s.pts) {
            flat
              ..add(o.dx)
              ..add(o.dy);
          }
          data.add((pn, flat, s.color.toARGB32(), s.widthFrac, s.hl));
        }
      });
      final out = await _burnInk(bytes, data);
      final tmp = File('${widget.file.path}.tmp');
      await tmp.writeAsBytes(out, flush: true);
      await tmp.rename(widget.file.path);
      _strokes.clear();
      messenger.showSnackBar(
        const SnackBar(content: Text('Çizimler PDF\'e kaydedildi.')),
      );
      if (mounted) nav.pop();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      _snack('Kayıt hatası: $e');
    }
  }

  Future<void> _jumpDialog() async {
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sayfaya Git (1 - ${_total.value})'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Sayfa numarası',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Git'),
          ),
        ],
      ),
    );
    final n = int.tryParse((value ?? '').trim());
    if (n != null) await _go(n);
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile(widget.file.path)], subject: widget.title),
    );
  }

  Widget _thumbStrip() {
    return PdfDocumentViewBuilder.file(
      widget.file.path,
      builder: (context, document) {
        final n = document?.pages.length ?? 0;
        return SizedBox(
          height: 96,
          child: ListView.builder(
            controller: _strip,
            scrollDirection: Axis.horizontal,
            itemExtent: _thumbExtent,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            itemCount: n,
            itemBuilder: (context, i) {
              return GestureDetector(
                onTap: () => _go(i + 1),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white24),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: PdfPageView(
                          document: document,
                          pageNumber: i + 1,
                          alignment: Alignment.center,
                        ),
                      ),
                      Text('${i + 1}', style: const TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _hb(IconData icon, String tip, VoidCallback? onPressed,
      {bool active = false}) {
    return IconButton(
      tooltip: tip,
      iconSize: 22,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 48),
      color: active ? Theme.of(context).colorScheme.primary : null,
      icon: Icon(icon),
      onPressed: onPressed,
    );
  }

  Widget _header(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.96),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.maybePop(context),
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: _page,
                      builder: (context, page, _) =>
                          ValueListenableBuilder<int>(
                        valueListenable: _total,
                        builder: (context, total, _) => Text(
                          total > 0 ? 'Sayfa $page / $total' : 'Sayfa $page',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _hb(
                Icons.brush_outlined,
                'Kalem / Vurgu',
                () => _setInk(_ink == _Ink.off ? _Ink.pen : _Ink.off),
                active: _ink != _Ink.off,
              ),
              if (widget.onEdit != null)
                _hb(Icons.edit_outlined, 'Düzenle', widget.onEdit),
              _hb(
                _showStrip ? Icons.view_carousel : Icons.view_carousel_outlined,
                'Önizlemeler',
                () => setState(() => _showStrip = !_showStrip),
              ),
              _hb(Icons.pin_outlined, 'Sayfaya Git', _jumpDialog),
              _hb(Icons.share_outlined, 'Paylaş', _share),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolBtn(IconData icon, String label, bool on, VoidCallback tap) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22, color: on ? cs.primary : cs.onSurface),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11,
                color: on ? cs.primary : cs.onSurface,
                fontWeight: on ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawBar(BuildContext context) {
    final colors = _ink == _Ink.hl ? _hlColors : _penColors;
    final cur = _ink == _Ink.hl ? _hlColor : _penColor;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.96),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                _toolBtn(Icons.edit, 'Kalem', _ink == _Ink.pen,
                    () => _setInk(_Ink.pen)),
                _toolBtn(Icons.highlight, 'Vurgu', _ink == _Ink.hl,
                    () => _setInk(_Ink.hl)),
                const SizedBox(width: 4),
                for (final c in colors)
                  GestureDetector(
                    onTap: () => _pickColor(c),
                    child: Container(
                      width: 28,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == cur ? Colors.white : Colors.white24,
                          width: c == cur ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                _toolBtn(
                  _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined,
                  _nav ? 'Çiz' : 'Kaydır',
                  _nav,
                  _toggleNav,
                ),
                _toolBtn(Icons.undo, 'Geri Al', false, _undo),
                _toolBtn(Icons.check, 'Kaydet', false, _saveInk),
                _toolBtn(Icons.close, 'Kapat', false, () => _setInk(_Ink.off)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaydedilmemiş çizimler var'),
        content: const Text('Çıkarsanız çizimler silinir.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Çık'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _strokes.clear());
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 260);
    const curve = Curves.easeInOutCubic;
    final showBar = _ink != _Ink.off;
    return PopScope(
      canPop: !_hasInk,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) {
                  _pointers++;
                  _down = _pointers == 1 ? e.position : null;
                  _downMs = e.timeStamp.inMilliseconds;
                },
                onPointerUp: (e) {
                  final d = _down;
                  _pointers = _pointers > 0 ? _pointers - 1 : 0;
                  if (!_drawing &&
                      d != null &&
                      (e.position - d).distance < 12 &&
                      e.timeStamp.inMilliseconds - _downMs < 250) {
                    _toggleFs();
                  }
                  _down = null;
                },
                onPointerCancel: (_) {
                  _pointers = 0;
                  _down = null;
                },
                child: PdfViewer.file(
                  widget.file.path,
                  controller: _controller,
                  params: PdfViewerParams(
                    onPageChanged: _onPage,
                    // Yuksek deger = parmak birakildiktan sonra daha uzun suzulme.
                    interactionEndFrictionCoefficient: 0.008,
                    panEnabled: !_drawing,
                    scaleEnabled: !_drawing,
                    pageOverlaysBuilder: _pageOverlays,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: _fs,
                child: AnimatedSlide(
                  offset: _fs ? const Offset(0, -1.3) : Offset.zero,
                  duration: dur,
                  curve: curve,
                  child: AnimatedOpacity(
                    opacity: _fs ? 0.0 : 1.0,
                    duration: dur,
                    child: _header(context),
                  ),
                ),
              ),
            ),
            if (showBar || _showStrip)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: _fs,
                  child: AnimatedSlide(
                    offset: _fs ? const Offset(0, 1.3) : Offset.zero,
                    duration: dur,
                    curve: curve,
                    child: AnimatedOpacity(
                      opacity: _fs ? 0.0 : 1.0,
                      duration: dur,
                      child: showBar
                          ? _drawBar(context)
                          : Material(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainer
                                  .withValues(alpha: 0.96),
                              child: SafeArea(top: false, child: _thumbStrip()),
                            ),
                    ),
                  ),
                ),
              ),
            if (_busy)
              Positioned.fill(
                child: Container(
                  color: Colors.black45,
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
