#!/bin/bash
D=android_patch/gn
L=build_proj/lib
mkdir -p /tmp/gn5
rm -f /tmp/gn5/*.dart
if [ -f $L/big_viewer.dart ] && [ -f $L/pen_more_sheet.dart ]; then
  python3 $D/bv_patch5.py $L/big_viewer.dart /tmp/gn5/bv.dart $L/pen_more_sheet.dart /tmp/gn5/pm.dart
  if [ -s /tmp/gn5/bv.dart ] && [ -s /tmp/gn5/pm.dart ]; then
    cp /tmp/gn5/bv.dart $L/big_viewer.dart
    cp /tmp/gn5/pm.dart $L/pen_more_sheet.dart
    echo "OK vurgu"
  else
    echo "DEGISMEDI vurgu"
  fi
fi
if [ -f $L/settings_page.dart ]; then
  python3 $D/sp_patch.py $L/settings_page.dart /tmp/gn5/sp.dart
  if [ -s /tmp/gn5/sp.dart ]; then
    cp /tmp/gn5/sp.dart $L/settings_page.dart
    cp $D/new/premium_badge_data.dart $L/
    echo "OK rozet"
  else
    echo "DEGISMEDI rozet"
  fi
fi
exit 0
