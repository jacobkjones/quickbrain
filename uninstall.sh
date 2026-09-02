#!/usr/bin/env bash
# Remove Quickbrain harness wiring. Does not delete the wiki.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/harnesses.sh
source "$ROOT/lib/harnesses.sh"

echo "Removing Quickbrain symlinks and marked blocks (wiki is kept)."
qb_unwire

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now quickbrain-keeper.timer 2>/dev/null || true
  rm -f "$HOME/.config/systemd/user/quickbrain-keeper.timer" \
    "$HOME/.config/systemd/user/quickbrain-keeper.service"
  systemctl --user daemon-reload 2>/dev/null || true
fi

echo "Left in place:"
echo "  wiki:        see ~/.config/quickbrain/config"
echo "  rendered:    ~/.local/share/quickbrain"
echo "Delete those yourself if you want a full wipe."
