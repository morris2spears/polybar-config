#!/bin/bash
# Wireless IP status with a Nerd Font wifi glyph instead of the 🌐 emoji.
# Used by the external-monitor bar. Mirrors network-status.sh except the icon.

ip=$(ip -4 addr show $(iw dev | awk '$1=="Interface"{print $2}' | head -1) 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)

if [ -n "$ip" ]; then
    echo "%{F#E8875B}󰖩%{F-} $ip"
else
    echo "%{F#E8875B}󰖪%{F-} disconnected"
fi
