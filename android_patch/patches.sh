#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b19_0.diff || true
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b19_1.diff || true
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b19_2.diff || true
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b19_3.diff || true
exit 0
