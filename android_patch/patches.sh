#!/bin/bash
D=android_patch/gn
V=build_proj/lib/big_viewer.dart
mkdir -p /tmp/gn7
rm -f /tmp/gn7/*.dart
if [ -f $V ]; then
  python3 $D/bv_patch7.py $V /tmp/gn7/bv.dart $D/docmenu_new.txt
  if [ -s /tmp/gn7/bv.dart ]; then cp /tmp/gn7/bv.dart $V; echo "OK menu"; else echo "DEGISMEDI menu"; fi
fi
exit 0
