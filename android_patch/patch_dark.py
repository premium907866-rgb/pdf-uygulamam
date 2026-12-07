#!/usr/bin/env python3
# Tam koyu tema yamasi. Kullanim: python3 patch_dark.py <lib_klasoru>
# Her dosya hepsi-ya-hic: beklenen sayi tutmazsa o dosyaya dokunulmaz.
import os
import sys

STATS = {"files": 0, "edits": 0, "skipped": 0, "missing": 0}


def edit(path, edits, label):
    if not os.path.isfile(path):
        print(f"[{label}] dosya yok: {path}")
        STATS["missing"] += 1
        return False
    with open(path, encoding="utf-8") as f:
        src = f.read()
    cur = src
    for old, new, n in edits:
        c = cur.count(old)
        if c != n:
            print(f"[{label}] ATLANDI (beklenen {n}, bulunan {c}): {old[:70]!r}")
            STATS["skipped"] += 1
            return False
        cur = cur.replace(old, new)
    if cur != src:
        with open(path, "w", encoding="utf-8") as f:
            f.write(cur)
    STATS["files"] += 1
    STATS["edits"] += len(edits)
    print(f"[{label}] tamam ({len(edits)} edit)")
    return True


def plan(lib):
    p = lambda n: os.path.join(lib, n)
    return [
        (p("app_main.dart"), "app_main", [
            ("theme: AppTheme.data(Brightness.light),", "theme: AppTheme.data(Brightness.dark),", 1),
            ("themeMode: ThemeMode.light,", "themeMode: ThemeMode.dark,", 1),
            ("color: on ? const Color(0x24FFFFFF) : Colors.transparent,",
             "color: on ? AppTheme.accent(context) : Colors.transparent,", 1),
            ("color: AppTheme.ink,",
             "color: AppTheme.card(context),\n            border: Border.all(color: AppTheme.line(context)),", 1),
            ("value: SystemUiOverlayStyle.dark,", "value: SystemUiOverlayStyle.light,", 1),
        ]),
        (p("ui_kit.dart"), "ui_kit", [
            ("border: Border.all(color: dark ? AppTheme.line(context) : Colors.white, width: 1.2),",
             "border: Border.all(color: AppTheme.line(context), width: 1.2),", 1),
        ]),
        (p("home_hero.dart"), "home_hero", [
            ("color: Color(0xFFE9EBEF),", "color: Color(0xFF16181F),", 1),
            ("'Dosyalar', const Color(0xFFE7E9ED), const Color(0xFF0B0C10)",
             "'Dosyalar', const Color(0xFF16181F), const Color(0xFF2F7BFF)", 1),
            ("'Favoriler', const Color(0xFFE7E9ED), const Color(0xFF2A2D36)",
             "'Favoriler', const Color(0xFF16181F), const Color(0xFF2F7BFF)", 1),
            ("'Geçmiş', const Color(0xFFE7E9ED), const Color(0xFF2A2D36)",
             "'Geçmiş', const Color(0xFF16181F), const Color(0xFF2F7BFF)", 1),
            ("'İndirilenler', const Color(0xFFE7E9ED), const Color(0xFF2A2D36)",
             "'İndirilenler', const Color(0xFF16181F), const Color(0xFF2F7BFF)", 1),
            ("color: const Color(0xFFFFFFFF),", "color: const Color(0xFF16181F),", 1),
            ("backgroundColor: Colors.white,", "backgroundColor: const Color(0xFF262A33),", 1),
            ("valueColor: const AlwaysStoppedAnimation(Color(0xFF0B0C10)),",
             "valueColor: const AlwaysStoppedAnimation(Color(0xFF2F7BFF)),", 1),
        ]),
        (p("settings_page.dart"), "settings_page", [
            ("_SRow(Icons.light_mode_outlined, 'Görünüm', () => _info('Görünüm', 'Uygulama açık temayla çalışır.'), value: 'Açık'),",
             "_SRow(Icons.dark_mode_outlined, 'Görünüm', () => _info('Görünüm', 'Uygulama koyu temayla çalışır.'), value: 'Koyu'),", 1),
            ("color: const Color(0xFF2A2D36)),", "color: const Color(0xFFF5B301)),", 1),
            ("fillColor: const Color(0xFFE9EBEF),", "fillColor: const Color(0xFF16181F),", 1),
            ("decoration: const BoxDecoration(color: Color(0xFFE7E9ED), shape: BoxShape.circle),",
             "decoration: const BoxDecoration(color: Color(0xFF1B2740), shape: BoxShape.circle),", 1),
            ("size: 36, color: Color(0xFF0B0C10)),", "size: 36, color: Color(0xFF2F7BFF)),", 1),
            ("color: const Color(0xFFFFE9EA), borderRadius", "color: const Color(0xFF2A1518), borderRadius", 1),
        ]),
        (p("tools_hub.dart"), "tools_hub", [
            ("fillColor: const Color(0xFFE9EBEF),", "fillColor: const Color(0xFF16181F),", 1),
        ]),
        (p("create_hub.dart"), "create_hub", [
            ("backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF16181F) : const Color(0xFFF7F3FF),",
             "backgroundColor: const Color(0xFF16181F),", 1),
        ]),
        (p("files_screen.dart"), "files_screen", [
            ("const Color _blue = Color(0xFF0B0C10);", "const Color _blue = Color(0xFF2F7BFF);", 1),
            ("Color bg = const Color(0xFFECEEF5);", "Color bg = const Color(0xFF262A33);", 1),
            ("bg = const Color(0xFFFFEBEC);", "bg = const Color(0xFF2A1518);", 1),
            ("bg = const Color(0xFFE7E9ED);", "bg = const Color(0xFF1B2740);", 1),
            ("bg = const Color(0xFFE3F4EA);", "bg = const Color(0xFF10261A);", 1),
            ("color: Colors.white,", "color: AppTheme.card(context),", 2),
            ("boxShadow: const [AppTheme.shadow],", "border: Border.all(color: AppTheme.line(context)),", 2),
            ("decoration: BoxDecoration(color: const Color(0xFFE7E9ED), borderRadius: BorderRadius.circular(18)),",
             "decoration: BoxDecoration(color: const Color(0xFF1B2740), borderRadius: BorderRadius.circular(18)),", 1),
            ("color: const Color(0xFFE7E9ED),", "color: const Color(0xFF1B2740),", 1),
            ("color: on ? const Color(0xFFE7E9ED) : null,", "color: on ? const Color(0xFF1B2740) : null,", 1),
            ("color: on ? _blue : Colors.black38", "color: on ? _blue : AppTheme.sub(context)", 1),
            ("const chipBg = Color(0xFFE9EBEF);", "const chipBg = Color(0xFF16181F);", 1),
        ]),
        (p("home_page.dart"), "home_page", [
            ("backgroundColor: Colors.red.shade50,", "backgroundColor: const Color(0xFF2A1518),", 1),
        ]),
        (p("pdf_pen_toolbar.dart"), "pdf_pen_toolbar", [
            ("static const Color _purple = Color(0xFF16181F);", "static const Color _purple = Color(0xFF2F7BFF);", 1),
            ("static const Color _lilac = Color(0xFFE2E4E9);", "static const Color _lilac = Color(0xFF1B2740);", 1),
            ("Color(0xFF16181F)", "Color(0xFFF2F4F8)", 1),
            ("Color(0xFF25232D)", "Color(0xFFF2F4F8)", 5),
            ("Color(0xFF3A3A44)", "Color(0xFFC3C8D2)", 1),
            ("color: const Color(0xFFF6F7F9),", "color: const Color(0xFF16181F),", 1),
            ("color: const Color(0xFFF9FAFB),", "color: const Color(0xFF16181F),", 1),
            ("Color(0xFFEBEDF1)", "Color(0xFF262A33)", 3),
            ("..color = Colors.black87", "..color = const Color(0xFFF2F4F8)", 1),
            ("final c = enabled ? _ink : Colors.black26;", "final c = enabled ? _ink : const Color(0xFF4A505C);", 1),
            ("color: Colors.black.withValues(alpha: .13),", "color: const Color(0xFF262A33),", 1),
            ("Colors.black12", "const Color(0xFF262A33)", 3),
        ]),
        (p("sticky_note.dart"), "sticky_note", [
            ("const Color(0xFF6D4AFF) : Colors.black12,", "const Color(0xFF2F7BFF) : Colors.white24,", 1),
        ]),
    ]


def main():
    if len(sys.argv) != 2:
        print("kullanim: python3 patch_dark.py <lib_klasoru>")
        sys.exit(2)
    lib = sys.argv[1]
    for path, label, edits in plan(lib):
        edit(path, edits, label)
    print(f"\nOZET: {STATS['files']} dosya, {STATS['edits']} edit, "
          f"{STATS['skipped']} atlanan dosya, {STATS['missing']} eksik dosya")


if __name__ == "__main__":
    main()
