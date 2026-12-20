#!/usr/bin/env bash
set -Eeuo pipefail

DOTFILES_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
install_upstream=1
fetch_ui=0
install_dependencies=1
configure_mcp=1

usage() {
	cat <<'EOF'
Usage: ./setup-ai-skills.sh [options]

Install source-managed AI skills, optionally fetch licensed ui.sh skills, and
expose the shared skill directory to Claude Code. Run after `mise install`.

Options:
  --skip-upstream       Do not install public skills from their Git sources
  --with-ui             Fetch licensed ui.sh skills (requires UIDOTSH_TOKEN)
  --skip-ui             Do not fetch licensed ui.sh skills (default)
  --skip-dependencies   Do not install helper dependencies inside skills
  --skip-mcp            Do not configure Claude's uidotsh MCP server
  -h, --help            Show this help
EOF
}

log() {
	printf 'ai-skills: %s\n' "$*"
}

warn() {
	printf 'ai-skills: warning: %s\n' "$*" >&2
}

while (($#)); do
	case "$1" in
	--skip-upstream)
		install_upstream=0
		;;
	--with-ui)
		fetch_ui=1
		;;
	--skip-ui)
		fetch_ui=0
		;;
	--skip-dependencies)
		install_dependencies=0
		;;
	--skip-mcp)
		configure_mcp=0
		;;
	-h | --help)
		usage
		exit 0
		;;
	*)
		printf 'ai-skills: error: unknown option: %s\n' "$1" >&2
		exit 2
		;;
	esac
	shift
done

if command -v skills >/dev/null 2>&1; then
	skills_command=(skills)
elif command -v npx >/dev/null 2>&1; then
	skills_command=(npx --yes skills@latest)
else
	printf 'ai-skills: error: skills CLI is unavailable; run `mise install` first\n' >&2
	exit 1
fi

non_claude_agent_arguments=(
	--agent codex
	--agent gemini-cli
	--agent github-copilot
	--agent opencode
)
agent_arguments=(--agent claude-code "${non_claude_agent_arguments[@]}")

install_all_from() {
	local source="$1"
	shift
	log "installing skills from $source"
	"${skills_command[@]}" add "$source" \
		--global \
		--skill '*' \
		"$@" \
		--yes
}

install_selected_from() {
	local source="$1"
	shift
	local skill
	local -a skill_arguments=()

	for skill in "$@"; do
		skill_arguments+=(--skill "$skill")
	done

	log "installing selected skills from $source"
	"${skills_command[@]}" add "$source" \
		--global \
		"${skill_arguments[@]}" \
		"${agent_arguments[@]}" \
		--yes \
		--full-depth
}

if ((install_upstream)); then
	install_selected_from vercel-labs/skills find-skills
	install_selected_from vercel-labs/agent-browser agent-browser
	install_selected_from https://github.com/plannotator/artifact-server/tree/v0.1.2/skills/artifact-server artifact-server
	install_selected_from mattpocock/skills \
		grill-me \
		handoff \
		improve-codebase-architecture \
		prototype \
		setup-matt-pocock-skills \
		tdd \
		triage
	install_all_from gokapso/agent-skills "${agent_arguments[@]}"
	install_all_from nicobailon/visual-explainer "${agent_arguments[@]}"
	# Claude Code gets Cloudflare's skills and MCP server from its plugin.
	install_all_from cloudflare/skills "${non_claude_agent_arguments[@]}"
	if command -v claude >/dev/null 2>&1; then
		log "installing the Cloudflare plugin for Claude Code"
		claude plugin marketplace add cloudflare/skills
		claude plugin install cloudflare@cloudflare
	fi
fi

if ((fetch_ui)); then
	if [[ -n ${UIDOTSH_TOKEN:-} ]]; then
		ui_destination="$HOME/.agents/skills"
		legacy_ui_root="$DOTFILES_DIR/agents/.agents/skills"
		legacy_probe="$ui_destination/add-dark-mode/SKILL.md"
		if [[ -L $legacy_probe ]] && resolved_probe=$(readlink -f -- "$legacy_probe"); then
			if [[ $resolved_probe == "$legacy_ui_root/"* ]]; then
				ui_destination=$legacy_ui_root
				log "using the legacy ignored ui.sh skill cache"
			fi
		fi

		python3 "$DOTFILES_DIR/scripts/fetch-ui-skills.py" \
			--destination "$ui_destination"
	else
		warn "UIDOTSH_TOKEN is not set; licensed ui.sh skills were skipped"
	fi
fi

if ((configure_mcp)) && command -v claude >/dev/null 2>&1; then
	if ! claude mcp get uidotsh >/dev/null 2>&1; then
		log "configuring uidotsh MCP for Claude Code"
		claude mcp add \
			--scope user \
			--transport http \
			uidotsh \
			'https://ui.sh/mcp?agent=claude' \
			--header 'Authorization: Bearer ${UIDOTSH_TOKEN}'
	fi
fi

# Pi discovers ~/.agents/skills directly; targeting it in the Skills CLI also
# copies skills to ~/.pi/agent/skills and causes name collisions.
# Claude Code uses ~/.claude/skills. Other configured harnesses discover the
# canonical ~/.agents/skills directory directly or are linked by the skills CLI.
mkdir -p "$HOME/.claude/skills"
cloudflare_plugin="$HOME/.claude/plugins/cache/cloudflare/cloudflare"
claude_skip_file="$DOTFILES_DIR/ai-skills/claude-skills-skip.txt"
for source in "$HOME/.agents/skills"/*; do
	[[ -d $source || -L $source ]] || continue
	name="${source##*/}"
	target="$HOME/.claude/skills/$name"

	# Kept out of Claude Code to keep its skill list small.
	if [[ -f $claude_skip_file ]] && grep -qxF -- "$name" "$claude_skip_file"; then
		if [[ -L $target ]]; then
			rm -- "$target"
		fi
		continue
	fi

	# Claude Code already has this skill from the Cloudflare plugin.
	if compgen -G "$cloudflare_plugin/*/skills/$name" >/dev/null; then
		continue
	fi

	if [[ -L $target && ! -e $target ]]; then
		rm -- "$target"
	fi
	if [[ ! -e $target && ! -L $target ]]; then
		ln -s "../../.agents/skills/$name" "$target"
	fi
done

# Expose dotfiles-managed personal skills (e.g. ship, release-check) to Codex and Antigravity (agy).
mkdir -p "$HOME/.codex/skills" "$HOME/.gemini/config/skills"
for skill_dir in "$DOTFILES_DIR/ai-skills/.agents/skills"/*; do
	[[ -d $skill_dir && -s $skill_dir/SKILL.md ]] || continue
	name="${skill_dir##*/}"
	canonical="$HOME/.agents/skills/$name"
	[[ -e $canonical ]] || ln -s "../../dotfiles/ai-skills/.agents/skills/$name" "$canonical"
	[[ -e "$HOME/.codex/skills/$name" || -L "$HOME/.codex/skills/$name" ]] || \
		ln -s "../../.agents/skills/$name" "$HOME/.codex/skills/$name"
	[[ -e "$HOME/.gemini/config/skills/$name" || -L "$HOME/.gemini/config/skills/$name" ]] || \
		ln -s "../../../.agents/skills/$name" "$HOME/.gemini/config/skills/$name"
done

if ((install_dependencies)); then
	if command -v npm >/dev/null 2>&1; then
		npm_command=(npm)
	elif command -v mise >/dev/null 2>&1; then
		npm_command=(mise exec node@25 -- npm)
	else
		npm_command=()
		warn "npm is unavailable; skill helper dependencies were skipped"
	fi

	if ((${#npm_command[@]})); then
		for name in automate-whatsapp integrate-whatsapp observe-whatsapp; do
			directory="$HOME/.agents/skills/$name"
			[[ -f $directory/package.json ]] || continue
			log "installing helper dependencies for $name"
			"${npm_command[@]}" install \
				--prefix "$directory" \
				--omit=dev \
				--ignore-scripts \
				--no-audit \
				--no-fund \
				--no-package-lock
		done
	fi
fi

missing=0
for directory in "$HOME/.agents/skills"/*; do
	[[ -d $directory || -L $directory ]] || continue
	if [[ ! -s $directory/SKILL.md ]]; then
		warn "missing SKILL.md: $directory"
		missing=1
	fi
done

((missing == 0)) || exit 1
python3 "$DOTFILES_DIR/pi/patch-rpiv-manifests.py"
log "setup complete"
