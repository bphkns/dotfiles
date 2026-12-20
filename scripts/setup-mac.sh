#!/bin/bash
# Set up a new Mac from this repo and a Linux machine reached over SSH through
# Cloudflare Access. Works with the Bash 3.2 that ships with macOS.
# Secrets go from SSH straight into 1Password; their values never touch the disk.
set -euo pipefail

DOTFILES_REPO="https://github.com/bphkns/dotfiles.git"
DOTFILES_DIR="$HOME/dotfiles"
PRIVATE_DIR="$HOME/.config/dotfiles-private"
SSH_KEY="$HOME/.ssh/id_ed25519"
SSH_ALIAS="linux-box"
OP_ITEM="dotfiles-env"

FORMULAE="bash coreutils stow git gh mise fzf zoxide starship eza bat fd ripgrep lazygit tmux jq neovim yazi cloudflared"
CASKS="1password 1password-cli ghostty gcloud-cli font-iosevka-term-nerd-font"

usage() {
	cat <<'EOF'
Usage: setup-mac.sh <step>

  base                 Homebrew, packages, SSH key, GitHub login, dotfiles
  link <user@host>     Save the Linux machine as SSH host "linux-box" and test it
  secrets              Copy env.sh values from Linux into 1Password
  agents               Coding agents and T3 Code, with their settings and skills
  projects             Clone ~/work repos, fetch Linux-only branches, copy env files
  check                Show what works and what still needs a login

Run them in that order. Every step is safe to run again.
EOF
}

log() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

load_brew() {
	local brew_bin
	for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
		if [ -x "$brew_bin" ]; then
			eval "$("$brew_bin" shellenv)"
			return 0
		fi
	done
	return 1
}

filevault_on() { [[ "$(fdesetup status)" == *"FileVault is On"* ]]; }

require_filevault() {
	filevault_on ||
		die "turn on FileVault first (System Settings > Privacy & Security)"
}

require_link() {
	grep -qsx "Host $SSH_ALIAS" "$HOME/.ssh/config" || die "run first: setup-mac.sh link <user@host>"
	ssh "$SSH_ALIAS" true </dev/null || die "cannot reach $SSH_ALIAS over SSH"
}

step_base() {
	filevault_on || warn "FileVault is off; later steps will refuse to copy secrets"

	log "Homebrew"
	if ! load_brew; then
		/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
		load_brew || die "Homebrew was not installed"
	fi
	# Word splitting is intended: these are fixed package lists.
	# shellcheck disable=SC2086
	brew install $FORMULAE
	# shellcheck disable=SC2086
	brew install --cask $CASKS

	log "SSH key"
	mkdir -p "$HOME/.ssh"
	chmod 700 "$HOME/.ssh"
	if [ ! -f "$SSH_KEY" ]; then
		echo "Choose a passphrase. macOS Keychain will remember it."
		ssh-keygen -t ed25519 -f "$SSH_KEY"
	fi
	if ssh-keygen -y -P '' -f "$SSH_KEY" >/dev/null 2>&1; then
		die "$SSH_KEY has no passphrase; add one with: ssh-keygen -p -f $SSH_KEY"
	fi
	if ! grep -qs 'UseKeychain yes' "$HOME/.ssh/config"; then
		printf '\nHost *\n  IgnoreUnknown UseKeychain\n  UseKeychain yes\n  AddKeysToAgent yes\n' >>"$HOME/.ssh/config"
		chmod 600 "$HOME/.ssh/config"
	fi
	/usr/bin/ssh-add --apple-use-keychain "$SSH_KEY"

	log "GitHub login (say yes when it offers to upload the SSH key)"
	gh auth status >/dev/null 2>&1 || gh auth login --hostname github.com --git-protocol ssh --web

	log "Dotfiles"
	[ -d "$DOTFILES_DIR/.git" ] || git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
	grep -q MACOS_PACKAGES "$DOTFILES_DIR/install.sh" || die "the dotfiles clone has no macOS support yet; push it from Linux, then git pull"
	"$(brew --prefix)/bin/bash" "$DOTFILES_DIR/install.sh" --backup

	log "Header bar (replaces the macOS menu bar, which then shows on hover)"
	brew install FelixKratz/formulae/sketchybar
	brew services start sketchybar
	osascript -e 'tell application "System Events" to set autohide menu bar of dock preferences to true' ||
		warn "could not auto-hide the menu bar; set it in System Settings"

	# The token only raises GitHub's download limit for mise.
	GITHUB_TOKEN="$(gh auth token)" mise install || warn "some mise tools failed; rerun: mise install"

	log "Next: allow this Mac on the Linux machine. Run this there:"
	printf "echo '%s' >> ~/.ssh/authorized_keys\n" "$(cat "$SSH_KEY.pub")"
}

step_link() {
	local target="${1:-}" user host cloudflared_bin
	case "$target" in
	?*@?*) ;;
	*) die "usage: setup-mac.sh link <user@host>" ;;
	esac
	user="${target%%@*}"
	host="${target#*@}"
	cloudflared_bin="$(command -v cloudflared)" || die "cloudflared is missing; run the base step"

	if grep -qsx "Host $SSH_ALIAS" "$HOME/.ssh/config"; then
		echo "$SSH_ALIAS is already in ~/.ssh/config; leaving it as it is"
	else
		cat >>"$HOME/.ssh/config" <<EOF

Host $SSH_ALIAS
  HostName $host
  User $user
  IdentityFile $SSH_KEY
  IdentitiesOnly yes
  ProxyCommand $cloudflared_bin access ssh --hostname %h
  ControlMaster auto
  ControlPath ~/.ssh/cm-%C
  ControlPersist 10m
EOF
		chmod 600 "$HOME/.ssh/config"
	fi
	log "Testing (a browser window may ask for your Cloudflare Access code)"
	ssh "$SSH_ALIAS" true </dev/null || die "SSH failed; is this Mac's public key in authorized_keys on Linux?"
	echo "connected"
}

# Prints a JSON array: {name,value} for secrets, {name,path} for credential files.
read_linux_env() {
	ssh "$SSH_ALIAS" bash -s <<'REMOTE'
set -eu
env_file="$HOME/.config/dotfiles-private/env.sh"
[ -r "$env_file" ] || { echo "no $env_file" >&2; exit 1; }
. "$env_file"
{
for name in $(grep -oE '^export [A-Z0-9_]+' "$env_file" | cut -d' ' -f2 | sort -u); do
	value="${!name:-}"
	case "$value" in
	"") echo "skipped $name: empty" >&2 ;;
	"$HOME"/*)
		if [ -f "$value" ]; then
			name="$name" path="${value#"$HOME"/}" jq -nc '{name: env.name, path: env.path}'
		else
			echo "skipped $name: its file does not exist on Linux" >&2
		fi
		;;
	*) name="$name" value="$value" jq -nc '{name: env.name, value: env.value}' ;;
	esac
done
# Key files that agent configs read by path.
for path in opencode-authorization-header pi-authorization-header pi.env; do
	path=".config/artifact-server-deploy/$path"
	if [ -f "$HOME/$path" ]; then path="$path" jq -nc '{path: env.path}'; fi
done
} | jq -s .
REMOTE
}

step_secrets() {
	local payload item vault_id item_id name path failed=0 count=0
	require_filevault
	require_link
	op vault list >/dev/null || die "turn on 1Password > Settings > Developer > Integrate with 1Password CLI, then retry"

	log "Reading secrets from Linux"
	payload="$(read_linux_env)"
	[ "$(printf '%s' "$payload" | jq '[.[] | select(.value)] | length')" -gt 0 ] || die "no secrets found on Linux"

	log "Saving to 1Password item \"$OP_ITEM\""
	if item="$(op item get "$OP_ITEM" --format json 2>/dev/null)"; then
		echo "item already exists; keeping it (delete it in 1Password to import again)"
	else
		item="$(printf '%s' "$payload" | jq --arg title "$OP_ITEM" '{
			title: $title, category: "SECURE_NOTE",
			fields: [.[] | select(.value) | {id: .name, label: .name, type: "CONCEALED", value: .value}]
		}' | op item create --format json -)"
	fi
	item_id="$(printf '%s' "$item" | jq -er .id)"
	vault_id="$(printf '%s' "$item" | jq -er .vault.id)"
	unset item

	log "Writing $PRIVATE_DIR/env.sh (references only, no values)"
	mkdir -p "$PRIVATE_DIR"
	(
		umask 077
		printf '%s' "$payload" | jq -r --arg ref "op://$vault_id/$item_id" \
			'.[] | select(.value) | "export \(.name)='\''{{ \($ref)/\(.name) }}'\''"' >"$PRIVATE_DIR/env.1password"
		cat >"$PRIVATE_DIR/env.sh" <<'EOF'
# Written by setup-mac.sh. Holds no secrets: 1Password fills in env.1password.
if [ -z "${DOTFILES_ENV_LOADED:-}" ] && command -v op >/dev/null 2>&1; then
  if _dotfiles_env="$(op inject --strict -i "$HOME/.config/dotfiles-private/env.1password")"; then
    eval "$_dotfiles_env"
    export DOTFILES_ENV_LOADED=1
  fi
  unset _dotfiles_env
fi
EOF
		printf '%s' "$payload" | jq -r '.[] | select(.path and .name) | "export \(.name)=\"$HOME/\(.path)\""' >>"$PRIVATE_DIR/env.sh"
	)

	# Programs need these credentials as real files, so they are copied as files.
	while IFS= read -r path <&3; do
		[ -n "$path" ] || continue
		mkdir -p "$(dirname "$HOME/$path")"
		(umask 077 && ssh "$SSH_ALIAS" "cat -- $(printf '%q' "$path")" </dev/null >"$HOME/$path")
		echo "copied ~/$path"
	done 3< <(printf '%s' "$payload" | jq -r '.[] | select(.path) | .path')

	log "Checking every value against Linux"
	unset DOTFILES_ENV_LOADED
	# shellcheck disable=SC1091
	. "$PRIVATE_DIR/env.sh"
	while IFS= read -r name <&3; do
		count=$((count + 1))
		if [ "${!name:-}" != "$(printf '%s' "$payload" | name="$name" jq -r '.[] | select(.name == env.name) | .value')" ]; then
			warn "$name differs"
			failed=1
		fi
	done 3< <(printf '%s' "$payload" | jq -r '.[] | select(.value) | .name')
	[ "$failed" -eq 0 ] || die "1Password does not match Linux"
	echo "all $count values match"
}

# Writes stdin to a config file, keeping a copy of any different file already there.
put_config() {
	local target="$HOME/$1" content
	content="$(cat)"
	[ -n "$content" ] || { warn "nothing to write for ~/$1"; return 0; }
	mkdir -p "$(dirname "$target")"
	if [ -f "$target" ]; then
		[ "$(cat "$target")" != "$content" ] || { echo "unchanged ~/$1"; return 0; }
		cp -p "$target" "$target.before-setup-mac"
	fi
	printf '%s\n' "$content" >"$target"
	echo "wrote ~/$1"
}

linux_file() { ssh "$SSH_ALIAS" "cat -- $(printf '%q' "$1")" </dev/null; }

# Keeps only the Codex tables that make sense on another machine: no Linux paths,
# no trusted projects, no hooks (git-ai adds its own), no Linux-only agent browser.
portable_codex_config() {
	awk '
		function flush() {
			if (buf !~ /\/home\/|\/usr\/lib\/|127\.0\.0\.1:9333/ && buf !~ /^\[+(hooks|shell_environment_policy)/) printf "%s", buf
			buf = ""
		}
		/^\[/ { flush() }
		/^use_linux_sandbox_bwrap/ { next }
		{ buf = buf $0 "\n" }
		END { flush() }'
}

brew_unless_present() {
	local command_name="$1"
	shift
	if command -v "$command_name" >/dev/null 2>&1; then
		echo "$command_name is already installed"
	else
		brew install "$@"
	fi
}

step_agents() {
	require_link
	if pgrep -f '/Applications/T3 Code' >/dev/null; then die "quit T3 Code first; it overwrites its settings while running"; fi

	log "Installing agents that mise did not install"
	eval "$(mise activate bash --shims)"
	brew_unless_present claude --cask claude-code
	brew_unless_present codex --cask codex
	brew_unless_present opencode opencode
	brew_unless_present pi pi-coding-agent
	brew_unless_present devin --cask devin-cli
	brew_unless_present slack --cask slack-cli
	brew_unless_present herdr herdr
	[ -d "/Applications/T3 Code (Beta).app" ] || brew install --cask t3-code
	if [ ! -x "$HOME/.local/bin/agy" ]; then
		curl -fsSL https://antigravity.google/cli/install.sh | bash || warn "Antigravity CLI was not installed"
	fi

	log "Settings (no logins, no history)"
	linux_file .codex/config.toml | portable_codex_config | put_config .codex/config.toml
	[ -e "$HOME/.codex/AGENTS.md" ] || ln -s "$DOTFILES_DIR/codex/.codex/AGENTS.md" "$HOME/.codex/AGENTS.md"
	linux_file .t3/userdata/settings.json | jq 'del(.defaultTheme, .defaultThemeSetAt)' | put_config .t3/userdata/settings.json
	linux_file .t3/userdata/client-settings.json | put_config .t3/userdata/client-settings.json
	linux_file .t3/userdata/keybindings.json | put_config .t3/userdata/keybindings.json

	log "MCP servers and skills"
	claude mcp get figma >/dev/null 2>&1 || claude mcp add --scope user --transport http figma https://mcp.figma.com/mcp
	claude mcp get mobbin >/dev/null 2>&1 || claude mcp add --scope user --transport http mobbin https://api.mobbin.com/mcp
	"$(brew --prefix)/bin/bash" "$DOTFILES_DIR/setup-ai-skills.sh" || warn "some skills failed; rerun: ~/dotfiles/setup-ai-skills.sh"

	if [ ! -x "$HOME/.git-ai/bin/git-ai" ]; then
		log "git-ai (adds its hooks to the agents above)"
		curl -fsSL https://usegitai.com/install.sh | bash || warn "git-ai was not installed"
	fi
}

list_linux_repos() {
	ssh "$SSH_ALIAS" bash -s <<'REMOTE'
for git_dir in "$HOME"/work/*/.git; do
	[ -d "$git_dir" ] || continue
	repo="${git_dir%/.git}"
	printf '%s|%s\n' "$(basename "$repo")" "$(git -C "$repo" remote get-url origin 2>/dev/null)"
done
REMOTE
}

# Streams a tar of the git-ignored env files in one repo. Tracked files come from the clone.
stream_env_files() {
	ssh "$SSH_ALIAS" bash -s -- "$(printf '%q' "$1")" <<'REMOTE'
cd "$HOME/work/$1" || exit 1
find . \( -name node_modules -o -name .git -o -name 'dist*' -o -name .claude \) -prune -o \
	-type f \( -name '.env*' -o -name '.dev.vars*' \) ! -name '*.example' -print0 |
	git check-ignore -z --stdin | tar -cf - --null -T -
REMOTE
}

step_projects() {
	local repos name url dir
	require_filevault
	require_link
	mkdir -p "$HOME/work"
	repos="$(list_linux_repos)"
	[ -n "$repos" ] || die "no repos found in ~/work on Linux"

	while IFS='|' read -r name url <&3; do
		dir="$HOME/work/$name"
		log "$name"
		if [ ! -d "$dir/.git" ]; then
			if ! git clone "${url:-$SSH_ALIAS:work/$name}" "$dir" </dev/null; then
				warn "could not clone $name"
				continue
			fi
		fi
		# Branches that were never pushed show up here as linux/<branch>.
		git -C "$dir" remote get-url linux >/dev/null 2>&1 || git -C "$dir" remote add linux "$SSH_ALIAS:work/$name"
		git -C "$dir" fetch --quiet linux </dev/null || warn "could not fetch Linux branches for $name"
		# -k keeps files that already exist on the Mac.
		(umask 077 && stream_env_files "$name" | tar --no-same-permissions -xkf - -C "$dir") || warn "could not copy env files for $name"
	done 3< <(printf '%s\n' "$repos")

	log "Not copied: stashes, uncommitted changes, and anything outside ~/work"
}

report() {
	local label="$1"
	shift
	if "$@" >/dev/null 2>&1; then
		printf '  ok       %s\n' "$label"
	else
		printf '  missing  %s\n' "$label"
	fi
}

# GitHub closes the session with status 1 even when the key works.
github_ssh() { [[ "$(ssh -T git@github.com </dev/null 2>&1)" == *"successfully authenticated"* ]]; }
gcloud_login() { [ -n "$(gcloud auth list --filter=status:ACTIVE --format='value(account)')" ]; }

step_check() {
	local agent
	eval "$(mise activate bash --shims)"
	PATH="$HOME/.local/bin:$HOME/.git-ai/bin:$PATH"
	report "FileVault" filevault_on
	report "GitHub over SSH" github_ssh
	report "gh login (gh auth login)" gh auth status
	report "gcloud login (gcloud auth login)" gcloud_login
	report "1Password CLI" op vault list
	for agent in claude codex opencode pi devin agy herdr git-ai; do
		report "$agent installed" command -v "$agent"
	done
	report "T3 Code installed" test -d "/Applications/T3 Code (Beta).app"
	report "env.sh in place" test -f "$PRIVATE_DIR/env.sh"
	report "Linux machine over SSH" ssh "$SSH_ALIAS" true
	echo
	echo "Sign in by hand: claude, codex, opencode, pi, devin, agy, T3 Code, cf, stripe, docker, gws-work, gws-personal, browsers."
}

main() {
	local step="${1:-}"
	case "$step" in
	base | link | secrets | agents | projects | check) ;;
	*)
		usage
		exit 2
		;;
	esac
	[ "$(uname -s)" = Darwin ] || die "this script is for macOS"
	load_brew || [ "$step" = base ] || die "run the base step first"
	shift
	"step_$step" "$@"
}

main "$@"
