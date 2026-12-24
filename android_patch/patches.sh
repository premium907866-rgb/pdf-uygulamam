#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b15.diff || true
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b16.diff || true
exit 0
