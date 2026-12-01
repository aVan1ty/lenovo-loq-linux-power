#!/usr/bin/env bash
# Auto Refresh Rate & Power Mode Switcher for Lenovo LOQ (Wayland & X11).
# AC plugged in : 144Hz + Balanced power profile
# On battery    : 60Hz  + Power Saver power profile

set -u

AC_ONLINE_PATH="/sys/class/power_supply/ACAD/online"
MONITOR="eDP-1"
WAYLAND_MODE_144="1920x1080@144.001"
WAYLAND_MODE_60="1920x1080@60.001"
X11_RES="1920x1080"
X11_RATE_144="144"
X11_RATE_60="60"

last_state=""
monitor_pid=""

cleanup() {
    if [[ -n "$monitor_pid" ]]; then
        kill "$monitor_pid" 2>/dev/null || true
    fi
    exit 0
}
trap cleanup SIGTERM SIGINT SIGHUP

set_display_and_power() {
    local wayland_mode="$1"
    local x11_rate="$2"
    local power_profile="$3"
    local label="$4"

    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $label"

    if [[ "${XDG_SESSION_TYPE:-}" == "wayland" ]] || [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        gdctl set --logical-monitor --primary --monitor "$MONITOR" --mode "$wayland_mode" 2>/dev/null || true
    else
        xrandr --output "$MONITOR" --mode "$X11_RES" --rate "$x11_rate" 2>/dev/null || true
    fi

    if command -v powerprofilesctl &>/dev/null; then
        powerprofilesctl set "$power_profile" 2>/dev/null || true
    fi
}

apply_state() {
    if [[ ! -f "$AC_ONLINE_PATH" ]]; then
        return 1
    fi

    local current_state
    current_state=$(cat "$AC_ONLINE_PATH" 2>/dev/null || true)
    if [[ -z "$current_state" ]]; then
        return 1
    fi

    # Skip duplicate upower property-change bursts when AC online state is unchanged.
    if [[ -n "$last_state" && "$current_state" == "$last_state" ]]; then
        return 0
    fi
    last_state="$current_state"

    if [[ "$current_state" == "1" ]]; then
        set_display_and_power "$WAYLAND_MODE_144" "$X11_RATE_144" "balanced" \
            "AC plugged in (online=1): Setting 144Hz & Balanced mode..."
    else
        set_display_and_power "$WAYLAND_MODE_60" "$X11_RATE_60" "power-saver" \
            "On battery (online=0): Setting 60Hz & Power Saver mode..."
    fi
}

# Initial sync on session startup
apply_state

# Use process substitution so last_state persists in the main shell.
exec {upower_fd}< <(upower --monitor)
monitor_pid=$!
while read -r -u "$upower_fd" _event; do
    apply_state
done
