#!/bin/bash
python3 - <<'PYEOF'
L='build_proj/lib/'
def apply(fn, edits):
    p=L+fn
    s=open(p,encoding='utf-8').read()
    for i,(old,new) in enumerate(edits):
        c=s.count(old)
        if c!=1:
            print('BULUNAMADI',fn,i,c); return
    for old,new in edits:
        s=s.replace(old,new,1)
    open(p,'w',encoding='utf-8').write(s)
    print('uygulandi',fn)

apply('pdf_pen_toolbar.dart',[
("  bool _eBack = false;\n  Set<String> _hide = {};","  bool _eBack = false;\n  int _dash = 0;\n  int _tip = 0;\n  Set<String> _hide = {};"),
("    _eBack = m['eback'] == true;\n","    _eBack = m['eback'] == true;\n    _dash = ((m['dash'] as num?) ?? 0).toInt().clamp(0, 2).toInt();\n    _tip = ((m['tip'] as num?) ?? 0).toInt().clamp(0, 1).toInt();\n"),
("        'eback': _eBack,\n","        'eback': _eBack,\n        'dash': _dash,\n        'tip': _tip,\n"),
("      t('SilgiGeri:${_eBack ? 1 : 0}');\n      t('SadeceKalem","      t('SilgiGeri:${_eBack ? 1 : 0}');\n      t('CizgiStil:$_dash');\n      t('UcSekli:$_tip');\n      t('SadeceKalem"),
("        _label('Kalınlık'),\n","        _optRow(isPen),\n        _label('Kalınlık'),\n"),
("  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {",
 """  Widget _optRow(bool isPen) {
    final names = isPen ? const ['Düz', 'Kesikli', 'Noktalı'] : const ['Kare uç', 'Yuvarlak uç'];
    final cur = isPen ? _dash : _tip;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          for (var i = 0; i < names.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (isPen) {
                      _dash = i;
                    } else {
                      _tip = i;
                    }
                  });
                  widget.onToolChanged?.call(isPen ? 'CizgiStil:$i' : 'UcSekli:$i');
                  _persist();
                },
                child: Container(
                  height: 36,
                  margin: EdgeInsets.only(right: i == names.length - 1 ? 0 : 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cur == i ? AppTheme.accentSoft(context) : AppTheme.fill(context),
                    borderRadius: BorderRadius.circular(12),
                    border: cur == i ? Border.all(color: AppTheme.accent(context)) : null,
                  ),
                  child: Text(
                    names[i],
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cur == i ? AppTheme.accent(context) : AppTheme.text2(context)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toggle(IconData icon, String label, bool on, VoidCallback onTap) {"""),
])
PYEOF
echo yama tamam
