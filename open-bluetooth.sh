#!/bin/bash
pkill -f "alacritty --class bluetooth-tui" 2>/dev/null
alacritty --class bluetooth-tui -e ~/.config/polybar/bluetooth-tui.sh &
