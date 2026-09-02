#!/usr/bin/env bash
# Optional nightly Quickbrain dream. Reads ~/.config/quickbrain/config.
set -euo pipefail

export HOME="${HOME:-$(eval echo ~)}"
export PATH="${HOME}/.local/share/mise/shims:${HOME}/.local/bin:/usr/local/bin:/usr/bin:${PATH}"

if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash --shims)" 2>/dev/null || true
fi

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/quickbrain/config"
if [[ ! -f "$CONFIG" ]]; then
  echo "quickbrain config missing: $CONFIG" >&2
  exit 1
fi

WIKI="$(sed -n 's/^wiki=//p' "$CONFIG" | head -1)"
if [[ -z "$WIKI" || ! -d "$WIKI" ]]; then
  echo "wiki path missing or not a directory: $WIKI" >&2
  exit 1
fi

LOGDIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickbrain"
mkdir -p "$LOGDIR"
LOG="$LOGDIR/nightly-$(date +%Y%m%d-%H%M%S).log"
ln -sfn "$LOG" "$LOGDIR/latest.log"

PROMPT='Update the brain. Invoke the brain-keeper skill and run a full dream cycle.

Crawl closed transcripts from ALL local harnesses listed in the skill (skip any path that does not exist). Only ingest sources newer than the last Brain Changelog date. Write only under the configured Quickbrain wiki. If the Obsidian CLI is unavailable, edit the markdown files directly. Cite or omit. Do not store secrets. When finished, list harnesses scanned, session counts, and pages created or updated.'

run_agent() {
  local bin="$1"
  shift
  echo "agent=$bin $*"
  exec "$bin" "$@"
}

{
  echo "=== quickbrain nightly $(date -Is) ==="
  echo "wiki=$WIKI"
  echo

  if command -v grok >/dev/null 2>&1; then
    run_agent grok -p "$PROMPT" \
      --cwd "$WIKI" \
      --always-approve \
      --permission-mode bypassPermissions \
      --max-turns 80 \
      --no-auto-update \
      --output-format plain
  elif command -v claude >/dev/null 2>&1; then
    run_agent claude -p "$PROMPT" --output-format text
  else
    echo "no grok or claude on PATH; skip nightly" >&2
    exit 1
  fi
} >>"$LOG" 2>&1
