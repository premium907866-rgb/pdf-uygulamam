#!/bin/bash
D=android_patch/gn
L=build_proj/lib
TS=$L/tools_screen.dart
mkdir -p /tmp/gn2
rm -f /tmp/gn2/ts_new.dart
if [ ! -f "$TS" ]; then echo "BULUNAMADI tools_screen"; exit 0; fi
python3 $D/ts_patch.py "$TS" /tmp/gn2/ts_new.dart
if [ -s /tmp/gn2/ts_new.dart ]; then
  cp $D/new/link_tool.dart $D/new/page_transfer_tool.dart $D/new/batch_tool.dart $L/
  cp /tmp/gn2/ts_new.dart "$TS"
  echo "OK araclar eklendi"
else
  echo "DEGISMEDI"
fi
exit 0
