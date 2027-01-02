import 'dart:isolate';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import 'app_theme.dart';
import 'main.dart' show PdfService;
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'tools_screen.dart' show LibraryService, TrashService;
import 'ui_kit.dart';

typedef _Pdf = ({String name, Uint8List bytes});

String _stem(String n) {
  final d = n.lastIndexOf('.');
  return d > 0 ? n.substring(0, d) : n;
}

void _snack(BuildContext c, String t) {
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
}

Future<_Pdf?> _pickOne() async {
  final picked = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['pdf']);
  if (picked == null) return null;
  final bytes = await picked.readAsBytes();
  return (name: picked.name as String, bytes: bytes);
}

Future<List<_Pdf>> _pickMany() async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
  final out = <_Pdf>[];
  for (final f in files) {
    final bytes = await f.readAsBytes();
    out.add((name: f.name as String, bytes: bytes));
  }
  return out;
}

Future<Uint8List?> _thumbOf(Uint8List b) async {
  try {
    await for (final r in Printing.raster(b, pages: const [0], dpi: 48)) {
      return await r.toPng();
    }
  } catch (_) {}
  return null;
}

// Buyuk dosyada ekran donmasin diye arka planda sayilir.
Future<int> _pageCount(Uint8List b) async {
  try {
    return await Isolate.run(() {
      final d = sfpdf.PdfDocument(inputBytes: b);
      final n = d.pages.count;
      d.dispose();
      return n;
    });
  } catch (_) {
    return 0;
  }
}

Future<void> _finish(BuildContext context, Uint8List bytes, String name, {String note = ''}) async {
  final file = await PdfService.saveBytesToLibrary(bytes, name);
  if (!context.mounted) return;
  await Navigator.pushReplacement(
    context,
    MaterialPageRoute(builder: (_) => _ResultScreen(bytes: bytes, name: name, file: file, note: note)),
  );
}

class _Enter extends StatelessWidget {
  final int i;
  final Widget child;
  const _Enter(this.i, this.child);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset.zero, child: ch),
      ),
      child: child,
    );
  }
}

class _StudioScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final Widget? bottom;
  final List<Widget>? actions;
  const _StudioScaffold({required this.title, required this.body, this.bottom, this.actions});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: actions,
      ),
      body: body,
      bottomNavigationBar: bottom == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: bottom,
              ),
            ),
    );
  }
}

class _BigBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback? onTap;
  const _BigBtn({required this.label, required this.icon, required this.busy, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
      ),
      onPressed: busy || onTap == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              onTap!();
            },
      icon: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            )
          : Icon(icon),
      label: Text(busy ? 'İşleniyor' : label),
    );
  }
}

class _EmptyPick extends StatelessWidget {
  final IconData icon;
  final String text;
  final String btn;
  final VoidCallback onTap;
  const _EmptyPick({required this.icon, required this.text, required this.btn, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.6, end: 1),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              builder: (c, v, ch) => Transform.scale(scale: v, child: ch),
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  color: AppTheme.accentSoft(context),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 44, color: AppTheme.accent(context)),
              ),
            ),
            const SizedBox(height: 18),
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: AppTheme.text2(context))),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.add_rounded),
              label: Text(btn),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _box(BuildContext context, Widget child, {EdgeInsets pad = const EdgeInsets.all(14)}) {
  return Container(
    padding: pad,
    decoration: BoxDecoration(
      color: AppTheme.card(context),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppTheme.line(context)),
    ),
    child: child,
  );
}

Widget _label(BuildContext context, String t) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
      child: Text(
        t,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          color: AppTheme.sub(context),
        ),
      ),
    );

Widget _fileRow(BuildContext context, String name, String sub, Uint8List? thumb, {Widget? trailing}) {
  return Row(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 46,
          height: 60,
          color: Colors.white,
          child: thumb == null
              ? const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFE5484D))
              : Image.memory(thumb, fit: BoxFit.cover),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context)),
            ),
            const SizedBox(height: 3),
            Text(sub, style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context))),
          ],
        ),
      ),
      if (trailing != null) trailing,
    ],
  );
}

// ==================== SONUC EKRANI ====================

class _ResultScreen extends StatelessWidget {
  final Uint8List bytes;
  final String name;
  final File file;
  final String note;
  const _ResultScreen({required this.bytes, required this.name, required this.file, required this.note});

  @override
  Widget build(BuildContext context) {
    return _StudioScaffold(
      title: 'Hazır',
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (c, v, ch) => Transform.scale(scale: v, child: ch),
                child: Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    color: AppTheme.accentSoft(context),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check_rounded, size: 58, color: AppTheme.accent(context)),
                ),
              ),
              const SizedBox(height: 22),
              Text('Dosya hazır',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.text(context))),
              const SizedBox(height: 8),
              Text(name, textAlign: TextAlign.center, style: TextStyle(color: AppTheme.text2(context))),
              const SizedBox(height: 4),
              Text(
                note.isEmpty ? fmtSize(bytes.length) : '${fmtSize(bytes.length)} • $note',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.sub(context)),
              ),
              const SizedBox(height: 6),
              Text('Kütüphaneye kaydedildi.', style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
              const SizedBox(height: 28),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ProPdfViewerScreen(
                      initialBytes: bytes,
                      title: name,
                      sourceFile: file,
                      displayFile: file,
                    ),
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('PDF\'i Aç'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: () => PdfService.sharePdf(bytes, name),
                icon: const Icon(Icons.ios_share_rounded),
                label: const Text('Paylaş'),
              ),
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
            ],
          ),
        ),
      ),
    );
  }
}

// ==================== BIRLESTIR ====================

class _MItem {
  final int id;
  final String name;
  final Uint8List bytes;
  final Uint8List? thumb;
  final int pages;
  _MItem(this.id, this.name, this.bytes, this.thumb, this.pages);
}

class MergeStudioScreen extends StatefulWidget {
  const MergeStudioScreen({super.key});

  @override
  State<MergeStudioScreen> createState() => _MergeStudioState();
}

class _MergeStudioState extends State<MergeStudioScreen> {
  final List<_MItem> _items = [];
  int _id = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _add());
  }

  Future<void> _add() async {
    try {
      final picked = await _pickMany();
      if (picked.isEmpty || !mounted) return;
      setState(() => _busy = true);
      for (final p in picked) {
        final t = await _thumbOf(p.bytes);
        final n = await _pageCount(p.bytes);
        if (!mounted) return;
        setState(() => _items.add(_MItem(_id++, p.name, p.bytes, t, n)));
      }
    } catch (e) {
      if (mounted) _snack(context, 'Eklenemedi: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _merge() async {
    setState(() => _busy = true);
    try {
      final out = await PdfService.mergePdfs([for (final i in _items) i.bytes]);
      if (!mounted) return;
      final total = _items.fold<int>(0, (a, b) => a + b.pages);
      await _finish(context, out, 'Birlestirilmis_${DateTime.now().millisecondsSinceEpoch}.pdf', note: '$total sayfa');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Birleştirilemedi: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return _StudioScaffold(
      title: 'PDF Birleştir',
      bottom: _BigBtn(
        label: 'Birleştir (${_items.length})',
        icon: Icons.call_merge_rounded,
        busy: _busy,
        onTap: _items.length >= 2 ? _merge : null,
      ),
      body: _items.isEmpty
          ? _EmptyPick(
              icon: Icons.call_merge_rounded,
              text: 'Birleştirmek istediğin PDF\'leri seç.',
              btn: 'PDF ekle',
              onTap: _add,
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Sıralamak için basılı tutup sürükle.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                    ),
                  ),
                ),
                Expanded(
                  child: ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    buildDefaultDragHandles: false,
                    itemCount: _items.length,
                    onReorder: (o, n) {
                      if (n > o) n -= 1;
                      HapticFeedback.selectionClick();
                      setState(() => _items.insert(n, _items.removeAt(o)));
                    },
                    itemBuilder: (context, i) {
                      final it = _items[i];
                      return ReorderableDelayedDragStartListener(
                        key: ValueKey(it.id),
                        index: i,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: _box(
                            context,
                            _fileRow(
                              context,
                              it.name,
                              '${i + 1}. • ${it.pages} sayfa • ${fmtSize(it.bytes.length)}',
                              it.thumb,
                              trailing: IconButton(
                                icon: Icon(Icons.close_rounded, color: AppTheme.sub(context)),
                                onPressed: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _items.removeAt(i));
                                },
                              ),
                            ),
                            pad: const EdgeInsets.all(10),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _add,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Daha fazla PDF ekle'),
                ),
              ],
            ),
    );
  }
}

// ==================== BOL ====================

class SplitStudioScreen extends StatefulWidget {
  const SplitStudioScreen({super.key});

  @override
  State<SplitStudioScreen> createState() => _SplitStudioState();
}

class _SplitStudioState extends State<SplitStudioScreen> {
  _Pdf? _pdf;
  Uint8List? _thumb;
  int _pages = 0;
  RangeValues _r = const RangeValues(1, 1);
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  Future<void> _pick() async {
    final p = await _pickOne();
    if (p == null || !mounted) return;
    final n = await _pageCount(p.bytes);
    if (n == 0) {
      if (mounted) _snack(context, 'PDF açılamadı.');
      return;
    }
    final t = await _thumbOf(p.bytes);
    if (!mounted) return;
    setState(() {
      _pdf = p;
      _pages = n;
      _thumb = t;
      _r = RangeValues(1, n.toDouble());
    });
  }

  Future<void> _split() async {
    final p = _pdf;
    if (p == null) return;
    final from = _r.start.round();
    final to = _r.end.round();
    setState(() => _busy = true);
    try {
      final out = await PdfService.splitOrExtractPages(bytes: p.bytes, startPage: from, endPage: to);
      if (!mounted) return;
      await _finish(context, out, '${_stem(p.name)}_$from-$to.pdf', note: '${to - from + 1} sayfa');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Ayrılamadı: $e');
    }
  }

  void _setRange(double a, double b) {
    HapticFeedback.selectionClick();
    setState(() => _r = RangeValues(a, b));
  }

  Widget _num(BuildContext context, String label, int v) {
    return Expanded(
      child: Column(
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: AppTheme.sub(context))),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
            child: Text(
              '$v',
              key: ValueKey(v),
              style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: AppTheme.accent(context)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _pdf;
    final from = _r.start.round();
    final to = _r.end.round();
    return _StudioScaffold(
      title: 'PDF Böl',
      bottom: p == null
          ? null
          : _BigBtn(
              label: 'Seçili sayfaları ayır',
              icon: Icons.call_split_rounded,
              busy: _busy,
              onTap: _split,
            ),
      body: p == null
          ? _EmptyPick(
              icon: Icons.call_split_rounded,
              text: 'Bölmek istediğin PDF\'i seç.',
              btn: 'PDF seç',
              onTap: _pick,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                _box(
                  context,
                  _fileRow(
                    context,
                    p.name,
                    '$_pages sayfa • ${fmtSize(p.bytes.length)}',
                    _thumb,
                    trailing: IconButton(
                      icon: const Icon(Icons.swap_horiz_rounded),
                      onPressed: _pick,
                    ),
                  ),
                  pad: const EdgeInsets.all(10),
                ),
                _label(context, 'SAYFA ARALIĞI'),
                _box(
                  context,
                  Column(
                    children: [
                      Row(
                        children: [
                          _num(context, 'Başlangıç', from),
                          Icon(Icons.arrow_forward_rounded, color: AppTheme.sub(context)),
                          _num(context, 'Bitiş', to),
                        ],
                      ),
                      if (_pages > 1)
                        RangeSlider(
                          values: _r,
                          min: 1,
                          max: _pages.toDouble(),
                          divisions: _pages - 1,
                          onChanged: (v) => setState(() => _r = v),
                        ),
                      Text(
                        '${to - from + 1} sayfa seçildi',
                        style: TextStyle(color: AppTheme.text2(context), fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            PillChip('Tümü', from == 1 && to == _pages, () => _setRange(1, _pages.toDouble())),
                            PillChip('İlk yarı', from == 1 && to == (_pages / 2).ceil(),
                                () => _setRange(1, (_pages / 2).ceil().toDouble())),
                            PillChip('İkinci yarı', from == (_pages / 2).floor() + 1 && to == _pages,
                                () => _setRange(((_pages / 2).floor() + 1).clamp(1, _pages).toDouble(), _pages.toDouble())),
                            PillChip('Sadece ilk sayfa', from == 1 && to == 1, () => _setRange(1, 1)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ==================== SIKISTIR ====================

class CompressStudioScreen extends StatefulWidget {
  const CompressStudioScreen({super.key});

  @override
  State<CompressStudioScreen> createState() => _CompressStudioState();
}

class _CompressStudioState extends State<CompressStudioScreen> {
  _Pdf? _pdf;
  Uint8List? _thumb;
  int _pages = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  Future<void> _pick() async {
    final p = await _pickOne();
    if (p == null || !mounted) return;
    final n = await _pageCount(p.bytes);
    final t = await _thumbOf(p.bytes);
    if (!mounted) return;
    setState(() {
      _pdf = p;
      _pages = n;
      _thumb = t;
    });
  }

  Future<void> _run() async {
    final p = _pdf;
    if (p == null) return;
    setState(() => _busy = true);
    try {
      final out = await PdfService.compressPdf(p.bytes);
      if (!mounted) return;
      final before = p.bytes.length;
      final after = out.length;
      final pct = before > 0 ? ((before - after) * 100 / before).round() : 0;
      final note = after < before
          ? '%$pct küçüldü (${fmtSize(before)} → ${fmtSize(after)})'
          : 'Dosya zaten optimize';
      await _finish(context, out, 'Sikistirilmis_${p.name}', note: note);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, 'Sıkıştırılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _pdf;
    return _StudioScaffold(
      title: 'PDF Sıkıştır',
      bottom: p == null
          ? null
          : _BigBtn(label: 'Sıkıştır', icon: Icons.compress_rounded, busy: _busy, onTap: _run),
      body: p == null
          ? _EmptyPick(
              icon: Icons.compress_rounded,
              text: 'Küçültmek istediğin PDF\'i seç.',
              btn: 'PDF seç',
              onTap: _pick,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                _box(
                  context,
                  _fileRow(
                    context,
                    p.name,
                    '$_pages sayfa',
                    _thumb,
                    trailing: IconButton(icon: const Icon(Icons.swap_horiz_rounded), onPressed: _pick),
                  ),
                  pad: const EdgeInsets.all(10),
                ),
                const SizedBox(height: 14),
                _box(
                  context,
                  Column(
                    children: [
                      Text('Şu anki boyut', style: TextStyle(color: AppTheme.sub(context))),
                      const SizedBox(height: 6),
                      Text(
                        fmtSize(p.bytes.length),
                        style: TextStyle(
                          fontSize: 40,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accent(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Dosya yeniden paketlenir, yazılar net kalır. Resim ağırlıklı PDF\'lerde küçülme az olabilir. Orijinal dosyan silinmez.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

// ==================== KILITLE / KILIDI AC ====================

class LockStudioScreen extends StatefulWidget {
  final bool unlock;
  const LockStudioScreen({super.key, this.unlock = false});

  @override
  State<LockStudioScreen> createState() => _LockStudioState();
}

class _LockStudioState extends State<LockStudioScreen> {
  _Pdf? _pdf;
  Uint8List? _thumb;
  late bool _unlock;
  final TextEditingController _pw = TextEditingController();
  bool _show = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _unlock = widget.unlock;
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final p = await _pickOne();
    if (p == null || !mounted) return;
    final t = await _thumbOf(p.bytes);
    if (!mounted) return;
    setState(() {
      _pdf = p;
      _thumb = t;
    });
  }

  int _score(String s) {
    var n = 0;
    if (s.length >= 6) n++;
    if (s.length >= 10) n++;
    if (RegExp(r'[a-z]').hasMatch(s) && RegExp(r'[A-Z]').hasMatch(s)) n++;
    if (RegExp(r'[0-9]').hasMatch(s)) n++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(s)) n++;
    return n;
  }

  Future<void> _go() async {
    final p = _pdf;
    final pw = _pw.text;
    if (p == null || pw.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (_unlock) {
        final out = await PdfService.removePassword(bytes: p.bytes, currentPassword: pw);
        if (!mounted) return;
        await _finish(context, out, 'Kilitsiz_${p.name}');
      } else {
        final out = await PdfService.protectWithPassword(bytes: p.bytes, newPassword: pw);
        if (!mounted) return;
        await _finish(context, out, 'Kilitli_${p.name}', note: 'Şifre korumalı');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(context, _unlock ? 'Şifre yanlış olabilir: $e' : 'Kilitlenemedi: $e');
    }
  }

  Widget _seg(BuildContext context, String t, bool on, VoidCallback tap) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          tap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(21),
            color: on ? AppTheme.card(context) : Colors.transparent,
            boxShadow: on
                ? const [BoxShadow(color: Color(0x33402E96), blurRadius: 8, offset: Offset(0, 2))]
                : null,
          ),
          child: Text(
            t,
            style: TextStyle(
              fontWeight: on ? FontWeight.w800 : FontWeight.w600,
              color: on ? AppTheme.accent(context) : AppTheme.sub(context),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _pdf;
    final sc = _score(_pw.text);
    const cols = [Color(0xFFE53935), Color(0xFFE53935), Color(0xFFFB8C00), Color(0xFFFDD835), Color(0xFF43A047), Color(0xFF2E7D32)];
    const names = ['', 'Zayıf', 'Zayıf', 'Orta', 'Güçlü', 'Çok güçlü'];
    return _StudioScaffold(
      title: _unlock ? 'Kilidi Aç' : 'PDF Şifrele',
      bottom: p == null
          ? null
          : _BigBtn(
              label: _unlock ? 'Kilidi aç' : 'Kilitle',
              icon: _unlock ? Icons.lock_open_rounded : Icons.lock_rounded,
              busy: _busy,
              onTap: _pw.text.isEmpty ? null : _go,
            ),
      body: p == null
          ? _EmptyPick(
              icon: Icons.lock_rounded,
              text: 'Şifrelemek veya kilidini açmak istediğin PDF\'i seç.',
              btn: 'PDF seç',
              onTap: _pick,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppTheme.accentSoft(context).withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Row(
                    children: [
                      _seg(context, 'Kilitle', !_unlock, () => setState(() => _unlock = false)),
                      _seg(context, 'Kilidi Aç', _unlock, () => setState(() => _unlock = true)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _box(
                  context,
                  _fileRow(
                    context,
                    p.name,
                    fmtSize(p.bytes.length),
                    _thumb,
                    trailing: IconButton(icon: const Icon(Icons.swap_horiz_rounded), onPressed: _pick),
                  ),
                  pad: const EdgeInsets.all(10),
                ),
                _label(context, _unlock ? 'MEVCUT ŞİFRE' : 'YENİ ŞİFRE'),
                TextField(
                  controller: _pw,
                  obscureText: !_show,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Şifre',
                    prefixIcon: const Icon(Icons.key_rounded),
                    suffixIcon: IconButton(
                      icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
                if (!_unlock) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      for (var i = 1; i <= 5; i++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3),
                              color: sc >= i ? cols[sc] : AppTheme.line(context),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sc == 0 ? 'Bir şifre yaz.' : 'Şifre gücü: ${names[sc]}',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Şifreyi unutursan dosyayı açamazsın. Orijinal dosyan silinmez, kilitli kopya ayrıca kaydedilir.',
                    style: TextStyle(fontSize: 12, color: AppTheme.sub(context)),
                  ),
                ],
              ],
            ),
    );
  }
}

// ==================== DOSYALARIM ====================

class StudioFilesScreen extends StatefulWidget {
  final Directory? dir;
  const StudioFilesScreen({super.key, this.dir});

  @override
  State<StudioFilesScreen> createState() => _StudioFilesState();
}

class _StudioFilesState extends State<StudioFilesScreen> {
  Directory? _dir;
  List<Directory> _folders = [];
  List<File> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final root = await PdfService.getSavedPdfsDir();
      final dir = widget.dir ?? root;
      final ents = await dir.list().toList();
      final folders = ents
          .whereType<Directory>()
          .where((d) => !LibraryService.baseName(d.path).startsWith('.'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      final files = ents.whereType<File>().where((f) => f.path.toLowerCase().endsWith('.pdf')).toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (!mounted) return;
      setState(() {
        _dir = dir;
        _folders = folders;
        _files = files;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Klasör oluştur'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Klasör adı'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Oluştur')),
        ],
      ),
    );
    if (name == null || name.trim().isEmpty || _dir == null) return;
    await LibraryService.createFolder(_dir!, name);
    await _load();
  }

  Future<void> _open(File f) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProPdfViewerScreen(
          title: LibraryService.baseName(f.path),
          sourceFile: f,
          displayFile: f,
        ),
      ),
    );
    await _load();
  }

  Future<void> _trash(File f) async {
    await TrashService.moveToTrash(f);
    if (mounted) _snack(context, 'Çöp kutusuna taşındı.');
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.dir == null ? 'Dosyalarım' : LibraryService.baseName(widget.dir!.path);
    final empty = _folders.isEmpty && _files.isEmpty;
    return _StudioScaffold(
      title: title,
      actions: [
        IconButton(
          tooltip: 'Klasör oluştur',
          icon: const Icon(Icons.create_new_folder_rounded),
          onPressed: _newFolder,
        ),
      ],
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent(context)))
          : empty
              ? Center(
                  child: Text('Bu klasör boş.', style: TextStyle(color: AppTheme.sub(context))),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    for (var i = 0; i < _folders.length; i++)
                      _Enter(
                        i,
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SoftCard(
                            radius: 20,
                            padding: const EdgeInsets.all(14),
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => StudioFilesScreen(dir: _folders[i])),
                              );
                              await _load();
                            },
                            child: Row(
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF5B301).withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: const Icon(Icons.folder_rounded, color: Color(0xFFF5B301)),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Text(
                                    LibraryService.baseName(_folders[i].path),
                                    style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context)),
                                  ),
                                ),
                                Icon(Icons.chevron_right_rounded, color: AppTheme.sub(context)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    for (var i = 0; i < _files.length; i++)
                      _Enter(
                        _folders.length + i,
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SoftCard(
                            radius: 20,
                            padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
                            onTap: () => _open(_files[i]),
                            child: Row(
                              children: [
                                PdfThumb(_files[i], width: 46, height: 60, radius: 10),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        LibraryService.baseName(_files[i].path),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context)),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${fmtSize(_files[i].lengthSync())} • ${fmtAgo(_files[i].lastModifiedSync())}',
                                        style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  popUpAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 120), reverseDuration: Duration(milliseconds: 90)),
                                  icon: Icon(Icons.more_vert_rounded, color: AppTheme.sub(context)),
                                  onSelected: (v) {
                                    if (v == 'open') _open(_files[i]);
                                    if (v == 'trash') _trash(_files[i]);
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(value: 'open', child: Text('Aç')),
                                    PopupMenuItem(
                                      value: 'trash',
                                      child: Text('Çöp kutusuna taşı', style: TextStyle(color: Colors.red)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

// ==================== COP KUTUSU ====================

class StudioTrashScreen extends StatefulWidget {
  const StudioTrashScreen({super.key});

  @override
  State<StudioTrashScreen> createState() => _StudioTrashState();
}

class _StudioTrashState extends State<StudioTrashScreen> {
  List<File> _files = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final trash = await LibraryService.trashDir();
      final files = (await trash.list().toList()).whereType<File>().toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      if (!mounted) return;
      setState(() {
        _files = files;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _restore(File f) async {
    final root = await PdfService.getSavedPdfsDir();
    final path = await LibraryService.uniquePath(root, TrashService.displayName(f.path));
    await f.rename(path);
    if (mounted) _snack(context, 'Geri yüklendi.');
    await _load();
  }

  Future<void> _delete(File f) async {
    await f.delete();
    await _load();
  }

  Future<void> _emptyAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Çöp kutusunu boşalt'),
        content: const Text('Tüm dosyalar kalıcı olarak silinir.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Boşalt')),
        ],
      ),
    );
    if (ok != true) return;
    for (final f in _files) {
      try {
        await f.delete();
      } catch (_) {}
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return _StudioScaffold(
      title: 'Çöp Kutusu',
      actions: [
        if (_files.isNotEmpty)
          IconButton(
            tooltip: 'Boşalt',
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: _emptyAll,
          ),
      ],
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent(context)))
          : _files.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 56, color: AppTheme.sub(context)),
                      const SizedBox(height: 10),
                      Text('Çöp kutusu boş.', style: TextStyle(color: AppTheme.sub(context))),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    for (var i = 0; i < _files.length; i++)
                      _Enter(
                        i,
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SoftCard(
                            radius: 20,
                            padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                            child: Row(
                              children: [
                                Icon(Icons.picture_as_pdf_rounded, color: AppTheme.sub(context)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        TrashService.displayName(_files[i].path),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.text(context)),
                                      ),
                                      Text(
                                        fmtSize(_files[i].lengthSync()),
                                        style: TextStyle(fontSize: 12.5, color: AppTheme.sub(context)),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Geri yükle',
                                  icon: Icon(Icons.restore_rounded, color: AppTheme.accent(context)),
                                  onPressed: () => _restore(_files[i]),
                                ),
                                IconButton(
                                  tooltip: 'Kalıcı sil',
                                  icon: const Icon(Icons.delete_forever_rounded, color: Colors.red),
                                  onPressed: () => _delete(_files[i]),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
