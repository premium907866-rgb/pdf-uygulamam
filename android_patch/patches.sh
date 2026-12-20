#!/bin/bash
# GoodNotes yamalari: android_patch/gn/*.py dosyalarini uygular
D=android_patch/gn
mkdir -p /tmp/gn
T=build_proj/lib/pdf_pen_toolbar.dart
V=build_proj/lib/big_viewer.dart
F=build_proj/lib/files_screen.dart
X=build_proj/lib/viewer_extras.dart
if [ ! -f "$T" ] || [ ! -f "$V" ] || [ ! -f "$F" ] || [ ! -f "$X" ]; then echo "BULUNAMADI dosyalar yok"; exit 0; fi
rm -f /tmp/gn/*.dart
python3 $D/gen_toolbar.py "$T" /tmp/gn/toolbar_new.dart
python3 $D/bv_patch.py "$V" /tmp/gn/bv_new.dart
if [ -s /tmp/gn/bv_new.dart ]; then
  python3 $D/bv_patch2.py /tmp/gn/bv_new.dart /tmp/gn/bv_new2.dart
  if [ -s /tmp/gn/bv_new2.dart ]; then mv -f /tmp/gn/bv_new2.dart /tmp/gn/bv_new.dart; else rm -f /tmp/gn/bv_new.dart; fi
fi
python3 $D/gn_ana.py "$F" "$X" /tmp/gn/f_new.dart /tmp/gn/x_new.dart
if [ -s /tmp/gn/toolbar_new.dart ] && [ -s /tmp/gn/bv_new.dart ] && [ -s /tmp/gn/f_new.dart ] && [ -s /tmp/gn/x_new.dart ]; then
  cp /tmp/gn/toolbar_new.dart "$T"
  cp /tmp/gn/bv_new.dart "$V"
  cp /tmp/gn/f_new.dart "$F"
  cp /tmp/gn/x_new.dart "$X"
  echo "OK GoodNotes yamalari uygulandi"
else
  echo "DEGISMEDI yama uygulanamadi"
fi
