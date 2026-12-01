#!/usr/bin/env bash
# Read-only health, power, VA-API, and dual-boot diagnostic script.

set -u

echo "=== 1. BATTERY & POWER RATE ==="
if command -v upower &>/dev/null; then
    BAT=$(upower -e | grep -m1 BAT || true)
    if [[ -n "$BAT" ]]; then
        upower -i "$BAT" | grep -E "state|percentage|energy-rate|time to empty|capacity" || true
    fi
fi

echo ""
echo "=== 2. GPU MODE & PCI BUS ==="
if command -v envycontrol &>/dev/null; then
    echo "EnvyControl mode : $(envycontrol -q 2>/dev/null || echo unknown)"
else
    echo "EnvyControl      : not installed"
fi
lspci -nn | grep -iE "vga|3d|display|nvidia" || true
nvidia_mods=$(lsmod | grep -oE '^(nvidia|nvidia_drm|nvidia_modeset|nvidia_uvm|nouveau)\b' | tr '\n' ' ' || true)
echo "NVIDIA modules   : ${nvidia_mods:-none (clean)}"
if [[ -e /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed ]]; then
    echo "dGPU d3cold_allowed : $(cat /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed 2>/dev/null || true)"
    echo "dGPU runtime_status : $(cat /sys/bus/pci/devices/0000:01:00.0/power/runtime_status 2>/dev/null || true)"
fi
echo "pciehp dGPU bound   : $(ls /sys/bus/pci_express/drivers/pciehp/*0000:00:01.0* 2>/dev/null || echo 'no (safe)')"

echo ""
echo "=== 3. AUTO-REFRESH & POWER PROFILE ==="
echo "Service active   : $(systemctl --user is-active auto-refresh.service 2>/dev/null || echo inactive)"
echo "Service enabled  : $(systemctl --user is-enabled auto-refresh.service 2>/dev/null || echo disabled)"
echo "Power profile    : $(powerprofilesctl get 2>/dev/null || echo unknown)"
if command -v gdctl &>/dev/null; then
    gdctl show 2>/dev/null | grep -E "Current mode|1920x1080|2560x1440" || true
fi

echo ""
echo "=== 4. GNOME GPU PROFILE SELECTOR ==="
if command -v gnome-extensions &>/dev/null; then
    gnome-extensions info GPU_profile_selector@lorenzo9904.gmail.com 2>/dev/null | grep -E "Name|Version|Enabled|State" || echo "Not active/installed"
fi
if command -v dconf &>/dev/null; then
    echo "dconf rtd3       : $(dconf read /org/gnome/shell/extensions/GPU_profile_selector/rtd3 2>/dev/null || echo unset)"
fi

echo ""
echo "=== 5. INTEL VA-API & AUDIO POWER SAVE ==="
ls -lh /usr/lib/x86_64-linux-gnu/dri/iHD_drv_video.so 2>/dev/null || echo "iHD_drv_video.so: NOT INSTALLED"
echo "snd_hda_intel power_save            : $(cat /sys/module/snd_hda_intel/parameters/power_save 2>/dev/null || echo n/a)"
echo "snd_hda_intel power_save_controller : $(cat /sys/module/snd_hda_intel/parameters/power_save_controller 2>/dev/null || echo n/a)"

echo ""
echo "=== 6. DUAL-BOOT & RECENT NVRM KERNEL LOGS ==="
grep -E "^GRUB_DEFAULT|^GRUB_CMDLINE_LINUX_DEFAULT" /etc/default/grub 2>/dev/null || true
timedatectl 2>/dev/null | grep -E "Time zone|RTC in local TZ" || true
echo "NVRM removal errors this boot:"
nvrm_errs=$(journalctl -k -b 0 2>/dev/null | grep -iE "removing device|non-zero usage count" | tail -n 5 || true)
echo "${nvrm_errs:-None}"
