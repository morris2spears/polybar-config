#!/usr/bin/env bash

# Terminate already running bar instances
killall -q polybar

# Wait until the processes have been shut down
while pgrep -u $UID -x polybar >/dev/null; do sleep 1; done

# Wait for audio to be ready (avoids triggering broken UCM/DRC on Lunar Lake)
# sleep 2

# Launch polybar on all connected monitors.
# The laptop panel (eDP-*) uses the 'main' bar (color emoji); external displays
# use the 'external' bar, scaled down to physically match the laptop bar and
# using Nerd Font icons instead of the un-shrinkable color-emoji bitmap.
echo "---" | tee -a /tmp/polybar.log

for m in $(polybar --list-monitors | cut -d":" -f1); do
    case "$m" in
        eDP-*) BAR=main ;;
        *)     BAR=external ;;
    esac
    MONITOR=$m polybar --reload "$BAR" 2>&1 | tee -a "/tmp/polybar-$BAR-$m.log" & disown
    echo "Polybar ($BAR) launched on $m..."
done

echo "Polybar launch complete."
