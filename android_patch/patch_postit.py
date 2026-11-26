# Gercek post-it: sayfa uzerinde canli katman. Yazi/cizim okuyucunun kendi fircasiyla yapilir (pencere yok).
# Firca ust cubuguna post-it ekleme dugmesi (6 renk). Hepsi birlikte uygulanir ya da hic. Tolerant.
import os
import re
import sys

L = sys.argv[1]
P = os.path.join(L, 'big_viewer.dart')

try:
    s = open(P, encoding='utf-8').read()
    assert "postit.dart" not in s

    def one(old, new):
        global s
        assert s.count(old) == 1, old[:70]
        s = s.replace(old, new)

    # alan + dispose
    one("  final ValueNotifier<int> _tick = ValueNotifier<int>(0);\n",
        "  final ValueNotifier<int> _tick = ValueNotifier<int>(0);\n"
        "  late final PostItController _postits = PostItController(widget.file.path)..load();\n")
    one("    _tick.dispose();\n", "    _postits.dispose();\n    _tick.dispose();\n")

    # post-it katmani cizimin ALTINDA: fircayla kagidin uzerine yazilir
    one("    return [\n      Positioned.fill(\n        child: ValueListenableBuilder<int>(\n          valueListenable: _tick,\n",
        "    return [\n"
        "      Positioned.fill(\n"
        "        child: PostItLayer(\n"
        "          controller: _postits,\n"
        "          page: pn,\n"
        "          pageSize: pageRect.size,\n"
        "          zoom: () => _controller.value.getMaxScaleOnAxis(),\n"
        "          onEdit: (n) {},\n"
        "          onMenu: (n) => PostItUi.menu(context, _postits, n),\n"
        "        ),\n"
        "      ),\n"
        "      Positioned.fill(\n        child: ValueListenableBuilder<int>(\n          valueListenable: _tick,\n")

    # post-it'e dokununca tam ekran gecisi olmasin
    one("                  if (!_drawing &&\n                      d != null &&\n",
        "                  if (!_drawing &&\n                      !PostItHub.busy &&\n                      d != null &&\n")

    # ust menu satirlari
    one("_mi('sticky', Icons.sticky_note_2, 'Yapışkan Not Ekle'),\n",
        "_mi('sticky', Icons.sticky_note_2, 'Post-it Ekle'),\n"
        "                  _mi('stickyburn', Icons.layers_outlined, 'Post-itleri sayfaya işle'),\n")

    # islemler
    new_handler = (
        "    if (v == 'sticky') {\n"
        "      _addPostIt(0);\n"
        "      return;\n"
        "    }\n"
        "    if (v == 'stickyburn') {\n"
        "      if (_dirty) {\n        _snack('Önce çizimleri kaydedin (✓ Kaydet).');\n        return;\n      }\n"
        "      if (_postits.notes.isEmpty) {\n        _snack('Henüz post-it yok.');\n        return;\n      }\n"
        "      final burnOut = await PostItUi.burn(widget.file, _postits);\n"
        "      if (burnOut != null) {\n"
        "        await _applyBytes(burnOut, 'Post-it’ler sayfaya işlendi.');\n"
        "        _postits.clearAll();\n"
        "      }\n"
        "      return;\n"
        "    }\n"
    )
    s, cnt = re.subn(r"    if \(v == 'sticky'\) \{\n.*?\n    \}\n", lambda m: new_handler, s, count=1, flags=re.S)
    assert cnt == 1, 'sticky isleyicisi bulunamadi'

    # hizli ekleme yardimcisi
    one("  Future<void> _saveInk() async {\n",
        "  void _addPostIt(int ci) {\n"
        "    final k = _postits.notes.length % 5;\n"
        "    _postits.add(PNote(\n"
        "      id: '${DateTime.now().microsecondsSinceEpoch}',\n"
        "      page: _page.value,\n"
        "      fx: 0.29 + k * 0.03,\n"
        "      fy: 0.30 + k * 0.03,\n"
        "      s: 0.42,\n"
        "      ci: ci,\n"
        "    ));\n"
        "    _snack('Post-it eklendi. Fırçayla üzerine yaz; taşımak için “Kaydır” moduna geç.');\n"
        "  }\n\n"
        "  Future<void> _saveInk() async {\n")

    # firca ust cubugu: renkli post-it ekle dugmesi
    one("              const Spacer(),\n              TextButton.icon(\n                onPressed: _toggleNav,\n",
        "              const Spacer(),\n"
        "              PopupMenuButton<int>(\n"
        "                tooltip: 'Post-it ekle',\n"
        "                icon: const Icon(Icons.sticky_note_2_outlined),\n"
        "                onSelected: _addPostIt,\n"
        "                itemBuilder: (_) => [\n"
        "                  for (var i = 0; i < kPaper.length; i++)\n"
        "                    PopupMenuItem<int>(\n"
        "                      value: i,\n"
        "                      child: Row(\n"
        "                        children: [\n"
        "                          Container(\n"
        "                            width: 18,\n                            height: 18,\n"
        "                            decoration: BoxDecoration(\n"
        "                              color: kPaper[i],\n"
        "                              shape: BoxShape.circle,\n"
        "                              border: Border.all(color: Colors.black26),\n"
        "                            ),\n"
        "                          ),\n"
        "                          const SizedBox(width: 10),\n"
        "                          Text(kPaperNames[i]),\n"
        "                        ],\n"
        "                      ),\n"
        "                    ),\n"
        "                ],\n"
        "              ),\n"
        "              TextButton.icon(\n                onPressed: _toggleNav,\n")

    # Kaydet: once post-it kagitlari, sonra firca yazilari PDF'e islenir (yazi kagidin ustunde kalsin)
    one("      final out = await _burn(widget.file.path, inks, txts, reds);\n",
        "      if (_postits.notes.isNotEmpty) {\n"
        "        final pb = await PostItUi.burn(widget.file, _postits);\n"
        "        if (pb != null) {\n"
        "          await PdfService.backupBeforeOverwrite(widget.file);\n"
        "          await widget.file.writeAsBytes(pb, flush: true);\n"
        "          _postits.clearAll();\n"
        "        }\n"
        "      }\n"
        "      final out = await _burn(widget.file.path, inks, txts, reds);\n")

    s = "import 'postit.dart';\n" + s
    open(P, 'w', encoding='utf-8').write(s)
    print('okuyucu: post-it (firca ile yazilan) eklendi')
except Exception as e:
    print('post-it yamasi atlandi:', e)

# uzun basma menusundeki 'Duzenle' artik klavyeyle yazma (istege bagli)
try:
    Q = os.path.join(L, 'postit.dart')
    t = open(Q, encoding='utf-8').read()
    a = "const Text('Düzenle', style: TextStyle(color: Colors.white))"
    assert t.count(a) == 1
    t = t.replace(a, "const Text('Klavyeyle yaz', style: TextStyle(color: Colors.white))")
    open(Q, 'w', encoding='utf-8').write(t)
except Exception as e:
    print('menu metni atlandi:', e)
