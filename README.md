# Lenovo LOQ Linux dGPU Freeze Fix & Auto Refresh Rate Switcher

Kernel power-management configuration and an automatic refresh-rate daemon for Lenovo LOQ and Legion laptops running Linux with hybrid NVIDIA graphics under Wayland and X11.

## The Problem

On hybrid-graphics Lenovo LOQ laptops running Linux (Intel integrated graphics paired with an NVIDIA discrete GPU), unplugging the AC charger can cause the system to hang indefinitely on shutdown or reboot.

### Root Cause

1. When switching to battery, the Lenovo Embedded Controller (EC) changes power states aggressively, causing a momentary PCIe link drop while the discrete GPU sleeps in `D3cold` (full chip power cutoff).
2. Because `pciehp` (PCIe hotplug) binds to the internal dGPU root port (`0000:00:01.0:pcie004`), the kernel treats the glitch as a physical device unplug (Surprise Removal).
3. The kernel attempts to unbind the NVIDIA driver (`nv_pci_remove()`), while Wayland, browsers, or desktop apps still hold open descriptors on `/dev/nvidia*` (`usage_count > 0`):
   ```text
   [drm] [nvidia-drm] [GPU ID 0x00000100] Removing device
   [drm] [nvidia-drm] [GPU ID 0x00000100] Unloading driver
   NVRM: Attempting to remove device 0000:01:00.0 with non-zero usage count!
   ```
4. The kernel enters an unrecoverable D-state deadlock, and `systemd-shutdown` stalls waiting for the PCI device to release.

## How It Fixes This

1. **Prevent dGPU surprise removal (`udev/80-nvidia-fix-loq.rules` & `modprobe/nvidia-runtimepm.conf`)**
   - Unbinds `pciehp` from the internal dGPU root port (`0000:00:01.0:pcie004`), since the GPU is soldered to the motherboard and never hot-plugged.
   - Disables `D3cold` (`d3cold_allowed=0`) and configures `NVreg_DynamicPowerManagement=0x01` so the GPU rests in `D3hot`, saving power while keeping the PCIe link and config space alive.
2. **Switch refresh rate and power profile automatically (`bin/auto-refresh.sh` & `systemd/auto-refresh.service`)**
   - Monitors `/sys/class/power_supply/ACAD/online` via `upower --monitor`.
   - On AC power (`online=1`), sets `eDP-1` to `144Hz` (`gdctl` on Wayland, `xrandr` on X11) and sets `powerprofilesctl` to `balanced`.
   - On battery (`online=0`), switches `eDP-1` to `60Hz` and sets `powerprofilesctl` to `power-saver`.

## Tested Environment

- Machine: Lenovo LOQ 15IRX10 (83JE)
- CPU / iGPU: Intel 13th/14th Gen Core i5/i7 with Intel UHD Graphics
- dGPU: NVIDIA GeForce RTX 5050 Mobile / RTX 40-series Mobile (NVIDIA 570+ / 595+ Open Kernel Modules)
- OS: Ubuntu 24.04 LTS / 24.10 on Wayland (`mutter 50.1`)

> Note: PCI addresses (`0000:01:00.0`, `0000:00:01.0:pcie004`), AC power supply path (`ACAD`), and display mode strings (`1920x1080@144.001` / `1920x1080@60.001` on `eDP-1`) match the tested hardware above. Check `lspci`, `/sys/class/power_supply/`, and `gdctl show` (or `xrandr`) before applying on a different laptop revision.

## Installation

```bash
git clone https://github.com/aVan1ty/lenovo-loq-dgpu-fix.git
cd lenovo-loq-dgpu-fix
chmod +x install.sh
./install.sh
```

`install.sh` performs four steps:

1. Copies `udev/80-nvidia-fix-loq.rules` to `/etc/udev/rules.d/` and `modprobe/nvidia-runtimepm.conf` to `/etc/modprobe.d/`.
2. Applies `d3cold_allowed=0` and unbinds `pciehp` for the current boot, then runs `udevadm control --reload-rules` and `update-initramfs -u`.
3. Installs `bin/auto-refresh.sh` to `~/.local/bin/` and `systemd/auto-refresh.service` to `~/.config/systemd/user/`.
4. Reloads systemd user units and enables `auto-refresh.service`.

## Manual Installation

### 1. Disable D3cold and unbind `pciehp`

Create `/etc/udev/rules.d/80-nvidia-fix-loq.rules`:

```udev
ACTION=="add|bind", SUBSYSTEM=="pci", KERNEL=="0000:01:00.0", ATTR{d3cold_allowed}="0"
ACTION=="add|bind", SUBSYSTEM=="pci", KERNEL=="0000:00:01.0", ATTR{d3cold_allowed}="0"

ACTION=="add", SUBSYSTEM=="pci_express", KERNEL=="0000:00:01.0:pcie004", DRIVER=="pciehp", RUN+="/bin/sh -c 'echo 0000:00:01.0:pcie004 > /sys/bus/pci_express/drivers/pciehp/unbind 2>/dev/null || true'"
```

### 2. Set NVIDIA runtime power management

Create `/etc/modprobe.d/nvidia-runtimepm.conf`:

```ini
options nvidia "NVreg_DynamicPowerManagement=0x01"
```

### 3. Apply runtime settings and rebuild initramfs

```bash
echo 0 | sudo tee /sys/bus/pci/devices/0000:01:00.0/d3cold_allowed
echo 0 | sudo tee /sys/bus/pci/devices/0000:00:01.0/d3cold_allowed
echo "0000:00:01.0:pcie004" | sudo tee /sys/bus/pci_express/drivers/pciehp/unbind 2>/dev/null || true
sudo udevadm control --reload-rules
sudo update-initramfs -u
```

## Uninstallation

```bash
cd lenovo-loq-dgpu-fix
chmod +x uninstall.sh
./uninstall.sh
```

`uninstall.sh` stops and disables `auto-refresh.service`, removes the installed user files, deletes the udev and modprobe rules, and updates `initramfs`.

## Project Structure

```text
.
├── bin/
│   └── auto-refresh.sh         # AC/battery refresh-rate and power-profile switcher
├── modprobe/
│   └── nvidia-runtimepm.conf   # NVIDIA dynamic power management option (D3hot)
├── systemd/
│   └── auto-refresh.service    # Systemd user unit
├── udev/
│   └── 80-nvidia-fix-loq.rules # PCIe D3cold disable & pciehp unbind rules
├── install.sh
├── uninstall.sh
├── .gitignore
└── LICENSE
```

## License

Licensed under the [MIT License](LICENSE).
