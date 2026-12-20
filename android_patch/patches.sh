#!/bin/bash
V=build_proj/lib/big_viewer.dart
mkdir -p /tmp/gn4
rm -f /tmp/gn4/v.dart
[ -f "$V" ] && python3 android_patch/gn/bv_patch4.py "$V" /tmp/gn4/v.dart
if [ -s /tmp/gn4/v.dart ]; then cp /tmp/gn4/v.dart "$V"; echo "OK menu"; else echo "DEGISMEDI"; fi
exit 0
