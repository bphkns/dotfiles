# Homebrew (macOS) must be on PATH before the credentials below, which may use op.
for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [[ -x $brew_bin ]]; then
    eval "$("$brew_bin" shellenv)"
    break
  fi
done
unset brew_bin

# Load machine-local credentials without storing them in the dotfiles repository.
private_env="${XDG_CONFIG_HOME:-$HOME/.config}/dotfiles-private/env.sh"
if [[ -r $private_env ]]; then
  source "$private_env"
fi
unset private_env
