#!/bin/bash
D=android_patch/gn
V=build_proj/lib/big_viewer.dart
mkdir -p /tmp/gn8
rm -f /tmp/gn8/*.dart
if [ -f $V ] && [ -f $D/bv_patch7.py ]; then
  python3 $D/bv_patch7.py $V /tmp/gn8/bv.dart $D/docmenu2.txt
  if [ -s /tmp/gn8/bv.dart ]; then cp /tmp/gn8/bv.dart $V; echo "OK menu"; else echo "DEGISMEDI menu"; fi
fi
exit 0
