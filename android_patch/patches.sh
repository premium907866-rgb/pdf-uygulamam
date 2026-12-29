#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b64.diff || true
rm -rf android_patch/gn
exit 0
