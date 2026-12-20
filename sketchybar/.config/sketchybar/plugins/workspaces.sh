#!/bin/bash
# Draws every workspace: 1-5 always, 6-9 when in use, with one icon per app.
# With several Chrome profiles, each gets its own icon, badged with its initial.
# The focused number sits in a box when tiled and a circle when in accordion.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
source "$CONFIG_DIR/colors.sh"

MAX_APPS=5
BOX=(󰎡 󰎤 󰎧 󰎪 󰎭 󰎱 󰎳 󰎶 󰎹 󰎼)
CIRCLE=(󰲞 󰲠 󰲢 󰲤 󰲦 󰲨 󰲪 󰲬 󰲮 󰲰)

badges=($BADGES)

# Chrome ends its window titles with the profile's name when there are several.
# "Name (company.com)" is a managed profile, best told apart by the company.
chrome_profile() {
	local marker=" - Google Chrome – "
	[[ $1 == com.google.Chrome && $2 == *"$marker"* ]] && printf '%s' "${2##*"$marker"}"
}

badge_args() {
	local item="$1" profile="$2" name="$2" hash
	[[ -n $profile ]] || { args+=(--set "$item" label.drawing=off); return; }
	[[ $profile =~ \((.+)\)$ ]] && name="${BASH_REMATCH[1]}"
	hash="$(cksum <<<"$profile")"
	args+=(--set "$item" label.drawing=on label="$(tr '[:lower:]' '[:upper:]' <<<"${name:0:1}")"
		label.background.drawing=on label.background.color="${badges[${hash%% *} % ${#badges[@]}]}")
}

# One switch fires several events. Run one at a time, so that the last to draw
# is also the last to have read AeroSpace's state.
exec 9>"${TMPDIR:-/tmp}/sketchybar-workspaces.lock"
/usr/bin/lockf -s -t 5 9 || exit 0

# AeroSpace may still be starting; it triggers an update once it is up.
workspaces="$(aerospace list-workspaces --monitor all --format '%{workspace}|%{workspace-is-focused}|%{workspace-root-container-layout}' 2>/dev/null)" || exit 0
windows="$(aerospace list-windows --all --format '%{workspace}|%{app-bundle-id}|%{window-title}' 2>/dev/null)" || exit 0

args=()
while IFS='|' read -r ws focused layout; do
	[[ $ws =~ ^[1-9]$ ]] || continue

	seen="|"
	count=0
	while IFS='|' read -r window_ws app title; do
		[[ $window_ws == "$ws" && -n $app ]] || continue
		profile="$(chrome_profile "$app" "$title")"
		[[ $seen == *"|$app/$profile|"* ]] && continue
		((count == MAX_APPS)) && break
		seen+="$app/$profile|"
		((count++))
		args+=(--set "ws.$ws.app$count" drawing=on background.image="app.$app")
		badge_args "ws.$ws.app$count" "$profile"
	done <<<"$windows"
	for ((i = count + 1; i <= MAX_APPS; i++)); do
		args+=(--set "ws.$ws.app$i" drawing=off)
	done

	shown=on
	pill=off
	icon="$ws"
	color="$FG_OCCUPIED"
	if [[ $focused == true ]]; then
		pill=on
		color="$ON_ACCENT"
		icon="${BOX[$ws]}"
		[[ $layout == *accordion ]] && icon="${CIRCLE[$ws]}"
	elif ((count == 0)); then
		color="$FG_EMPTY"
		((ws > 5)) && shown=off
	fi
	args+=(--set "ws.$ws" drawing="$shown" icon="$icon" icon.color="$color"
		--set "ws.$ws.pill" background.drawing="$pill")
done <<<"$workspaces"

((${#args[@]})) && sketchybar "${args[@]}"
