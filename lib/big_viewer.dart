import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart' show Printing;
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'crop_screen.dart' show CropScreen;
import 'main.dart' show PdfService;
import 'pdf_to_word.dart' show PdfToWord;
import 'pro_tools.dart' show ProPageOrganizerScreen;
import 'pro_viewer_ops.dart' show ProViewerOps;

// Bu boyuttan buyuk PDF'ler hizli goruntuleyicide acilir (bayt). 0 = hepsi.
const int kBigPdfBytes = 0;
// Cizimi PDF'e isleme ve sayfa islemleri icin ust sinir (bayt).
const int kEditMaxBytes = 100 * 1024 * 1024;

enum _Tool { off, pen, hl, line, fix, text, eraser, redact }

abstract class _Item {}

class _BStroke extends _Item {
  final List<Offset> pts; // sayfaya gore 0..1
  final Color color; // opak taban renk
  final double widthFrac; // sayfa genisligine oran
  final int kind; // 0 kalem, 1 vurgu, 2 alti cizgi
  _BStroke(this.pts, this.color, this.widthFrac, this.kind);
}

class _BText extends _Item {
  final Rect rect; // sayfaya gore 0..1
  final String text;
  final Color color;
  final double fs; // sayfa yuksekligine oran
  final bool cover; // altini beyazla kapat (yazi duzeltme)
  final String font; // PDF'ten algilanan font adi ('' = bilinmiyor)
  _BText(this.rect, this.text, this.color, this.fs, this.cover,
      [this.font = '']);
}

// Kalici karartma alani (sayfaya gore 0..1).
class _BRedact extends _Item {
  final Rect rect;
  _BRedact(this.rect);
}

// ---- Font yardimcilari ----

// 0 sans, 1 serif, 2 mono
int _famOf(String name) {
  final n = name.toLowerCase();
  if (n.contains('courier') ||
      n.contains('mono') ||
      n.contains('consolas') ||
      n.contains('menlo')) {
    return 2;
  }
  if (n.contains('sans') || n.contains('arial') || n.contains('helvet')) {
    return 0;
  }
  if (n.contains('times') ||
      n.contains('serif') ||
      n.contains('georgia') ||
      n.contains('garamond') ||
      n.contains('cambria') ||
      n.contains('minion') ||
      n.contains('palatino') ||
      n.contains('book')) {
    return 1;
  }
  return 0;
}

bool _isBold(String name) {
  final n = name.toLowerCase();
  return n.contains('bold') ||
      n.contains('black') ||
      n.contains('heavy') ||
      n.contains('semibold');
}

bool _isItalic(String name) {
  final n = name.toLowerCase();
  return n.contains('italic') || n.contains('oblique');
}

bool _needsUnicode(String t) => t.runes.any((r) => r > 255);

void _paintBStroke(Canvas canvas, Size size, _BStroke s) {
  if (s.pts.isEmpty) return;
  final color = s.kind == 1 ? s.color.withValues(alpha: 0.35) : s.color;
  var pts = s.pts;
  if (s.kind == 2 && pts.length >= 2) {
    pts = [pts.first, Offset(pts.last.dx, pts.first.dy)];
  }
  if (pts.length == 1) {
    final p = Offset(pts[0].dx * size.width, pts[0].dy * size.height);
    canvas.drawCircle(p, s.widthFrac * size.width / 2, Paint()..color = color);
    return;
  }
  final paint = Paint()
    ..color = color
    ..strokeWidth = s.widthFrac * size.width
    ..strokeCap = s.kind == 1 ? StrokeCap.butt : StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  final path = Path()..moveTo(pts[0].dx * size.width, pts[0].dy * size.height);
  for (int i = 1; i < pts.length; i++) {
    path.lineTo(pts[i].dx * size.width, pts[i].dy * size.height);
  }
  canvas.drawPath(path, paint);
}

void _paintBText(Canvas canvas, Size size, _BText t) {
  final r = Rect.fromLTRB(
    t.rect.left * size.width,
    t.rect.top * size.height,
    t.rect.right * size.width,
    t.rect.bottom * size.height,
  );
  if (t.cover) canvas.drawRect(r, Paint()..color = Colors.white);
  final fam = _famOf(t.font);
  final tp = TextPainter(
    text: TextSpan(
      text: t.text,
      style: TextStyle(
        color: t.color,
        fontSize: t.fs * size.height,
        height: 1.15,
        fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
        fontWeight: _isBold(t.font) ? FontWeight.bold : FontWeight.normal,
        fontStyle: _isItalic(t.font) ? FontStyle.italic : FontStyle.normal,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(
      maxWidth: t.cover
          ? math.max(10.0, size.width - r.left)
          : math.max(10.0, r.width),
    );
  tp.paint(canvas, r.topLeft);
}

class _BInkPainter extends CustomPainter {
  final List<_Item> items;
  final int version;
  _BInkPainter(this.items, this.version);

  @override
  void paint(Canvas canvas, Size size) {
    for (final it in items) {
      if (it is _BStroke) {
        _paintBStroke(canvas, size, it);
      } else if (it is _BText) {
        _paintBText(canvas, size, it);
      } else if (it is _BRedact) {
        canvas.drawRect(
          Rect.fromLTRB(
            it.rect.left * size.width,
            it.rect.top * size.height,
            it.rect.right * size.width,
            it.rect.bottom * size.height,
          ),
          Paint()..color = const Color(0xF2000000),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BInkPainter old) => old.version != version;
}

class _BLivePainter extends CustomPainter {
  final _BStroke? Function() stroke;
  final Rect? Function() rect;
  _BLivePainter(this.stroke, this.rect, Listenable repaint)
      : super(repaint: repaint);

  @override
  void paint(Canvas canvas, Size size) {
    final s = stroke();
    if (s != null) _paintBStroke(canvas, size, s);
    final r = rect();
    if (r != null) {
      final cr = Rect.fromLTRB(
        r.left * size.width,
        r.top * size.height,
        r.right * size.width,
        r.bottom * size.height,
      );
      canvas.drawRect(cr, Paint()..color = const Color(0x55FFFFFF));
      canvas.drawRect(
        cr,
        Paint()
          ..color = const Color(0xFF7E57C2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BLivePainter old) => true;
}

// (sayfa no, [x0,y0,x1,y1...], renk, genislik orani, tur)
typedef _InkRec = (int, List<double>, int, double, int);

// PDF'e islenecek metin isi (isolate'a gonderilir).
class _TxtJob {
  final int page;
  final double l, t, r, b; // 0..1
  final String text;
  final int argb;
  final double fs; // sayfa yuksekligine oran
  final bool cover;
  final String font;
  final Uint8List? png; // Turkce/unicode icin gorsel (yoksa gercek metin)
  final double w, h; // png boyutu (pt)
  _TxtJob(this.page, this.l, this.t, this.r, this.b, this.text, this.argb,
      this.fs, this.cover, this.font, this.png, this.w, this.h);
}

// Karartilmis sayfa gorseli (siyah alanlar icine islenmis, metin geri okunamaz).
class _RedImg {
  final Uint8List png;
  final double w, h; // pt
  _RedImg(this.png, this.w, this.h);
}

// Sayfadaki bir kelime (PDF'ten okunan, 0..1 koordinat).
class _Wd {
  final double l, t, r, b, fs;
  final String text, font;
  final int line;
  _Wd(this.l, this.t, this.r, this.b, this.fs, this.text, this.font, this.line);
}

// Bir sayfanin kelimelerini, konumlarini ve fontlarini arka planda okur.
Future<List<_Wd>> _readWords(String path, int pIdx) =>
    Isolate.run<List<_Wd>>(() {
      final doc = sf.PdfDocument(inputBytes: File(path).readAsBytesSync());
      try {
        if (pIdx < 0 || pIdx >= doc.pages.count) return <_Wd>[];
        final pw = doc.pages[pIdx].size.width;
        final ph = doc.pages[pIdx].size.height;
        if (pw <= 0 || ph <= 0) return <_Wd>[];
        final lines = sf.PdfTextExtractor(doc)
            .extractTextLines(startPageIndex: pIdx, endPageIndex: pIdx);
        final out = <_Wd>[];
        for (int li = 0; li < lines.length; li++) {
          for (final w in lines[li].wordCollection) {
            final b = w.bounds;
            out.add(_Wd(b.left / pw, b.top / ph, b.right / pw, b.bottom / ph,
                w.fontSize / ph, w.text, w.fontName, li));
          }
        }
        return out;
      } finally {
        doc.dispose();
      }
    });

String _latin(String t) {
  final b = StringBuffer();
  for (final r in t.runes) {
    b.write(r <= 255 ? String.fromCharCode(r) : '?');
  }
  return b.toString();
}

sf.PdfFont _pickFont(String name, double size) {
  final fam = _famOf(name);
  final family = fam == 1
      ? sf.PdfFontFamily.timesRoman
      : (fam == 2 ? sf.PdfFontFamily.courier : sf.PdfFontFamily.helvetica);
  final style = _isBold(name)
      ? sf.PdfFontStyle.bold
      : (_isItalic(name) ? sf.PdfFontStyle.italic : sf.PdfFontStyle.regular);
  return sf.PdfStandardFont(family, size, style: style);
}

// Cizimleri, metinleri ve karartmalari PDF'e isleme: arka planda (arayuz donmaz).
// Dosya isolate icinde diskten okunur (buyuk veri kopyalanmaz).
Future<Uint8List> _burn(
  String path,
  List<_InkRec> inks,
  List<_TxtJob> txts,
  Map<int, _RedImg> reds,
) =>
    Isolate.run(() async {
      var doc = sf.PdfDocument(inputBytes: File(path).readAsBytesSync());
      try {
        // Karartma: o sayfalar resim olarak yeniden kurulur (alttaki yazi tamamen silinir).
        if (reds.isNotEmpty) {
          final out = sf.PdfDocument();
          for (int i = 0; i < doc.pages.count; i++) {
            final r = reds[i + 1];
            final sec = out.sections!.add();
            sec.pageSettings.margins.all = 0;
            if (r != null) {
              sec.pageSettings.size = Size(r.w, r.h);
              final pg = sec.pages.add();
              pg.graphics.drawImage(
                sf.PdfBitmap(r.png),
                Rect.fromLTWH(0, 0, r.w, r.h),
              );
            } else {
              final sp = doc.pages[i];
              final tpl = sp.createTemplate();
              sec.pageSettings.size = tpl.size;
              final pg = sec.pages.add();
              pg.graphics.drawPdfTemplate(tpl, Offset.zero);
              pg.rotation = sp.rotation;
            }
          }
          doc.dispose();
          doc = out;
        }
        for (final d in inks) {
          final pIdx = d.$1 - 1;
          final flat = d.$2;
          final argb = d.$3;
          final wf = d.$4;
          final kind = d.$5;
          if (pIdx < 0 || pIdx >= doc.pages.count || flat.length < 2) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final pen = sf.PdfPen(
            sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            width: wf * pw,
          );
          pen.lineCap = kind == 1 ? sf.PdfLineCap.flat : sf.PdfLineCap.round;
          pen.lineJoin = sf.PdfLineJoin.round;
          final st = g.save();
          if (kind == 1) g.setTransparency(0.35);
          var n = flat.length ~/ 2;
          var xs = flat;
          if (kind == 2 && n >= 2) {
            xs = [flat[0], flat[1], flat[(n - 1) * 2], flat[1]];
            n = 2;
          }
          if (n == 1) {
            final a = Offset(xs[0] * pw, xs[1] * ph);
            g.drawLine(pen, a, a.translate(0.1, 0));
          } else {
            for (int i = 1; i < n; i++) {
              g.drawLine(
                pen,
                Offset(xs[(i - 1) * 2] * pw, xs[(i - 1) * 2 + 1] * ph),
                Offset(xs[i * 2] * pw, xs[i * 2 + 1] * ph),
              );
            }
          }
          g.restore(st);
        }
        for (final t in txts) {
          final pIdx = t.page - 1;
          if (pIdx < 0 || pIdx >= doc.pages.count) continue;
          final page = doc.pages[pIdx];
          final g = page.graphics;
          final pw = page.size.width;
          final ph = page.size.height;
          final rect = Rect.fromLTRB(t.l * pw, t.t * ph, t.r * pw, t.b * ph);
          if (t.cover) {
            g.drawRectangle(brush: sf.PdfBrushes.white, bounds: rect);
          }
          final size = t.fs * ph;
          final png = t.png;
          if (png != null) {
            g.drawImage(
              sf.PdfBitmap(png),
              Rect.fromLTWH(rect.left, rect.top, t.w, t.h),
            );
            continue;
          }
          final argb = t.argb;
          g.drawString(
            _latin(t.text),
            _pickFont(t.font, size),
            brush: sf.PdfSolidBrush(
              sf.PdfColor((argb >> 16) & 255, (argb >> 8) & 255, argb & 255),
            ),
            bounds: Rect.fromLTWH(
              rect.left,
              rect.top,
              math.max(20.0, pw - rect.left),
              math.max(rect.height, size * 1.3),
            ),
          );
        }
        return Uint8List.fromList(await doc.save());
      } finally {
        doc.dispose();
      }
    });

// Akici goruntuleyici (PDFium): sadece ekrandaki sayfalar cizilir.
// Tek dokunusla ust/alt cubuklar gizlenir. Cubuklar goruntuleyicinin ustunde
// durur ve sadece kayar + solar; PDF alani yeniden olculmez (takilma olmaz).
// Tum kalem/vurgu/silgi/yazi/karartma araclari, arama ve sayfa islemleri bu ekranda.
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
  static const List<double> _penW = [0.0022, 0.0035, 0.006];
  static const List<double> _hlW = [0.02, 0.03, 0.045];
  static const List<double> _lineW = [0.0025, 0.004, 0.0065];
  static const List<double> _textFs = [0.013, 0.018, 0.026];
  static const List<double> _eraseR = [0.012, 0.025, 0.05];
  static const List<Color> _palette = [
    Color(0xFF111111),
    Color(0xFFE53935),
    Color(0xFFFB8C00),
    Color(0xFFFDD835),
    Color(0xFF43A047),
    Color(0xFF00ACC1),
    Color(0xFF1E88E5),
    Color(0xFF8E24AA),
    Color(0xFFEC407A),
    Color(0xFF757575),
  ];

  late PdfViewerController _controller;
  late PdfTextSearcher _searcher;
  final TextEditingController _q = TextEditingController();
  bool _searchOpen = false;
  bool _searched = false;
  String _lastQ = '';
  final ScrollController _strip = ScrollController();
  final ValueNotifier<int> _page = ValueNotifier<int>(1);
  final ValueNotifier<int> _total = ValueNotifier<int>(0);
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  final ValueNotifier<bool> _scrolling = ValueNotifier<bool>(false);
  Timer? _idleTimer;
  bool _scrollQueued = false;
  bool _showStrip = false;
  bool _fs = false;
  Offset? _down;
  int _downMs = 0;
  int _pointers = 0;

  // Gosterilen dosya (islem sonrasi gecici kopyaya gecilir: onbellek sorunu olmasin).
  late File _view;
  File? _tempView;
  int _rev = 0;
  int _fileLen = 0;

  // Sayfa boyutlari (pt) ve okunan kelimeler (yazi duzeltme icin).
  final Map<int, Size> _pageSz = {};
  final Map<int, List<_Wd>> _wordCache = {};

  // Cizim durumu
  _Tool _tool = _Tool.off;
  bool _nav = false; // arac secili ama kaydirma/yakinlastirma modu
  int _sizeIdx = 1;
  int _eraseMode = 0; // 0 cizgi sil, 1 alan sil
  final Map<_Tool, Color> _toolColor = {
    _Tool.pen: _palette[1],
    _Tool.hl: _palette[3],
    _Tool.line: _palette[1],
    _Tool.fix: _palette[0],
    _Tool.text: _palette[0],
  };
  Map<int, List<_Item>> _items = {};
  final List<Map<int, List<_Item>>> _hist = [];
  final List<Map<int, List<_Item>>> _redo = [];
  _BStroke? _live;
  Rect? _liveRect;
  Offset? _liveStart;
  int _livePage = 0;
  int? _ptr;
  Offset? _lastPx;
  bool _erased = false;
  int _ver = 0;
  bool _busy = false;

  bool get _drawing => _tool != _Tool.off && !_nav;
  bool get _dirty => _items.values.any((l) => l.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _view = widget.file;
    _controller = PdfViewerController();
    _searcher = PdfTextSearcher(_controller)..addListener(_onSearch);
    // Kaydirma ve Sayfa Git sonrasi sayac her zaman ekrandaki sayfayla esitlenir.
    _controller.addListener(_syncPage);
    widget.file.length().then((v) {
      if (mounted) setState(() => _fileLen = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    _q.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _idleTimer?.cancel();
    _scrolling.dispose();
    _strip.dispose();
    _page.dispose();
    _total.dispose();
    _tick.dispose();
    try {
      _tempView?.deleteSync();
    } catch (_) {}
    super.dispose();
  }

  void _onSearch() {
    if (mounted) setState(() {});
  }

  void _runSearch(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _lastQ = q;
    _searched = true;
    // Ilk sayfadan baslayip son sayfaya dogru sonuclar siralanir.
    _searcher.startTextSearch(
      q,
      caseInsensitive: true,
      goToFirstMatch: true,
      startPageNumber: 1,
    );
    setState(() {});
  }

  void _nextMatch() {
    if (_q.text.trim() != _lastQ || !_searched) {
      _runSearch(_q.text);
      return;
    }
    if (_searcher.matches.isNotEmpty) _searcher.goToNextMatch();
  }

  void _prevMatch() {
    if (_q.text.trim() != _lastQ || !_searched) {
      _runSearch(_q.text);
      return;
    }
    if (_searcher.matches.isNotEmpty) _searcher.goToPrevMatch();
  }

  void _openSearch() {
    setState(() {
      _searchOpen = true;
      _fs = false;
    });
  }

  void _closeSearch() {
    _searcher.resetTextSearch();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searchOpen = false;
      _searched = false;
      _lastQ = '';
    });
  }

  void _syncPage() {
    _noteScroll();
    try {
      final p = _controller.pageNumber;
      if (p != null && p != _page.value) _setPage(p);
      if (_total.value == 0) {
        final c = _controller.pageCount;
        if (c > 0) _total.value = c;
      }
    } catch (_) {}
  }

  // Kaydirma sirasinda alt serit onizlemeleri cizilmez (ana sayfalara oncelik).
  void _noteScroll() {
    if (!_showStrip) return;
    if (!_scrolling.value && !_scrollQueued) {
      _scrollQueued = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollQueued = false;
        if (mounted) _scrolling.value = true;
      });
    }
    _idleTimer?.cancel();
    _idleTimer = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _scrolling.value = false;
    });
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
    if (_searchOpen) return;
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

  // ---- Gecmis (Geri Al / Yinele) ----

  Map<int, List<_Item>> _snapshot() => {
        for (final e in _items.entries) e.key: List<_Item>.of(e.value),
      };

  void _pushHist() {
    _hist.add(_snapshot());
    if (_hist.length > 60) _hist.removeAt(0);
    _redo.clear();
  }

  void _undo() {
    if (_hist.isEmpty) return;
    _redo.add(_snapshot());
    setState(() {
      _items = _hist.removeLast();
      _ver++;
    });
    _tick.value++;
  }

  void _redoAct() {
    if (_redo.isEmpty) return;
    _hist.add(_snapshot());
    setState(() {
      _items = _redo.removeLast();
      _ver++;
    });
    _tick.value++;
  }

  void _clearPage() {
    final p = _page.value;
    if ((_items[p] ?? const []).isEmpty) return;
    _pushHist();
    setState(() {
      _items[p] = [];
      _ver++;
    });
    _tick.value++;
  }

  // ---- Arac secimi ----

  void _setTool(_Tool t) {
    setState(() {
      _tool = t;
      _nav = false;
    });
    _cancelLive();
  }

  void _toggleNav() {
    setState(() => _nav = !_nav);
    _cancelLive();
  }

  void _cancelLive() {
    _ptr = null;
    _live = null;
    _liveRect = null;
    _liveStart = null;
    _tick.value++;
  }

  double _widthFor(_Tool t) {
    switch (t) {
      case _Tool.hl:
        return _hlW[_sizeIdx];
      case _Tool.line:
        return _lineW[_sizeIdx];
      default:
        return _penW[_sizeIdx];
    }
  }

  Offset _normPt(Offset p, Size size) => Offset(
        (p.dx / size.width).clamp(0.0, 1.0),
        (p.dy / size.height).clamp(0.0, 1.0),
      );

  Offset _px(Offset n, Size size) => Offset(n.dx * size.width, n.dy * size.height);

  // ---- Isaretci olaylari ----

  void _pDown(PointerDownEvent e, int pn, Size size) {
    if (!_drawing || size.width <= 0 || size.height <= 0 || _ptr != null) {
      // Ikinci parmak: islemi iptal et.
      _cancelLive();
      return;
    }
    _ptr = e.pointer;
    _livePage = pn;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        final kind = _tool == _Tool.hl ? 1 : (_tool == _Tool.line ? 2 : 0);
        _live = _BStroke([n], _toolColor[_tool]!, _widthFor(_tool), kind);
      case _Tool.fix:
      case _Tool.redact:
        _liveStart = n;
        _liveRect = Rect.fromPoints(n, n);
      case _Tool.text:
        _liveStart = n;
      case _Tool.eraser:
        _pushHist();
        _erased = false;
        _eraseAt(pn, e.localPosition, size);
      case _Tool.off:
        break;
    }
    _tick.value++;
  }

  void _pMove(PointerMoveEvent e, Size size) {
    if (e.pointer != _ptr) return;
    final last = _lastPx;
    // Yakin noktalar atlanir (sayfa koordinatinda): hafif ve akici cizim.
    if (last != null && (e.localPosition - last).distanceSquared < 2.0) return;
    _lastPx = e.localPosition;
    final n = _normPt(e.localPosition, size);
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        _live?.pts.add(n);
      case _Tool.fix:
      case _Tool.redact:
        final st = _liveStart;
        if (st != null) _liveRect = Rect.fromPoints(st, n);
      case _Tool.eraser:
        _eraseAt(_livePage, e.localPosition, size);
      case _Tool.text:
      case _Tool.off:
        break;
    }
    _tick.value++;
  }

  Future<void> _pUp(PointerUpEvent e) async {
    if (e.pointer != _ptr) return;
    _ptr = null;
    final pn = _livePage;
    switch (_tool) {
      case _Tool.pen:
      case _Tool.hl:
      case _Tool.line:
        final s = _live;
        _live = null;
        if (s != null) {
          var fin = s;
          if (s.kind == 2 && s.pts.length >= 2) {
            final a = s.pts.first;
            final b = s.pts.last;
            if ((b.dx - a.dx).abs() < 0.01) {
              _tick.value++;
              if (mounted) setState(() => _ver++);
              return;
            }
            fin = _BStroke([a, Offset(b.dx, a.dy)], s.color, s.widthFrac, 2);
          }
          _pushHist();
          _items.putIfAbsent(pn, () => []).add(fin);
        }
      case _Tool.fix:
        final r = _liveRect;
        _liveRect = null;
        _liveStart = null;
        _tick.value++;
        if (r != null) await _placeFix(pn, r);
      case _Tool.redact:
        final rrd = _liveRect;
        _liveRect = null;
        _liveStart = null;
        _tick.value++;
        if (rrd != null && rrd.width > 0.01 && rrd.height > 0.004) {
          _pushHist();
          _items.putIfAbsent(pn, () => []).add(_BRedact(rrd));
        }
      case _Tool.text:
        final p = _liveStart;
        _liveStart = null;
        if (p != null) await _placeText(pn, p);
      case _Tool.eraser:
        if (!_erased && _hist.isNotEmpty) _hist.removeLast();
      case _Tool.off:
        break;
    }
    if (mounted) setState(() => _ver++);
    _tick.value++;
  }

  void _pCancel(PointerCancelEvent e) {
    if (e.pointer != _ptr) return;
    _cancelLive();
  }

  Future<String?> _askText(String title, String hint, {String initial = ''}) {
    final ctrl = TextEditingController(text: initial);
    ctrl.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }

  // Sayfadaki kelimeleri (konum + font) okur; sayfa basina bir kez.
  Future<List<_Wd>> _wordsFor(int pn) async {
    final c = _wordCache[pn];
    if (c != null) return c;
    if (_fileLen > kEditMaxBytes) return const [];
    final w = await _readWords(widget.file.path, pn - 1);
    _wordCache[pn] = w;
    return w;
  }

  // Yazi Duzelt: dokunulan/secilen mevcut kelimeler bulunur, sadece onlar
  // kapatilir, yeni yazi PDF'in kendi font ailesi/boyutuyla yazilir.
  Future<void> _placeFix(int pn, Rect r) async {
    var rr = r;
    if (rr.width < 0.02 || rr.height < 0.006) {
      rr = Rect.fromCenter(
        center: r.center,
        width: math.max(r.width, 0.03),
        height: math.max(r.height, 0.012),
      );
    }
    List<_Wd> words = const [];
    setState(() => _busy = true);
    try {
      words = await _wordsFor(pn);
    } catch (_) {
      words = const [];
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    final hits = words
        .where((w) =>
            w.r > rr.left && w.l < rr.right && w.b > rr.top && w.t < rr.bottom)
        .toList();
    Rect cover = rr;
    String initial = '';
    String font = '';
    double fs = rr.height * 0.72;
    if (hits.isNotEmpty) {
      // En yakin satiri sec (tek satir duzeltilir).
      hits.sort((a, b) => ((a.t + a.b) / 2 - rr.center.dy)
          .abs()
          .compareTo(((b.t + b.b) / 2 - rr.center.dy).abs()));
      final line = hits.first.line;
      final sel = hits.where((w) => w.line == line).toList()
        ..sort((a, b) => a.l.compareTo(b.l));
      var l = sel.first.l, t = sel.first.t, rt = sel.first.r, b = sel.first.b;
      for (final w in sel) {
        l = math.min(l, w.l);
        t = math.min(t, w.t);
        rt = math.max(rt, w.r);
        b = math.max(b, w.b);
      }
      cover = Rect.fromLTRB(l - 0.001, t - 0.001, rt + 0.001, b + 0.001);
      initial = sel.map((w) => w.text).join(' ');
      font = sel.first.font;
      if (sel.first.fs > 0) fs = sel.first.fs;
    }

    final t = await _askText(
      hits.isNotEmpty ? 'Yazıyı Düzelt' : 'Yazıyı Değiştir',
      'Yeni metni yazın',
      initial: initial,
    );
    if (t == null || t.trim().isEmpty) return;
    if (t.trim() == initial.trim()) return;
    _pushHist();
    _items.putIfAbsent(pn, () => []).add(
          _BText(cover, t.trim(), _toolColor[_Tool.fix]!, fs, true, font),
        );
  }

  Future<void> _placeText(int pn, Offset p) async {
    final t = await _askText('Metin Ekle', 'Yazılacak metin');
    if (t == null || t.trim().isEmpty) return;
    final fs = _textFs[_sizeIdx];
    final left = p.dx.clamp(0.0, 0.85).toDouble();
    final w = math.min(0.6, 0.98 - left);
    final top = p.dy.clamp(0.0, 0.97).toDouble();
    _pushHist();
    _items.putIfAbsent(pn, () => []).add(
          _BText(
            Rect.fromLTWH(left, top, w, fs * 1.5),
            t.trim(),
            _toolColor[_Tool.text]!,
            fs,
            false,
          ),
        );
  }

  // ---- Silgi ----

  double _segDist(Offset a, Offset b, Offset p) {
    final ab = b - a;
    final l2 = ab.distanceSquared;
    if (l2 == 0) return (p - a).distance;
    final ap = p - a;
    var t = (ap.dx * ab.dx + ap.dy * ab.dy) / l2;
    t = t < 0 ? 0.0 : (t > 1 ? 1.0 : t);
    return (p - (a + ab * t)).distance;
  }

  bool _hit(_BStroke s, Offset p, Size size, double rad) {
    var a = _px(s.pts.first, size);
    if (s.pts.length == 1) return (a - p).distance < rad;
    for (int i = 1; i < s.pts.length; i++) {
      final b = _px(s.pts[i], size);
      if (_segDist(a, b, p) < rad) return true;
      a = b;
    }
    return false;
  }

  void _eraseAt(int pn, Offset p, Size size) {
    final list = _items[pn];
    if (list == null || list.isEmpty) return;
    final rad = _eraseR[_sizeIdx] * size.width;
    final out = <_Item>[];
    var changed = false;
    for (final it in list) {
      if (it is _BText) {
        final r = Rect.fromLTRB(
          it.rect.left * size.width,
          it.rect.top * size.height,
          it.rect.right * size.width,
          it.rect.bottom * size.height,
        );
        if (r.inflate(rad * 0.5).contains(p)) {
          changed = true;
          continue;
        }
        out.add(it);
      } else if (it is _BRedact) {
        final r = Rect.fromLTRB(
          it.rect.left * size.width,
          it.rect.top * size.height,
          it.rect.right * size.width,
          it.rect.bottom * size.height,
        );
        if (r.inflate(rad * 0.5).contains(p)) {
          changed = true;
          continue;
        }
        out.add(it);
      } else if (it is _BStroke) {
        if (!_hit(it, p, size, rad)) {
          out.add(it);
          continue;
        }
        if (_eraseMode == 0 || it.kind == 2) {
          changed = true;
          continue;
        }
        // Alan silgi: yaklasan noktalar silinir, cizgi bolunur.
        final anyPt = it.pts.any((pt) => (_px(pt, size) - p).distance < rad);
        if (!anyPt) {
          out.add(it);
          continue;
        }
        changed = true;
        var run = <Offset>[];
        for (final pt in it.pts) {
          if ((_px(pt, size) - p).distance < rad) {
            if (run.length >= 2) {
              out.add(_BStroke(run, it.color, it.widthFrac, it.kind));
            }
            run = <Offset>[];
          } else {
            run.add(pt);
          }
        }
        if (run.length >= 2) {
          out.add(_BStroke(run, it.color, it.widthFrac, it.kind));
        }
      }
    }
    if (changed) {
      _items[pn] = out;
      _erased = true;
      _ver++;
    }
  }

  List<Widget> _pageOverlays(BuildContext context, Rect pageRect, PdfPage page) {
    final pn = page.pageNumber;
    _pageSz[pn] = Size(page.width, page.height);
    return [
      Positioned.fill(
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, __) {
            final items = _items[pn] ?? const <_Item>[];
            final size = pageRect.size;
            final ink = Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(painter: _BInkPainter(items, _ver)),
                ),
                CustomPaint(
                  painter: _BLivePainter(
                    () => _livePage == pn ? _live : null,
                    () => _livePage == pn ? _liveRect : null,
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
              onPointerUp: (e) => _pUp(e),
              onPointerCancel: _pCancel,
              child: ink,
            );
          },
        ),
      ),
    ];
  }

  // ---- Kaydetme ve dosya degisimi ----

  Future<Uint8List?> _readEditable() async {
    final len = await widget.file.length();
    if (len > kEditMaxBytes) {
      _snack(
        'Bu dosya ${(len / 1048576).toStringAsFixed(0)} MB. '
        'Bu işlem 100 MB üstü dosyalarda kapalı.',
      );
      return null;
    }
    return widget.file.readAsBytes();
  }

  // Sonucu dosyaya yazar (yedekli) ve okuyucuyu yeni icerikle yeniler.
  Future<void> _applyBytes(Uint8List out, String done) async {
    await PdfService.backupBeforeOverwrite(widget.file);
    final tmp = File('${widget.file.path}.tmp');
    await tmp.writeAsBytes(out, flush: true);
    await tmp.rename(widget.file.path);
    final dir = await getTemporaryDirectory();
    final nf = File(
      '${dir.path}/fastview_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    // Ikinci kez yazmak yerine yerel kopyalama (daha hizli).
    await widget.file.copy(nf.path);
    if (!mounted) return;
    final old = _tempView;
    _controller.removeListener(_syncPage);
    _searcher.removeListener(_onSearch);
    _searcher.dispose();
    final c = PdfViewerController();
    c.addListener(_syncPage);
    final s = PdfTextSearcher(c)..addListener(_onSearch);
    setState(() {
      _items = {};
      _hist.clear();
      _redo.clear();
      _wordCache.clear();
      _tempView = nf;
      _view = nf;
      _controller = c;
      _searcher = s;
      _searched = false;
      _lastQ = '';
      _rev++;
      _total.value = 0;
      _fileLen = out.length;
      _ver++;
    });
    _tick.value++;
    Future.delayed(const Duration(seconds: 3), () {
      try {
        old?.deleteSync();
      } catch (_) {}
    });
    _snack(done);
  }

  Future<void> _busyRun(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      _snack('Hata: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Turkce/unicode metni gorsel olarak olusturur (PNG, 3x netlik).
  Future<(Uint8List, double, double)?> _renderText(
    String text,
    Color color,
    double fsPts,
    String font,
    double maxW,
  ) async {
    final fam = _famOf(font);
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fsPts,
          height: 1.15,
          fontFamily: fam == 1 ? 'serif' : (fam == 2 ? 'monospace' : null),
          fontWeight: _isBold(font) ? FontWeight.bold : FontWeight.normal,
          fontStyle: _isItalic(font) ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(20.0, maxW));
    const sc = 3.0;
    final w = tp.width.ceilToDouble() + 2;
    final h = tp.height.ceilToDouble() + 2;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    c.scale(sc);
    tp.paint(c, const Offset(1, 1));
    final img = await rec.endRecording().toImage((w * sc).ceil(), (h * sc).ceil());
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    if (bd == null) return null;
    return (bd.buffer.asUint8List(), w, h);
  }

  // Karartilacak sayfalari resme cevirip siyah alanlari icine isler.
  Future<Map<int, _RedImg>> _redactImages(
    Uint8List bytes,
    Map<int, List<Rect>> rects,
  ) async {
    final out = <int, _RedImg>{};
    const dpi = 160.0;
    for (final e in rects.entries) {
      await for (final pg in Printing.raster(bytes, pages: [e.key - 1], dpi: dpi)) {
        final png = await pg.toPng();
        final codec = await ui.instantiateImageCodec(png);
        final frame = await codec.getNextFrame();
        final img = frame.image;
        final w = img.width.toDouble();
        final h = img.height.toDouble();
        final rec = ui.PictureRecorder();
        final c = Canvas(rec);
        c.drawImage(img, Offset.zero, Paint());
        final paint = Paint()..color = Colors.black;
        for (final r in e.value) {
          c.drawRect(
            Rect.fromLTRB(
              r.left * w - 1,
              r.top * h - 1,
              r.right * w + 1,
              r.bottom * h + 1,
            ),
            paint,
          );
        }
        final res = await rec.endRecording().toImage(img.width, img.height);
        final bd = await res.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        res.dispose();
        if (bd != null) {
          out[e.key] = _RedImg(bd.buffer.asUint8List(), w * 72 / dpi, h * 72 / dpi);
        }
        break;
      }
    }
    return out;
  }

  Future<void> _saveInk() async {
    if (!_dirty) {
      _snack('Kaydedilecek değişiklik yok.');
      return;
    }
    if (_fileLen > kEditMaxBytes) {
      _snack(
        'Dosya ${(_fileLen / 1048576).toStringAsFixed(0)} MB. Çizimler 100 MB '
        'üstü dosyalara işlenemiyor.',
      );
      return;
    }
    await _busyRun(() async {
      final inks = <_InkRec>[];
      final txts = <_TxtJob>[];
      final redRects = <int, List<Rect>>{};
      final entries = _items.entries.toList();
      for (final e in entries) {
        final pn = e.key;
        for (final it in e.value) {
          if (it is _BStroke) {
            final flat = <double>[];
            for (final o in it.pts) {
              flat
                ..add(o.dx)
                ..add(o.dy);
            }
            inks.add((pn, flat, it.color.toARGB32(), it.widthFrac, it.kind));
          } else if (it is _BRedact) {
            redRects.putIfAbsent(pn, () => []).add(it.rect);
          } else if (it is _BText) {
            Uint8List? png;
            double iw = 0, ih = 0;
            if (_needsUnicode(it.text)) {
              final sz = _pageSz[pn] ?? const Size(595, 842);
              final res = await _renderText(
                it.text,
                it.color,
                it.fs * sz.height,
                it.font,
                (1 - it.rect.left) * sz.width,
              );
              if (res != null) {
                png = res.$1;
                iw = res.$2;
                ih = res.$3;
              }
            }
            txts.add(_TxtJob(
              pn,
              it.rect.left,
              it.rect.top,
              it.rect.right,
              it.rect.bottom,
              it.text,
              it.color.toARGB32(),
              it.fs,
              it.cover,
              it.font,
              png,
              iw,
              ih,
            ));
          }
        }
      }
      var reds = <int, _RedImg>{};
      if (redRects.isNotEmpty) {
        final bytes = await widget.file.readAsBytes();
        reds = await _redactImages(bytes, redRects);
        if (reds.length != redRects.length) {
          throw 'Karartma için sayfa görüntüsü alınamadı.';
        }
      }
      final out = await _burn(widget.file.path, inks, txts, reds);
      await _applyBytes(out, 'Değişiklikler PDF\'e kaydedildi.');
    });
  }

  // PDF -> Word (.docx): paragraf, font ve bicim korunur; paylasim ekrani acilir.
  Future<void> _toWord() async {
    final out = await PdfToWord.convert(widget.file.path);
    if (out == null) {
      _snack('PDF içinde metin bulunamadı (taranmış olabilir).');
      return;
    }
    final dir = await getTemporaryDirectory();
    var stem = widget.title;
    if (stem.toLowerCase().endsWith('.pdf')) {
      stem = stem.substring(0, stem.length - 4);
    }
    stem = stem.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final f = File('${dir.path}/$stem.docx');
    await f.writeAsBytes(out, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(f.path)], subject: '$stem.docx'),
    );
  }

  // ---- Menü (eski düzenleme modundaki üç nokta menüsü) ----

  Future<void> _menu(String v) async {
    if (v == 'jump') {
      await _jumpDialog();
      return;
    }
    if (v == 'share') {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(widget.file.path)], subject: widget.title),
      );
      return;
    }
    if (_dirty && v != 'print' && v != 'saveas') {
      _snack('Önce çizimleri kaydedin (✓ Kaydet).');
      return;
    }
    if (v == 'word') {
      await _busyRun(_toWord);
      return;
    }
    await _busyRun(() async {
      final base = await _readEditable();
      if (base == null) return;
      final pIdx = (_page.value - 1).clamp(0, 99999).toInt();
      switch (v) {
        case 'studio':
          if (!mounted) return;
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ProPageOrganizerScreen(bytes: base, name: widget.title),
            ),
          );
        case 'crop':
          if (!mounted) return;
          final out1 = await Navigator.push<Uint8List?>(
            context,
            MaterialPageRoute(
              builder: (_) => CropScreen(bytes: base, pageIndex: pIdx),
            ),
          );
          if (out1 != null) await _applyBytes(out1, 'Kırpma uygulandı.');
        case 'rotate':
          final out2 = await ProViewerOps.rotatePage(base, pIdx, null);
          await _applyBytes(out2, 'Sayfa döndürüldü.');
        case 'delete':
          final out3 = await ProViewerOps.deletePage(base, pIdx, null);
          await _applyBytes(out3, 'Sayfa silindi.');
        case 'compress':
          final out4 = await ProViewerOps.compress(base, null);
          await _applyBytes(
            out4,
            'Sıkıştırıldı: ${(base.length / 1048576).toStringAsFixed(1)} MB → '
            '${(out4.length / 1048576).toStringAsFixed(1)} MB',
          );
        case 'print':
          await PdfService.printPdf(base, widget.title);
        case 'saveas':
          await PdfService.saveAsToDevice(base, widget.title);
      }
    });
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

  Widget _thumbStrip() {
    return PdfDocumentViewBuilder.file(
      _view.path,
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
                        child: ValueListenableBuilder<bool>(
                          valueListenable: _scrolling,
                          builder: (context, sc, _) => sc
                              ? const SizedBox.expand()
                              : PdfPageView(
                                  document: document,
                                  pageNumber: i + 1,
                                  alignment: Alignment.center,
                                ),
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

  PopupMenuItem<String> _mi(String v, IconData ic, String t, {Color? color}) {
    return PopupMenuItem<String>(
      value: v,
      child: Row(
        children: [
          Icon(ic, size: 20, color: color),
          const SizedBox(width: 12),
          Flexible(child: Text(t)),
        ],
      ),
    );
  }

  // Arama cubugu: yazip klavyedeki ara tusuna bas; asagi ok = sonraki,
  // yukari ok = onceki sonuc (ilk sayfadan son sayfaya dogru).
  Widget _searchBar(BuildContext context) {
    final m = _searcher.matches.length;
    final cur = _searcher.currentIndex;
    String info = '';
    if (_searched) {
      if (_searcher.isSearching) {
        info = m > 0 ? '${(cur ?? 0) + 1} / $m…' : 'Aranıyor…';
      } else {
        info = m == 0 ? 'Bulunamadı' : '${(cur ?? 0) + 1} / $m';
      }
    }
    final canNav = _q.text.trim().isNotEmpty;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer.withValues(alpha: 0.98),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Aramayı kapat',
                icon: const Icon(Icons.close),
                onPressed: _closeSearch,
              ),
              Expanded(
                child: TextField(
                  controller: _q,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _runSearch,
                  decoration: const InputDecoration(
                    hintText: 'PDF içinde ara',
                    border: InputBorder.none,
                  ),
                ),
              ),
              Text(
                info,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              _hb(Icons.keyboard_arrow_up, 'Önceki sonuç',
                  canNav ? _prevMatch : null),
              _hb(Icons.keyboard_arrow_down, 'Sonraki sonuç',
                  canNav ? _nextMatch : null),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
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
              _hb(Icons.search, 'PDF içinde ara', _openSearch),
              _hb(
                Icons.brush_outlined,
                'Çizim araçları',
                () => _setTool(_tool == _Tool.off ? _Tool.pen : _Tool.off),
                active: _tool != _Tool.off,
              ),
              _hb(
                _showStrip ? Icons.view_carousel : Icons.view_carousel_outlined,
                'Önizlemeler',
                () => setState(() => _showStrip = !_showStrip),
              ),
              PopupMenuButton<String>(
                tooltip: 'Menü',
                icon: const Icon(Icons.more_vert, size: 22),
                padding: EdgeInsets.zero,
                onSelected: _menu,
                itemBuilder: (_) => [
                  _mi('jump', Icons.pin_outlined, 'Sayfaya Git'),
                  const PopupMenuDivider(),
                  _mi('studio', Icons.grid_view_rounded, 'Sayfa Stüdyosu'),
                  _mi('crop', Icons.crop, 'Sayfaları Kırp'),
                  _mi('rotate', Icons.rotate_right, 'Bu Sayfayı Döndür'),
                  _mi('delete', Icons.delete_outline, 'Bu Sayfayı Sil',
                      color: Colors.red),
                  _mi('compress', Icons.compress, 'Sıkıştır'),
                  const PopupMenuDivider(),
                  _mi('word', Icons.description_outlined, 'Word\'e Dönüştür (.docx)'),
                  _mi('print', Icons.print_outlined, 'Yazdır'),
                  _mi('saveas', Icons.save_as_outlined, 'Cihaza Farklı Kaydet'),
                  _mi('share', Icons.share_outlined, 'Paylaş'),
                ],
              ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toolBtn(
    IconData icon,
    String label,
    bool on,
    VoidCallback? tap, {
    Widget? iconWidget,
  }) {
    final cs = Theme.of(context).colorScheme;
    final col = tap == null ? cs.onSurface.withValues(alpha: 0.3) : (on ? cs.primary : cs.onSurface);
    return InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            iconWidget ?? Icon(icon, size: 22, color: col),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 11,
                color: col,
                fontWeight: on ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sizeChip(int i, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: const TextStyle(fontSize: 12)),
        visualDensity: VisualDensity.compact,
        selected: _sizeIdx == i,
        onSelected: (_) => setState(() => _sizeIdx = i),
      ),
    );
  }

  Widget _drawBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isErase = _tool == _Tool.eraser;
    final isRedact = _tool == _Tool.redact;
    final usesSize = _tool != _Tool.fix && !isRedact;
    final cur = _toolColor[_tool];
    final big = _fileLen > kEditMaxBytes;
    return Material(
      color: cs.surfaceContainer.withValues(alpha: 0.97),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 58,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                children: [
                  _toolBtn(Icons.edit, 'Kalem', _tool == _Tool.pen,
                      () => _setTool(_Tool.pen)),
                  _toolBtn(Icons.highlight, 'Vurgu', _tool == _Tool.hl,
                      () => _setTool(_Tool.hl)),
                  _toolBtn(Icons.format_underlined, 'Altı Çiz',
                      _tool == _Tool.line, () => _setTool(_Tool.line)),
                  _toolBtn(Icons.edit_note, 'Yazı Düzelt', _tool == _Tool.fix,
                      () => _setTool(_Tool.fix)),
                  _toolBtn(Icons.text_fields, 'Metin', _tool == _Tool.text,
                      () => _setTool(_Tool.text)),
                  _toolBtn(Icons.hide_source, 'Karart', isRedact,
                      () => _setTool(_Tool.redact)),
                  _toolBtn(Icons.cleaning_services_outlined, 'Silgi',
                      _tool == _Tool.eraser, () => _setTool(_Tool.eraser)),
                  const SizedBox(width: 6),
                  _toolBtn(
                    _nav ? Icons.edit_outlined : Icons.pan_tool_alt_outlined,
                    _nav ? 'Çiz' : 'Kaydır',
                    _nav,
                    _toggleNav,
                  ),
                  _toolBtn(Icons.undo, 'Geri Al', false,
                      _hist.isEmpty ? null : _undo),
                  _toolBtn(Icons.redo, 'Yinele', false,
                      _redo.isEmpty ? null : _redoAct),
                  _toolBtn(
                    Icons.check,
                    'Kaydet',
                    false,
                    _saveInk,
                    iconWidget: Badge(
                      smallSize: 8,
                      isLabelVisible: _dirty,
                      child: Icon(Icons.check, size: 22, color: cs.onSurface),
                    ),
                  ),
                  _toolBtn(Icons.close, 'Kapat', false,
                      () => _setTool(_Tool.off)),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  if (isErase) ...[
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Çizgi Sil',
                            style: TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        selected: _eraseMode == 0,
                        onSelected: (_) => setState(() => _eraseMode = 0),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: const Text('Alan Sil',
                            style: TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        selected: _eraseMode == 1,
                        onSelected: (_) => setState(() => _eraseMode = 1),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: ActionChip(
                        label: const Text('Sayfayı Temizle',
                            style: TextStyle(fontSize: 12)),
                        visualDensity: VisualDensity.compact,
                        onPressed: _clearPage,
                      ),
                    ),
                  ] else if (!isRedact)
                    for (final c in _palette)
                      GestureDetector(
                        onTap: () => setState(() => _toolColor[_tool] = c),
                        child: Container(
                          width: 28,
                          height: 28,
                          margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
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
                  if (usesSize) ...[
                    const SizedBox(width: 4),
                    _sizeChip(0, 'İnce'),
                    _sizeChip(1, 'Orta'),
                    _sizeChip(2, 'Kalın'),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Text(
                big
                    ? 'Bu dosya 100 MB üstü: çizimler ekranda görünür ama PDF\'e kaydedilemez.'
                    : (isRedact
                        ? 'Gizlenecek yeri sürükle. Kaydedince o sayfa resme çevrilir, yazı geri okunamaz.'
                        : (_tool == _Tool.fix
                            ? 'Yazının üzerine dokun veya sürükle: mevcut yazı düzenlenir.'
                            : (_drawing
                                ? 'Çizerken sayfa kaymaz. Gezinmek için "Kaydır"a bas.'
                                : 'Kaydır modu açık: sayfayı gezebilirsin. Çizmek için "Çiz"e bas.'))),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: big ? Colors.orangeAccent : null,
                      fontSize: 11,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaydedilmemiş değişiklikler var'),
        content: const Text('Çıkarsanız çizimler ve yazılar silinir.'),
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
      setState(() => _items = {});
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 260);
    const curve = Curves.easeInOutCubic;
    final showBar = _tool != _Tool.off;
    return PopScope(
      canPop: !_dirty && !_searchOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_searchOpen) {
          _closeSearch();
        } else {
          _confirmLeave();
        }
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
                  _view.path,
                  key: ValueKey(_rev),
                  controller: _controller,
                  params: PdfViewerParams(
                    onPageChanged: _onPage,
                    calculateInitialPageNumber: (doc, c) =>
                        math.min(_page.value, doc.pages.length),
                    // Yuksek deger = parmak birakildiktan sonra daha uzun suzulme.
                    interactionEndFrictionCoefficient: 0.008,
                    verticalCacheExtent: 2.0,
                    horizontalCacheExtent: 1.0,
                    maxImageBytesCachedOnMemory: 160 * 1024 * 1024,
                    panEnabled: !_drawing,
                    scaleEnabled: !_drawing,
                    pageOverlaysBuilder: _pageOverlays,
                    pagePaintCallbacks: [
                      (canvas, pageRect, page) =>
                          _searcher.pageTextMatchPaintCallback(
                              canvas, pageRect, page),
                    ],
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
                    child: _searchOpen ? _searchBar(context) : _header(context),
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
