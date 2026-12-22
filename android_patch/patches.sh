#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b6.diff || true
exit 0
