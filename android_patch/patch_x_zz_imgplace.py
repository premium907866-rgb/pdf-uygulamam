# Goruntuleyici menusu: 'Resim Ekle / Degistir'. Tolerant.
import os
import sys

BV = os.path.join(sys.argv[1], 'big_viewer.dart')


def one(s, old, new):
    assert s.count(old) == 1, old[:70]
    return s.replace(old, new)


try:
    s = open(BV, encoding='utf-8').read()
    assert 'image_place.dart' not in s
    s = one(s, "_mi('crop', Icons.crop, 'Sayfaları Kırp'),",
            "_mi('crop', Icons.crop, 'Sayfaları Kırp'),\n                  _mi('imgplace', Icons.add_photo_alternate_outlined, 'Resim Ekle / Değiştir'),")
    s = one(s, "        case 'rotate':\n",
            "        case 'imgplace':\n"
            "          if (!mounted) return;\n"
            "          final outI = await Navigator.push<Uint8List?>(\n"
            "            context,\n"
            "            MaterialPageRoute(builder: (_) => ImagePlaceScreen(bytes: base, pageIndex: pIdx)),\n"
            "          );\n"
            "          if (outI != null) await _applyBytes(outI, 'Resim eklendi.');\n"
            "        case 'rotate':\n")
    s = "import 'image_place.dart';\n" + s
    open(BV, 'w', encoding='utf-8').write(s)
    print('okuyucu: Resim Ekle/Degistir eklendi')
except Exception as e:
    print('resim ekle atlandi:', e)
