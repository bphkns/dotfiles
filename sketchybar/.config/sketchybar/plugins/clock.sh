#!/bin/bash
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

cities=""
for city in "Kolkata Asia/Kolkata" "Houston America/Chicago"; do
	read -r name zone <<<"$city"
	# The main clock already shows local time.
	[[ $(TZ=$zone date '+%z') == "$(date '+%z')" ]] && continue
	cities+="$name $(TZ=$zone date '+%H:%M')  "
done
sketchybar --set clock label="$(date '+%A %H:%M')" --set cities label="${cities%  }"
