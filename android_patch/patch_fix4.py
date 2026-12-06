import os
import sys

L = sys.argv[1]


def rd(n):
    return open(os.path.join(L, n), encoding='utf-8').read()


def wr(n, s):
    open(os.path.join(L, n), 'w', encoding='utf-8').write(s)


def edit(name, pairs, tag):
    try:
        s = rd(name)
    except Exception as e:
        print(tag, ': dosya yok', e)
        return False
    for a, b, c in pairs:
        if s.count(a) != c:
            print(tag, ': isaret yok ->', a[:70].replace('\n', ' '), s.count(a))
            return False
    for a, b, c in pairs:
        s = s.replace(a, b)
    wr(name, s)
    print(tag, ': tamam')
    return True


V = 'big_viewer.dart'

edit(V, [
    ('repl = _BStroke(it.pts.map(f).toList(), it.color, it.widthFrac * wScale, it.kind);',
     'repl = _BStroke(it.pts.map(f).toList(), it.color, it.widthFrac * wScale, it.kind)..pen = it.pen;', 1),
    ('add.add(_BStroke(it.pts.map((p) => p + d).toList(), it.color, it.widthFrac, it.kind));',
     'add.add(_BStroke(it.pts.map((p) => p + d).toList(), it.color, it.widthFrac, it.kind)..pen = it.pen);', 1),
    ('r = _BStroke(it.pts, c, it.widthFrac, it.kind);', 'r = _BStroke(it.pts, c, it.widthFrac, it.kind)..pen = it.pen;', 1),
    ('out.add(_BStroke(run, it.color, it.widthFrac, it.kind));', 'out.add(_BStroke(run, it.color, it.widthFrac, it.kind)..pen = it.pen);', 2),
    ('made = _BStroke(cur.pts, act.withValues(alpha: cur.color.a), cur.widthFrac, cur.kind);',
     'made = _BStroke(cur.pts, act.withValues(alpha: cur.color.a), cur.widthFrac, cur.kind)..pen = cur.pen;', 1),
], 'doku korunur')

edit(V, [
    ('_BStroke? _live;\n', '_BStroke? _live;\n  Uint8List? _preEdit;\n', 1),
    ("final baseBytes = await File('${widget.file.path}.base').readAsBytes();\n",
     "final baseBytes = await File('${widget.file.path}.base').readAsBytes();\n          _preEdit = await widget.file.readAsBytes();\n", 1),
    ('_postits.dispose();\n    _hideToast();\n',
     'if (_editingInk && _preEdit != null) {\n      try {\n        File(widget.file.path).writeAsBytesSync(_preEdit!, flush: true);\n      } catch (_) {}\n    }\n    _postits.dispose();\n    _hideToast();\n', 1),
], 'duzenleme geri yazim')

edit(V, [
    ("await _applyBytes(out3, 'Sayfa silindi.');",
     "await _applyBytes(out3, 'Sayfa silindi.');\n            _postits.notes.removeWhere((q) => q.page == pIdx + 1);\n            for (final q in _postits.notes) {\n              if (q.page > pIdx + 1) q.page--;\n            }\n            _postits.changed();", 1),
], 'sayfa sil post-it')

PI_OK = edit('postit.dart', [
    ('static Future<Uint8List?> burn(File file, PostItController c) async {',
     'static Future<Uint8List?> burn(File file, PostItController c, {List<PNote>? done}) async {', 1),
    ('          g.restore();\n        } catch (_) {}\n      }\n      return Uint8List.fromList(await doc.save());',
     '          g.restore();\n          done?.add(n);\n        } catch (_) {}\n      }\n      return Uint8List.fromList(await doc.save());', 1),
], 'postit burn')

OLD_SAVE = """      if (_postits.notes.isNotEmpty) {
        final pb = await PostItUi.burn(widget.file, _postits);
        if (pb != null) {
          await PdfService.backupBeforeOverwrite(widget.file);
          await widget.file.writeAsBytes(pb, flush: true);
          _postits.clearAll();
        }
      }
"""
NEW_SAVE = """      if (_postits.notes.isNotEmpty) {
        final done = <PNote>[];
        final pb = await PostItUi.burn(widget.file, _postits, done: done);
        if (pb != null) {
          await PdfService.backupBeforeOverwrite(widget.file);
          await widget.file.writeAsBytes(pb, flush: true);
          _postits.notes.removeWhere(done.contains);
          _postits.changed();
        }
      }
      var reds = <int, _RedImg>{};
"""
OLD_BURN = """      final burnOut = await PostItUi.burn(widget.file, _postits);
      if (burnOut != null) {
        await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.');
        _postits.clearAll();
      }
      return;
"""
NEW_BURN = """      await _busyRun(() async {
        final done = <PNote>[];
        final burnOut = await PostItUi.burn(widget.file, _postits, done: done);
        if (burnOut != null) {
          await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.');
          _postits.notes.removeWhere(done.contains);
          _postits.changed();
        }
      });
      return;
"""
if PI_OK:
    edit(V, [
        (OLD_SAVE, '', 1),
        ('      var reds = <int, _RedImg>{};\n', NEW_SAVE, 1),
        (OLD_BURN, NEW_BURN, 1),
    ], 'postit isleme')
