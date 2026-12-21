import sys
s = open(sys.argv[1], encoding='utf-8').read()
n = open(sys.argv[3], encoding='utf-8').read()
a = "  void _docMenu() {\n"
b = "  Widget _pageSub(BuildContext context) {"
if s.count(a) != 1 or s.count(b) != 1:
    print('BULUNAMADI')
    sys.exit(0)
i = s.index(a)
j = s.index(b)
if j < i:
    print('BULUNAMADI sira')
    sys.exit(0)
open(sys.argv[2], 'w', encoding='utf-8').write(s[:i] + n + s[j:])
print('OK')
