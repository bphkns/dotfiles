#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
source "$CONFIG_DIR/colors.sh"
status="$(pmset -g batt)"
[[ $status =~ ([0-9]+)% ]] || { sketchybar --set "$NAME" drawing=off; exit 0; }
percent="${BASH_REMATCH[1]}"

LEVELS=(󰁺 󰁺 󰁻 󰁼 󰁽 󰁾 󰁿 󰂀 󰂁 󰂂 󰁹)
icon="${LEVELS[$((percent / 10))]}"
color="$FG"
((percent <= 20)) && color="$RED"
[[ $status == *"AC Power"* ]] && icon="󰂄" && color="$GREEN"
sketchybar --set "$NAME" drawing=on icon="$icon" icon.color="$color" label="$percent%"
