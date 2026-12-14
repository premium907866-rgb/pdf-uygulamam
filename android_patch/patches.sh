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

apply('files_screen.dart',[
("""  final ValueChanged<String>? onMenu;

  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu});""",
"""  final ValueChanged<String>? onMenu;
  final Color? color;

  const FolderRow({super.key, required this.name, required this.count, this.onTap, this.onMenu, this.color});"""),
("""              decoration: BoxDecoration(color: AppTheme.accentSoft(context), borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.folder_rounded, color: AppTheme.accent(context), size: 28),""",
"""              decoration: BoxDecoration(color: widget.color == null ? AppTheme.accentSoft(context) : widget.color!.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.folder_rounded, color: widget.color ?? AppTheme.accent(context), size: 28),"""),
("""                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
""","""                PopupMenuItem(value: 'rename', child: Text('Yeniden adlandır')),
                PopupMenuItem(value: 'color', child: Text('Renk')),
"""),
("""  Set<String> _favs = {};
  Directory? _root;""","""  Set<String> _favs = {};
  Map<String, int> _fcol = {};
  Directory? _root;"""),
("""    _grid = _sGrid;
    _load();""","""    _grid = _sGrid;
    _loadColors();
    _load();"""),
("""  Future<void> _load() async {
    try {
      final favs = <String>{};""","""  Future<File> _colFile() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}/folder_colors.json');
  }

  Future<void> _loadColors() async {
    try {
      final f = await _colFile();
      if (!await f.exists()) return;
      final m = jsonDecode(await f.readAsString());
      if (m is Map && mounted) {
        setState(() => _fcol = {for (final e in m.entries) if (e.value is num) e.key.toString(): (e.value as num).toInt()});
      }
    } catch (_) {}
  }

  Future<void> _saveColors() async {
    try {
      await (await _colFile()).writeAsString(jsonEncode(_fcol));
    } catch (_) {}
  }

  Future<void> _pickFolderColor(String f) async {
    const cols = [0xFFE53935, 0xFFF57C00, 0xFFFBC02D, 0xFF43A047, 0xFF00897B, 0xFF1E88E5, 0xFF5E35B1, 0xFFD81B60, 0xFF6D4C41, 0xFF546E7A];
    final r = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Klasör rengi'),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in cols)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, c),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: Color(c), shape: BoxShape.circle),
                  child: _fcol[f] == c ? const Icon(Icons.check_rounded, color: Colors.white) : null,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Varsayılan')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal')),
        ],
      ),
    );
    if (r == null) return;
    setState(() {
      if (r == 0) {
        _fcol.remove(f);
      } else {
        _fcol[f] = r;
      }
    });
    await _saveColors();
  }

  Future<void> _load() async {
    try {
      final favs = <String>{};"""),
("""      await Directory(oldDir).rename(newDir);
""","""      await Directory(oldDir).rename(newDir);
      if (_fcol.containsKey(f)) {
        _fcol[newRel] = _fcol.remove(f)!;
        await _saveColors();
      }
"""),
("""                    return FolderRow(
                      name: _lastOf(f),""","""                    return FolderRow(
                      color: _fcol[f] == null ? null : Color(_fcol[f]!),
                      name: _lastOf(f),"""),
("""                        } else if (v == 'delete') {
                          _deleteFolder(f);
                        } else {""","""                        } else if (v == 'color') {
                          _pickFolderColor(f);
                        } else if (v == 'delete') {
                          _deleteFolder(f);
                        } else {"""),
])
PYEOF
echo yama tamam
