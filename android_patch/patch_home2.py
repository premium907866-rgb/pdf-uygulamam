# Ana ekran: yenile ikonu kalkar, Favoriler son kullanilanlari da gosterir,
# dosya secici (Drive vb.) beklerken 'Dosya aliniyor' penceresi acilir. Her adim tolerant.
import os
import sys

P = os.path.join(sys.argv[1], 'home_page.dart')
s = open(P, encoding='utf-8').read()


def step(name, fn):
    global s
    try:
        s = fn(s)
        print('ok:', name)
    except Exception as e:
        print('atlandi:', name, e)


def one(t, old, new):
    assert t.count(old) == 1, old[:50]
    return t.replace(old, new)


step('yenile ikonu', lambda t: one(
    t,
    "        actions: [\n          IconButton(\n            tooltip: 'Yenile',\n            icon: const Icon(Icons.refresh),\n            onPressed: _refreshLibrary,\n          ),\n        ],\n",
    ''))


def favs(t):
    assert '_recents' in t
    return one(
        t,
        "    if (_tab == 2) base = _files.where((f) => _favs.contains(f.name)).toList();\n",
        """    if (_tab == 2) {
      final all = <_PdfInfo>[..._files];
      for (final r in _recents) {
        if (!all.any((x) => x.file.path == r.file.path)) all.add(r);
      }
      base = all.where((f) => _favs.contains(f.name)).toList();
    }
""")


step('favoriler', favs)

HELP = """  bool _picking = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _picking && mounted) {
      setState(() => _loading = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<PlatformFile?> _pick({
    required FileType type,
    List<String>? allowedExtensions,
  }) async {
    _picking = true;
    try {
      return await FilePicker.pickFile(
        type: type,
        allowedExtensions: allowedExtensions,
      );
    } finally {
      _picking = false;
      if (mounted && _dl == null) setState(() => _loading = false);
    }
  }

"""


def picker(t):
    assert 'void dispose()' not in t
    assert '_dl' in t
    t = one(t, 'class _HomePageState extends State<HomePage> {', 'class _HomePageState extends State<HomePage> with WidgetsBindingObserver {')
    t = one(t, '    _loadTools();\n', '    WidgetsBinding.instance.addObserver(this);\n    _loadTools();\n')
    t = one(t, '  Future<File> _toolsFile() async {\n', HELP + '  Future<File> _toolsFile() async {\n')
    assert 'await FilePicker.pickFile(' in t
    t = t.replace('await FilePicker.pickFile(', 'await _pick(')
    # _pick icindeki asil cagri geri duzelsin
    t = t.replace('return await _pick(\n        type: type,', 'return await FilePicker.pickFile(\n        type: type,')
    return t


step('dosya secici bekleme', picker)


def overlay(t):
    return one(
        t,
        "                child: _dl == null\n                    ? const CircularProgressIndicator()\n",
        """                child: _dl == null
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text(
                            'Dosya alınıyor… (Drive dosyaları biraz sürebilir)',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      )
""")


step('bekleme yazisi', overlay)

open(P, 'w', encoding='utf-8').write(s)
