#!/usr/bin/env bash
set -euo pipefail

# Uninstaller for Lenovo LOQ Linux Power Toolkit
# Usage:
#   ./uninstall.sh        Remove core fix & auto-refresh service
#   ./uninstall.sh --all  Also reset EnvyControl to hybrid & remove GPU Profile Selector extension

REMOVE_ALL=false
EXT_UUID="GPU_profile_selector@lorenzo9904.gmail.com"

for arg in "$@"; do
    case "$arg" in
        --all) REMOVE_ALL=true ;;
        -h|--help)
            echo "Usage: $0 [--all]"
            echo "  (default)  Remove udev/modprobe core fix and auto-refresh service"
            echo "  --all      Also uninstall GPU Profile Selector extension & switch EnvyControl back to hybrid"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

echo "=========================================================="
echo " Lenovo LOQ Linux Power Toolkit Uninstaller"
echo "=========================================================="
echo ""

echo "[1/3] Removing user auto-refresh service..."
systemctl --user stop auto-refresh.service 2>/dev/null || true
systemctl --user disable auto-refresh.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/auto-refresh.service"
rm -f "$HOME/.local/bin/auto-refresh.sh"
systemctl --user daemon-reload

echo "[2/3] Removing core udev and modprobe configurations..."
sudo rm -f /etc/udev/rules.d/80-nvidia-fix-loq.rules
sudo rm -f /etc/modprobe.d/nvidia-runtimepm.conf
sudo udevadm control --reload-rules

if [[ "$REMOVE_ALL" == true ]]; then
    echo "[+] Removing GPU Profile Selector GNOME extension..."
    gnome-extensions disable "$EXT_UUID" 2>/dev/null || true
    gnome-extensions uninstall "$EXT_UUID" 2>/dev/null || rm -rf "$HOME/.local/share/gnome-shell/extensions/$EXT_UUID"

    if command -v envycontrol &>/dev/null; then
        echo "[+] Resetting EnvyControl back to hybrid..."
        sudo envycontrol -s hybrid || true
    fi
    sudo rm -f /usr/bin/envycontrol /usr/local/bin/envycontrol
fi

echo "[3/3] Updating initramfs..."
sudo update-initramfs -u

echo ""
echo "=========================================================="
echo " Uninstallation completed. Reboot to apply all changes."
echo "=========================================================="
