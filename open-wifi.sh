#!/bin/bash
pkill -f "alacritty --class wifi-tui" 2>/dev/null
alacritty --class wifi-tui -e ~/.config/polybar/wifi-tui.sh &
