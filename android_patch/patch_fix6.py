import os
import sys

p = os.path.join(sys.argv[1], 'files_screen.dart')
try:
    s = open(p, encoding='utf-8').read()
except Exception as e:
    print('klasor: dosya yok', e)
    sys.exit(0)

A = "      if (_folder == f) _folder = null;\n"
B = r"""      final nn2 = n.trim().replaceAll(RegExp(r'[\\/]'), '_');
      final docsDir = await getApplicationDocumentsDirectory();
      var favChanged = false;
      for (final d in _docs.where((x) => x.folder == f).toList()) {
        final np = '${_root!.path}/$nn2/${d.name}';
        if (_favs.remove(d.file.path)) {
          _favs.add(np);
          favChanged = true;
        }
        try {
          final oh = d.file.path.hashCode.toUnsigned(32).toRadixString(16);
          final nh = np.hashCode.toUnsigned(32).toRadixString(16);
          final pf = File('${docsDir.path}/postits/$oh.json');
          if (await pf.exists()) await pf.rename('${docsDir.path}/postits/$nh.json');
        } catch (_) {}
      }
      if (favChanged) {
        try {
          await (await _favFile()).writeAsString(jsonEncode(_favs.toList()));
        } catch (_) {}
      }
"""
if s.count(A) != 1:
    print('klasor: isaret yok', s.count(A))
else:
    s = s.replace(A, B + A, 1)
    open(p, 'w', encoding='utf-8').write(s)
    print('klasor: tamam')
