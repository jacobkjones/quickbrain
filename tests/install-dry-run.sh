#!/usr/bin/env bash
# Smoke-test install.sh in a fake HOME. Does not touch the real user profile.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/quickbrain-test.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

export HOME="$TMP/home"
unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME
mkdir -p "$HOME/.grok" "$HOME/.claude" "$HOME/.codex" "$HOME/.warp"
printf '# existing Codex instructions\nDo not clobber me.\n' >"$HOME/.codex/AGENTS.md"
printf '# Warp\nKeep me.\n' >"$HOME/.warp/WARP.md"

WIKI="$TMP/wiki"
bash "$ROOT/install.sh" --yes --wiki "$WIKI" \
  --name "Ada Lovelace" \
  --work "mathematician and programmer" \
  --projects "analytical engine, notes archive" \
  --people "Charles Babbage" \
  --prefs "Prefer precise language"

# Wiki seed
test -f "$WIKI/Concepts/How Quickbrain Works.md"
test -f "$WIKI/Entities/Ada Lovelace.md"
test -f "$WIKI/Projects/analytical engine.md"
test -f "$WIKI/Entities/Charles Babbage.md"
test -f "$WIKI/Preferences/Agent defaults.md"
grep -q 'How Quickbrain Works' "$WIKI/Brain Index.md"
grep -q 'Ada Lovelace' "$WIKI/Brain Index.md"

# Wiring
test -L "$HOME/.grok/rules/brain.md"
test -L "$HOME/.grok/skills/brain-keeper"
test -L "$HOME/.claude/rules/brain.md"
test -L "$HOME/.agents/skills/brain-keeper"
grep -q "$WIKI" "$HOME/.local/share/quickbrain/rules/brain.md"
grep -q 'never the whole job' "$HOME/.local/share/quickbrain/rules/brain.md"

# Do not clobber existing AGENTS.md / WARP.md
grep -q 'Do not clobber me' "$HOME/.codex/AGENTS.md"
grep -q 'quickbrain:start' "$HOME/.codex/AGENTS.md"
grep -q 'Keep me' "$HOME/.warp/WARP.md"
grep -q 'quickbrain:start' "$HOME/.warp/WARP.md"

# Uninstall keeps wiki, strips markers
bash "$ROOT/uninstall.sh"
test -f "$WIKI/Concepts/How Quickbrain Works.md"
! grep -q 'quickbrain:start' "$HOME/.codex/AGENTS.md"
grep -q 'Do not clobber me' "$HOME/.codex/AGENTS.md"

echo "OK $TMP"
