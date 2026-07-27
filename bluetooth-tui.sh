#!/bin/bash
# Minimal TUI bluetooth picker - j/k or arrows to move, enter to connect

declare -a devices
declare -a device_macs
declare -a device_status
declare -a device_battery

PAGE_SIZE=6

is_mac_like_name() {
    local name="$1"

    [[ "$name" =~ ^([[:xdigit:]]{2}[:-]){5}[[:xdigit:]]{2}$ ]]
}

device_display_name() {
    local mac="$1"
    local advertised_name="$2"
    local info name

    # `bluetoothctl devices` can sometimes show the MAC as the device name.
    # Prefer BlueZ's human-readable alias/name, but keep the MAC separately for
    # pair/connect/disconnect commands.
    info=$(bluetoothctl info "$mac" 2>/dev/null)
    name=$(awk -F': ' '/^[[:space:]]*Alias: / { print $2; exit }' <<< "$info")
    [[ -z "$name" ]] && name=$(awk -F': ' '/^[[:space:]]*Name: / { print $2; exit }' <<< "$info")

    if [[ -z "$name" ]] || is_mac_like_name "$name"; then
        name="$advertised_name"
    fi
    if [[ -z "$name" ]] || is_mac_like_name "$name"; then
        name="Unknown Bluetooth device"
    fi

    printf '%s' "$name"
}

device_battery_percentage() {
    local info="$1"
    local percentage

    # BlueZ reports values such as "Battery Percentage: 0x4b (75)".
    # Only accept the decimal value in parentheses so the hex value is never
    # exposed in the menu. An empty result means the device/driver does not
    # currently provide battery information.
    percentage=$(awk '
        /^[[:space:]]*(Battery )?Percentage:/ {
            if (match($0, /\([0-9]+\)/)) {
                value = substr($0, RSTART + 1, RLENGTH - 2)
                value += 0
                if (value >= 0 && value <= 100) {
                    print value
                    exit
                }
            }
        }
    ' <<< "$info")

    printf '%s' "$percentage"
}

refresh_devices() {
    devices=()
    device_macs=()
    device_status=()
    device_battery=()
    
    # Get paired devices
    while IFS= read -r line; do
        mac=$(echo "$line" | awk '{print $2}')
        advertised_name=$(echo "$line" | cut -d' ' -f3-)
        [[ -z "$mac" ]] && continue
        name=$(device_display_name "$mac" "$advertised_name")
        devices+=("$name")
        device_macs+=("$mac")
        # Check if connected and use the same BlueZ response for battery data.
        info=$(bluetoothctl info "$mac" 2>/dev/null)
        if grep -q "Connected: yes" <<< "$info"; then
            device_status+=("connected")
            device_battery+=("$(device_battery_percentage "$info")")
        else
            device_status+=("paired")
            device_battery+=("")
        fi
    done < <(bluetoothctl devices Paired 2>/dev/null)
    
    # Get nearby devices (scanning results)
    while IFS= read -r line; do
        mac=$(echo "$line" | awk '{print $2}')
        advertised_name=$(echo "$line" | cut -d' ' -f3-)
        [[ -z "$mac" ]] && continue
        name=$(device_display_name "$mac" "$advertised_name")
        # Skip if already in paired list
        [[ " ${device_macs[*]} " =~ " $mac " ]] && continue
        # Anonymous BLE advertisements often expose only a MAC-like alias.
        [[ "$name" == "Unknown Bluetooth device" ]] && continue
        devices+=("$name")
        device_macs+=("$mac")
        device_status+=("nearby")
        device_battery+=("")
    done < <(bluetoothctl devices 2>/dev/null)
}

refresh_devices

[[ ${#devices[@]} -eq 0 ]] && devices=("No devices found") && device_macs=("") && device_status=("") && device_battery=("")

selected=0
total=${#devices[@]}
page=0

get_total_pages() {
    [[ $total -eq 0 ]] && echo 1 && return
    echo $(( (total + PAGE_SIZE - 1) / PAGE_SIZE ))
}

HEADER_LINES=7

draw_full() {
    printf '\e[H'
    
    local total_pages=$(get_total_pages)
    echo "Bluetooth Devices"
    echo "(j/k or ↑/↓ to move)"
    echo "(h/l or ←/→ for prev/next page)"
    echo "(Enter to connect/pair, Backspace to disconnect)"
    echo "(s to scan, q or Esc to quit)"
    echo "─────────────────────── page $((page + 1))/$total_pages ────────────────────────"
    echo
    
    local start=$((page * PAGE_SIZE))
    local end=$((start + PAGE_SIZE))
    [[ $end -gt $total ]] && end=$total
    
    for ((i = start; i < end; i++)); do
        name="${devices[$i]}"
        status="${device_status[$i]}"
        battery="${device_battery[$i]}"
        
        case "$status" in
            connected) icon="*" ;;
            paired) icon="+" ;;
            nearby) icon="" ;;
            *) icon="" ;;
        esac
        
        if [[ -n "$battery" ]]; then
            details="$icon  ${battery}%"
        else
            details="$icon"
        fi

        if [[ $i -eq $selected ]]; then
            printf " > %-40s %s\e[K\n" "$name" "$details"
        else
            printf "   %-40s %s\e[K\n" "$name" "$details"
        fi
    done
    
    # Clear remaining lines if page not full
    for ((i = end - start; i < PAGE_SIZE; i++)); do
        printf "   \e[K\n"
    done
    
    echo
    echo "* = connected  + = paired"
}

update_selection() {
    local old_pos=$1
    local new_pos=$2
    local start=$((page * PAGE_SIZE))
    
    # Calculate line positions (1-based, after header)
    local old_line=$((HEADER_LINES + 1 + old_pos - start))
    local new_line=$((HEADER_LINES + 1 + new_pos - start))
    
    # Clear old arrow
    printf '\e[%d;1H' "$old_line"
    printf "  "
    
    # Draw new arrow
    printf '\e[%d;1H' "$new_line"
    printf " >"
    
    # Move cursor out of the way
    printf '\e[%d;1H' "$((HEADER_LINES + PAGE_SIZE + 3))"
}

clear

connect_device() {
    mac="${device_macs[$selected]}"
    name="${devices[$selected]}"
    status="${device_status[$selected]}"
    
    [[ -z "$mac" ]] && return
    
    clear
    printf '\e[?25h'  # Show cursor for feedback
    
    if [[ "$status" == "nearby" ]]; then
        echo "Pairing with: $name"
        echo
        bluetoothctl pair "$mac"
        bluetoothctl trust "$mac"
        bluetoothctl connect "$mac"
    else
        echo "Connecting to: $name"
        echo
        result=$(bluetoothctl connect "$mac" 2>&1)
        if echo "$result" | grep -q "successful"; then
            echo "Connected!"
        else
            echo "Failed to connect"
        fi
    fi
    
    echo
    echo "Press any key to continue..."
    read -n1
    printf '\e[?25l'  # Hide cursor again
    refresh_devices
    total=${#devices[@]}
    [[ $selected -ge $total ]] && selected=$((total - 1))
    clear
}

disconnect_device() {
    mac="${device_macs[$selected]}"
    name="${devices[$selected]}"
    
    [[ -z "$mac" ]] && return
    
    clear
    echo "Disconnecting: $name"
    bluetoothctl disconnect "$mac"
    echo
    echo "Press any key to continue..."
    read -n1
    refresh_devices
    total=${#devices[@]}
    clear
}

scan_devices() {
    clear
    echo "Scanning for devices (5 seconds)..."
    # Start scan
    bluetoothctl --timeout 5 scan on 2>/dev/null
    refresh_devices
    total=${#devices[@]}
    [[ $selected -ge $total ]] && selected=$((total - 1))
    [[ $selected -lt 0 ]] && selected=0
    clear
}

# Main loop
stty -echo
printf '\e[?25l'  # Hide cursor
trap "stty echo; printf '\e[?25h'; exit" EXIT INT TERM

draw_full
prev_selected=$selected
prev_page=$page

while true; do
    read -rsn1 key
    
    if [[ "$key" == $'\x1b' ]]; then
        read -rsn2 -t 0.1 seq
        case "$seq" in
            '[A') key='k' ;;
            '[B') key='j' ;;
            '[D') key='h' ;;  # Left arrow
            '[C') key='l' ;;  # Right arrow
            '') key='ESC' ;;
        esac
    fi
    
    total_pages=$(get_total_pages)
    prev_selected=$selected
    prev_page=$page
    
    case "$key" in
        j|J)
            if [[ $total -gt 0 ]]; then
                start=$((page * PAGE_SIZE))
                end=$((start + PAGE_SIZE))
                [[ $end -gt $total ]] && end=$total
                page_count=$((end - start))
                pos_in_page=$((selected - start))
                # Wrap within current page only
                pos_in_page=$(( (pos_in_page + 1) % page_count ))
                selected=$((start + pos_in_page))
            fi
            ;;
        k|K)
            if [[ $total -gt 0 ]]; then
                start=$((page * PAGE_SIZE))
                end=$((start + PAGE_SIZE))
                [[ $end -gt $total ]] && end=$total
                page_count=$((end - start))
                pos_in_page=$((selected - start))
                # Wrap within current page only
                pos_in_page=$(( (pos_in_page - 1 + page_count) % page_count ))
                selected=$((start + pos_in_page))
            fi
            ;;
        h|H)  # Prev page
            [[ $total_pages -gt 0 ]] && ((page = (page - 1 + total_pages) % total_pages))
            selected=$((page * PAGE_SIZE))
            ;;
        l|L)  # Next page
            [[ $total_pages -gt 0 ]] && ((page = (page + 1) % total_pages))
            selected=$((page * PAGE_SIZE))
            ;;
        '') connect_device; draw_full ;;  # Enter
        $'\x7f') disconnect_device; draw_full ;;  # Backspace
        s|S) scan_devices; draw_full ;;
        q|Q|ESC) break ;;
    esac
    
    # Only update arrow if on same page, otherwise full redraw
    if [[ $page -eq $prev_page ]]; then
        update_selection $prev_selected $selected
    else
        draw_full
    fi
done

stty echo
