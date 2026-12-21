#!/bin/bash
D=android_patch/gn
V=build_proj/lib/big_viewer.dart
mkdir -p /tmp/gn9
rm -f /tmp/gn9/*.dart
if [ -f $V ] && [ -f $D/bv_patch9.py ]; then
  python3 $D/bv_patch9.py $V /tmp/gn9/bv.dart
  if [ -s /tmp/gn9/bv.dart ]; then cp /tmp/gn9/bv.dart $V; echo "OK silgi"; else echo "DEGISMEDI silgi"; fi
fi
exit 0
