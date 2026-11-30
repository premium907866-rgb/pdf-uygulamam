#!/bin/bash
# Derleme oncesi tolerant yamalar. Biri tutmazsa dosya oldugu gibi kalir.
# Not: kalem ekrani (page_editor.dart), hizli okuyucu (big_viewer.dart; prefetch ve serit erteleme dahil)
# artik kaynakta duzeltildi; patch_pen / patch_prefetch / patch_strip kullanilmiyor.
# Yeni yamalar: android_patch/patch_x_*.py adiyla eklenir, asagidaki dongu otomatik calistirir (bu dosyayi tekrar duzenlemeye gerek yok).
L=build_proj/lib
python3 android_patch/patch_viewer.py $L/pro_viewer.dart || echo "viewer yamasi atlandi"
python3 android_patch/patch_night.py $L/pro_viewer.dart || true
python3 android_patch/patch_big.py $L/pro_viewer.dart || echo "buyuk dosya yamasi atlandi"
python3 android_patch/patch_fs.py $L/pro_viewer.dart || echo "tam ekran yamasi atlandi"
python3 android_patch/patch_crop.py $L/pro_viewer.dart || echo "kirpma yamasi atlandi"
python3 android_patch/patch_nopen.py $L/pro_viewer.dart || echo "kalem dugmesi yamasi atlandi"
python3 android_patch/patch_share.py $L/main.dart || echo "paylas yamasi atlandi"
python3 android_patch/patch_perf.py $L/main.dart || echo "perf yamasi atlandi"
python3 android_patch/patch_home.py $L/home_page.dart || echo "home yamasi atlandi"
python3 android_patch/patch_ui.py $L || echo "ui yamasi atlandi"
python3 android_patch/patch_chips.py $L/home_page.dart || echo "klasor sekmesi yamasi atlandi"
python3 android_patch/patch_size.py $L/home_page.dart || echo "boyut yamasi atlandi"
python3 android_patch/patch_recent.py $L || echo "son kullanilanlar yamasi atlandi"
python3 android_patch/patch_home2.py $L || echo "ana ekran duzeltmeleri atlandi"
python3 android_patch/patch_home3.py $L || echo "ana ekran gosterge atlandi"
python3 android_patch/patch_bigbar.py $L || echo "arac cubugu yamasi atlandi"
# patch_search (eski, dinleyiciye dokunan ortalama) kapali: aramayi bozuyordu
python3 android_patch/patch_tools2.py $L/tools_screen.dart || echo "araclar temizligi atlandi"
python3 android_patch/patch_wordfix.py $L/tools_screen.dart || echo "word yamasi atlandi"
python3 android_patch/patch_extra.py $L/pro_converters.dart || echo "ek donusturucu yamasi atlandi"
python3 android_patch/patch_toolshub.py $L || echo "araclar duzeni yamasi atlandi"
python3 android_patch/patch_viewerextras.py $L || echo "yer imi/form yamasi atlandi"
python3 android_patch/patch_fix2.py $L || echo "kaldigi yer / arama ortalama yamasi atlandi"
python3 android_patch/patch_batch2.py $L || echo "sayfa no / karsilastir / cerceve yamasi atlandi"
python3 android_patch/patch_batch3.py $L || echo "vurgu ve notlar yamasi atlandi"
python3 android_patch/patch_batch4.py $L || echo "yapiskan not yamasi atlandi"
python3 android_patch/patch_postit.py $L || echo "gercek post-it yamasi atlandi"
python3 android_patch/patch_drawplus.py $L || echo "lasso/sekil/cikartma yamasi atlandi"
python3 android_patch/patch_drawplus2.py $L || echo "cetvel/lazer yamasi atlandi"
python3 android_patch/patch_paper.py $L || echo "bos defter yamasi atlandi"
python3 android_patch/patch_theme.py $L || echo "tema yamasi atlandi"
python3 android_patch/patch_theme2.py $L || echo "tema ince ayar atlandi"
python3 android_patch/patch_batch5.py $L || echo "ayarlar/excel/cop yamasi atlandi"
python3 android_patch/patch_batch6.py $L || echo "post-it yazi/kalinlik/cikartma/cop kutusu yamasi atlandi"
python3 android_patch/patch_batch7.py $L || echo "favori kalem / secim rengi yamasi atlandi"
for f in android_patch/patch_x_*.py; do
  [ -f "$f" ] && { python3 "$f" $L || echo "$f atlandi"; }
done
python3 android_patch/patch_scroll.py $L || echo "suzulme yamasi atlandi"
# Syncfusion onay kutusu: ozellik adi isChecked
sed -i 's/e.checked = f.checked == true;/final dynamic dc = f; e.checked = dc.isChecked == true;/; s/f.checked = e.checked;/f.isChecked = e.checked;/' $L/viewer_extras.dart || true
# Kaydirma suzulmesi yedegi: dinamik yama tutmazsa sabit deger (buyuk deger = daha uzun suzulme)
sed -i 's/interactionEndFrictionCoefficient: 0.008/interactionEndFrictionCoefficient: 0.05/' $L/big_viewer.dart || true
python3 android_patch/patch_backup.py $L || echo "yedek yamasi atlandi"
