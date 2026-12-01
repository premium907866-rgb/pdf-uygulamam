# Okuyucu: kaydedilmemis cizimler otomatik taslak olarak saklanir; uygulama kapansa bile sonraki acilista geri yuklenebilir. Tolerant.
import os
import sys

BV = os.path.join(sys.argv[1], 'big_viewer.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


DRAFT = '''  Timer? _draftT;

  void _scheduleDraft() {
    _draftT?.cancel();
    _draftT = Timer(const Duration(seconds: 2), _writeDraft);
  }

  Future<void> _writeDraft() async {
    try {
      final f = File('${widget.file.path}.draft.json');
      if (!_dirty) {
        if (await f.exists()) await f.delete();
        return;
      }
      final all = <String, List<dynamic>>{};
      for (final e in _items.entries) {
        final l = <dynamic>[];
        for (final it in e.value) {
          final j = _inkJson(it);
          if (j != null) l.add(j);
        }
        if (l.isNotEmpty) all['${e.key}'] = l;
      }
      if (all.isEmpty) return;
      await f.writeAsString(jsonEncode(all));
    } catch (_) {}
  }

  Future<void> _checkDraft() async {
    try {
      final f = File('${widget.file.path}.draft.json');
      if (!await f.exists() || _items.isNotEmpty || !mounted) return;
      final m = jsonDecode(await f.readAsString());
      if (m is! Map) return;
      final out = <int, List<_Item>>{};
      for (final e in m.entries) {
        final pn = int.tryParse('${e.key}');
        if (pn == null) continue;
        final l = <_Item>[];
        for (final j in (e.value as List)) {
          final it = _inkFromJson(j);
          if (it != null) l.add(it);
        }
        if (l.isNotEmpty) out[pn] = l;
      }
      if (out.isEmpty) {
        await f.delete();
        return;
      }
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kaydedilmemiş çizimler bulundu'),
          content: const Text('Bu belgede kaydedilmemiş çizimleriniz var. Geri yüklensin mi?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Sil')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Geri yükle')),
          ],
        ),
      );
      if (yes == true && mounted) {
        setState(() {
          _items = out;
          _ver++;
        });
        _tick.value++;
      } else {
        await f.delete();
      }
    } catch (_) {}
  }

'''

try:
    s = open(BV, encoding='utf-8').read()
    assert '_scheduleDraft' not in s and '_inkFromJson' in s
    s = one(s, "  void _undo() {\n", DRAFT + "  void _undo() {\n")
    s = one(s, "    _hist.add(_snapshot());\n    if (_hist.length > 60) _hist.removeAt(0);\n    _redo.clear();\n  }\n",
            "    _hist.add(_snapshot());\n    if (_hist.length > 60) _hist.removeAt(0);\n    _redo.clear();\n    _scheduleDraft();\n  }\n")
    s = one(s, "    _view = widget.file;\n",
            "    _view = widget.file;\n    WidgetsBinding.instance.addPostFrameCallback((_) => _checkDraft());\n")
    s = one(s, "  Future<void> _applyBytes(Uint8List out, String done) async {\n",
            "  Future<void> _applyBytes(Uint8List out, String done) async {\n"
            "    try {\n      File('${widget.file.path}.draft.json').deleteSync();\n    } catch (_) {}\n")
    open(BV, 'w', encoding='utf-8').write(s)
    print('okuyucu: otomatik taslak eklendi')
except Exception as e:
    print('otomatik taslak atlandi:', e)
