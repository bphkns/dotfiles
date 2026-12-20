# Omarchy dotfiles

Personal Omarchy configuration managed with
[GNU Stow](https://www.gnu.org/software/stow/). The portable installer links
all app configurations by default, including **Herdr** (`herdr`).

## Set up the ProArt P16

Start from a working Omarchy installation using the same Linux username
(`bikash`):

```bash
omarchy pkg add git stow
git clone git@github.com:bphkns/dotfiles.git ~/dotfiles
cd ~/dotfiles

# Inspect conflicts without changing anything.
./install.sh --dry-run

# Preserve stock/existing files, then replace them with Stow links.
./install.sh --backup
```

Conflicting files are moved to:

```text
~/.local/state/dotfiles/backups/<timestamp>/
```

The installer uses `--no-folding`, so account files and other machine-local
state can safely coexist beside the managed links.

## What is stowed

The default install includes every portable package in the repository:

- Desktop: `omarchy-shell`, `xdph`, `omarchy-hooks`, `fontconfig`,
  `desktop-defaults`, `hypr-bindings`, `wireplumber`
- Terminals and shells: `alacritty`, `ghostty`, `tmux`, `zellij`, `bash`,
  `zsh`, `shell-profile`, `starship`
- Editors and developer tools: `nvim`, `mise`, `bat`, `btop`, `lazygit`,
  `mcphub`, `git`, `gh`, `cf`, `zed`, `ccstatusline`, `local-bin`
- AI tools: `claude`, `codex`, `opencode`, `pi`, `ai-skills`
- Other apps: **`herdr`**
- macOS only: `aerospace` (tiling), `sketchybar` (Omarchy-style header)

The tracked Mise configuration is linked to `~/.config/mise/config.toml`, and
Herdr's portable configuration is linked to `~/.config/herdr/config.toml`.
Authentication, session history, logs, and machine-local integrations remain
local. The Git package adds a portable include while leaving credential helpers
and Git-AI runtime settings in `~/.config/git/config`.

Install or refresh only selected packages by naming them:

```bash
./install.sh --backup ai-skills herdr hypr-bindings omarchy-shell mise nvim ghostty
```

With `omarchy-shell`, the script also clones the shell plugins that
`shell.json` uses (`OMARCHY_SHELL_PLUGINS` in `install.sh`) when they are
missing, with `omarchy plugin add --yes`. Add a plugin's id and git URL there
when you add it to the bar.

The script links configuration; it does not install every application. Create
the private shell environment from the secret-free template and fill it only
with newly rotated credentials:

```bash
install -m 600 ~/.config/dotfiles-private/env.sh.example \
  ~/.config/dotfiles-private/env.sh
${EDITOR:-nano} ~/.config/dotfiles-private/env.sh
source ~/.zprofile
```

Then install configured Mise tools as needed:

```bash
mise install
```

Install public AI skills and fetch licensed ui.sh skills after setting your
local `UIDOTSH_TOKEN`:

```bash
./setup-ai-skills.sh
```

The token and licensed ui.sh skill bodies are never committed. See
[`docs/ai-skills.md`](docs/ai-skills.md) for the complete inventory and source
policy.

Then apply running-app configuration:

```bash
hyprctl reload
hyprctl configerrors
omarchy restart xcompose
omarchy restart audio
omarchy restart shell
omarchy restart terminal
omarchy restart tmux
systemctl --user restart xdg-desktop-portal-hyprland xdg-desktop-portal
```

## AI configuration

Claude settings in `claude/.claude/settings.json` set effort to `high`, including
`CLAUDE_CODE_EFFORT_LEVEL` so the level applies across models and subagents.
Codex and Pi keep their own reasoning levels.

Chrome DevTools MCP runs as `npx -y chrome-devtools-mcp@latest`. Its portable
entries live in `codex/.codex/config.toml` and
`pi/.pi/agent/mcp-adapter.json` (Pi uses `pi-mcp-adapter`). Claude keeps user MCP
servers in its machine-local `~/.claude.json`; register it on each machine:

```bash
claude mcp add --scope user chrome-devtools -- npx -y chrome-devtools-mcp@latest
```

Restart Claude and Codex, and run `/reload` in Pi after changing MCP config.
The `@latest` tag intentionally follows upstream releases.

## ProArt P16 hardware safety

The portable `hypr-bindings` package installs only personal Lua shortcuts.
Input and monitor settings use Omarchy's Quattro defaults, including automatic
monitor detection.

The Intel BE200 suspend scripts under [`omarchy/`](omarchy/) are documented for
the Lenovo Yoga only. Do **not** run them on the ProArt P16 without first
confirming that its Wi-Fi hardware and failure mode match.

## Setting up a Mac

`scripts/setup-mac.sh` installs Homebrew, the macOS packages, coding agents and
repos, and moves secrets from the Linux machine into 1Password. Run it without
arguments to see its steps.

To run it yourself:

```bash
curl -fsSL https://raw.githubusercontent.com/bphkns/dotfiles/main/scripts/setup-mac.sh -o ~/setup-mac.sh
bash ~/setup-mac.sh base
```

To have an agent guide you through it, install Claude Code and start it with the
prompt below. If the prompt is gone after the first sign-in, run the second line
again.

```bash
curl -fsSL https://claude.ai/install.sh | bash
~/.local/bin/claude "$(curl -fsSL https://raw.githubusercontent.com/bphkns/dotfiles/main/README.md | sed -n '/^Set up this new personal Mac/,/^Finish with/p')"
```

The prompt:

```text
Set up this new personal Mac from my Linux machine, using my script. Both machines stay in use. Be concise.

Script: https://raw.githubusercontent.com/bphkns/dotfiles/main/scripts/setup-mac.sh
Linux SSH: bikash@ssh.thewebkernel.com (through Cloudflare Access, keys only). It must be on and awake.

The script passed in a simulated Mac but has never run on a real one. Homebrew, the app installers, the Cloudflare login and 1Password were only stubbed, so expect possible problems there.

Rules
- Never print, log or ask me to paste secret values. Refer to secrets by name only. Don't open env.sh values, .env*, .dev.vars*, credential files or private keys.
- Don't weaken a safety check (FileVault, key passphrase, 1Password comparison) to get past an error.
- Don't change anything on the Linux machine. If something must be run there, give me the command.
- If a step fails, find the cause, then rerun that step; every step is safe to rerun. If the script needs a fix, show me the diff. Don't commit or push without my OK.
- Ask me before deleting or overwriting anything the script didn't create.

Steps, in order
1. Download the script to ~/setup-mac.sh and read it fully. Check `fdesetup status`. If FileVault is off, have me turn it on.
2. Have me run these myself in Terminal, one at a time, because they need passwords, browser logins or 1Password approval. Wait for me after each one, and check the result without reading secrets.
   a. bash ~/setup-mac.sh base
      Use a real passphrase for the SSH key. Say yes to uploading it to GitHub. At the end it prints an authorized_keys line, which I run on Linux.
   b. ssh -T git@github.com
      Accept the host key only if it matches GitHub's published fingerprint.
   c. bash ~/setup-mac.sh link bikash@ssh.thewebkernel.com
   d. Before secrets, ask me whether I have: replaced any expired or exposed keys on Linux (the script copies whatever is there), signed in to the 1Password app, and turned on Settings > Developer > Integrate with 1Password CLI.
   e. bash ~/setup-mac.sh secrets
      Success is "all N values match".
3. Run these yourself. If one needs a password or a terminal prompt, hand it to me.
   a. bash ~/setup-mac.sh agents (T3 Code must be closed)
   b. bash ~/setup-mac.sh projects
   c. bash ~/setup-mac.sh check
4. Verify for real:
   - A new login shell starts without errors, and the variables named in ~/.config/dotfiles-private/env.1password are set (names only).
   - claude, codex, opencode, pi, devin, agy, herdr and git-ai each print a version.
   - Each repo in ~/work has its env files, plus a `linux` remote with linux/<branch> refs.
5. Walk me through the manual sign-ins: claude, codex, opencode, pi, devin, agy, T3 Code, gcloud, cf, stripe, docker, gws-work, gws-personal, browsers.

Not copied, so don't report these as failures: git stashes, uncommitted changes, anything outside ~/work, agent logins and chat history, clauth.

Finish with a short list: what works, what failed and why, what I still need to do, and what you couldn't verify.
```

## Secrets and machine-local state

Authentication files, credentials, tokens, caches, generated backups, and
agent runtime state are ignored. `~/.zprofile` only loads the ignored,
mode-600 `~/.config/dotfiles-private/env.sh`; the repository contains a
secret-free example. Rotate exposed credentials before placing replacement
values there. Sign in again on each machine instead of copying application
sessions into Git.

## Updating another machine

```bash
cd ~/dotfiles
git pull --ff-only
./install.sh --backup
mise install
./setup-ai-skills.sh
```
