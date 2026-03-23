#!/bin/bash
# Get wireless IP address

ip=$(ip -4 addr show $(iw dev | awk '$1=="Interface"{print $2}' | head -1) 2>/dev/null | grep -oP '(?<=inet\s)\d+(\.\d+){3}' | head -1)

if [ -n "$ip" ]; then
    echo "🌐 $ip"
else
    echo "🌐 disconnected"
fi
