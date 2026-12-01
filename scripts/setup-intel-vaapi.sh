#!/usr/bin/env bash
# Enable Intel VA-API hardware video decoding (H264, VP9, HEVC, AV1)
# for Ubuntu Wayland browsers (Chrome 143+/158+) and media players.

set -euo pipefail

echo "[1/2] Installing Intel non-free VA-API media driver & vainfo..."
sudo apt update
sudo apt install -y intel-media-va-driver-non-free vainfo

echo "[2/2] Verifying VA-API profiles..."
RENDER_NODE=$(ls /dev/dri/renderD* 2>/dev/null | head -n 1 || true)
if [[ -n "$RENDER_NODE" ]]; then
    vainfo --display drm --device "$RENDER_NODE" | grep -E "Driver version|VAProfile(H264Main|VP9Profile0|HEVCMain|AV1Profile0)" || true
else
    vainfo || true
fi

echo ""
echo "Done!"
echo "Note for Google Chrome (.deb) on Ubuntu Wayland:"
echo "  - Chrome 143+ automatically enables VaapiVideoDecoder once iHD_drv_video.so is installed."
echo "  - Official /opt/google/chrome/google-chrome ignores ~/.config/chrome-flags.conf."
echo "  - Verify in Chrome by visiting chrome://gpu -> Video Decode: Hardware accelerated."
