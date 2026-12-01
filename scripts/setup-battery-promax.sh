#!/usr/bin/env bash
# Battery Pro Max Setup: Install EnvyControl (works on Python 3.14+),
# add /usr/bin/envycontrol symlink for pkexec, and disable the NVIDIA dGPU on Linux.

set -euo pipefail

ENVYCONTROL_URL="https://raw.githubusercontent.com/bayasdev/envycontrol/v3.5.2/envycontrol.py"
INSTALL_TARGET="/usr/local/bin/envycontrol"
PKEXEC_SYMLINK="/usr/bin/envycontrol"

install_envycontrol() {
    if [[ -x "$INSTALL_TARGET" ]]; then
        echo "[*] EnvyControl already present at $INSTALL_TARGET"
        return 0
    fi

    echo "[1/3] Downloading EnvyControl v3.5.2 via Python stdlib (no pip/curl needed)..."
    local tmp_script
    tmp_script=$(mktemp /tmp/envycontrol.XXXXXX)
    trap 'rm -f "${tmp_script:-}"' RETURN

    python3 - "$ENVYCONTROL_URL" "$tmp_script" << 'PYEOF'
import sys, urllib.request
url, dst = sys.argv[1], sys.argv[2]
req = urllib.request.Request(url, headers={"User-Agent": "lenovo-loq-linux-power"})
with urllib.request.urlopen(req, timeout=20) as resp, open(dst, "wb") as out:
    out.write(resp.read())
PYEOF

    chmod +x "$tmp_script"
    # Sanity check before moving to system directory.
    python3 -m py_compile "$tmp_script"
    sudo install -m 0755 "$tmp_script" "$INSTALL_TARGET"
}

ensure_pkexec_symlink() {
    # pkexec restricts PATH to /usr/sbin:/usr/bin:/sbin:/bin and excludes /usr/local/bin.
    echo "[2/3] Linking $PKEXEC_SYMLINK -> $INSTALL_TARGET for GUI pkexec support..."
    sudo ln -sf "$INSTALL_TARGET" "$PKEXEC_SYMLINK"
}

switch_to_integrated() {
    echo "[3/3] Switching Linux GPU profile to 'integrated' (0W dGPU)..."
    sudo "$INSTALL_TARGET" -s integrated
}

main() {
    install_envycontrol
    ensure_pkexec_symlink
    switch_to_integrated

    echo ""
    echo "Done! Reboot Linux to apply integrated-only mode (Windows gaming stays untouched)."
}

main "$@"
