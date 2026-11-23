#!/bin/bash
# Derleme oncesi tolerant yamalar. Biri tutmazsa dosya oldugu gibi kalir.
L=build_proj/lib
python3 android_patch/patch_viewer.py $L/pro_viewer.dart || echo "viewer yamasi atlandi"
python3 android_patch/patch_night.py $L/pro_viewer.dart || true
python3 android_patch/patch_big.py $L/pro_viewer.dart || echo "buyuk dosya yamasi atlandi"
python3 android_patch/patch_fs.py $L/pro_viewer.dart || echo "tam ekran yamasi atlandi"
python3 android_patch/patch_perf.py $L/main.dart || echo "perf yamasi atlandi"
python3 android_patch/patch_pen.py $L/page_editor.dart || echo "kalem yamasi atlandi"
python3 android_patch/patch_home.py $L/home_page.dart || echo "home yamasi atlandi"
python3 android_patch/patch_ui.py $L || echo "ui yamasi atlandi"
python3 android_patch/patch_tools2.py $L/tools_screen.dart || echo "araclar temizligi atlandi"
# Kaydirma hissi: sonuna kadar kayma (Drive gibi). Buyuk deger = daha uzun kayma.
sed -i 's/PdfViewerParams(onPageChanged: _onPage)/PdfViewerParams(onPageChanged: _onPage, interactionEndFrictionCoefficient: 0.0001)/' $L/big_viewer.dart
