#!/usr/bin/env bash
set -euo pipefail

# Unified Installer for Lenovo LOQ Linux Power Toolkit
# Usage:
#   ./install.sh          Install Core Fix (dGPU freeze fix + auto-refresh/power sync)
#   ./install.sh --all    Install Core Fix + Integrated 0W mode + Safe GNOME UI Toggle + Intel VA-API

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_ALL=false

for arg in "$@"; do
    case "$arg" in
        --all) INSTALL_ALL=true ;;
        --core) INSTALL_ALL=false ;;
        -h|--help)
            echo "Usage: $0 [--core | --all]"
            echo "  --core   Install dGPU AC-unplug freeze fix + auto-refresh/power-mode service (default)"
            echo "  --all    Install --core + EnvyControl Integrated mode (0W dGPU) + Safe GNOME UI + Intel VA-API"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 1
            ;;
    esac
done

echo "=========================================================="
echo " Lenovo LOQ Linux Power Toolkit Installer"
echo "=========================================================="
echo ""

# 1. Core System-level Fix (Prevents pciehp / D3cold surprise-removal deadlock in Hybrid mode)
echo "[1/4] Installing core udev rules & NVIDIA D3hot runtime PM config..."
sudo cp "$SCRIPT_DIR/udev/80-nvidia-fix-loq.rules" /etc/udev/rules.d/
sudo cp "$SCRIPT_DIR/modprobe/nvidia-runtimepm.conf" /etc/modprobe.d/

echo "[2/4] Applying runtime PCIe settings (D3hot & unbind pciehp)..."
echo 0 | sudo tee /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed >/dev/null 2>&1 || true
echo 0 | sudo tee /sys/bus/pci/devices/0000:00:01.0/d3cold_allowed >/dev/null 2>&1 || true
echo "0000:00:01.0:pcie004" | sudo tee /sys/bus/pci_express/drivers/pciehp/unbind >/dev/null 2>&1 || true

sudo udevadm control --reload-rules
sudo update-initramfs -u

# 2. User-level Auto Refresh Rate & Power Profile Switcher
echo "[3/4] Installing user auto-refresh service..."
mkdir -p "$HOME/.local/bin" "$HOME/.config/systemd/user"
install -m 0755 "$SCRIPT_DIR/bin/auto-refresh.sh" "$HOME/.local/bin/auto-refresh.sh"
cp "$SCRIPT_DIR/systemd/auto-refresh.service" "$HOME/.config/systemd/user/auto-refresh.service"

echo "[4/4] Activating systemd user service..."
systemctl --user daemon-reload
systemctl --user enable --now auto-refresh.service

if [[ "$INSTALL_ALL" == true ]]; then
    echo ""
    echo "--- Installing Optional Battery Pro Max Modules ---"
    bash "$SCRIPT_DIR/scripts/setup-intel-vaapi.sh"
    bash "$SCRIPT_DIR/scripts/setup-battery-promax.sh"
    bash "$SCRIPT_DIR/scripts/setup-gpu-toggle-ui.sh"
fi

echo ""
echo "=========================================================="
echo " Installation completed!"
echo " - Core dGPU surprise-removal fix : ACTIVE"
echo " - Auto 144Hz/Balanced (AC) & 60Hz/Power Saver (Bat): ACTIVE"
if [[ "$INSTALL_ALL" == true ]]; then
    echo " - Battery Pro Max (Integrated 0W + Safe UI + VA-API): INSTALLED"
    echo "   -> Reboot & re-login required to activate Integrated mode & UI."
else
    echo " - Optional modules available in ./scripts/ (or run ./install.sh --all)"
fi
echo "=========================================================="
