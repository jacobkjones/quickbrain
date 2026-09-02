# shellcheck shell=bash
# Detect local coding harnesses and install Quickbrain wiring without
# replacing a stranger's AGENTS.md / WARP.md / CLAUDE.md.

QB_MARKER_START="<!-- quickbrain:start -->"
QB_MARKER_END="<!-- quickbrain:end -->"
QB_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/quickbrain"

qb_present() {
  local dir="$1" bin="$2"
  [[ -d "$dir" ]] || command -v "$bin" >/dev/null 2>&1
}

qb_detect() {
  DETECTED=()
  qb_present "$HOME/.grok" grok && DETECTED+=(grok)
  qb_present "$HOME/.claude" claude && DETECTED+=(claude)
  qb_present "$HOME/.codex" codex && DETECTED+=(codex)
  qb_present "$HOME/.config/opencode" opencode && DETECTED+=(opencode)
  qb_present "$HOME/.pi" pi && DETECTED+=(pi)
  qb_present "$HOME/.warp" warp && DETECTED+=(warp)
  qb_present "$HOME/.cursor" cursor && DETECTED+=(cursor)
  qb_present "$HOME/.gemini" gemini && DETECTED+=(gemini)
}

qb_link() {
  local target="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ -L "$dest" ]]; then
      rm -f "$dest"
    elif [[ -d "$dest" ]]; then
      # Never rm -rf a real directory that is not our symlink.
      echo "  skip (exists, not a symlink): $dest" >&2
      return 1
    else
      # Dedicated rule filename we own (brain.md / quickbrain.mdc).
      rm -f "$dest"
    fi
  fi
  ln -sfn "$target" "$dest"
  echo "  $dest -> $target"
}

qb_upsert_marked() {
  local dest="$1" payload="$2"
  mkdir -p "$(dirname "$dest")"
  local block
  block=$(printf '%s\n%s\n%s\n' "$QB_MARKER_START" "$payload" "$QB_MARKER_END")
  if [[ ! -f "$dest" ]]; then
    printf '%s\n' "$block" >"$dest"
    echo "  wrote $dest"
    return
  fi
  python3 - "$dest" "$QB_MARKER_START" "$QB_MARKER_END" "$block" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
start, end, block = sys.argv[2], sys.argv[3], sys.argv[4]
text = path.read_text(encoding="utf-8")
if start in text and end in text:
    pre, rest = text.split(start, 1)
    _, post = rest.split(end, 1)
    path.write_text(pre.rstrip() + "\n\n" + block + "\n" + post.lstrip("\n"), encoding="utf-8")
else:
    path.write_text(text.rstrip() + "\n\n" + block + "\n", encoding="utf-8")
PY
  echo "  updated $dest (marked block)"
}

qb_remove_marked() {
  local dest="$1"
  [[ -f "$dest" ]] || return 0
  python3 - "$dest" "$QB_MARKER_START" "$QB_MARKER_END" <<'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
start, end = sys.argv[2], sys.argv[3]
text = path.read_text(encoding="utf-8")
if start not in text or end not in text:
    raise SystemExit(0)
pre, rest = text.split(start, 1)
_, post = rest.split(end, 1)
out = (pre.rstrip() + "\n" + post.lstrip("\n")).strip() + "\n"
path.write_text(out, encoding="utf-8")
PY
  echo "  stripped markers from $dest"
}

qb_pointer_payload() {
  local wiki="$1"
  cat <<EOF
# Quickbrain

Shared wiki (consult + light updates only): \`$wiki\`
Always-on rule: see the Quickbrain block / \`brain.md\` rule installed for this harness.
Full distillation: skill \`brain-keeper\`. Say **Update the brain.**
Never store secrets in the wiki. Do not replace this marked block by hand; re-run install.sh.
EOF
}

qb_wire_skill() {
  local skill_src="$1"
  qb_link "$skill_src" "$HOME/.agents/skills/brain-keeper"
  qb_present "$HOME/.grok" grok && qb_link "$skill_src" "$HOME/.grok/skills/brain-keeper"
  qb_present "$HOME/.claude" claude && qb_link "$skill_src" "$HOME/.claude/skills/brain-keeper"
  qb_present "$HOME/.codex" codex && qb_link "$skill_src" "$HOME/.codex/skills/brain-keeper"
  qb_present "$HOME/.pi" pi && qb_link "$skill_src" "$HOME/.pi/agent/skills/brain-keeper"
  qb_present "$HOME/.config/opencode" opencode && qb_link "$skill_src" "$HOME/.config/opencode/skills/brain-keeper"
  qb_present "$HOME/.cursor" cursor && {
    mkdir -p "$HOME/.cursor/skills"
    qb_link "$skill_src" "$HOME/.cursor/skills/brain-keeper"
  }
  qb_present "$HOME/.gemini" gemini && {
    mkdir -p "$HOME/.gemini/skills"
    qb_link "$skill_src" "$HOME/.gemini/skills/brain-keeper"
  }
}

qb_wire_rules() {
  local rule="$1" wiki="$2"
  local pointer
  pointer="$(qb_pointer_payload "$wiki")"

  if qb_present "$HOME/.grok" grok; then
    mkdir -p "$HOME/.grok/rules"
    qb_link "$rule" "$HOME/.grok/rules/brain.md"
  fi
  if qb_present "$HOME/.claude" claude; then
    mkdir -p "$HOME/.claude/rules"
    qb_link "$rule" "$HOME/.claude/rules/brain.md"
    qb_upsert_marked "$HOME/.claude/CLAUDE.md" "$pointer"
  fi
  if qb_present "$HOME/.codex" codex; then
    qb_upsert_marked "$HOME/.codex/AGENTS.md" "$(cat "$rule")"
  fi
  if qb_present "$HOME/.config/opencode" opencode; then
    qb_upsert_marked "$HOME/.config/opencode/AGENTS.md" "$(cat "$rule")"
  fi
  if qb_present "$HOME/.pi" pi; then
    qb_upsert_marked "$HOME/.pi/agent/AGENTS.md" "$(cat "$rule")"
    python3 - <<'PY'
import json
from pathlib import Path
p = Path.home() / ".pi/agent/settings.json"
data = json.loads(p.read_text()) if p.exists() else {}
skills = list(data.get("skills") or [])
for extra in ("~/.grok/skills", "~/.claude/skills", "~/.codex/skills", "~/.agents/skills"):
    if extra not in skills:
        skills.append(extra)
data["skills"] = skills
p.parent.mkdir(parents=True, exist_ok=True)
p.write_text(json.dumps(data, indent=2) + "\n")
PY
  fi
  if qb_present "$HOME/.warp" warp; then
    mkdir -p "$HOME/.warp/rules"
    qb_link "$rule" "$HOME/.warp/rules/brain.md"
    qb_upsert_marked "$HOME/.warp/AGENTS.md" "$pointer"
    qb_upsert_marked "$HOME/.warp/WARP.md" "$pointer"
  fi
  if qb_present "$HOME/.cursor" cursor; then
    mkdir -p "$HOME/.cursor/rules"
    local mdc="$QB_DATA/rules/quickbrain.mdc"
    cat >"$mdc" <<EOF
---
description: Quickbrain always-on wiki
alwaysApply: true
---

$(cat "$rule")
EOF
    qb_link "$mdc" "$HOME/.cursor/rules/quickbrain.mdc"
  fi
  if qb_present "$HOME/.gemini" gemini; then
    qb_upsert_marked "$HOME/.gemini/GEMINI.md" "$(cat "$rule")"
  fi
}

qb_unwire() {
  local paths=(
    "$HOME/.grok/rules/brain.md"
    "$HOME/.grok/skills/brain-keeper"
    "$HOME/.claude/rules/brain.md"
    "$HOME/.claude/skills/brain-keeper"
    "$HOME/.codex/skills/brain-keeper"
    "$HOME/.pi/agent/skills/brain-keeper"
    "$HOME/.config/opencode/skills/brain-keeper"
    "$HOME/.agents/skills/brain-keeper"
    "$HOME/.warp/rules/brain.md"
    "$HOME/.cursor/skills/brain-keeper"
    "$HOME/.cursor/rules/quickbrain.mdc"
    "$HOME/.gemini/skills/brain-keeper"
  )
  local p
  for p in "${paths[@]}"; do
    if [[ -L "$p" ]]; then
      rm -f "$p"
      echo "  removed symlink $p"
    fi
  done
  qb_remove_marked "$HOME/.claude/CLAUDE.md"
  qb_remove_marked "$HOME/.codex/AGENTS.md"
  qb_remove_marked "$HOME/.config/opencode/AGENTS.md"
  qb_remove_marked "$HOME/.pi/agent/AGENTS.md"
  qb_remove_marked "$HOME/.warp/AGENTS.md"
  qb_remove_marked "$HOME/.warp/WARP.md"
  qb_remove_marked "$HOME/.gemini/GEMINI.md"
}
