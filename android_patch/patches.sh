#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b29.diff || true
rm -f build_proj/lib/app_settings_holder.dart build_proj/lib/home_page.dart build_proj/lib/link_tool.dart build_proj/lib/quick_store.dart build_proj/lib/tab_hub.dart build_proj/lib/xlsx_utils.dart
exit 0
