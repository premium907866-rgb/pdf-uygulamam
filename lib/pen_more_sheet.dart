import 'package:flutter/material.dart';

import 'app_theme.dart';

// "Tüm Araçlar" sayfası: kalem çubuğunun en sağındaki tuşla açılır.
class AllTool {
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final String? sym; // simge yerine harf (U, S)
  final TextDecoration? deco;
  const AllTool(this.label, this.onTap, {this.icon, this.sym, this.deco});
}

class AllSwitch {
  final String label;
  final IconData icon;
  final bool value;
  final ValueChanged<bool> onChanged;
  const AllSwitch(this.label, this.icon, this.value, this.onChanged);
}

Future<void> showAllTools(
  BuildContext context, {
  required List<(String, List<AllTool>)> sections,
  required List<AllSwitch> switches,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.card(context),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => _AllToolsSheet(sections: sections, switches: switches),
  );
}

class _AllToolsSheet extends StatefulWidget {
  final List<(String, List<AllTool>)> sections;
  final List<AllSwitch> switches;
  const _AllToolsSheet({required this.sections, required this.switches});

  @override
  State<_AllToolsSheet> createState() => _AllToolsSheetState();
}

class _AllToolsSheetState extends State<_AllToolsSheet> {
  String _q = '';

  // Turkce buyuk harfler once cevrilir (I/İ).
  static String _low(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  Widget _tile(AllTool t) {
    final accent = AppTheme.accent(context);
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () {
        Navigator.pop(context);
        t.onTap();
      },
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppTheme.fill(context), borderRadius: BorderRadius.circular(15)),
            child: t.icon != null
                ? Icon(t.icon, size: 23, color: accent)
                : Text(t.sym ?? '', style: TextStyle(fontSize: 20, color: accent, decoration: t.deco, decorationColor: accent)),
          ),
          const SizedBox(height: 6),
          Text(
            t.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppTheme.text2(context)),
          ),
        ],
      ),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 9),
        child: Text(t, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: AppTheme.sub(context))),
      );

  @override
  Widget build(BuildContext context) {
    final q = _low(_q.trim());
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(width: 38, height: 4, decoration: BoxDecoration(color: AppTheme.line(context), borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text('Tüm Araçlar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.text(context)))),
                  IconButton(
                    tooltip: 'Kapat',
                    style: IconButton.styleFrom(backgroundColor: AppTheme.fill(context)),
                    icon: Icon(Icons.close_rounded, size: 18, color: AppTheme.text2(context)),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (v) => setState(() => _q = v),
                style: TextStyle(fontSize: 13, color: AppTheme.text(context)),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  fillColor: AppTheme.fill(context),
                  hintText: 'Araç ara…',
                  hintStyle: TextStyle(fontSize: 13, color: AppTheme.sub(context)),
                  prefixIcon: Icon(Icons.search, size: 18, color: AppTheme.sub(context)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
              for (final s in widget.sections)
                if (s.$2.any((t) => _low(t.label).contains(q))) ...[
                  _head(s.$1 == 'İşaretle' ? 'İŞARETLE' : s.$1.toUpperCase()),
                  GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 6,
                    childAspectRatio: 1.0,
                    children: [
                      for (final t in s.$2)
                        if (_low(t.label).contains(q)) _tile(t),
                    ],
                  ),
                ],
              if (q.isEmpty) ...[
                _head('ÇİZİM AYARLARI'),
                for (final w in widget.switches)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    secondary: Icon(w.icon, color: AppTheme.accent(context)),
                    title: Text(w.label, style: TextStyle(fontSize: 13.5, color: AppTheme.text(context))),
                    value: w.value,
                    onChanged: (v) {
                      Navigator.pop(context);
                      w.onChanged(v);
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
