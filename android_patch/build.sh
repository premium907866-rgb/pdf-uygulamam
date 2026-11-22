#!/bin/bash
set -e

flutter create --platforms=android --org com.pdfmaster --project-name pdf_master build_proj
cp pubspec.yaml build_proj/
cp Max_a_offff_olm_PDF_ili_al.jpeg build_proj/
rm -rf build_proj/lib build_proj/test
cp -r lib build_proj/
sed -i 's/StickyNoteAnnotation(/StickyNoteAnnotation(icon: PdfStickyNoteIcon.comment, /g' build_proj/lib/main.dart

# Gorunturuye Kalem / Yazi Duzelt dugmelerini ekle ve Araclar duzenini degistir
python3 android_patch/patch_main.py build_proj/lib/main.dart
python3 android_patch/patch_tools.py build_proj/lib/tools_screen.dart
sed -i 's/const ProConvertersSection()/ProConvertersSection()/' build_proj/lib/tools_screen.dart
python3 android_patch/patch_editor.py build_proj/lib/page_editor.dart || echo "page_editor yamasi atlandi"
python3 android_patch/patch_night.py build_proj/lib/main.dart build_proj/lib/pro_viewer.dart || true

mkdir -p build_proj/assets/fonts
curl -fsSL "https://github.com/googlefonts/roboto/raw/main/src/hinted/Roboto-Regular.ttf" -o build_proj/assets/fonts/Roboto-Regular.ttf || true
if [ ! -s build_proj/assets/fonts/Roboto-Regular.ttf ]; then
  FLUTTER_BIN="$(dirname "$(which flutter)")"
  FONT_FILE="$(find "$FLUTTER_BIN/cache/artifacts/material_fonts" -iname "roboto-regular.ttf" | head -n 1 || true)"
  if [ -n "$FONT_FILE" ]; then
    cp "$FONT_FILE" build_proj/assets/fonts/Roboto-Regular.ttf
  fi
fi
if [ ! -s build_proj/assets/fonts/Roboto-Regular.ttf ]; then
  sed -i '/assets:/d;/assets\/fonts/d' build_proj/pubspec.yaml
fi

MANIFEST="build_proj/android/app/src/main/AndroidManifest.xml"
grep -q "android.permission.INTERNET" "$MANIFEST" || sed -i 's|<application|    <uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$MANIFEST"
grep -q "android.permission.CAMERA" "$MANIFEST" || sed -i 's|<application|    <uses-permission android:name="android.permission.CAMERA"/>\n    <application|' "$MANIFEST"
sed -i 's/android:label="pdf_master"/android:label="PDF"/' "$MANIFEST"

python3 android_patch/patch_manifest.py "$MANIFEST"
find build_proj/android/app/src/main -name "MainActivity.*" -delete
KDIR="build_proj/android/app/src/main/kotlin/com/pdfmaster/pdf_master"
mkdir -p "$KDIR"
cp android_patch/MainActivity.kt "$KDIR/MainActivity.kt"

GRADLE_KTS="build_proj/android/app/build.gradle.kts"
GRADLE_GRV="build_proj/android/app/build.gradle"
if [ -f "$GRADLE_KTS" ]; then
  sed -i 's/compileSdk = flutter.compileSdkVersion/compileSdk = 36/g' "$GRADLE_KTS"
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' "$GRADLE_KTS"
  sed -i 's/buildTypes {/lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n    buildTypes {/' "$GRADLE_KTS"
elif [ -f "$GRADLE_GRV" ]; then
  sed -i 's/compileSdk = flutter.compileSdkVersion/compileSdk = 36/g' "$GRADLE_GRV"
  sed -i 's/compileSdkVersion flutter.compileSdkVersion/compileSdkVersion 36/g' "$GRADLE_GRV"
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' "$GRADLE_GRV"
  sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' "$GRADLE_GRV"
  sed -i 's/buildTypes {/lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n    buildTypes {/' "$GRADLE_GRV"
fi

cd build_proj
flutter pub get
dart run flutter_launcher_icons
find android/app/src/main/res -name "ic_launcher*.webp" -delete || true
flutter build apk --release
