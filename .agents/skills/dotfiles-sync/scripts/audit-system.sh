#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -f "$SCRIPT_DIR/../../../../import.sh" ]; then
  DOTFILES_DIR="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
else
  DOTFILES_DIR="${DOTFILES_DIR:-$HOME/Work/personal/configFiles}"
fi

if [ ! -f "$DOTFILES_DIR/import.sh" ]; then
  echo "ERROR: Could not locate configFiles repo at $DOTFILES_DIR" >&2
  exit 1
fi

print_list() {
  local prefix="$1"
  local items="$2"
  while IFS= read -r item; do
    [ -n "$item" ] && printf '  %s %s\n' "$prefix" "$item"
  done <<< "$items"
}

echo "=== 1. DOTFILES LINK & SKILL SYNC STATUS ==="
"$DOTFILES_DIR/import.sh"

echo ""
echo "=== 2. GIT STATUS ($DOTFILES_DIR) ==="
git -C "$DOTFILES_DIR" status -sb

echo ""
echo "=== 3. AUR / FOREIGN PACKAGES vs packages-aur.txt ==="
if command -v pacman &>/dev/null && [ -f "$DOTFILES_DIR/packages-aur.txt" ]; then
  missing_aur="$(comm -23 <(pacman -Qqem | sort) <(grep -vE '^\s*(#|$)' "$DOTFILES_DIR/packages-aur.txt" | sort))"
  extra_aur="$(comm -13 <(pacman -Qqem | sort) <(grep -vE '^\s*(#|$)' "$DOTFILES_DIR/packages-aur.txt" | sort))"
  if [ -n "$missing_aur" ]; then
    echo "Installed foreign packages NOT in packages-aur.txt:"
    print_list "+" "$missing_aur"
  else
    echo "  [OK] All installed foreign packages are listed in packages-aur.txt"
  fi
  if [ -n "$extra_aur" ]; then
    echo "Listed in packages-aur.txt but NOT installed as foreign (may be in pacman repo or uninstalled):"
    print_list "?" "$extra_aur"
  fi
else
  echo "  [SKIP] pacman or packages-aur.txt unavailable"
fi

echo ""
echo "=== 4. RECENT EXPLICIT PACMAN INSTALLS (LAST 30 DAYS) NOT IN MANIFESTS ==="
if command -v pacman &>/dev/null && [ -r /var/log/pacman.log ] && [ -f "$DOTFILES_DIR/packages.txt" ]; then
  cutoff_date="$(date -d '30 days ago' +%Y-%m-%d)"
  tracked_pkgs="$(cat "$DOTFILES_DIR/packages.txt" "$DOTFILES_DIR/packages-aur.txt" 2>/dev/null | grep -vE '^\s*(#|$)' | sort -u)"
  explicit_pkgs="$(pacman -Qqe | sort -u)"
  recent_installed="$(awk -v cutoff="$cutoff_date" '
    /\[ALPM\] installed / {
      d = substr($1, 2, 10)
      if (d >= cutoff) print $4
    }
  ' /var/log/pacman.log | sort -u)"
  recent_explicit="$(comm -12 <(printf '%s\n' "$recent_installed") <(printf '%s\n' "$explicit_pkgs"))"
  untracked_recent="$(comm -23 <(printf '%s\n' "$recent_explicit") <(printf '%s\n' "$tracked_pkgs"))"
  if [ -n "$untracked_recent" ]; then
    echo "Explicitly installed in last 30 days and NOT in packages.txt / packages-aur.txt:"
    print_list "+" "$untracked_recent"
  else
    echo "  [OK] No untracked explicit installs in the last 30 days"
  fi
else
  echo "  [SKIP] /var/log/pacman.log or packages.txt unavailable"
fi

echo ""
echo "=== 5. MISE GLOBAL TOOLS vs mise/config.toml ==="
if command -v mise &>/dev/null; then
  mise ls --global 2>/dev/null || true
else
  echo "  [SKIP] mise not found"
fi
