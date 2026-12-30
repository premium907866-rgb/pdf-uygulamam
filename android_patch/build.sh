#!/bin/bash
set -e

# ---- GitHub erisim bilgisi (checkout'tan) ----
H="$(git config --get http.https://github.com/.extraheader || true)"
TOKEN="$(echo "${H#AUTHORIZATION: basic }" | base64 -d 2>/dev/null | cut -d: -f2 || true)"
REPO="$(git config --get remote.origin.url | sed 's#.*github.com/##;s#\.git$##' || true)"
ROOT="$(pwd)"

# ---- Eski artifact dosyalarini sil (GitHub depolama kotasi dolmasin) ----
(
  if [ -n "$TOKEN" ] && [ -n "$REPO" ]; then
    IDS="$(curl -s -H "Authorization: Bearer $TOKEN" "https://api.github.com/repos/$REPO/actions/artifacts?per_page=100" | python3 -c "import sys,json;print(' '.join(str(a['id']) for a in json.load(sys.stdin).get('artifacts',[])))" || true)"
    for id in $IDS; do
      curl -s -X DELETE -H "Authorization: Bearer $TOKEN" "https://api.github.com/repos/$REPO/actions/artifacts/$id" > /dev/null || true
    done
    echo "Eski artifact dosyalari temizlendi: $IDS"
  fi
) || true

# ---- Tek seferlik: yamalari kaynak koda isle (android_patch/BAKE varsa) ----
# Repoya yazilamazsa her sey geri alinir ve eski yontemle (yamalarla) derlenir.
if [ -f android_patch/BAKE ]; then
  echo "BAKE: yamalar kaynak koda isleniyor"
  rm -rf build_proj
  mkdir -p build_proj
  cp -r lib build_proj/
  sed -i 's/StickyNoteAnnotation(/StickyNoteAnnotation(icon: PdfStickyNoteIcon.comment, /g' build_proj/lib/main.dart
  bash android_patch/patches.sh || true
  rm -rf lib
  cp -r build_proj/lib lib
  rm -rf build_proj
  for f in android_patch/patch_*.py; do
    [ "$(basename $f)" = "patch_manifest.py" ] && continue
    [ "$(basename $f)" = "patch_x_gradle.py" ] && continue
    rm -f "$f"
  done
  rm -f android_patch/BAKE
  printf '#!/bin/bash\n# Yamalar kaynak koda islendi. Artik tum degisiklikler dogrudan lib/ icinde yapilir.\n' > android_patch/patches.sh
  if (
    git config user.name "github-actions" &&
    git config user.email "actions@github.com" &&
    git add -A &&
    git commit -q -m "Yamalar kaynak koda islendi, yama dosyalari kaldirildi" &&
    git push
  ); then
    echo "BAKE: repoya yazildi"
  else
    echo "BAKE: repoya yazilamadi (izin yok). Her sey geri aliniyor, yamalarla derlenecek."
    git reset -q --hard HEAD 2>/dev/null || true
    git status --short | head -n 5 || true
  fi
fi

flutter create --platforms=android --org com.pdfmaster --project-name pdf_master build_proj
cp pubspec.yaml build_proj/
cp Max_a_offff_olm_PDF_ili_al.jpeg build_proj/ || true
cp file_00000000e7d081fd8888a6f87dd0bba6.png build_proj/ || true
rm -rf build_proj/lib build_proj/test
cp -r lib build_proj/
sed -i 's/StickyNoteAnnotation(/StickyNoteAnnotation(icon: PdfStickyNoteIcon.comment, /g' build_proj/lib/main.dart

# Tolerant yamalar (patches.sh icinde)
bash android_patch/patches.sh || true

mkdir -p build_proj/assets/fonts
curl -fsSL "https://github.com/googlefonts/roboto/raw/main/src/hinted/Roboto-Regular.ttf" -o build_proj/assets/fonts/Roboto-Regular.ttf || true
if [ ! -s build_proj/assets/fonts/Roboto-Regular.ttf ]; then
  FLUTTER_BIN="$(dirname "$(which flutter)")"
  FONT_FILE="$(find "$FLUTTER_BIN/cache/artifacts/material_fonts" -iname "roboto-regular.ttf" | head -n 1 || true)"
  if [ -n "$FONT_FILE" ]; then
    cp "$FONT_FILE" build_proj/assets/fonts/Roboto-Regular.ttf
  fi
fi
# Turkce harfli yazilar icin Liberation tipleri (acik lisans; Arial/Times/Courier olculeri)
LIB_DIR=""
find_lib() { LIB_DIR="$(dirname "$(find /usr/share/fonts -name LiberationSans-Regular.ttf 2>/dev/null | head -n 1)" 2>/dev/null)"; }
find_lib
if [ ! -f "$LIB_DIR/LiberationSans-Regular.ttf" ]; then
  (sudo apt-get update -qq && sudo apt-get install -y -qq fonts-liberation) || true
  find_lib
fi
cp "$LIB_DIR"/Liberation{Sans,Serif,Mono}-*.ttf build_proj/assets/fonts/ 2>/dev/null || echo "Liberation tipleri yok: Turkce yazi gorsel kalir"

if [ ! -s build_proj/assets/fonts/Roboto-Regular.ttf ]; then
  sed -i '/assets:/d;/assets\/fonts/d' build_proj/pubspec.yaml
fi

MANIFEST="build_proj/android/app/src/main/AndroidManifest.xml"
grep -q "android.permission.INTERNET" "$MANIFEST" || sed -i 's|<application|    <uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$MANIFEST"
grep -q "android.permission.CAMERA" "$MANIFEST" || sed -i 's|<application|    <uses-permission android:name="android.permission.CAMERA"/>\n    <application|' "$MANIFEST"
sed -i 's/android:label="pdf_master"/android:label="PDF Master"/' "$MANIFEST"

python3 android_patch/patch_manifest.py "$MANIFEST"
find build_proj/android/app/src/main -name "MainActivity.*" -delete
KDIR="build_proj/android/app/src/main/kotlin/com/pdfmaster/pdf_master"
mkdir -p "$KDIR"
cp android_patch/MainActivity.kt "$KDIR/MainActivity.kt"
# Ana ekran "Hizli Not" araci
cp android_patch/NoteWidget.kt "$KDIR/NoteWidget.kt"
RES="build_proj/android/app/src/main/res"
mkdir -p "$RES/layout" "$RES/xml" "$RES/drawable"
cp android_patch/widget/note_widget.xml "$RES/layout/note_widget.xml"
cp android_patch/widget/note_widget_info.xml "$RES/xml/note_widget_info.xml"
cp android_patch/widget/note_widget_bg.xml "$RES/drawable/note_widget_bg.xml"

GRADLE_KTS="build_proj/android/app/build.gradle.kts"
GRADLE_GRV="build_proj/android/app/build.gradle"
if [ -f "$GRADLE_KTS" ]; then
  sed -i 's/compileSdk = flutter.compileSdkVersion/compileSdk = 36/g' "$GRADLE_KTS"
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' "$GRADLE_KTS"
  sed -i 's/buildTypes {/lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n    buildTypes {/' "$GRADLE_KTS"
  # ML Kit: R8 kucultme kapali (eksik dil siniflari hatasi)
  grep -q "isMinifyEnabled = false" "$GRADLE_KTS" || sed -i '0,/release {/s//release {\n            isMinifyEnabled = false\n            isShrinkResources = false/' "$GRADLE_KTS"
elif [ -f "$GRADLE_GRV" ]; then
  sed -i 's/compileSdk = flutter.compileSdkVersion/compileSdk = 36/g' "$GRADLE_GRV"
  sed -i 's/compileSdkVersion flutter.compileSdkVersion/compileSdkVersion 36/g' "$GRADLE_GRV"
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/g' "$GRADLE_GRV"
  sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/g' "$GRADLE_GRV"
  sed -i 's/buildTypes {/lint {\n        checkReleaseBuilds false\n        abortOnError false\n    }\n    buildTypes {/' "$GRADLE_GRV"
  grep -q "minifyEnabled false" "$GRADLE_GRV" || sed -i '0,/release {/s//release {\n            minifyEnabled false\n            shrinkResources false/' "$GRADLE_GRV"
fi

cd build_proj
# Ikonu kirp / ortala / kare yap (basarisiz olursa eski ikon kalir)
(pip install pillow >/dev/null 2>&1 || pip install --break-system-packages pillow >/dev/null 2>&1 || true)
python3 ../android_patch/make_icon.py . || echo "ikon yamasi atlandi"
flutter pub get
dart run flutter_launcher_icons
find android/app/src/main/res -name "ic_launcher*.webp" -delete || true
flutter build apk --release

# ---- APK'yi Releases sayfasina yukle (artifact kotasi dolu olsa da calisir) ----
cd "$ROOT"
APK="build_proj/build/app/outputs/flutter-apk/app-release.apk"
(
  [ -n "$TOKEN" ] && [ -n "$REPO" ] && [ -f "$APK" ] || exit 1
  AUTH="Authorization: Bearer $TOKEN"
  API="https://api.github.com/repos/$REPO"
  TAG="apk-son"
  OLD="$(curl -s -H "$AUTH" "$API/releases/tags/$TAG" | python3 -c "import sys,json;print(json.load(sys.stdin).get('id',''))" || true)"
  if [ -n "$OLD" ]; then
    curl -s -X DELETE -H "$AUTH" "$API/releases/$OLD" > /dev/null || true
  fi
  curl -s -X DELETE -H "$AUTH" "$API/git/refs/tags/$TAG" > /dev/null || true
  SHA="$(git rev-parse HEAD)"
  RESP="$(curl -s -X POST -H "$AUTH" "$API/releases" -d "{\"tag_name\":\"$TAG\",\"target_commitish\":\"$SHA\",\"name\":\"Son APK\",\"body\":\"En son derleme. Telefona indirip kur.\"}")"
  UP="$(echo "$RESP" | python3 -c "import sys,json;print(json.load(sys.stdin).get('upload_url',''))")"
  [ -n "$UP" ] || { echo "Release olusturulamadi: $RESP"; exit 1; }
  UP="${UP%%\{*}"
  OUT="$(curl -s -X POST -H "$AUTH" -H "Content-Type: application/vnd.android.package-archive" --data-binary @"$APK" "$UP?name=PDF-Master.apk")"
  echo "$OUT" | grep -q browser_download_url || { echo "APK yuklenemedi: $OUT"; exit 1; }
  echo "APK Releases sayfasina yuklendi."
) && rm -f "$APK" || echo "Release yuklemesi basarisiz; artifact yoluna dusuluyor."
