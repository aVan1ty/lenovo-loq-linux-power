# Lenovo LOQ Linux Power & Hybrid GPU Toolkit

Kernel power-management configuration, automatic refresh-rate/power-profile daemon, and dual-boot battery optimization toolkit for **Lenovo LOQ / Legion laptops** running Ubuntu / Linux under Wayland and X11.

## The Problem

On hybrid-graphics Lenovo LOQ laptops running Linux (Intel integrated graphics paired with an NVIDIA discrete GPU), unplugging the AC charger can cause the system to hang indefinitely on shutdown or reboot. Additionally, keeping the dGPU partially awake (`P8` idle) and decoding browser video in software drains battery rapidly on the go.

### Root Cause of the Shutdown Hang

1. When switching to battery, the Lenovo Embedded Controller (EC) changes power states aggressively, causing a momentary PCIe link drop while the discrete GPU sleeps in `D3cold` (full chip power cutoff).
2. Because `pciehp` (PCIe hotplug) binds to the internal dGPU root port (`0000:00:01.0:pcie004`), the kernel treats the glitch as a physical device unplug (Surprise Removal).
3. The kernel attempts to unbind the NVIDIA driver (`nv_pci_remove()`), while Wayland, browsers, or desktop apps still hold open descriptors on `/dev/nvidia*` (`usage_count > 0`):
   ```text
   [drm] [nvidia-drm] [GPU ID 0x00000100] Removing device
   [drm] [nvidia-drm] [GPU ID 0x00000100] Unloading driver
   NVRM: Attempting to remove device 0000:01:00.0 with non-zero usage count!
   ```
4. The kernel enters an unrecoverable D-state deadlock, and `systemd-shutdown` stalls waiting for the PCI device to release.

## What This Toolkit Provides

### Core Modules (`./install.sh`)

1. **Prevent dGPU surprise removal (`udev/80-nvidia-fix-loq.rules` & `modprobe/nvidia-runtimepm.conf`)**
   - Unbinds `pciehp` from the internal dGPU root port (`0000:00:01.0:pcie004`), since the GPU is soldered to the motherboard and never hot-plugged.
   - Disables `D3cold` (`d3cold_allowed=0`) and configures `NVreg_DynamicPowerManagement=0x01` so the GPU rests in `D3hot`, saving power while keeping the PCIe link and config space alive.
2. **Switch refresh rate and power profile automatically (`bin/auto-refresh.sh` & `systemd/auto-refresh.service`)**
   - Monitors `/sys/class/power_supply/ACAD/online` via `upower --monitor`.
   - On AC power (`online=1`), sets `eDP-1` to `144Hz` (`gdctl` on Wayland, `xrandr` on X11) and sets `powerprofilesctl` to `balanced`.
   - On battery (`online=0`), switches `eDP-1` to `60Hz` and sets `powerprofilesctl` to `power-saver`.

### Optional Dual-Boot "Battery Pro Max" Modules (`./install.sh --all` or `./scripts/`)

3. **0W Integrated-Only GPU Mode (`scripts/setup-battery-promax.sh`)**
   - Ideal if you game on Windows and want maximum battery life on Linux.
   - Installs EnvyControl `v3.5.2` cleanly using Python 3 stdlib (working around `pip` distribution failures on Python 3.14), creates a `/usr/bin/envycontrol` symlink for `pkexec`, and switches Linux to `integrated` (`0W` dGPU draw) without affecting Windows.
4. **Safe Quick Settings GPU Toggle (`scripts/setup-gpu-toggle-ui.sh`)**
   - Installs GNOME Shell extension `GPU_profile_selector` (`v27`, supporting GNOME 45–51).
   - Forces `rtd3=false` in `dconf` so switching back to `Hybrid` (e.g., for HDMI output) never overwrites `D3hot` (`0x01`) with `D3cold` (`0x02`).
   - Strips the risky Xorg-only `Nvidia` menu option from `QuickSettingsView.js` and `TopBarView.js`, leaving only safe `Integrated` ↔ `Hybrid` toggles.
5. **Intel VA-API Hardware Video Decode (`scripts/setup-intel-vaapi.sh`)**
   - Installs `intel-media-va-driver-non-free` (`iHD_drv_video.so`) and `vainfo` (with `libva-wayland2`), enabling `H264`, `VP9`, `HEVC`, and `AV1` hardware video decoding via Intel QuickSync.
6. **Read-Only System & Power Audit (`scripts/audit-power.sh`)**
   - Inspects battery discharge rate, dGPU state, `pciehp` binding, `auto-refresh.service`, GNOME extension settings, `iHD_drv_video.so`, `snd_hda_intel` audio power-save, dual-boot GRUB/RTC settings, and recent kernel `NVRM` logs.

## Tested Environment

- Machine: Lenovo LOQ 15IRX10 (`83JE`)
- CPU: 13th Gen Intel Core `i5-13450HX`
- iGPU: Intel UHD Graphics (`8086:468b`, Alder Lake-S)
- dGPU: NVIDIA GeForce RTX 5050 Mobile (`0000:01:00.0`, NVIDIA `595.99.02` Open Kernel Modules)
- OS / Desktop: Ubuntu `26.04.1 LTS (Resolute Raccoon)`, Linux `7.0.0`, GNOME Shell `50.1` (`mutter 50.1`, Wayland)
- Browser: Google Chrome `158` (`.deb`)

> Note: PCI addresses (`0000:01:00.0`, `0000:00:01.0:pcie004`), AC power supply path (`ACAD`), and display mode strings (`1920x1080@144.001` / `1920x1080@60.001` on `eDP-1`) match the tested hardware above. Check `lspci`, `/sys/class/power_supply/`, and `gdctl show` (or `xrandr`) before applying on a different laptop revision.

## Installation

```bash
git clone https://github.com/aVan1ty/lenovo-loq-linux-power.git
cd lenovo-loq-linux-power
chmod +x install.sh uninstall.sh scripts/*.sh
```

**Core Fix Only** (keeps hybrid GPU active):

```bash
./install.sh
```

**Full Dual-Boot Power Stack** (core fix + 0W integrated mode + safe UI toggle + Intel VA-API):

```bash
./install.sh --all
```

Or run individual optional scripts under `./scripts/` independently, then reboot and log back in on Wayland.

## Engineering Notes & Edge Cases

- **Python 3.14 & minimal Ubuntu environments:** `pip install envycontrol --break-system-packages` currently fails on Ubuntu `26.04` (Python `3.14`), and `curl` is not preinstalled by default. `setup-battery-promax.sh` uses Python 3 stdlib (`urllib.request` + `py_compile`) to fetch and verify `envycontrol.py`.
- **`pkexec` PATH restriction:** `GPU_profile_selector` runs `pkexec envycontrol -s ...`, while `pkexec` restricts `PATH` to `/usr/sbin:/usr/bin:/sbin:/bin` (omitting `/usr/local/bin`). Symlinking `/usr/bin/envycontrol -> /usr/local/bin/envycontrol` prevents silent GUI switch failures.
- **Google Chrome `.deb` VA-API on Wayland:** `/opt/google/chrome/google-chrome` ignores `~/.config/chrome-flags.conf`. On Chrome `143+` / `158`, `VaapiVideoDecoder` activates automatically on Wayland once `iHD_drv_video.so` (`intel-media-va-driver-non-free`) is present—no experimental `chrome://flags` or Vulkan overrides required (Chrome warns that `--ozone-platform=wayland` is incompatible with Vulkan).
- **Dual-boot Windows safety:** `envycontrol` only alters Linux `/etc/modprobe.d/` and `/etc/udev/rules.d/` files without touching BIOS MUX switches, `GRUB_DEFAULT` (`Windows Boot Manager`), or Windows drivers. Keeping `RTC in local TZ: yes` (`timedatectl set-local-rtc 1`) avoids dual-boot clock drift.

## Diagnostics

```bash
./scripts/audit-power.sh
```

## Uninstallation

Remove core fix and `auto-refresh.service`:

```bash
./uninstall.sh
```

Revert everything including `GPU_profile_selector` and switch EnvyControl back to `hybrid`:

```bash
./uninstall.sh --all
```

## Project Structure

```text
.
├── bin/
│   └── auto-refresh.sh             # AC/battery refresh-rate and power-profile switcher
├── modprobe/
│   └── nvidia-runtimepm.conf       # NVIDIA dynamic power management option (D3hot)
├── scripts/
│   ├── audit-power.sh              # Read-only power, GPU, VA-API, and dual-boot audit
│   ├── setup-battery-promax.sh     # EnvyControl 0W integrated mode + pkexec symlink
│   ├── setup-gpu-toggle-ui.sh      # Safe GPU Profile Selector GNOME extension installer
│   └── setup-intel-vaapi.sh        # Intel iHD VA-API driver installer & check
├── systemd/
│   └── auto-refresh.service        # Systemd user unit
├── udev/
│   └── 80-nvidia-fix-loq.rules     # PCIe D3cold disable & pciehp unbind rules
├── install.sh
├── uninstall.sh
├── .gitignore
└── LICENSE
```

## License

Licensed under the [MIT License](LICENSE).
