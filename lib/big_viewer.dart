import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

// Bu boyuttan buyuk PDF'ler bu hizli goruntuleyicide acilir (bayt).
const int kBigPdfBytes = 25 * 1024 * 1024;

// Buyuk dosyalar icin akici goruntuleyici: sadece ekrandaki sayfalar cizilir,
// belleğe tum dosya alinmaz. Alt kisimda kucuk sayfa onizleme seridi vardir.
class BigPdfViewerScreen extends StatefulWidget {
  final File file;
  final String title;

  const BigPdfViewerScreen({super.key, required this.file, required this.title});

  @override
  State<BigPdfViewerScreen> createState() => _BigPdfViewerScreenState();
}

class _BigPdfViewerScreenState extends State<BigPdfViewerScreen> {
  final PdfViewerController _controller = PdfViewerController();
  final ScrollController _strip = ScrollController();
  int _page = 1;
  int _total = 0;

  static const double _thumbExtent = 72;

  @override
  void dispose() {
    _strip.dispose();
    super.dispose();
  }

  Future<void> _go(int n) async {
    var page = n;
    if (_total > 0) page = page.clamp(1, _total);
    if (page < 1) page = 1;
    await _controller.goToPage(pageNumber: page);
  }

  void _onPage(int? p) {
    if (p == null || !mounted) return;
    setState(() => _page = p);
    if (_strip.hasClients) {
      final target = ((p - 1) * _thumbExtent - 100)
          .clamp(0.0, _strip.position.maxScrollExtent);
      _strip.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _jumpDialog() async {
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sayfaya Git (1 - $_total)'),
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
      ShareParams(
        files: [XFile(widget.file.path)],
        subject: widget.title,
      ),
    );
  }

  Widget _thumbStrip() {
    return PdfDocumentViewBuilder.file(
      widget.file.path,
      builder: (context, document) {
        final n = document?.pages.length ?? 0;
        if (n != _total) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _total != n) setState(() => _total = n);
          });
        }
        return SizedBox(
          height: 96,
          child: ListView.builder(
            controller: _strip,
            scrollDirection: Axis.horizontal,
            itemExtent: _thumbExtent,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            itemCount: n,
            itemBuilder: (context, i) {
              final selected = (i + 1) == _page;
              return GestureDetector(
                onTap: () => _go(i + 1),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white24,
                      width: selected ? 2.5 : 1,
                    ),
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
                      Text(
                        '${i + 1}',
                        style: const TextStyle(fontSize: 10),
                      ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 16),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _total > 0 ? 'Sayfa $_page / $_total' : 'Yükleniyor...',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Sayfaya Git',
            icon: const Icon(Icons.pin_outlined),
            onPressed: _total > 0 ? _jumpDialog : null,
          ),
          IconButton(
            tooltip: 'Paylaş',
            icon: const Icon(Icons.share_outlined),
            onPressed: _share,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: Colors.amber.withValues(alpha: 0.15),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: const Text(
              'Büyük dosya modu: hızlı okuma. Düzenleme araçları kapalı.',
              style: TextStyle(fontSize: 11),
            ),
          ),
          Expanded(
            child: PdfViewer.file(
              widget.file.path,
              controller: _controller,
              params: PdfViewerParams(onPageChanged: _onPage),
            ),
          ),
          SafeArea(top: false, child: _thumbStrip()),
        ],
      ),
    );
  }
}
