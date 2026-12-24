#!/bin/bash
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b18_0.diff || true
patch -p1 --no-backup-if-mismatch -d build_proj < android_patch/gn/b18_1.diff || true
rm -f build_proj/lib/word_editui.dart build_proj/lib/word_ops.dart build_proj/lib/slide_editor.dart build_proj/lib/doc_pro.dart build_proj/lib/doc_pro_export.dart build_proj/lib/doc_editor.dart build_proj/lib/studio_export.dart build_proj/lib/studio_models.dart build_proj/lib/new_docs_ui.dart build_proj/lib/new_docx.dart
exit 0
