#!/bin/bash
# Yuzen oval kalem cubugu + tekrar eden tuslarin temizligi
mkdir -p /tmp/gn3
T=build_proj/lib/pdf_pen_toolbar.dart
P=build_proj/lib/pen_more_sheet.dart
if [ ! -f "$T" ] || [ ! -f "$P" ]; then echo "BULUNAMADI dosyalar yok"; exit 0; fi
rm -f /tmp/gn3/*.dart
python3 android_patch/gn/tb_patch3.py "$T" "$P" /tmp/gn3/tb.dart /tmp/gn3/pms.dart
if [ -s /tmp/gn3/tb.dart ] && [ -s /tmp/gn3/pms.dart ]; then
  cp /tmp/gn3/tb.dart "$T"
  cp /tmp/gn3/pms.dart "$P"
  echo "OK yuzen cubuk yamalandi"
else
  echo "DEGISMEDI yama uygulanamadi"
fi
