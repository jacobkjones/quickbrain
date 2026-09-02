#!/usr/bin/env bash
# List closed-session artifacts newer than N days (default 14).
set -euo pipefail
DAYS="${1:-14}"
echo "# Transcripts modified in the last ${DAYS} days"
echo

list_glob() {
  local label="$1"
  shift
  echo "## ${label}"
  local found=0
  for pat in "$@"; do
    [[ -e "$pat" ]] || continue
    while IFS= read -r -d '' f; do
      echo "$f"
      found=1
    done < <(find "$pat" -type f \( -name '*.jsonl' -o -name '*.jsonl.zst' -o -name 'summary.json' -o -name 'updates.jsonl' -o -name 'chat_history.jsonl' \) -mtime "-${DAYS}" -print0 2>/dev/null || true)
  done
  if [ "$found" -eq 0 ]; then
    echo "(none)"
  fi
  echo
}

list_glob "Grok" "$HOME/.grok/sessions"
list_glob "Claude Code" "$HOME/.claude/projects"
list_glob "Codex" "$HOME/.codex/sessions"
list_glob "Pi" "$HOME/.pi/agent/sessions"
list_glob "Cursor" "$HOME/.cursor"
list_glob "Gemini CLI" "$HOME/.gemini"

echo "## OpenCode (sqlite)"
if [ -f "$HOME/.local/share/opencode/opencode.db" ]; then
  sqlite3 "$HOME/.local/share/opencode/opencode.db" \
    "SELECT id || '  ' || COALESCE(title,'') || '  ' || COALESCE(directory,'') FROM session ORDER BY id DESC LIMIT 30;" \
    2>/dev/null || echo "(could not query opencode.db)"
else
  echo "(no opencode.db)"
fi
echo

echo "## Codex thread index (sqlite)"
if [ -f "$HOME/.codex/state_5.sqlite" ]; then
  sqlite3 "$HOME/.codex/state_5.sqlite" \
    "SELECT id || '  ' || COALESCE(title,'') || '  ' || COALESCE(rollout_path,'') FROM threads ORDER BY updated_at DESC LIMIT 30;" \
    2>/dev/null || echo "(could not query state_5.sqlite)"
else
  echo "(no state_5.sqlite)"
fi
echo

echo "## Warp"
echo "No reliable local transcript glob. Check ~/.local/share/warp-terminal/ or skip."
