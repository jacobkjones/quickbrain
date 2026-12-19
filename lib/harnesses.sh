# shellcheck shell=bash
# Detect local coding harnesses and install Quickbrain wiring without
# replacing a stranger's AGENTS.md / WARP.md / CLAUDE.md.

QB_MARKER_START="<!-- quickbrain:start -->"
QB_MARKER_END="<!-- quickbrain:end -->"
QB_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/quickbrain"

# Unique CLI names may be detected by PATH. `pi` is too generic, so Pi is
# wired only when its agent config directory already exists.
qb_present() {
  local dir="$1" bin="${2:-}"
  if [[ -d "$dir" ]]; then
    return 0
  fi
  if [[ -n "$bin" ]] && command -v "$bin" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

qb_has() {
  case "$1" in
  grok) qb_present "$HOME/.grok" grok ;;
  claude) qb_present "$HOME/.claude" claude ;;
  codex) qb_present "$HOME/.codex" codex ;;
  opencode) qb_present "$HOME/.config/opencode" opencode ;;
  pi) [[ -d "$HOME/.pi/agent" ]] ;;
  warp) qb_present "$HOME/.warp" warp ;;
  cursor) qb_present "$HOME/.cursor" cursor ;;
  gemini) qb_present "$HOME/.gemini" gemini ;;
  *) return 1 ;;
  esac
}

qb_selected() {
  [[ " ${SELECTED[*]:-} " == *" $1 "* ]]
}

# Refuse to replace another tool's skill or dedicated rules.
qb_preflight_links() {
  local name path target
  while IFS='|' read -r name path target; do
    [[ "$name" == shared ]] || qb_selected "$name" || continue
    if [[ -e "$path" || -L "$path" ]]; then
      if [[ ! -L "$path" || "$(readlink "$path")" != "$target" ]]; then
        echo "Existing wiring belongs to another installation: $path" >&2
        echo 'Keep it, or move it aside yourself before installing Quickbrain.' >&2
        return 1
      fi
    fi
  done < <(qb_link_manifest)
}

qb_link_manifest() {
  cat <<EOF
shared|$HOME/.agents/skills/brain-keeper|$QB_DATA/skills/brain-keeper
grok|$HOME/.grok/rules/brain.md|$QB_DATA/rules/brain.md
grok|$HOME/.grok/skills/brain-keeper|$QB_DATA/skills/brain-keeper
claude|$HOME/.claude/rules/brain.md|$QB_DATA/rules/brain.md
claude|$HOME/.claude/skills/brain-keeper|$QB_DATA/skills/brain-keeper
codex|$HOME/.codex/skills/brain-keeper|$QB_DATA/skills/brain-keeper
opencode|$HOME/.config/opencode/skills/brain-keeper|$QB_DATA/skills/brain-keeper
pi|$HOME/.pi/agent/skills/brain-keeper|$QB_DATA/skills/brain-keeper
warp|$HOME/.warp/rules/brain.md|$QB_DATA/rules/brain.md
cursor|$HOME/.cursor/rules/quickbrain.mdc|$QB_DATA/rules/quickbrain.mdc
cursor|$HOME/.cursor/skills/brain-keeper|$QB_DATA/skills/brain-keeper
gemini|$HOME/.gemini/skills/brain-keeper|$QB_DATA/skills/brain-keeper
EOF
}

qb_detect() {
  DETECTED=()
  local name
  for name in grok claude codex opencode pi warp cursor gemini; do
    if qb_has "$name"; then
      DETECTED+=("$name")
    fi
  done
  return 0
}

qb_link() {
  local target="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ -L "$dest" && "$(readlink "$dest")" == "$target" ]]; then
      return 0
    fi
    echo "Refusing to replace existing wiring: $dest" >&2
    return 1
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
  qb_selected grok && qb_link "$skill_src" "$HOME/.grok/skills/brain-keeper"
  qb_selected claude && qb_link "$skill_src" "$HOME/.claude/skills/brain-keeper"
  qb_selected codex && qb_link "$skill_src" "$HOME/.codex/skills/brain-keeper"
  qb_selected pi && qb_link "$skill_src" "$HOME/.pi/agent/skills/brain-keeper"
  qb_selected opencode && qb_link "$skill_src" "$HOME/.config/opencode/skills/brain-keeper"
  if qb_selected cursor; then
    mkdir -p "$HOME/.cursor/skills"
    qb_link "$skill_src" "$HOME/.cursor/skills/brain-keeper"
  fi
  if qb_selected gemini; then
    mkdir -p "$HOME/.gemini/skills"
    qb_link "$skill_src" "$HOME/.gemini/skills/brain-keeper"
  fi
}

qb_wire_rules() {
  local rule="$1" wiki="$2"
  local pointer
  pointer="$(qb_pointer_payload "$wiki")"

  if qb_selected grok; then
    mkdir -p "$HOME/.grok/rules"
    qb_link "$rule" "$HOME/.grok/rules/brain.md"
  fi
  if qb_selected claude; then
    mkdir -p "$HOME/.claude/rules"
    qb_link "$rule" "$HOME/.claude/rules/brain.md"
    qb_upsert_marked "$HOME/.claude/CLAUDE.md" "$pointer"
  fi
  if qb_selected codex; then
    qb_upsert_marked "$HOME/.codex/AGENTS.md" "$(cat "$rule")"
  fi
  if qb_selected opencode; then
    qb_upsert_marked "$HOME/.config/opencode/AGENTS.md" "$(cat "$rule")"
  fi
  if qb_selected pi; then
    qb_upsert_marked "$HOME/.pi/agent/AGENTS.md" "$(cat "$rule")"
  fi
  if qb_selected warp; then
    mkdir -p "$HOME/.warp/rules"
    qb_link "$rule" "$HOME/.warp/rules/brain.md"
    qb_upsert_marked "$HOME/.warp/AGENTS.md" "$pointer"
    qb_upsert_marked "$HOME/.warp/WARP.md" "$pointer"
  fi
  if qb_selected cursor; then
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
  if qb_selected gemini; then
    qb_upsert_marked "$HOME/.gemini/GEMINI.md" "$(cat "$rule")"
  fi
}

qb_unwire() {
  local name p target
  while IFS='|' read -r name p target; do
    if [[ -L "$p" && "$(readlink "$p")" == "$target" ]]; then
      rm -f "$p"
      echo "  removed symlink $p"
    fi
  done < <(qb_link_manifest)
  qb_remove_marked "$HOME/.claude/CLAUDE.md"
  qb_remove_marked "$HOME/.codex/AGENTS.md"
  qb_remove_marked "$HOME/.config/opencode/AGENTS.md"
  qb_remove_marked "$HOME/.pi/agent/AGENTS.md"
  qb_remove_marked "$HOME/.warp/AGENTS.md"
  qb_remove_marked "$HOME/.warp/WARP.md"
  qb_remove_marked "$HOME/.gemini/GEMINI.md"
}
