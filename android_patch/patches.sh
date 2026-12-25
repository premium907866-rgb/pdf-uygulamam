#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b23.diff || true
exit 0
