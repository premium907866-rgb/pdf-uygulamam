import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'create_hub.dart' show CreateHub;
import 'main.dart' show PdfService;
import 'pptx_view.dart';
import 'pro_viewer.dart' show ProPdfViewerScreen;
import 'recent_store.dart';
import 'sheet_view.dart';
import 'word_view.dart';

/// Baska uygulamalardan ("Birlikte ac") gelen dosyalari acar.
class OpenHandler {
  static const MethodChannel _ch = MethodChannel('pdfmaster/open');

  static Future<void> start(BuildContext context) async {
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'opened' && call.arguments is Map) {
        await _incoming(context, call.arguments as Map);
      }
    });
    try {
      final m = await _ch.invokeMethod('getInitial');
      if (m is Map && context.mounted) await _incoming(context, m);
    } catch (_) {}
  }

  static Future<void> _incoming(BuildContext context, Map m) async {
    if (!context.mounted) return;
    if (m['action'] == 'quicknote') {
      await CreateHub.quickNote(context);
      return;
    }
    await open(context, m['path'] as String, m['name'] as String);
  }

  static void _msg(BuildContext c, String t) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(persist: false, duration: const Duration(milliseconds: 4000), content: Text(t)));
  }

  static Future<void> open(BuildContext context, String path, String name) async {
    try {
      name = await RecentStore.fixName(File(path), name);
      if (!context.mounted) return;
      if (name.toLowerCase().endsWith('.pdf')) {
        final adopted = await RecentStore.adopt(File(path), name);
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProPdfViewerScreen(
              title: name,
              displayFile: adopted,
            ),
          ),
        );
        return;
      }
      final Uint8List bytes = await File(path).readAsBytes();
      if (!context.mounted) return;
      if (name.toLowerCase().endsWith('.xlsx')) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SheetViewScreen(bytes: bytes, name: name, file: File(path))),
        );
        return;
      }
      if (name.toLowerCase().endsWith('.docx')) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WordViewScreen(bytes: bytes, name: name, file: File(path))),
        );
        return;
      }
      if (name.toLowerCase().endsWith('.pptx')) {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PptxViewScreen(bytes: bytes, name: name, file: File(path))),
        );
        return;
      }
      await openBytes(context, bytes, name);
    } catch (e) {
      if (context.mounted) _msg(context, 'Dosya acilamadi: $e');
    }
  }

  static Future<void> openBytes(
    BuildContext context,
    Uint8List bytes,
    String name,
  ) async {
    name = RecentStore.fixBytes(name, bytes);
    final lower = name.toLowerCase();
    final dot = lower.lastIndexOf('.');
    final ext = dot >= 0 ? lower.substring(dot + 1) : '';
    final base = dot > 0 ? name.substring(0, dot) : name;
    try {
      if (ext == 'xlsx') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SheetViewScreen(bytes: bytes, name: name)),
        );
        return;
      }
      if (ext == 'docx') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => WordViewScreen(bytes: bytes, name: name)),
        );
        return;
      }
      if (ext == 'pptx') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => PptxViewScreen(bytes: bytes, name: name)),
        );
        return;
      }
      Uint8List pdfBytes;
      String title = name;
      File? saved;
      if (ext == 'pdf') {
        pdfBytes = bytes;
      } else {
        String text;
        if (ext == 'txt') {
          text = utf8.decode(bytes, allowMalformed: true);
        } else {
          if (context.mounted) {
            _msg(context,
                'Bu bicim desteklenmiyor ($ext). Eski .doc/.xls/.ppt yerine .docx/.xlsx/.pptx kullanin.');
          }
          return;
        }
        pdfBytes = await PdfService.createPdfFromText(title: '', body: text);
        title = '$base.pdf';
        saved = await PdfService.saveBytesToLibrary(pdfBytes, title);
      }
      if (!context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProPdfViewerScreen(
            initialBytes: pdfBytes,
            title: title,
            sourceFile: saved,
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) _msg(context, 'Dosya acilamadi: $e');
    }
  }
}
