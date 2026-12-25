#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b24.diff || true
exit 0
