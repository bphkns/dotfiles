#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
source "$CONFIG_DIR/colors.sh"
wifi="$(networksetup -listallhardwareports | awk '/Wi-Fi/ { getline; print $2 }')"

if [[ -n $wifi && -n $(ipconfig getifaddr "$wifi") ]]; then
	sketchybar --set "$NAME" icon="󰖩" icon.color="$FG"
elif route -n get default >/dev/null 2>&1; then
	sketchybar --set "$NAME" icon="󰈀" icon.color="$FG"
else
	sketchybar --set "$NAME" icon="󰖪" icon.color="$RED"
fi
