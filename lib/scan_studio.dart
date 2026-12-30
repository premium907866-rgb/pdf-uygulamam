import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'scan_tools.dart';

class _Flt {
  final String label;
  final IconData icon;
  final bool gray;
  final double k;
  final double off;
  const _Flt(this.label, this.icon, this.gray, this.k, this.off);
}

const List<_Flt> _filters = [
  _Flt('Sihirli Renk', Icons.auto_fix_high_rounded, false, 1.4, 16),
  _Flt('Fotokopi', Icons.filter_b_and_w_rounded, true, 2.6, -145),
  _Flt('Gri', Icons.gradient_rounded, true, 1.2, 12),
  _Flt('Netleştir', Icons.tune_rounded, false, 1.25, 24),
  _Flt('Beyaz Tahta', Icons.draw_rounded, false, 1.6, 30),
  _Flt('Orijinal', Icons.photo_rounded, false, 1.0, 0),
];

List<double> _matrix(_Flt f, double bright) {
  final o = f.off + bright * 60;
  if (f.gray) {
    final r = 0.2126 * f.k;
    final g = 0.7152 * f.k;
    final b = 0.0722 * f.k;
    return <double>[r, g, b, 0, o, r, g, b, 0, o, r, g, b, 0, o, 0, 0, 0, 1, 0];
  }
  return <double>[f.k, 0, 0, 0, o, 0, f.k, 0, 0, o, 0, 0, f.k, 0, o, 0, 0, 0, 1, 0];
}

Future<ui.Image> _decode(Uint8List b) async {
  var codec = await ui.instantiateImageCodec(b);
  var img = (await codec.getNextFrame()).image;
  if (img.width > 2400) {
    img.dispose();
    codec = await ui.instantiateImageCodec(b, targetWidth: 2400);
    img = (await codec.getNextFrame()).image;
  }
  return img;
}

Future<Uint8List> _toPng(ui.Image img) async {
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

Future<Uint8List> _applyFilter(Uint8List src, int fi, double bright) async {
  if (fi == 5 && bright == 0) return src;
  final img = await _decode(src);
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.drawImage(
    img,
    Offset.zero,
    ui.Paint()..colorFilter = ui.ColorFilter.matrix(_matrix(_filters[fi], bright)),
  );
  final out = await rec.endRecording().toImage(img.width, img.height);
  final r = await _toPng(out);
  img.dispose();
  out.dispose();
  return r;
}

Future<Uint8List> _rotate90(Uint8List src) async {
  final img = await _decode(src);
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  c.translate(img.height.toDouble(), 0);
  c.rotate(math.pi / 2);
  c.drawImage(img, Offset.zero, ui.Paint());
  final out = await rec.endRecording().toImage(img.height, img.width);
  final r = await _toPng(out);
  img.dispose();
  out.dispose();
  return r;
}

// Basit otomatik kenar algilama: kucuk kopyada Otsu esigi ile parlak (kagit) bolgeyi bulur.
// Bulamazsa ya da belge zaten kadrajdaysa null doner.
Future<Rect?> _autoRect(Uint8List src) async {
  final full = await _decode(src);
  try {
    final w0 = full.width;
    final h0 = full.height;
    const tw = 160;
    final th = math.max(1, (h0 * tw / w0).round());
    final codec = await ui.instantiateImageCodec(src, targetWidth: tw, targetHeight: th);
    final small = (await codec.getNextFrame()).image;
    final bd = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
    small.dispose();
    if (bd == null) return null;
    final px = bd.buffer.asUint8List();
    final n = tw * th;
    if (px.length < n * 4) return null;
    final lum = List<int>.filled(n, 0);
    final hist = List<int>.filled(256, 0);
    for (var i = 0; i < n; i++) {
      final v = (px[i * 4] * 54 + px[i * 4 + 1] * 183 + px[i * 4 + 2] * 19) >> 8;
      lum[i] = v;
      hist[v]++;
    }
    var sum = 0.0;
    for (var i = 0; i < 256; i++) {
      sum += i * hist[i];
    }
    var sumB = 0.0;
    var wB = 0;
    var best = 0.0;
    var thr = 128;
    for (var t = 0; t < 256; t++) {
      wB += hist[t];
      if (wB == 0) continue;
      final wF = n - wB;
      if (wF == 0) break;
      sumB += t * hist[t];
      final mB = sumB / wB;
      final mF = (sum - sumB) / wF;
      final between = wB.toDouble() * wF * (mB - mF) * (mB - mF);
      if (between > best) {
        best = between;
        thr = t;
      }
    }
    final rows = List<int>.filled(th, 0);
    final cols = List<int>.filled(tw, 0);
    var bright = 0;
    for (var y = 0; y < th; y++) {
      for (var x = 0; x < tw; x++) {
        if (lum[y * tw + x] > thr) {
          rows[y]++;
          cols[x]++;
          bright++;
        }
      }
    }
    final frac = bright / n;
    if (frac < 0.12 || frac > 0.97) return null;
    var top = 0;
    var bottom = th - 1;
    var left = 0;
    var right = tw - 1;
    while (top < th && rows[top] < tw * 0.25) {
      top++;
    }
    while (bottom > top && rows[bottom] < tw * 0.25) {
      bottom--;
    }
    while (left < tw && cols[left] < th * 0.25) {
      left++;
    }
    while (right > left && cols[right] < th * 0.25) {
      right--;
    }
    if (top >= bottom || left >= right) return null;
    final cw = (right - left + 1) / tw;
    final ch = (bottom - top + 1) / th;
    if (cw * ch > 0.94 || cw * ch < 0.2) return null;
    final l = ((left / tw) - 0.012).clamp(0.0, 1.0).toDouble();
    final r = (((right + 1) / tw) + 0.012).clamp(0.0, 1.0).toDouble();
    final tp = ((top / th) - 0.012).clamp(0.0, 1.0).toDouble();
    final bt = (((bottom + 1) / th) + 0.012).clamp(0.0, 1.0).toDouble();
    return Rect.fromLTRB(l, tp, r, bt);
  } finally {
    full.dispose();
  }
}

class _Pg {
  final int id;
  Uint8List orig;
  Uint8List out;
  int f;
  double b;
  Uint8List? prev;
  _Pg(this.id, this.orig, this.out, this.f, this.b);
}

class ScanStudioScreen extends StatefulWidget {
  final List<Uint8List> initialPhotos;
  const ScanStudioScreen({super.key, required this.initialPhotos});

  @override
  State<ScanStudioScreen> createState() => _ScanStudioScreenState();
}

class _ScanStudioScreenState extends State<ScanStudioScreen> {
  final List<_Pg> _pages = [];
  final PageController _pc = PageController(viewportFraction: 0.86);
  int _cur = 0;
  int _idc = 0;
  bool _busy = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _addAll(widget.initialPhotos);
  }

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
  }

  Future<void> _addAll(List<Uint8List> list) async {
    if (list.isEmpty) return;
    setState(() => _busy = true);
    try {
      for (final b in list) {
        final out = await _applyFilter(b, 0, 0);
        if (!mounted) return;
        setState(() => _pages.add(_Pg(_idc++, b, out, 0, 0)));
      }
      if (mounted && _pages.isNotEmpty) {
        final last = _pages.length - 1;
        setState(() => _cur = last);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pc.hasClients) {
            _pc.animateToPage(last,
                duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
          }
        });
      }
    } catch (e) {
      _msg('Görsel işlenemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pick(ImageSource src) async {
    final picker = ImagePicker();
    final List<Uint8List> got = [];
    if (src == ImageSource.camera) {
      final p = await picker.pickImage(source: ImageSource.camera, imageQuality: 92);
      if (p != null) got.add(await p.readAsBytes());
    } else {
      final l = await picker.pickMultiImage(imageQuality: 92);
      for (final p in l) {
        got.add(await p.readAsBytes());
      }
    }
    await _addAll(got);
  }

  Future<void> _reapply(_Pg p) async {
    setState(() => _busy = true);
    try {
      p.out = await _applyFilter(p.orig, p.f, p.b);
    } catch (e) {
      _msg('Filtre uygulanamadı: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setFilter(int fi) async {
    if (_pages.isEmpty) return;
    final p = _pages[_cur];
    if (p.f == fi) return;
    HapticFeedback.selectionClick();
    p.f = fi;
    await _reapply(p);
  }

  Future<void> _applyAll() async {
    if (_pages.isEmpty) return;
    final f = _pages[_cur].f;
    final b = _pages[_cur].b;
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    try {
      for (final p in List<_Pg>.of(_pages)) {
        p.f = f;
        p.b = b;
        p.out = await _applyFilter(p.orig, f, b);
      }
    } catch (e) {
      _msg('Uygulanamadı: $e');
    }
    if (mounted) setState(() => _busy = false);
    _msg('Filtre tüm sayfalara uygulandı.');
  }

  Future<void> _rotate() async {
    if (_pages.isEmpty) return;
    HapticFeedback.selectionClick();
    final p = _pages[_cur];
    setState(() => _busy = true);
    try {
      p.orig = await _rotate90(p.orig);
      p.prev = null;
      p.out = await _applyFilter(p.orig, p.f, p.b);
    } catch (e) {
      _msg('Döndürülemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  // Duzenlenen gorsel sayfanin yeni asli olur; bir adim geri alinabilir.
  Future<void> _replace(_Pg p, Uint8List img) async {
    setState(() => _busy = true);
    try {
      p.prev = p.orig;
      p.orig = img;
      p.out = await _applyFilter(p.orig, p.f, p.b);
    } catch (e) {
      _msg('İşlenemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _corners() async {
    if (_pages.isEmpty) return;
    final p = _pages[_cur];
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    Rect? found;
    try {
      found = await _autoRect(p.orig);
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
    final res = await Navigator.push<Object>(
      context,
      MaterialPageRoute(builder: (_) => CornerScreen(image: p.orig, initial: found, canUndo: p.prev != null)),
    );
    if (!mounted || res == null) return;
    if (res is Uint8List) {
      await _replace(p, res);
    } else if (p.prev != null) {
      p.orig = p.prev!;
      p.prev = null;
      await _reapply(p);
    }
  }

  Future<void> _heal() async {
    if (_pages.isEmpty) return;
    final p = _pages[_cur];
    final res = await Navigator.push<Uint8List>(context, MaterialPageRoute(builder: (_) => HealScreen(image: p.orig)));
    if (!mounted || res == null) return;
    await _replace(p, res);
  }

  Future<bool> _ask(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Uygula')),
          ],
        ),
      ) ??
      false;

  void _show(int i) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pc.hasClients) _pc.jumpToPage(i);
    });
  }

  Future<void> _book() async {
    if (_pages.isEmpty) return;
    final p = _pages[_cur];
    if (!await _ask('Kitap modu', 'Bu sayfa ortadan ikiye ayrılır: sol ve sağ sayfa.') || !mounted) return;
    setState(() => _busy = true);
    try {
      final parts = await splitBook(p.orig);
      final made = <_Pg>[];
      for (final part in parts) {
        made.add(_Pg(_idc++, part, await _applyFilter(part, p.f, p.b), p.f, p.b));
      }
      if (!mounted) return;
      final i = _pages.indexOf(p);
      if (i >= 0) {
        setState(() => _pages.replaceRange(i, i + 1, made));
        _show(i);
      }
    } catch (e) {
      _msg('Bölünemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _idCard() async {
    if (_pages.length < 2) {
      _msg('Önce kimliğin ön ve arka yüzünü iki sayfa olarak çek.');
      return;
    }
    final i = _cur >= _pages.length - 1 ? _pages.length - 2 : _cur;
    if (!await _ask('Kimlik modu', '${i + 1}. ve ${i + 2}. sayfalar ön ve arka yüz olarak tek sayfada birleşir.') || !mounted) return;
    setState(() => _busy = true);
    try {
      final sheet = await idSheet(_pages[i].out, _pages[i + 1].out);
      if (!mounted) return;
      setState(() {
        _pages.replaceRange(i, i + 2, [_Pg(_idc++, sheet, sheet, 5, 0)]);
        _cur = i;
      });
      _show(i);
    } catch (e) {
      _msg('Birleştirilemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _tool(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _busy || _pages.isEmpty ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: AppTheme.accent(context)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 11.5, color: AppTheme.text2(context))),
            ],
          ),
        ),
      ),
    );
  }

  void _delete() {
    if (_pages.length <= 1) {
      _msg('Son sayfa silinemez.');
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() {
      _pages.removeAt(_cur);
      _cur = _cur.clamp(0, _pages.length - 1).toInt();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pc.hasClients) _pc.jumpToPage(_cur);
    });
  }

  void _reorder(int o, int n) {
    if (n > o) n -= 1;
    setState(() {
      final p = _pages.removeAt(o);
      _pages.insert(n, p);
      _cur = n;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pc.hasClients) _pc.jumpToPage(_cur);
    });
  }

  String _name() {
    final d = DateTime.now();
    String t(int v) => v.toString().padLeft(2, '0');
    return 'Tarama_${d.year}${t(d.month)}${t(d.day)}_${t(d.hour)}${t(d.minute)}.pdf';
  }

  Future<void> _save() async {
    if (_pages.isEmpty || _saving) return;
    HapticFeedback.mediumImpact();
    setState(() => _saving = true);
    try {
      final images = _pages.map((p) => p.out).toList();
      final pdfBytes = await PdfService.imagesToPdf(images);
      final fileName = _name();
      final file = await PdfService.saveBytesToLibrary(pdfBytes, fileName);
      if (!mounted) return;
      setState(() => _saving = false);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            initialBytes: pdfBytes,
            title: fileName,
            sourceFile: file,
            displayFile: file,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _msg('PDF oluşturma hatası: $e');
    }
  }

  void _preview(Uint8List bytes) {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: InteractiveViewer(
            maxScale: 6,
            child: Center(child: Image.memory(bytes)),
          ),
        ),
      ),
    );
  }

  Widget _top(BuildContext context) {
    final n = _pages.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Belge Tarayıcı',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.text(context),
                    )),
                Text(n == 0 ? 'Hazırlanıyor' : 'Sayfa ${_cur + 1} / $n',
                    style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Döndür',
            icon: const Icon(Icons.rotate_right_rounded),
            onPressed: _busy || n == 0 ? null : _rotate,
          ),
          IconButton(
            tooltip: 'Sayfayı sil',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: n > 1 && !_busy ? _delete : null,
          ),
          const SizedBox(width: 4),
          FilledButton.icon(
            onPressed: _saving || _busy || n == 0 ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_rounded, size: 18),
            label: const Text('PDF Yap'),
          ),
        ],
      ),
    );
  }

  Widget _pager(BuildContext context) {
    if (_pages.isEmpty) {
      return Center(child: CircularProgressIndicator(color: AppTheme.accent(context)));
    }
    return PageView.builder(
      controller: _pc,
      itemCount: _pages.length,
      onPageChanged: (i) {
        HapticFeedback.selectionClick();
        setState(() => _cur = i);
      },
      itemBuilder: (context, i) {
        final p = _pages[i];
        return AnimatedScale(
          key: ValueKey(p.id),
          scale: i == _cur ? 1.0 : 0.9,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: GestureDetector(
            onTap: () => _preview(p.out),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(color: Color(0x33402E96), blurRadius: 24, offset: Offset(0, 10)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.memory(p.out, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
        );
      },
    );
  }

  Widget _pill(BuildContext context, int i) {
    final f = _filters[i];
    final on = _pages.isNotEmpty && _pages[_cur].f == i;
    final accent = AppTheme.accent(context);
    return GestureDetector(
      onTap: _busy ? null : () => _setFilter(i),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.only(right: 8, top: 8, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: on ? AppTheme.accentSoft(context) : Colors.transparent,
          border: Border.all(color: on ? accent : AppTheme.line(context)),
        ),
        child: Row(
          children: [
            AnimatedScale(
              scale: on ? 1.15 : 1.0,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              child: Icon(f.icon, size: 18, color: on ? accent : AppTheme.sub(context)),
            ),
            const SizedBox(width: 6),
            Text(
              f.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: on ? FontWeight.w800 : FontWeight.w600,
                color: on ? accent : AppTheme.text2(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addBtn(BuildContext context, IconData icon, String tip, ImageSource src) {
    return GestureDetector(
      onTap: _busy ? null : () => _pick(src),
      child: Tooltip(
        message: tip,
        child: Container(
          width: 46,
          height: 62,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: AppTheme.accentSoft(context),
          ),
          child: Icon(icon, color: AppTheme.accent(context), size: 22),
        ),
      ),
    );
  }

  Widget _thumb(BuildContext context, int i) {
    final p = _pages[i];
    final on = i == _cur;
    return ReorderableDelayedDragStartListener(
      key: ValueKey(p.id),
      index: i,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _pc.animateToPage(i,
              duration: const Duration(milliseconds: 360), curve: Curves.easeOutCubic);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          margin: EdgeInsets.only(right: 8, top: on ? 0 : 4, bottom: on ? 0 : 4),
          width: 46,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: on ? AppTheme.accent(context) : AppTheme.line(context),
              width: on ? 2.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Image.memory(p.out, fit: BoxFit.cover, cacheWidth: 120, gaplessPlayback: true),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final has = _pages.isNotEmpty;
    final b = has ? _pages[_cur].b : 0.0;
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      decoration: BoxDecoration(
        color: AppTheme.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.line(context)),
        boxShadow: const [
          BoxShadow(color: Color(0x33402E96), blurRadius: 22, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [for (int i = 0; i < _filters.length; i++) _pill(context, i)],
            ),
          ),
          Row(
            children: [
              Icon(Icons.brightness_6_rounded, size: 18, color: AppTheme.sub(context)),
              Expanded(
                child: Slider(
                  value: b.clamp(-1.0, 1.0).toDouble(),
                  min: -1,
                  max: 1,
                  onChanged: has ? (v) => setState(() => _pages[_cur].b = v) : null,
                  onChangeEnd: has ? (v) => _reapply(_pages[_cur]) : null,
                ),
              ),
              TextButton.icon(
                onPressed: _busy || !has ? null : _applyAll,
                icon: const Icon(Icons.copy_all_rounded, size: 18),
                label: const Text('Tümüne'),
              ),
            ],
          ),
          Row(
            children: [
              _tool(context, Icons.crop_free_rounded, 'Köşeler', _corners),
              _tool(context, Icons.healing_rounded, 'Leke sil', _heal),
              _tool(context, Icons.badge_outlined, 'Kimlik', _idCard),
              _tool(context, Icons.menu_book_rounded, 'Kitap', _book),
            ],
          ),
          SizedBox(
            height: 66,
            child: Row(
              children: [
                _addBtn(context, Icons.add_a_photo_rounded, 'Kamera', ImageSource.camera),
                _addBtn(context, Icons.add_photo_alternate_rounded, 'Galeri', ImageSource.gallery),
                Expanded(
                  child: ReorderableListView.builder(
                    scrollDirection: Axis.horizontal,
                    buildDefaultDragHandles: false,
                    itemCount: _pages.length,
                    onReorder: _reorder,
                    itemBuilder: (context, i) => _thumb(context, i),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Taranan sayfa varken yanlislikla geri basilirsa once sorulur.
    return PopScope(
      canPop: _pages.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: _scaffold(context),
    );
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tarama kaydedilmedi'),
        content: const Text('Çıkarsanız taranan sayfalar silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Çık')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: SafeArea(
        child: Column(
          children: [
            _top(context),
            Expanded(
              child: Stack(
                children: [
                  _pager(context),
                  if (_busy && _pages.isNotEmpty)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.card(context).withValues(alpha: 0.92),
                              shape: BoxShape.circle,
                            ),
                            child: SizedBox(
                              width: 26,
                              height: 26,
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: AppTheme.accent(context),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _panel(context),
          ],
        ),
      ),
    );
  }
}
