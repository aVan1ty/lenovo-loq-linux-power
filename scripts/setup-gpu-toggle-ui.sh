#!/usr/bin/env bash
# Safe GPU Profile Selector GNOME Extension Installer (v27):
# - Installs GPU_profile_selector@lorenzo9904.gmail.com
# - Strips the risky 'Nvidia' Xorg-only menu option (leaves only Integrated & Hybrid)
# - Forces rtd3=false so switching to Hybrid does not restore D3cold (0x02)

set -euo pipefail

EXT_UUID="GPU_profile_selector@lorenzo9904.gmail.com"
EXT_DIR="$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"
EXT_ZIP_URL="https://github.com/LorenzoMorelli/GPU_profile_selector/releases/download/v27/GPU_profile_selector%40lorenzo9904.gmail.com.zip"

check_gnome_support() {
    if ! command -v gnome-shell &>/dev/null || ! command -v gnome-extensions &>/dev/null; then
        echo "Error: GNOME Shell tools not found." >&2
        exit 1
    fi

    local shell_ver major_ver
    shell_ver=$(gnome-shell --version | awk '{print $3}')
    major_ver="${shell_ver%%.*}"
    echo "[*] Detected GNOME Shell $shell_ver"
    if (( major_ver < 45 || major_ver > 51 )); then
        echo "Warning: GPU_profile_selector v27 officially lists GNOME 45-51." >&2
    fi
}

install_extension() {
    echo "[1/4] Downloading & installing $EXT_UUID..."
    local tmp_zip
    tmp_zip=$(mktemp /tmp/gpu_selector.XXXXXX.zip)
    trap 'rm -f "${tmp_zip:-}"' RETURN

    python3 - "$EXT_ZIP_URL" "$tmp_zip" << 'PYEOF'
import sys, urllib.request
url, dst = sys.argv[1], sys.argv[2]
req = urllib.request.Request(url, headers={"User-Agent": "lenovo-loq-linux-power"})
with urllib.request.urlopen(req, timeout=20) as resp, open(dst, "wb") as out:
    out.write(resp.read())
PYEOF

    gnome-extensions install --force "$tmp_zip"
}

patch_remove_nvidia_option() {
    echo "[2/4] Removing risky Xorg-only 'Nvidia' mode from extension UI..."
    python3 - "$EXT_DIR" << 'PYEOF'
import os, sys

ext_dir = sys.argv[1]

def replace_exact(rel_path, replacements):
    path = os.path.join(ext_dir, rel_path)
    with open(path, "r", encoding="utf-8") as f:
        src = f.read()
    for target, repl in replacements:
        if target in src:
            src = src.replace(target, repl, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(src)

replace_exact("ui/QuickSettingsView.js", [(
"""        this._itemsSection.addAction('Nvidia'+ (this.activeProfile === 'nvidia' ? ' (Active)' : ''), () => {
            if (this.chosenProfile !== 'nvidia' && !this.doNotSwitch) {
                this.doNotSwitch = true;
                super.subtitle = 'Switching...';
                this.menu.setHeader('power-profile-performance-symbolic', super.title, 'Switching to Nvidia mode...');
                Utility.switchNvidia(this._all_settings, this._onSwitchComplete.bind(this));
            }
        });
""",
""
)])

replace_exact("ui/TopBarView.js", [
    ("const ICON_NVIDIA_FILE_NAME = '/img/nvidia_icon_plain.svg';\n", ""),
    (
"""        this.nvidia_menu_item = new PopupMenu.PopupMenuItem('Nvidia');
        this.nvidia_menu_item_id = this.nvidia_menu_item.connect('activate', () => {
            Utility.switchNvidia(this._all_settings, () => this._updateTopBarIcon());
        });

""",
""
    ),
    ("        this.menu.addMenuItem(this.nvidia_menu_item);\n", ""),
    ("            [Utility.GPU_PROFILE_NVIDIA]: { icon: ICON_NVIDIA_FILE_NAME, menuItem: this.nvidia_menu_item },\n", ""),
    (
"""        if (this.nvidia_menu_item_id) {
            this.nvidia_menu_item.disconnect(this.nvidia_menu_item_id);
            this.nvidia_menu_item_id = 0;
        }
        this.nvidia_menu_item.destroy();
        this.nvidia_menu_item = null;

""",
""
    ),
])
PYEOF

    if command -v gjs &>/dev/null; then
        for js_file in "$EXT_DIR"/ui/*.js; do
            local err
            err=$(gjs -m "$js_file" 2>&1 || true)
            if echo "$err" | grep -q "SyntaxError"; then
                echo "Error: JS syntax error detected in $js_file:" >&2
                echo "$err" >&2
                exit 1
            fi
        done
    fi
}

configure_safe_dconf() {
    echo "[3/4] Setting rtd3=false so Hybrid mode preserves D3hot fix..."
    gsettings --schemadir "$EXT_DIR/schemas" set org.gnome.shell.extensions.GPU_profile_selector rtd3 false

    echo "[4/4] Registering extension in GNOME enabled-extensions..."
    local current_list updated_list
    current_list=$(gsettings get org.gnome.shell enabled-extensions)
    updated_list=$(python3 - "$current_list" "$EXT_UUID" << 'PYEOF'
import ast, sys
cur = ast.literal_eval(sys.argv[1])
uuid = sys.argv[2]
if uuid not in cur:
    cur.append(uuid)
print(repr(cur))
PYEOF
)
    gsettings set org.gnome.shell enabled-extensions "$updated_list"
    gnome-extensions enable "$EXT_UUID" 2>/dev/null || true
}

main() {
    check_gnome_support
    install_extension
    patch_remove_nvidia_option
    configure_safe_dconf

    if [[ ! -x /usr/bin/envycontrol ]]; then
        echo ""
        echo "Note: /usr/bin/envycontrol not found. Run setup-battery-promax.sh or:"
        echo "  sudo ln -sf /usr/local/bin/envycontrol /usr/bin/envycontrol"
    fi

    echo ""
    echo "Done! Log out and log back in (or reboot) on Wayland so GNOME Shell loads the extension."
}

main "$@"
