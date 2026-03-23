#!/usr/bin/env bash

# Terminate already running bar instances
killall -q polybar

# Wait until the processes have been shut down
while pgrep -u $UID -x polybar >/dev/null; do sleep 1; done

# Wait for audio to be ready (avoids triggering broken UCM/DRC on Lunar Lake)
# sleep 2

# Launch polybar on all connected monitors
echo "---" | tee -a /tmp/polybar.log

# Launch main bar (laptop eDP-1 or external DP-2)
if xrandr | grep -E "(eDP-1|DP-2) connected" | grep -q "[0-9]x[0-9]"; then
    polybar main 2>&1 | tee -a /tmp/polybar-main.log & disown
    echo "Polybar launched on main monitor..."
fi

# Launch TV bar (1080p - HDMI-0)
if xrandr | grep "HDMI-0 connected" | grep -q "[0-9]x[0-9]"; then
    polybar tv 2>&1 | tee -a /tmp/polybar-tv.log & disown
    echo "Polybar launched on TV (HDMI-0)..."
fi

echo "Polybar launch complete."
