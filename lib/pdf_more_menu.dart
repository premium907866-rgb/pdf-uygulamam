import 'dart:ui';
import 'package:flutter/material.dart';

const Color menuPurple = Color(0xFF7661D8);
const Color menuInk = Color(0xFF19152F);

class PdfMoreMenu extends StatelessWidget {
  final VoidCallback onClose;
  final ValueChanged<String> onAction;

  const PdfMoreMenu({
    super.key,
    required this.onClose,
    required this.onAction,
  });

  static const List<List<Map<String, dynamic>>> groups = [
    [
      {'icon': Icons.pin_outlined, 'title': 'Sayfaya Git'},
      {'icon': Icons.format_list_bulleted, 'title': 'Çizim Listesi'},
      {'icon': Icons.content_cut, 'title': 'Parça Kes (deftere ekle)'},
      {'icon': Icons.bookmark_border, 'title': 'İçindekiler / Yer İmleri'},
      {'icon': Icons.edit_document, 'title': 'Formu Doldur'},
      {'icon': Icons.push_pin_outlined, 'title': 'Post-it Ekle'},
      {'icon': Icons.layers_outlined, 'title': 'Post-itleri sayfaya işle'},
      {'icon': Icons.chat_bubble_outline, 'title': 'Vurgu ve Notlar'},
    ],
    [
      {'icon': Icons.grid_view_rounded, 'title': 'Sayfa Stüdyosu'},
      {'icon': Icons.crop, 'title': 'Sayfaları Kırp'},
      {'icon': Icons.add_photo_alternate_outlined, 'title': 'Resim Ekle / Değiştir'},
      {'icon': Icons.rotate_right, 'title': 'Bu Sayfayı Döndür'},
      {'icon': Icons.delete_outline, 'title': 'Bu Sayfayı Sil', 'danger': true},
    ],
    [
      {'icon': Icons.edit_outlined, 'title': 'Sıkıştır'},
      {'icon': Icons.description_outlined, 'title': "Word'e Dönüştür (.docx)"},
      {'icon': Icons.print_outlined, 'title': 'Yazdır'},
      {'icon': Icons.share_outlined, 'title': 'Cihaza Farklı Kaydet'},
      {'icon': Icons.ios_share, 'title': 'Paylaş'},
    ],
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            width: 355,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * .86,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF211D38).withOpacity(.96)
                  : const Color(0xFFF9F8FF).withOpacity(.94),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: menuPurple.withOpacity(.17),
              ),
              boxShadow: [
                BoxShadow(
                  color: menuPurple.withOpacity(.13),
                  blurRadius: 35,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _header(context),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                    children: [
                      for (int i = 0; i < groups.length; i++)
                        _group(context, groups[i], i),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 17, 16, 17),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: menuPurple.withOpacity(.13),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.description_rounded,
              color: menuPurple,
              size: 30,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PDF Pro Premium',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: menuInk,
                  ),
                ),
                SizedBox(height: 5),
                Text(
                  'PDF işlemlerinizi yönetin',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _group(
    BuildContext context,
    List<Map<String, dynamic>> items,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withOpacity(.035)
            : Colors.white.withOpacity(.65),
        borderRadius: BorderRadius.circular(21),
        border: Border.all(
          color: menuPurple.withOpacity(.07),
        ),
      ),
      child: Column(
        children: items.map((item) {
          final bool danger = item['danger'] == true;

          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onAction(item['title'] as String),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 17,
                vertical: 12,
              ),
              child: Row(
                children: [
                  Icon(
                    item['icon'] as IconData,
                    size: 23,
                    color: danger ? Colors.redAccent : menuInk,
                  ),
                  const SizedBox(width: 17),
                  Expanded(
                    child: Text(
                      item['title'] as String,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: danger ? Colors.redAccent : menuInk,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey.withOpacity(.75),
                    size: 21,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
