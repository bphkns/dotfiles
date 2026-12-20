#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
volume="$INFO"
[[ $SENDER == volume_change ]] || volume="$(osascript -e 'output volume of (get volume settings)')"
# Outputs without software volume, such as HDMI, report no number.
[[ $volume =~ ^[0-9]+$ ]] || { sketchybar --set "$NAME" icon="󰕾" label=""; exit 0; }

icon="󰕾"
((volume < 60)) && icon="󰖀"
((volume < 25)) && icon="󰕿"
((volume == 0)) && icon="󰖁"
sketchybar --set "$NAME" icon="$icon" label="$volume%"
