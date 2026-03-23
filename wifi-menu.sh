#!/bin/bash
# Rofi wifi menu - fast startup with cached results

CACHE="$HOME/.cache/wifi-networks"

# Use cached results if they exist and are less than 30 seconds old
if [ -f "$CACHE" ] && [ $(($(date +%s) - $(stat -c %Y "$CACHE"))) -lt 30 ]; then
    networks=$(cat "$CACHE")
else
    # Use --rescan no for instant results (uses last scan)
    networks=$(nmcli -t -f SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null | grep -v '^--' | sort -t: -k2 -nr | uniq)
    echo "$networks" > "$CACHE"
    # Trigger background rescan for next time
    nmcli device wifi rescan &>/dev/null &
fi

# Show in rofi immediately
chosen=$(echo "$networks" | awk -F: '{if($1!="") printf "%-30s %3s%% %s\n", $1, $2, $3}' | rofi -dmenu -i -p "WiFi" -theme-str 'window {width: 400px;}')

# Extract SSID (first field, trimmed)
ssid=$(echo "$chosen" | awk '{print $1}')

if [ -n "$ssid" ]; then
    # Check if already a known network
    if nmcli -t -f NAME connection show | grep -qx "$ssid"; then
        nmcli connection up "$ssid"
    else
        # New network - prompt for password
        password=$(rofi -dmenu -p "Password for $ssid" -password -theme-str 'window {width: 400px;}')
        if [ -n "$password" ]; then
            nmcli device wifi connect "$ssid" password "$password"
        fi
    fi
fi
