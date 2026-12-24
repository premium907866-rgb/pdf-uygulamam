// Word (.docx) goruntuleyici / duzenleyici.
// Modul parcalara ayrildi (ayni kutuphane): word_xml (XML+bicim), word_doc (belge modeli),
// word_ops (bicim islemleri), word_editui (duzenleme), word_find (arama), word_tools (araclar).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'app_theme.dart';
import 'color_palette.dart' show showColorPalette;
import 'docx_utils.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;

part 'word_xml.dart';
part 'word_doc.dart';
part 'word_ops.dart';
part 'word_editui.dart';
part 'word_find.dart';
part 'word_tools.dart';

class _Ctx {
  final double px, maxW;
  final int theme;
  final Color ink;
  const _Ctx(this.px, this.maxW, this.theme, this.ink);
}

class _M {
  final _Para p;
  final int start;
  final int top;
  _M(this.p, this.start, this.top);
}

// Yeniden yazilinca kaybolacak icerik tasiyan paragraflar.
final RegExp _lockRe = RegExp(
    r'<w:(hyperlink|fldSimple|fldChar|instrText|footnoteReference|endnoteReference|commentReference|sym|sdt|drawing|pict|object|ptab)\b'
    r'|<m:oMath|<mc:AlternateContent|<w:br [^>]*w:type="(page|column)"');

// Turkce buyuk/kucuk harf esitligi (uzunluk degismez).
String _fold(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

class _Snap {
  final Uint8List bytes;
  bool dirty;
  _Snap(this.bytes, this.dirty);
}

class WordViewScreen extends StatefulWidget {
  final Uint8List bytes;
  final String name;
  final File? file;
  const WordViewScreen({super.key, required this.bytes, required this.name, this.file});

  @override
  State<WordViewScreen> createState() => _WordViewScreenState();
}

class _WordViewScreenState extends State<WordViewScreen> {
  static const List<Color> _pageCols = <Color>[Color(0xFFFFFFFF), Color(0xFFF4ECD8), Color(0xFF16181F)];
  static const List<Color> _inkCols = <Color>[Color(0xFF1B1B1B), Color(0xFF3B2F1E), Color(0xFFDDE0E6)];

  _Doc? _doc;
  _DocParser? _pr;
  String? _error;
  Map<String, Uint8List>? _files;
  String _xml = '';
  final List<String> _styleAdds = <String>[];

  double _zoom = 1.0;
  int _mode = 0; // 0 mobil, 1 sayfa
  int _theme = 0;
  bool _edit = false;
  bool _dirty = false;
  bool _showTrack = true;
  File? _savedAs;
  final List<_Ed> _eds = <_Ed>[];
  late Uint8List _src = widget.bytes; // son yuklenen surum
  int _rev = 0;
  final List<_Snap> _undo = <_Snap>[];
  final List<_Snap> _redo = <_Snap>[];
  String? _store; // taslak ve okuma konumu dosyalarinin kok yolu

  bool _finding = false;
  bool _replOn = false;
  final TextEditingController _findC = TextEditingController();
  final TextEditingController _replC = TextEditingController();
  String _q = '';
  final List<_M> _matches = <_M>[];
  final Map<_Para, List<int>> _pm = <_Para, List<int>>{};
  int _cur = 0;
  final GlobalKey _matchKey = GlobalKey();
  _Para? _keyPara;

  final ScrollController _sc = ScrollController();
  final Map<int, Offset> _pts = <int, Offset>{};
  double _pinch0 = 0, _zoom0 = 1;
  double _lastPx = 1.2, _lastW = 360;
  final Map<String, TapGestureRecognizer> _recs = <String, TapGestureRecognizer>{};

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 30), _load);
  }

  @override
  void dispose() {
    final st = _store;
    if (st != null && _sc.hasClients) {
      try {
        File('$st.pos').writeAsStringSync('${_sc.offset};$_mode;$_zoom');
      } catch (_) {}
    }
    for (final r in _recs.values) {
      r.dispose();
    }
    _sc.dispose();
    _findC.dispose();
    _replC.dispose();
    super.dispose();
  }

  void _load() {
    try {
      _reload(widget.bytes);
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() {});
    if (_error == null) _restore();
  }

  /// Belgeyi verilen surumden yeniden kurar.
  void _reload(Uint8List bytes) {
    final files = DocxUtils.readZip(bytes);
    final dx = files['word/document.xml'];
    if (dx == null) throw const FormatException('document.xml yok');
    final xml = utf8.decode(dx, allowMalformed: true);
    final pr = _DocParser(files, xml);
    final doc = pr.run();
    _files = files;
    _xml = xml;
    _doc = doc;
    _pr = pr;
    _src = bytes;
    _eds.clear();
    _styleAdds.clear();
    _keyPara = null;
    _matches.clear();
    _pm.clear();
    _cur = 0;
  }

  void _refresh(bool dirty) {
    if (!mounted) return;
    setState(() => _dirty = dirty);
    if (_finding) _doFind(_findC.text);
  }

  /// Degisiklik olduysa geri alma kaydi tutar, belgeyi yeniler ve taslak yazar.
  void _finishChange(Uint8List before, bool wasDirty, int rev) {
    if (_rev == rev) return;
    _undo.add(_Snap(before, wasDirty));
    if (_undo.length > 20) _undo.removeAt(0);
    _redo.clear();
    try {
      _reload(_buildBytes());
    } catch (e) {
      _reload(before);
      _undo.removeLast();
      _snack('İşlem uygulanamadı: $e');
      _refresh(wasDirty);
      return;
    }
    _refresh(true);
    _draftWrite();
  }

  void _step(List<_Snap> from, List<_Snap> to) {
    if (from.isEmpty) return;
    to.add(_Snap(_buildBytes(), _dirty));
    final s = from.removeLast();
    _reload(s.bytes);
    _refresh(s.dirty);
    if (s.dirty) {
      _draftWrite();
    } else {
      _draftDrop();
    }
  }

  void _draftWrite() {
    final st = _store;
    if (st == null) return;
    File('$st.docx').writeAsBytes(_src).then((_) {}, onError: (_) {});
  }

  void _draftDrop() {
    final st = _store;
    if (st == null) return;
    try {
      final f = File('$st.docx');
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  /// Kalinan yeri ve kaydedilmemis taslagi geri getirir.
  Future<void> _restore() async {
    try {
      final dir = Directory('${(await getApplicationSupportDirectory()).path}/word');
      await dir.create(recursive: true);
      _store = '${dir.path}/${widget.bytes.length}_${DocxUtils.crc32(widget.bytes)}';
      final pos = File('$_store.pos');
      if (await pos.exists()) {
        final v = (await pos.readAsString()).split(';');
        if (mounted && v.length == 3) {
          setState(() {
            _mode = int.tryParse(v[1]) ?? 0;
            _zoom = (double.tryParse(v[2]) ?? 1.0).clamp(0.5, 4.0).toDouble();
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_sc.hasClients) _sc.jumpTo(double.tryParse(v[0]) ?? 0);
          });
        }
      }
      final draft = File('$_store.docx');
      if (!await draft.exists() || !mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Kaydedilmemiş değişiklik bulundu'),
          content: const Text('Geri yüklensin mi?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Sil')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Geri yükle')),
          ],
        ),
      );
      if (yes == true) {
        final bytes = await draft.readAsBytes();
        _undo.add(_Snap(_buildBytes(), _dirty));
        _reload(bytes);
        _refresh(true);
      } else if (yes == false) {
        _draftDrop();
      }
    } catch (_) {}
  }

  /// Belgedeki tum paragraflar, sirasiyla.
  List<_Para> _allParas() {
    final out = <_Para>[];
    void walk(_Block b) {
      if (b is _Para) {
        out.add(b);
        b.extra.forEach(walk);
      } else if (b is _Tbl) {
        for (final r in b.rows) {
          for (final cl in r.cells) {
            cl.blocks.forEach(walk);
          }
        }
      }
    }

    _doc?.blocks.forEach(walk);
    return out;
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 2200), content: Text(t)));
  }

  String get _base {
    final n = widget.name;
    final d = n.lastIndexOf('.');
    return d > 0 ? n.substring(0, d) : n;
  }

  // ---------------- yazi stili ----------------

  String? _fam(String? f) {
    if (f == null) return null;
    final l = f.toLowerCase();
    if (l.contains('times') || l.contains('georgia') || l.contains('cambria') || l.contains('garamond') || l.contains('palatino') || l.contains('book antiqua')) {
      return 'serif';
    }
    if (l.contains('courier') || l.contains('consolas') || l.contains('mono')) return 'monospace';
    return null;
  }

  TextStyle _ts(_Rpr r, _Ctx c) {
    final dark = c.theme == 2;
    var fg = c.ink;
    final col = r.color;
    if (col != null) {
      fg = (dark && col.computeLuminance() < 0.3) ? c.ink : col;
    }
    if (r.hl != null && dark) fg = const Color(0xFF111111);
    final deco = <TextDecoration>[];
    if (r.u == true) deco.add(TextDecoration.underline);
    if (r.strike == true) deco.add(TextDecoration.lineThrough);
    var fs = (r.sz ?? 11.0) * c.px;
    if (r.va != null && r.va != 0) fs *= 0.7;
    return TextStyle(
      color: fg,
      fontSize: fs,
      fontWeight: r.b == true ? FontWeight.w700 : FontWeight.w400,
      fontStyle: r.i == true ? FontStyle.italic : FontStyle.normal,
      decoration: deco.isEmpty ? TextDecoration.none : TextDecoration.combine(deco),
      backgroundColor: r.hl,
      fontFamily: _fam(r.font),
    );
  }

  Color _shade(Color c, int theme) {
    if (theme == 2 && c.computeLuminance() > 0.6) return const Color(0xFF242832);
    return c;
  }

  _Para? get _curPara => _matches.isEmpty ? null : _matches[_cur].p;
  int get _curStart => _matches.isEmpty ? -1 : _matches[_cur].start;

  bool _isUrl(String l) =>
      l.startsWith('http') || l.startsWith('mailto:') || l.startsWith('tel:') || l.startsWith('www.');

  TapGestureRecognizer _rec(String url) {
    return _recs.putIfAbsent(url, () {
      final r = TapGestureRecognizer();
      r.onTap = () {
        Clipboard.setData(ClipboardData(text: url));
        _snack('Bağlantı kopyalandı: $url');
      };
      return r;
    });
  }

  void _addText(List<InlineSpan> out, String text, int base, _Para p, TextStyle st, bool caps, String? link) {
    String cp(String s) => caps ? s.toUpperCase() : s;
    final rec = (link != null && _isUrl(link)) ? _rec(link) : null;
    final ms = _pm[p];
    if (ms == null || _q.isEmpty) {
      out.add(TextSpan(text: cp(text), style: st, recognizer: rec));
      return;
    }
    var pos = 0;
    final end = text.length;
    for (final m in ms) {
      final a = m - base;
      final b = a + _q.length;
      if (b <= 0 || a >= end) continue;
      final from = math.max(a, 0);
      final to = math.min(b, end);
      if (from > pos) out.add(TextSpan(text: cp(text.substring(pos, from)), style: st, recognizer: rec));
      final isCur = identical(p, _curPara) && m == _curStart;
      out.add(TextSpan(
        text: cp(text.substring(from, to)),
        recognizer: rec,
        style: st.copyWith(
          backgroundColor: isCur ? const Color(0xFFFF9800) : const Color(0xFFFFEB3B),
          color: Colors.black,
        ),
      ));
      pos = to;
    }
    if (pos < end) out.add(TextSpan(text: cp(text.substring(pos)), style: st, recognizer: rec));
  }

  // ---------------- blok widget'lari ----------------

  Widget _blockW(_Block b, _Ctx c) {
    if (b is _Para) return _paraW(b, c);
    return _tblW(b as _Tbl, c);
  }

  Widget _paraW(_Para p, _Ctx c) {
    final px = c.px;
    final eff = p.eff;
    final spans = <InlineSpan>[];
    final fi = eff.first;
    if (fi != null && fi > 0 && p.label == null) {
      spans.add(WidgetSpan(child: SizedBox(width: fi * px)));
    }
    var off = 0;
    for (final s in p.segs) {
      final cid = s.cid;
      if (cid != null) {
        if (_doc != null && _doc!.comments.containsKey(cid)) {
          spans.add(WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: () => _showComment(cid),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 2 * px),
                child: Icon(Icons.comment_rounded, size: 13 * px + 4, color: const Color(0xFFF5A623)),
              ),
            ),
          ));
        }
        continue;
      }
      final im = s.img;
      if (im != null) {
        final wpx = math.min(im.w * px, c.maxW).toDouble();
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Image.memory(
            im.bytes,
            width: wpx,
            fit: BoxFit.contain,
            cacheWidth: 1400,
            gaplessPlayback: true,
            errorBuilder: (ctx, err, trace) => const SizedBox.shrink(),
          ),
        ));
        continue;
      }
      if (s.text.isEmpty) continue;
      if (s.mark == 2 && !_showTrack) {
        off += s.text.length;
        continue;
      }
      var rr = s.r;
      if (_showTrack && s.mark != 0) {
        rr = rr.copy();
        if (s.mark == 1) {
          rr.u = true;
          rr.color = const Color(0xFF1565C0);
        } else {
          rr.strike = true;
          rr.color = const Color(0xFFD32F2F);
        }
      }
      final style = _ts(rr, c);
      final va = rr.va ?? 0;
      if (va != 0) {
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Transform.translate(
            offset: Offset(0, -va * (style.fontSize ?? 12) * 0.45),
            child: Text(s.text, style: style),
          ),
        ));
      } else {
        _addText(spans, s.text, off, p, style, rr.caps == true, s.link);
      }
      off += s.text.length;
    }
    final lf = (eff.line ?? 1.0) * 1.15;
    final fs0 = (p.base.sz ?? 11.0) * px;
    final align = eff.jc == 'c'
        ? TextAlign.center
        : eff.jc == 'r'
            ? TextAlign.right
            : eff.jc == 'j'
                ? TextAlign.justify
                : TextAlign.left;
    Widget body;
    if (spans.isEmpty) {
      body = SizedBox(height: fs0 * lf);
    } else {
      body = Text.rich(
        TextSpan(children: spans, style: TextStyle(color: c.ink, height: lf, fontSize: fs0)),
        textAlign: align,
      );
    }
    Widget inner = body;
    final lab = p.label;
    if (lab != null) {
      inner = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: p.hang * px, child: Text(lab, style: _ts(p.firstFmt, c).copyWith(height: lf))),
          Expanded(child: body),
        ],
      );
    }
    final left = (eff.left ?? 0) - (lab != null ? p.hang : 0);
    final pad = EdgeInsets.fromLTRB(
      math.max(0.0, left) * px,
      (eff.before ?? 0) * px,
      (eff.right ?? 0) * px,
      (eff.after ?? 0) * px,
    );
    Widget w;
    if (eff.shd != null || eff.bdr != null) {
      final bs = BorderSide(color: eff.bdrColor ?? c.ink.withValues(alpha: 0.6), width: math.max(0.6, 0.75 * px));
      final bd = eff.bdr ?? '';
      w = Container(
        margin: pad,
        padding: EdgeInsets.symmetric(vertical: 2 * px, horizontal: 3 * px),
        decoration: BoxDecoration(
          color: eff.shd == null ? null : _shade(eff.shd!, c.theme),
          border: bd.isEmpty
              ? null
              : Border(
                  top: bd.contains('t') ? bs : BorderSide.none,
                  bottom: bd.contains('b') ? bs : BorderSide.none,
                  left: bd.contains('l') ? bs : BorderSide.none,
                  right: bd.contains('r') ? bs : BorderSide.none,
                ),
        ),
        child: inner,
      );
    } else {
      w = Padding(padding: pad, child: inner);
    }
    if (p.extra.isNotEmpty) {
      w = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        w,
        for (final e in p.extra) _blockW(e, c),
      ]);
    }
    if (identical(p, _keyPara)) w = KeyedSubtree(key: _matchKey, child: w);
    if (_edit) {
      w = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _editPara(p),
        child: p.edited
            ? DecoratedBox(
                decoration: BoxDecoration(border: Border(left: BorderSide(color: AppTheme.accent(context), width: 3))),
                child: w,
              )
            : w,
      );
    }
    return w;
  }

  Widget _tblW(_Tbl t, _Ctx c) {
    final bc = t.color ?? (c.theme == 2 ? const Color(0x66FFFFFF) : const Color(0xFF8A8A8A));
    final bs = BorderSide(color: bc, width: math.max(0.6, 0.5 * c.px));
    final rows = <Widget>[];
    for (final r in t.rows) {
      final cells = <Widget>[];
      for (final cell in r.cells) {
        final bordered = t.bordered || cell.bordered;
        final Widget content = cell.vm == 'continue'
            ? SizedBox(height: 4 * c.px)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final b in cell.blocks) _blockW(b, c)],
              );
        cells.add(Expanded(
          flex: (cell.w * 10).round().clamp(1, 100000).toInt(),
          child: Container(
            padding: EdgeInsets.all(3 * c.px),
            decoration: BoxDecoration(
              color: cell.fill == null ? null : _shade(cell.fill!, c.theme),
              border: bordered ? Border(right: bs, bottom: bs) : null,
            ),
            child: content,
          ),
        ));
      }
      if (cells.isEmpty) continue;
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells)));
    }
    return Container(
      margin: EdgeInsets.symmetric(vertical: 4 * c.px),
      decoration: t.bordered ? BoxDecoration(border: Border(top: bs, left: bs)) : null,
      child: Column(children: rows),
    );
  }

  // ---------------- tahmini yukseklik (gezinme icin) ----------------

  double _estH(_Block b, double w, double px) {
    if (b is _Para) {
      final fs = (b.base.sz ?? 11.0) * px;
      final iw = math.max(40.0, w - ((b.eff.left ?? 0) + (b.eff.right ?? 0)) * px);
      final cpl = math.max(6.0, iw / (fs * 0.5));
      final lines = math.max(1, (b.text.length / cpl).ceil());
      var h = lines * fs * 1.3 + ((b.eff.before ?? 0) + (b.eff.after ?? 0)) * px;
      for (final s in b.segs) {
        final im = s.img;
        if (im != null) h += im.h * px + 4;
      }
      for (final e in b.extra) {
        h += _estH(e, w, px);
      }
      return h;
    }
    final t = b as _Tbl;
    var total = 8 * px;
    for (final r in t.rows) {
      var tw = 0.0;
      for (final cl in r.cells) {
        tw += cl.w;
      }
      var mh = 0.0;
      for (final cl in r.cells) {
        final cw = tw > 0 ? w * cl.w / tw : w;
        var ch = 0.0;
        for (final x in cl.blocks) {
          ch += _estH(x, cw - 6 * px, px);
        }
        mh = math.max(mh, ch);
      }
      total += mh;
    }
    return total;
  }

  // ---------------- arayuz ----------------

  Widget _pillItem(IconData ic, String label, VoidCallback onTap, {bool hot = false}) {
    final col = hot ? AppTheme.accent(context) : AppTheme.text(context);
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(ic, color: col, size: 24),
            const SizedBox(height: 3),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: col, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _banner() {
    return Container(
      width: double.infinity,
      color: AppTheme.accentSoft(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.edit_note_rounded, color: AppTheme.accent(context)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Düzenleme açık: değiştirmek için bir paragrafa dokun.',
              style: TextStyle(color: AppTheme.text(context), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  double _dist() {
    if (_pts.length < 2) return 0;
    final v = _pts.values.toList();
    return (v[0] - v[1]).distance;
  }

  Widget _content(_Doc doc, BoxConstraints cons) {
    final vw = cons.maxWidth;
    double px, w, padL, padR;
    if (_mode == 0) {
      px = 1.15 * _zoom;
      w = vw;
      padL = 16;
      padR = 16;
    } else {
      px = (vw - 12) / doc.pgW * _zoom;
      w = doc.pgW * px;
      padL = doc.mL * px;
      padR = doc.mR * px;
    }
    final inner = math.max(60.0, w - padL - padR);
    _lastPx = px;
    _lastW = inner;
    final c = _Ctx(px, inner, _theme, _inkCols[_theme]);
    final blocks = doc.blocks;
    final list = ListView.builder(
      controller: _sc,
      physics: _pts.length >= 2 ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(padL, _mode == 0 ? 12 : 36 * px, padR, 130),
      itemCount: blocks.length,
      itemBuilder: (ctx, i) => _blockW(blocks[i], c),
    );
    Widget page = _edit ? list : SelectionArea(child: list);
    if (_mode == 0) {
      page = ColoredBox(color: _pageCols[_theme], child: page);
    } else {
      page = Container(width: w, color: _pageCols[_theme], child: page);
      if (w + 12 > vw) {
        page = SingleChildScrollView(scrollDirection: Axis.horizontal, child: page);
      } else {
        page = Center(child: page);
      }
    }
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: page,
    );
  }

  Widget _bodyW() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Word açılamadı: $_error', style: TextStyle(color: AppTheme.sub(context))),
        ),
      );
    }
    final doc = _doc;
    if (doc == null) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        if (_edit) _banner(),
        if (_finding) _findBar(),
        Expanded(
          child: LayoutBuilder(
            builder: (ctx, cons) => Stack(
              children: [
                Positioned.fill(
                  child: Listener(
                    onPointerDown: (e) {
                      _pts[e.pointer] = e.position;
                      if (_pts.length == 2) {
                        _pinch0 = _dist();
                        _zoom0 = _zoom;
                        setState(() {});
                      }
                    },
                    onPointerMove: (e) {
                      if (!_pts.containsKey(e.pointer)) return;
                      _pts[e.pointer] = e.position;
                      if (_pts.length == 2 && _pinch0 > 0) {
                        final z = (_zoom0 * _dist() / _pinch0).clamp(0.5, 4.0).toDouble();
                        if ((z - _zoom).abs() > 0.01) setState(() => _zoom = z);
                      }
                    },
                    onPointerUp: (e) {
                      _pts.remove(e.pointer);
                      if (_pts.length < 2) setState(() {});
                    },
                    onPointerCancel: (e) {
                      _pts.remove(e.pointer);
                      if (_pts.length < 2) setState(() {});
                    },
                    child: _content(doc, cons),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 10 + MediaQuery.of(context).padding.bottom,
                  child: Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.card(context),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(color: AppTheme.line(context)),
                      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 20, offset: Offset(0, 8))],
                    ),
                    child: Row(
                      children: [
                        _pillItem(Icons.edit_outlined, 'Düzenle', () => setState(() => _edit = !_edit), hot: _edit),
                        _pillItem(Icons.search_rounded, 'Bul', _toggleFind, hot: _finding),
                        _pillItem(_mode == 0 ? Icons.smartphone_rounded : Icons.description_outlined, _mode == 0 ? 'Mobil' : 'Sayfa',
                            () => setState(() => _mode = _mode == 0 ? 1 : 0)),
                        _pillItem(Icons.apps_rounded, 'Araçlar', _tools),
                        _pillItem(Icons.save_outlined, 'Kaydet', _save, hot: _dirty),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        appBar: AppBar(
          title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
          actions: [
            if (_edit || _undo.isNotEmpty || _redo.isNotEmpty) ...[
              IconButton(
                icon: const Icon(Icons.undo_rounded),
                tooltip: 'Geri al',
                onPressed: _undo.isEmpty ? null : () => _step(_undo, _redo),
              ),
              IconButton(
                icon: const Icon(Icons.redo_rounded),
                tooltip: 'Yinele',
                onPressed: _redo.isEmpty ? null : () => _step(_redo, _undo),
              ),
            ],
            IconButton(icon: const Icon(Icons.list_alt_rounded), tooltip: 'İçindekiler', onPressed: _outline),
          ],
        ),
        body: _bodyW(),
      ),
    );
  }
}
