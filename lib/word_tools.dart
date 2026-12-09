part of 'word_view.dart';

// Araclar: kaydet, paylas, PDF, icindekiler, belge bilgisi, yorumlar.

extension _WordTools on _WordViewScreenState {
  Uint8List _buildBytes() {
    if (_eds.isEmpty && _styleAdds.isEmpty) return widget.bytes;
    final list = <MapEntry<int, _Ed>>[];
    for (var i = 0; i < _eds.length; i++) {
      list.add(MapEntry<int, _Ed>(i, _eds[i]));
    }
    list.sort((a, b) {
      final c = b.value.s.compareTo(a.value.s);
      return c != 0 ? c : b.key.compareTo(a.key);
    });
    var x = _xml;
    for (final en in list) {
      final d = en.value;
      x = x.substring(0, d.s) + d.xml + x.substring(d.e);
    }
    final files = Map<String, Uint8List>.from(_files!);
    files['word/document.xml'] = Uint8List.fromList(utf8.encode(x));
    if (_styleAdds.isNotEmpty) {
      final sb = files['word/styles.xml'];
      if (sb != null) {
        var sx = utf8.decode(sb, allowMalformed: true);
        final k = sx.lastIndexOf('</w:styles>');
        if (k >= 0) {
          sx = sx.substring(0, k) + _styleAdds.join() + sx.substring(k);
          files['word/styles.xml'] = Uint8List.fromList(utf8.encode(sx));
        }
      }
    }
    return DocxUtils.writeZip(files);
  }

  Future<void> _save() async {
    try {
      final bytes = _buildBytes();
      File f;
      final have = _savedAs;
      if (have != null) {
        f = have;
      } else {
        final dir = widget.file?.parent ?? await PdfService.getSavedPdfsDir();
        f = File('${dir.path}/$_base (düzenlendi).docx');
      }
      await f.writeAsBytes(bytes);
      _savedAs = f;
      if (mounted) setState(() => _dirty = false);
      _snack('Kaydedildi: ${f.path.split('/').last}');
    } catch (e) {
      _snack('Kaydedilemedi: $e');
    }
  }

  Future<void> _share() async {
    try {
      await PdfService.sharePdf(_buildBytes(), '$_base.docx');
    } catch (e) {
      _snack('Paylaşılamadı: $e');
    }
  }

  void _plain(_Block b, StringBuffer o) {
    if (b is _Para) {
      o.writeln(b.text.replaceAll(_em2, '\t'));
      for (final e in b.extra) {
        _plain(e, o);
      }
    } else if (b is _Tbl) {
      for (final r in b.rows) {
        final cells = <String>[];
        for (final cl in r.cells) {
          final sb = StringBuffer();
          for (final x in cl.blocks) {
            _plain(x, sb);
          }
          cells.add(sb.toString().trim().replaceAll('\n', ' '));
        }
        o.writeln(cells.join('\t'));
      }
    }
  }

  String _allText() {
    final o = StringBuffer();
    for (final b in _doc!.blocks) {
      _plain(b, o);
    }
    return o.toString().trim();
  }

  Future<void> _toPdf() async {
    try {
      final pdf = await PdfService.createPdfFromText(title: '', body: _allText());
      final title = '$_base.pdf';
      final saved = await PdfService.saveBytesToLibrary(pdf, title);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProPdfViewerScreen(initialBytes: pdf, title: title, sourceFile: saved)),
      );
    } catch (e) {
      _snack('PDF\'e çevrilemedi: $e');
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Değişiklikler kaydedilsin mi?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'no'), child: const Text('Kaydetme')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('İptal')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'yes'), child: const Text('Kaydet')),
        ],
      ),
    );
    if (r == 'yes') {
      await _save();
      return !_dirty;
    }
    return r == 'no';
  }

  void _outline() {
    final doc = _doc;
    if (doc == null) return;
    final items = <MapEntry<int, _Para>>[];
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      if (b is _Para && b.hl > 0 && b.text.trim().isNotEmpty) {
        items.add(MapEntry<int, _Para>(i, b));
      }
    }
    if (items.isEmpty) {
      _snack('Bu belgede başlık bulunamadı.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('İçindekiler', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final it = items[i];
                    final lv = it.value.hl.clamp(1, 6).toInt();
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.only(left: 20.0 + (lv - 1) * 16, right: 20),
                      title: Text(
                        it.value.text.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: lv <= 2 ? FontWeight.w700 : FontWeight.w500),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _jump(it.key, it.value);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _info() {
    final doc = _doc;
    if (doc == null) return;
    final text = _allText();
    final words = RegExp(r'\S+').allMatches(text).length;
    final chars = text.replaceAll('\n', '').length;
    final noSp = text.replaceAll(RegExp(r'\s'), '').length;
    final paras = text.split('\n').where((l) => l.trim().isNotEmpty).length;
    var heads = 0;
    for (final b in doc.blocks) {
      if (b is _Para && b.hl > 0 && b.text.trim().isNotEmpty) heads++;
    }
    final pages = math.max(1, (words / 500).ceil());
    final mins = math.max(1, (words / 200).ceil());
    Widget row(String a, String b) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [Expanded(child: Text(a)), Text(b, style: const TextStyle(fontWeight: FontWeight.w700))]),
        );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Belge bilgisi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row('Kelime', '$words'),
            row('Karakter', '$chars'),
            row('Boşluksız karakter', '$noSp'),
            row('Paragraf', '$paras'),
            row('Başlık', '$heads'),
            row('Yorum', '${doc.comments.length}'),
            row('Tahmini sayfa', '~$pages'),
            row('Okuma süresi', '~$mins dk'),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam'))],
      ),
    );
  }

  void _showComment(String cid) {
    final c = _doc?.comments[cid];
    if (c == null) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Icon(Icons.comment_rounded, color: Color(0xFFF5A623)),
                const SizedBox(width: 8),
                Text(c[0].isEmpty ? 'Yorum' : c[0], style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 10),
              Text(c[1]),
            ],
          ),
        ),
      ),
    );
  }

  void _tools() {
    final hasTrack = _doc != null && (_doc!.comments.isNotEmpty || _hasTrackAny());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Row(
                  children: [
                    const Expanded(child: Text('Yazı boyutu', style: TextStyle(fontWeight: FontWeight.w700))),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _zoom = (_zoom - 0.1).clamp(0.5, 4.0).toDouble());
                      },
                    ),
                    Text('${(_zoom * 100).round()}%'),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() => _zoom = (_zoom + 0.1).clamp(0.5, 4.0).toDouble());
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Row(
                  children: [
                    const Expanded(child: Text('Okuma teması', style: TextStyle(fontWeight: FontWeight.w700))),
                    for (final e in const <MapEntry<int, String>>[MapEntry(0, 'Beyaz'), MapEntry(1, 'Kâğıt'), MapEntry(2, 'Koyu')])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _theme == e.key,
                          onSelected: (_) {
                            Navigator.pop(ctx);
                            setState(() => _theme = e.key);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              if (hasTrack)
                ListTile(
                  leading: Icon(_showTrack ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  title: Text(_showTrack ? 'İzlenen değişiklikleri gizle' : 'İzlenen değişiklikleri göster'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() => _showTrack = !_showTrack);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.list_alt_rounded),
                title: const Text('İçindekiler'),
                onTap: () {
                  Navigator.pop(ctx);
                  _outline();
                },
              ),
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('Belge bilgisi (kelime sayısı)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _info();
                },
              ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Metni kopyala'),
                onTap: () async {
                  Navigator.pop(ctx);
                  await Clipboard.setData(ClipboardData(text: _allText()));
                  _snack('Metin kopyalandı.');
                },
              ),
              ListTile(
                leading: const Icon(Icons.save_alt_rounded),
                title: const Text('Kopya olarak kaydet'),
                onTap: () {
                  Navigator.pop(ctx);
                  _save();
                },
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Paylaş'),
                onTap: () {
                  Navigator.pop(ctx);
                  _share();
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded),
                title: const Text('PDF\'e çevir (metin)'),
                onTap: () {
                  Navigator.pop(ctx);
                  _toPdf();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _hasTrackAny() {
    bool walk(_Block b) {
      if (b is _Para) {
        if (b.hasTrack) return true;
        for (final e in b.extra) {
          if (walk(e)) return true;
        }
      } else if (b is _Tbl) {
        for (final r in b.rows) {
          for (final cl in r.cells) {
            for (final x in cl.blocks) {
              if (walk(x)) return true;
            }
          }
        }
      }
      return false;
    }

    for (final b in _doc!.blocks) {
      if (walk(b)) return true;
    }
    return false;
  }
}
