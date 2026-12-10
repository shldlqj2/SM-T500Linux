#!/bin/sh
# Reproducibly patch and build wvkbd with Korean 2-beolsik (두벌식) layout + fcitx5 IME sync
# Installs to /usr/local/bin/wvkbd-gta4l without touching Debian's /usr/bin/wvkbd-mobintl.
set -eu

SRC_DIR="${1:-/tmp/wvkbd-src}"
if [ ! -d "$SRC_DIR" ]; then
    git clone --depth 1 https://github.com/jjsullivan5196/wvkbd.git "$SRC_DIR"
fi

python3 - "$SRC_DIR" <<'PYEOF'
import pathlib, sys

src = pathlib.Path(sys.argv[1])

# 1. Patch config.mobintl.h
cfg_p = src / "config.mobintl.h"
cfg = cfg_p.read_text(encoding="utf-8")
cfg = cfg.replace('#define DEFAULT_FONT "Sans 14"', '#define DEFAULT_FONT "Noto Sans CJK KR 18"')
if "LandscapeHangul" not in cfg:
    cfg = cfg.replace(
        "  Landscape, // First layout is the default layout on startup\n  LandscapeSpecial,",
        "  Landscape, // First layout is the default layout on startup\n  LandscapeHangul,\n  LandscapeSpecial,",
    )
cfg_p.write_text(cfg, encoding="utf-8")

# 2. Patch layout.mobintl.h
lay_p = src / "layout.mobintl.h"
lay = lay_p.read_text(encoding="utf-8")

if "LandscapeHangul," not in lay:
    lay = lay.replace(
        "\tLandscape,\n\tLandscapeSpecial,",
        "\tLandscape,\n\tLandscapeHangul,\n\tLandscapeSpecial,",
        1,
    )
if "keys_landscape_hangul[]" not in lay:
    lay = lay.replace(
        "keys_landscape[], keys_landscape_special[],",
        "keys_landscape[], keys_landscape_hangul[], keys_landscape_special[],",
        1,
    )
if "[LandscapeHangul]" not in lay:
    lay = lay.replace(
        '  [Landscape] = {keys_landscape, "latin", "landscape", true},\n',
        '  [Landscape] = {keys_landscape, "latin", "landscape", true},\n'
        '  [LandscapeHangul] = {keys_landscape_hangul, "latin", "landscapehangul", true},\n',
        1,
    )

old_bottom = '''  {"⌨͕", "⌨͔", 1.0, NextLayer, .scheme = 1},
  {"Cmp", "Cmp", 1.0, Compose, .scheme = 1},
  {"Ctr", "Ctr", 1.0, Mod, Ctrl, .scheme = 1},
  {",", "'", 1.0, Code, KEY_COMMA, &layouts[ComposeMath]},
  {"", "Tab", 5.0, Code, KEY_SPACE},'''

new_bottom = '''  {"123", "123", 1.0, Layout, .layout = &layouts[LandscapeSpecial], .scheme = 1},
  {"한/영", "한/영", 1.2, Layout, .layout = &layouts[LandscapeHangul], .scheme = 1},
  {"Ctr", "Ctr", 1.0, Mod, Ctrl, .scheme = 1},
  {",", "'", 1.0, Code, KEY_COMMA, &layouts[ComposeMath]},
  {"English", "Tab", 4.8, Code, KEY_SPACE},'''

if old_bottom in lay:
    lay = lay.replace(old_bottom, new_bottom, 1)

hangul_def = '''static struct key keys_landscape_hangul[] = {
  {"Esc", "Esc", 1.0, Code, KEY_ESC, .scheme = 1},
  {"", "", 0.5, Pad, .scheme = 1},
  {"ㅂ", "ㅃ", 1.0, Code, KEY_Q},
  {"ㅈ", "ㅉ", 1.0, Code, KEY_W},
  {"ㄷ", "ㄸ", 1.0, Code, KEY_E},
  {"ㄱ", "ㄲ", 1.0, Code, KEY_R},
  {"ㅅ", "ㅆ", 1.0, Code, KEY_T},
  {"ㅛ", "ㅛ", 1.0, Code, KEY_Y},
  {"ㅕ", "ㅕ", 1.0, Code, KEY_U},
  {"ㅑ", "ㅑ", 1.0, Code, KEY_I},
  {"ㅐ", "ㅒ", 1.0, Code, KEY_O},
  {"ㅔ", "ㅖ", 1.0, Code, KEY_P},
  {"", "", 0.5, Pad, .scheme = 1},
  {"Tab", "Ins", 1.0, Code, KEY_TAB, .shift_code = KEY_INSERT, .scheme = 1},
  {"", "", 0.0, EndRow},

  {"↑", "↑", 0.75, Code, KEY_UP, .scheme = 1},
  {"↓", "↓", 0.75, Code, KEY_DOWN, .scheme = 1},
  {"", "", 0.5, Pad, .scheme = 1},
  {"ㅁ", "ㅁ", 1.0, Code, KEY_A},
  {"ㄴ", "ㄴ", 1.0, Code, KEY_S},
  {"ㅇ", "ㅇ", 1.0, Code, KEY_D},
  {"ㄹ", "ㄹ", 1.0, Code, KEY_F},
  {"ㅎ", "ㅎ", 1.0, Code, KEY_G},
  {"ㅗ", "ㅗ", 1.0, Code, KEY_H},
  {"ㅓ", "ㅓ", 1.0, Code, KEY_J},
  {"ㅏ", "ㅏ", 1.0, Code, KEY_K},
  {"ㅣ", "ㅣ", 1.0, Code, KEY_L},
  {"'", "\\"", 1.0, Code, KEY_APOSTROPHE},
  {"/", "?", 1.0, Code, KEY_SLASH},
  {"", "", 0.0, EndRow},

  {"←", "←", 0.75, Code, KEY_LEFT, .scheme = 1},
  {"→", "→", 0.75, Code, KEY_RIGHT, .scheme = 1},
  {"⇧", "⇫", 1.5, Mod, Shift, .scheme = 1},
  {"ㅋ", "ㅋ", 1.0, Code, KEY_Z},
  {"ㅌ", "ㅌ", 1.0, Code, KEY_X},
  {"ㅊ", "ㅊ", 1.0, Code, KEY_C},
  {"ㅍ", "ㅍ", 1.0, Code, KEY_V},
  {"ㅠ", "ㅠ", 1.0, Code, KEY_B},
  {"ㅜ", "ㅜ", 1.0, Code, KEY_N},
  {"ㅡ", "ㅡ", 1.0, Code, KEY_M},
  {"", "", 0.5, Pad, .scheme = 1},
  {"-", "_", 1.0, Code, KEY_MINUS},
  {"⌫", "⌫", 1.5, Code, KEY_BACKSPACE, .scheme = 1},
  {"", "", 0.0, EndRow},

  {"123", "123", 1.0, Layout, .layout = &layouts[LandscapeSpecial], .scheme = 1},
  {"한/영", "한/영", 1.2, Layout, .layout = &layouts[Landscape], .scheme = 1},
  {"Ctr", "Ctr", 1.0, Mod, Ctrl, .scheme = 1},
  {",", "'", 1.0, Code, KEY_COMMA},
  {"한글", "Tab", 4.8, Code, KEY_SPACE},
  {".", "?", 1.0, Code, KEY_DOT},
  {"Enter", "Enter", 2.0, Code, KEY_ENTER, .scheme = 1},

  {"", "", 0.0, Last},
};

'''

if "static struct key keys_landscape_hangul[]" not in lay:
    anchor = "static struct key keys_landscape_special[]"
    assert anchor in lay, "anchor keys_landscape_special not found"
    lay = lay.replace(anchor, hangul_def + anchor, 1)

lay_p.write_text(lay, encoding="utf-8")

# 3. Patch keyboard.c to sync fcitx5 IME state on layout switch
kbd_p = src / "keyboard.c"
kbd = kbd_p.read_text(encoding="utf-8")

if "sync_gta4l_ime" not in kbd:
    helper = '''#include <sys/wait.h>
#include <unistd.h>

static void
sync_gta4l_ime(const char *mode)
{
    pid_t pid = fork();
    if (pid == 0) {
        pid_t child = fork();
        if (child == 0) {
            execlp("gta4l-ime", "gta4l-ime", mode, (char *)NULL);
            _exit(127);
        }
        _exit(0);
    } else if (pid > 0) {
        waitpid(pid, NULL, 0);
    }
}

void
kbd_switch_layout'''
    kbd = kbd.replace("void\nkbd_switch_layout", helper, 1)

    sync_hook = '''    if (kb->layout && kb->layout->name) {
        if (strcmp(kb->layout->name, "landscapehangul") == 0) {
            sync_gta4l_ime("set-ko");
        } else if (strcmp(kb->layout->name, "landscape") == 0 ||
                   strcmp(kb->layout->name, "landscapespecial") == 0 ||
                   strcmp(kb->layout->name, "full") == 0 ||
                   strcmp(kb->layout->name, "special") == 0) {
            sync_gta4l_ime("set-en");
        }
    }
    kbd_draw_layout(kb);'''
    assert "    kbd_draw_layout(kb);" in kbd, "kbd_draw_layout anchor not found"
    kbd = kbd.replace("    kbd_draw_layout(kb);", sync_hook, 1)

kbd_p.write_text(kbd, encoding="utf-8")

# 4. Patch main.c to negotiate wl_compositor version <= 6 (labwc 0.8.3 / wlroots 0.18 exposes v5)
main_p = src / "main.c"
main_c = main_p.read_text(encoding="utf-8")
main_c = main_c.replace(
    "wl_registry_bind(registry, name, &wl_compositor_interface, 6);",
    "wl_registry_bind(registry, name, &wl_compositor_interface, version < 6 ? version : 6);",
)
main_p.write_text(main_c, encoding="utf-8")
print("PATCHED_WVKBD_OK")
PYEOF

cd "$SRC_DIR"
make -j"$(nproc)" LAYOUT=mobintl wvkbd-mobintl
install -Dm755 "$SRC_DIR/wvkbd-mobintl" /usr/local/bin/wvkbd-gta4l
echo "=== BUILT WVKBD-GTA4L ==="
ls -lh /usr/local/bin/wvkbd-gta4l
/usr/local/bin/wvkbd-gta4l --list-layers | grep -iE 'landscape|hangul'
