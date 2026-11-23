import 'dart:io';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

// Bu boyuttan buyuk PDF'ler hizli goruntuleyicide acilir (bayt). 0 = hepsi.
const int kBigPdfBytes = 0;
// Hizli goruntuleyiciden "Duzenle" ile editore gecis icin ust sinir (bayt).
const int kEditMaxBytes = 80 * 1024 * 1024;

// Akici goruntuleyici (PDFium): sadece ekrandaki sayfalar cizilir.
// Tek dokunusla ust/alt cubuklar gizlenir. Cubuklar goruntuleyicinin ustunde
// durur ve sadece kayar + solar; PDF alani yeniden olculmez (takilma olmaz).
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
  final PdfViewerController _controller = PdfViewerController();
  final ScrollController _strip = ScrollController();
  final ValueNotifier<int> _page = ValueNotifier<int>(1);
  final ValueNotifier<int> _total = ValueNotifier<int>(0);
  bool _showStrip = false;
  bool _fs = false;
  Offset? _down;
  int _downMs = 0;
  int _pointers = 0;

  static const double _thumbExtent = 72;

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
              if (widget.onEdit != null)
                IconButton(
                  tooltip: 'Düzenle',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: widget.onEdit,
                ),
              IconButton(
                tooltip: 'Önizlemeler',
                icon: Icon(
                  _showStrip
                      ? Icons.view_carousel
                      : Icons.view_carousel_outlined,
                ),
                onPressed: () => setState(() => _showStrip = !_showStrip),
              ),
              IconButton(
                tooltip: 'Sayfaya Git',
                icon: const Icon(Icons.pin_outlined),
                onPressed: _jumpDialog,
              ),
              IconButton(
                tooltip: 'Paylaş',
                icon: const Icon(Icons.share_outlined),
                onPressed: _share,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const dur = Duration(milliseconds: 260);
    const curve = Curves.easeInOutCubic;
    return Scaffold(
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
                if (d != null &&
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
                  // Dusuk deger = parmak birakildiktan sonra daha uzun suzulme.
                  interactionEndFrictionCoefficient: 0.000004,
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
          if (_showStrip)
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
                    child: Material(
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
        ],
      ),
    );
  }
}
