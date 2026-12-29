#!/usr/bin/env bash
set -euo pipefail

repo_url="${1:-${DOTFILES_REPO_URL:-}}"
plugin_url="${OMADOT_PLUGIN_URL:-$repo_url}"
if [[ -z "$repo_url" ]]; then
  printf 'Usage: %s <private-dotfiles-ssh-url>\n' "$0" >&2
  exit 2
fi

for tool in git jq curl gitleaks ssh-add; do
  if ! command -v "$tool" >/dev/null; then
    printf 'Missing prerequisite: %s. Install it, then rerun bootstrap.\n' "$tool" >&2
    exit 1
  fi
done
if [[ ! -S "${SSH_AUTH_SOCK:-}" ]] || ! ssh-add -l >/dev/null 2>&1; then
  printf 'No usable SSH agent key was found. Start ssh-agent, add your GitHub key with ssh-add, and verify repository access before continuing.\n' >&2
  read -r -p 'Continue with a Git SSH access check? [y/N] ' answer
  [[ "$answer" == [yY] ]] || exit 1
fi
git ls-remote "$repo_url" HEAD >/dev/null || {
  printf 'Private repository access failed. Add your public key to the Git host and confirm this repository is accessible.\n' >&2
  exit 1
}

if [[ ! -d "$HOME/.dotfiles" ]]; then
  git clone --bare "$repo_url" "$HOME/.dotfiles"
fi
dot=(/usr/bin/git --git-dir="$HOME/.dotfiles" --work-tree="$HOME")
"${dot[@]}" config --local status.showUntrackedFiles no
mkdir -p "$HOME/.dotfiles/info" "$HOME/.dotfiles/hooks"
exclude="$HOME/.dotfiles/info/exclude"
touch "$exclude"
for pattern in '.dotfiles/' '.config/omarchy/plugins/*' '*auth*' '*token*' '*secret*' '*credential*' '*.pem' '*.key' '.ssh/id_*' '.ssh/known_hosts' '.gemini/oauth_creds.json' '.gemini/google_accounts.json' '.gemini/tmp/' '.gemini/history/' '.gemini/antigravity-cli/' '.local/state/omadot/'; do
  grep -Fxq "$pattern" "$exclude" || printf '%s\n' "$pattern" >> "$exclude"
done
alias="alias dot='/usr/bin/git --git-dir=\$HOME/.dotfiles/ --work-tree=\$HOME'"
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  if [[ "$rc" == "$HOME/.bashrc" || -f "$rc" ]]; then
    touch "$rc"
    if ! grep -Fq 'alias dot=' "$rc"; then printf '\n%s\n' "$alias" >> "$rc"; fi
  fi
done

while IFS= read -r tracked; do
  [[ -n "$tracked" && -e "$HOME/$tracked" ]] || continue
  if ! cmp -s "$HOME/$tracked" <("${dot[@]}" show "HEAD:$tracked" 2>/dev/null); then
    backup="$HOME/.dotfiles-backup/$tracked"
    if [[ -e "$backup" || -L "$backup" ]]; then backup="$backup.bootstrap-$(date +%Y%m%d%H%M%S)"; fi
    mkdir -p "$(dirname "$backup")"
    mv "$HOME/$tracked" "$backup"
  fi
done < <("${dot[@]}" ls-tree -r --name-only HEAD)
"${dot[@]}" checkout
for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
  if [[ "$rc" == "$HOME/.bashrc" || -f "$rc" ]]; then
    touch "$rc"
    if ! grep -Fq 'alias dot=' "$rc"; then printf '\n%s\n' "$alias" >> "$rc"; fi
  fi
done

meta="$HOME/.local/share/dotfiles-meta"
if [[ -s "$meta/pkglist.txt" ]]; then sudo pacman -Syu --needed --noconfirm - < "$meta/pkglist.txt"; fi
if [[ -s "$meta/aurlist.txt" ]]; then
  command -v yay >/dev/null || { printf 'Install yay to restore AUR packages.\n' >&2; exit 1; }
  yay -S --needed --noconfirm - < "$meta/aurlist.txt"
fi

install -Dm755 "$HOME/bin/omadot" "$HOME/.local/bin/omadot"
"$HOME/.local/bin/omadot" install-hook
if [[ -f "$meta/omarchy-plugins.json" ]] && command -v omarchy >/dev/null; then
  jq -r '.. | objects | select((.builtin? // false) == false) | (.url // .gitUrl // empty)' "$meta/omarchy-plugins.json" | sort -u | while IFS= read -r url; do
    [[ -n "$url" && "$url" != "$plugin_url" ]] && omarchy plugin add "$url" --enable --yes || true
  done
fi
if command -v omarchy >/dev/null; then
  omarchy plugin add "$plugin_url" --enable --yes
  omarchy bar put local.omadot --section right
fi
if command -v omarchy-shell >/dev/null; then omarchy-shell shell rescanPlugins; fi
printf 'Bootstrap complete. Restart or reload the Omarchy shell if omadot is not yet visible.\n'
