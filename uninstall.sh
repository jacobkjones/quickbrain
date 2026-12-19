#!/usr/bin/env bash
# Remove Quickbrain harness wiring. Does not delete the wiki.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/harnesses.sh
source "$ROOT/lib/harnesses.sh"

if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required to strip marked blocks from harness files." >&2
  exit 1
fi

echo "Removing Quickbrain symlinks and marked blocks (wiki is kept)."
qb_unwire
if [[ "$(readlink "$HOME/.local/bin/quickbrain" || true)" == "$QB_DATA/bin/quickbrain" ]]; then
  rm "$HOME/.local/bin/quickbrain"
fi

SERVICE="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.service"
if command -v systemctl >/dev/null 2>&1 && [[ -f "$SERVICE" ]] && \
    grep -Fq '# Managed by Quickbrain' "$SERVICE"; then
  systemctl --user disable --now quickbrain-keeper.timer 2>/dev/null || true
  rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.timer" \
    "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.service"
  systemctl --user daemon-reload 2>/dev/null || true
fi

echo "Left in place:"
echo "  wiki/config: ${XDG_CONFIG_HOME:-$HOME/.config}/quickbrain/config"
echo "  rendered:    $QB_DATA"
echo "Delete those yourself if you want a full wipe."
