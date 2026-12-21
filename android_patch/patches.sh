#!/bin/bash
D=android_patch/gn
L=build_proj/lib
mkdir -p /tmp/gn6
rm -f /tmp/gn6/*.dart
if [ -f $L/big_viewer.dart ] && [ -f $L/pen_more_sheet.dart ]; then
  python3 $D/bv_patch6.py $L/big_viewer.dart /tmp/gn6/bv.dart $L/pen_more_sheet.dart /tmp/gn6/pm.dart
  if [ -s /tmp/gn6/bv.dart ] && [ -s /tmp/gn6/pm.dart ]; then
    cp /tmp/gn6/bv.dart $L/big_viewer.dart
    cp /tmp/gn6/pm.dart $L/pen_more_sheet.dart
    echo "OK alt cubuk"
  else
    echo "DEGISMEDI alt cubuk"
  fi
fi
exit 0
