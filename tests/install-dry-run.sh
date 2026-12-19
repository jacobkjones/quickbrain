#!/usr/bin/env bash
# Smoke-test install.sh in a fake HOME. Does not touch the real user profile.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/quickbrain-test.XXXXXX")"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT

export HOME="$TMP/home"
unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME
# Host harness CLIs must not leak into detection. Keep python3 + coreutils.
bash "$ROOT/tests/isolated-path.sh" "$TMP/bin"
export PATH="$TMP/bin"
mkdir -p "$HOME/.grok" "$HOME/.claude" "$HOME/.codex" "$HOME/.warp"
printf '# existing Codex instructions\nDo not clobber me.\n' >"$HOME/.codex/AGENTS.md"
printf '# Warp\nKeep me.\n' >"$HOME/.warp/WARP.md"

WIKI="$TMP/wiki"
LOG="$TMP/install.log"
bash "$ROOT/install.sh" --yes --wiki "$WIKI" \
  --name "Ada Lovelace" \
  --work "mathematician and programmer" \
  --projects "analytical engine, notes archive" \
  --people "Charles Babbage" \
  --prefs "Prefer precise language" | tee "$LOG"

grep -q 'Detected harnesses: grok claude codex warp' "$LOG"
! grep -Eq 'Detected harnesses:.*(pi|opencode|gemini|cursor)' "$LOG"
test ! -e "$HOME/.pi"
test ! -e "$HOME/.config/opencode"
test ! -e "$HOME/.gemini"
test ! -e "$HOME/.pi/agent/settings.json"

# Wiki seed
test -f "$WIKI/Concepts/How Quickbrain Works.md"
test -f "$WIKI/Entities/Ada Lovelace.md"
test -f "$WIKI/Projects/analytical engine.md"
test -f "$WIKI/Entities/Charles Babbage.md"
test -f "$WIKI/Preferences/Agent defaults.md"
grep -q 'How Quickbrain Works' "$WIKI/Brain Index.md"
grep -q 'Ada Lovelace' "$WIKI/Brain Index.md"
# Seed dates are install-time, not the author's checkout date.
TODAY="$(date +%F)"
grep -q "created: ${TODAY}" "$WIKI/Concepts/How Quickbrain Works.md"
! grep -q '__TODAY__' "$WIKI/Concepts/How Quickbrain Works.md"

# Wiring
test -L "$HOME/.grok/rules/brain.md"
test -L "$HOME/.grok/skills/brain-keeper"
test -L "$HOME/.claude/rules/brain.md"
test -L "$HOME/.agents/skills/brain-keeper"
grep -q "$WIKI" "$HOME/.local/share/quickbrain/rules/brain.md"
grep -q 'never the whole job' "$HOME/.local/share/quickbrain/rules/brain.md"
grep -q "$HOME/.local/share/quickbrain/skills/brain-keeper/keeper.py" \
  "$HOME/.local/share/quickbrain/skills/brain-keeper/SKILL.md"
! grep -q '__QUICKBRAIN_HOME__' "$HOME/.local/share/quickbrain/skills/brain-keeper/SKILL.md"
! grep -q '__WIKI_PATH__' "$HOME/.local/share/quickbrain/rules/brain.md"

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

# A machine with no harnesses must still finish (set -e used to abort after Gemini).
EMPTY_HOME="$TMP/home-empty"
export HOME="$EMPTY_HOME"
mkdir -p "$HOME"
bash "$ROOT/install.sh" --yes --wiki "$TMP/wiki-empty" | tee "$TMP/empty.log"
grep -q 'Detected harnesses: (none)' "$TMP/empty.log"
grep -q '^Installed.' "$TMP/empty.log"
test -f "$TMP/wiki-empty/Concepts/How Quickbrain Works.md"
test -L "$HOME/.agents/skills/brain-keeper"

# Pi is wired only when ~/.pi/agent exists, and must not edit settings.json
PI_HOME="$TMP/home-pi"
export HOME="$PI_HOME"
mkdir -p "$HOME/.pi/agent" "$HOME/.grok"
bash "$ROOT/install.sh" --yes --wiki "$TMP/wiki-pi" | tee "$TMP/pi.log"
grep -q 'Detected harnesses: grok pi' "$TMP/pi.log"
test -L "$HOME/.pi/agent/skills/brain-keeper"
test -f "$HOME/.pi/agent/AGENTS.md"
test ! -e "$HOME/.pi/agent/settings.json"

echo "OK $TMP"
