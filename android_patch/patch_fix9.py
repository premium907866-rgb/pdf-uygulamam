import os
import sys

p = os.path.join(sys.argv[1], 'postit.dart')
try:
    s = open(p, encoding='utf-8').read()
except Exception as e:
    print('postit tasi: dosya yok', e)
    sys.exit(0)

MENU = """            ListTile(
              leading: const Icon(Icons.arrow_downward_rounded, color: Colors.white),
              title: const Text('Sonraki sayfaya taşı', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                if (n.page < PostItHub.total) {
                  n.page += 1;
                  n.fy = 0.1;
                  c.changed();
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.arrow_upward_rounded, color: Colors.white),
              title: const Text('Önceki sayfaya taşı', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                if (n.page > 1) {
                  n.page -= 1;
                  n.fy = 0.1;
                  c.changed();
                }
              },
            ),
"""
pairs = [
    ('  static bool busy = false;\n', '  static bool busy = false;\n  static int total = 99999;\n'),
    ('  Widget build(BuildContext context) {\n    return AnimatedBuilder(\n      animation: controller,',
     '  Widget build(BuildContext context) {\n    PostItHub.total = total;\n    return AnimatedBuilder(\n      animation: controller,'),
    ('            ListTile(\n              leading: const Icon(Icons.copy, color: Colors.white),', MENU + '            ListTile(\n              leading: const Icon(Icons.copy, color: Colors.white),'),
]
for a, b in pairs:
    if s.count(a) != 1:
        print('postit tasi: isaret yok ->', a[:60].replace('\n', ' '), s.count(a))
        sys.exit(0)
for a, b in pairs:
    s = s.replace(a, b, 1)
open(p, 'w', encoding='utf-8').write(s)
print('postit tasi: tamam')
