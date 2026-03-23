#!/bin/bash
# Get volume status (PulseAudio if available, otherwise ALSA)

vol=""
muted=""

if command -v pactl >/dev/null 2>&1 && pactl info >/dev/null 2>&1; then
    vol=$(pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | awk -F'/' 'NR==1 {gsub(/ /,"",$2); print $2}' | tr -d '%')
    muted=$(pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}')
    if [[ "$muted" == "yes" ]]; then
        muted="off"
    else
        muted="on"
    fi
else
    card=0
    vol=$(amixer -c "$card" sget "Post Mixer Speaker" 2>/dev/null | awk -F'[][]' '/\[[0-9]+%\]/ {print $2; exit}' | tr -d '%')
    muted=$(amixer -c "$card" sget "Speaker" 2>/dev/null | awk -F'[][]' '/\[(on|off)\]/ {print $2; exit}')

    # Fallback to Master if needed
    if [[ -z "$vol" ]]; then
        vol=$(amixer -c "$card" sget Master 2>/dev/null | awk -F'[][]' '/\[[0-9]+%\]/ {print $2; exit}' | tr -d '%')
        muted=$(amixer -c "$card" sget Master 2>/dev/null | awk -F'[][]' '/\[(on|off)\]/ {print $2; exit}')
    fi
fi

if [[ -z "$vol" ]]; then
    echo "🔈 --%"
    exit 0
fi

if [[ "$muted" == "off" ]]; then
    echo "🔇 muted"
elif [[ "$vol" -le 30 ]]; then
    echo "🔈 ${vol}%"
elif [[ "$vol" -le 70 ]]; then
    echo "🔉 ${vol}%"
else
    echo "🔊 ${vol}%"
fi
