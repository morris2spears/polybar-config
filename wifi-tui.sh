#!/bin/bash
# Minimal TUI wifi picker - j/k or arrows to move, enter to connect

# Get unique networks (strongest signal per SSID)
declare -A networks
declare -A security
declare -A saved

# Get saved connections
while read -r name; do
    saved[$name]=1
done < <(nmcli -t -f NAME connection show)

while IFS=: read -r ssid signal sec; do
    [[ -z "$ssid" ]] && continue
    if [[ -z "${networks[$ssid]}" ]] || [[ "$signal" -gt "${networks[$ssid]}" ]]; then
        networks[$ssid]=$signal
        security[$ssid]=$sec
    fi
done < <(nmcli -t -f SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null)

# Sort by signal strength
sorted_ssids=($(for ssid in "${!networks[@]}"; do
    echo "${networks[$ssid]} $ssid"
done | sort -rn | awk '{$1=""; print substr($0,2)}'))

[[ ${#sorted_ssids[@]} -eq 0 ]] && echo "No networks found" && sleep 2 && exit 1

selected=0
total=${#sorted_ssids[@]}

draw() {
    # Move cursor to top-left instead of clearing
    printf '\e[H'
    
    echo "WiFi Networks"
    echo "(j/k or ↑/↓ to move)"
    echo "(Enter to connect, Backspace to forget)"
    echo "(q or Esc to quit)"
    echo "──────────────────────────────────────────────────────"
    echo
    for i in "${!sorted_ssids[@]}"; do
        ssid="${sorted_ssids[$i]}"
        sig="${networks[$ssid]}"
        sec="${security[$ssid]}"
        icons=""
        [[ -n "$sec" ]] && icons="*"
        [[ -n "${saved[$ssid]}" ]] && icons="${icons}+"
        
        if [[ $i -eq $selected ]]; then
            printf " > %-35s %3s%% %s\e[K\n" "$ssid" "$sig" "$icons"
        else
            printf "   %-35s %3s%% %s\e[K\n" "$ssid" "$sig" "$icons"
        fi
    done
    echo
    echo "* = password required  + = saved"
}

# Initial clear, then just redraw in place
clear

connect() {
    ssid="${sorted_ssids[$selected]}"
    sec="${security[$ssid]}"
    
    clear
    echo "Connecting to: $ssid"
    echo
    
    # Check if already saved
    if nmcli -t -f NAME connection show | grep -qx "$ssid"; then
        echo "Using saved connection..."
        result=$(nmcli connection up "$ssid" 2>&1)
        if [[ $? -eq 0 ]]; then
            echo "Connected!"
        else
            echo "Failed: $result"
        fi
    elif [[ -z "$sec" ]]; then
        # Open network
        result=$(nmcli device wifi connect "$ssid" 2>&1)
        if [[ $? -eq 0 ]]; then
            echo "Connected!"
        else
            echo "Failed: $result"
        fi
    else
        # Need password
        echo -n "Password: "
        read -s password
        echo
        echo "Connecting..."
        result=$(nmcli device wifi connect "$ssid" password "$password" 2>&1)
        if [[ $? -eq 0 ]]; then
            echo "Connected!"
        else
            echo "Incorrect password or connection failed"
        fi
    fi
    echo
    echo "Press any key to exit..."
    read -n1
}

# Main loop
stty -echo
printf '\e[?25l'  # Hide cursor
trap "stty echo; printf '\e[?25h'; exit" EXIT INT TERM

while true; do
    draw
    
    # Read single keypress
    read -rsn1 key
    
    # Handle arrow keys and escape sequences
    if [[ "$key" == $'\x1b' ]]; then
        read -rsn2 -t 0.1 seq
        case "$seq" in
            '[A') key='k' ;;  # Up arrow
            '[B') key='j' ;;  # Down arrow
            '') key='ESC' ;;  # Just escape, no sequence
        esac
    fi
    
    case "$key" in
        j|J) ((selected = (selected + 1) % total)) ;;
        k|K) ((selected = (selected - 1 + total) % total)) ;;
        '') connect; break ;;  # Enter
        $'\x7f') # Backspace
            ssid="${sorted_ssids[$selected]}"
            if [[ -n "${saved[$ssid]}" ]]; then
                clear
                echo "Forgetting: $ssid"
                nmcli connection delete "$ssid" 2>/dev/null
                unset saved[$ssid]
                echo "Forgotten!"
                sleep 1
                clear
            fi
            ;;
        q|Q|ESC) break ;;
    esac
done

stty echo
