import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'big_viewer.dart' show BigPdfViewerScreen;

// PDF acan ekranlarin ortak girisi: dosya yoksa baytlar gecici dosyaya yazilir.
class ProPdfViewerScreen extends StatefulWidget {
  final Uint8List? initialBytes;
  final String title;
  final File? sourceFile;
  final File? displayFile;

  const ProPdfViewerScreen({
    super.key,
    this.initialBytes,
    required this.title,
    this.sourceFile,
    this.displayFile,
  });

  @override
  State<ProPdfViewerScreen> createState() => _ProPdfViewerScreenState();
}

class _ProPdfViewerScreenState extends State<ProPdfViewerScreen> {
  File? _file;

  @override
  void initState() {
    super.initState();
    _file = widget.sourceFile ?? widget.displayFile;
    if (_file == null) _writeTemp();
  }

  Future<void> _writeTemp() async {
    final bytes = widget.initialBytes;
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/view_${DateTime.now().microsecondsSinceEpoch}.pdf');
    await f.writeAsBytes(bytes, flush: true);
    if (mounted) setState(() => _file = f);
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    if (f == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return BigPdfViewerScreen(file: f, title: widget.title);
  }
}
