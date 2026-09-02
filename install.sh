#!/usr/bin/env bash
# Quickbrain installer. Optional prompts; never replaces a stranger's AGENTS.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/harnesses.sh
source "$ROOT/lib/harnesses.sh"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}/quickbrain"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickbrain"
CONF="$CONF_DIR/config"

WIKI_ARG=""
YES=0
NIGHTLY=0
NAME=""
WORK=""
PROJECTS=""
PEOPLE=""
PREFS=""

usage() {
  cat <<EOF
Usage: ./install.sh [options]

  --wiki PATH       Wiki folder (default: ~/Quickbrain)
  --yes             Accept defaults; skip prompts
  --nightly         Enable optional systemd user timer (off by default)
  --name TEXT       Onboarding: your name
  --work TEXT       Onboarding: what you do
  --projects LIST   Onboarding: comma-separated projects
  --people LIST     Onboarding: comma-separated people/companies
  --prefs TEXT      Onboarding: how agents should behave
  -h, --help        Show this help

Every onboarding field is optional. Empty answers are skipped.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
  --wiki)
    WIKI_ARG="${2:-}"
    shift 2
    ;;
  --wiki=*)
    WIKI_ARG="${1#--wiki=}"
    shift
    ;;
  --yes | -y)
    YES=1
    shift
    ;;
  --nightly)
    NIGHTLY=1
    shift
    ;;
  --name)
    NAME="${2:-}"
    shift 2
    ;;
  --work)
    WORK="${2:-}"
    shift 2
    ;;
  --projects)
    PROJECTS="${2:-}"
    shift 2
    ;;
  --people)
    PEOPLE="${2:-}"
    shift 2
    ;;
  --prefs)
    PREFS="${2:-}"
    shift 2
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "unknown option: $1" >&2
    usage >&2
    exit 2
    ;;
  esac
done

ask() {
  local prompt="$1" default="${2:-}"
  local ans=""
  if ((YES)); then
    printf '%s\n' "$default"
    return
  fi
  if [[ ! -t 0 ]]; then
    printf '%s\n' "$default"
    return
  fi
  if command -v gum >/dev/null 2>&1; then
    ans="$(gum input --prompt "$prompt " --placeholder "$default" || true)"
  else
    if [[ -n "$default" ]]; then
      read -r -p "$prompt [$default] " ans || true
    else
      read -r -p "$prompt " ans || true
    fi
  fi
  if [[ -z "$ans" ]]; then
    printf '%s\n' "$default"
  else
    printf '%s\n' "$ans"
  fi
}

ask_yes_no() {
  local prompt="$1" default="${2:-n}"
  local ans
  if ((YES)); then
    [[ "$default" == "y" ]] && return 0 || return 1
  fi
  if [[ ! -t 0 ]]; then
    [[ "$default" == "y" ]] && return 0 || return 1
  fi
  ans="$(ask "$prompt" "$default")"
  case "${ans,,}" in
  y | yes) return 0 ;;
  *) return 1 ;;
  esac
}

echo
echo "Quickbrain"
echo "=========="
echo
echo "A dream cycle reads every local coding-agent transcript it can find"
echo "(Grok, Claude Code, Codex, OpenCode, Pi, Warp, Cursor, Gemini)."
echo "Those files can contain API keys, customer names, and private data."
echo "The wiki rule is cite-or-omit: durable facts go in, secrets do not."
echo
if ((!YES)) && [[ -t 0 ]]; then
  read -r -p "Press Enter to continue (Ctrl-C to abort). " _ || true
  echo
fi

DEFAULT_WIKI="${WIKI_ARG:-$HOME/Quickbrain}"
WIKI="$(ask "Wiki folder (Obsidian vault, git repo, or any directory)" "$DEFAULT_WIKI")"
WIKI="$(python3 -c 'import os,sys; print(os.path.abspath(os.path.expanduser(sys.argv[1])))' "$WIKI")"

echo
echo "Optional quick start — press Enter to skip any question."
echo
[[ -n "$NAME" ]] || NAME="$(ask "Your name" "")"
[[ -n "$WORK" ]] || WORK="$(ask "What do you do? (one line)" "")"
[[ -n "$PROJECTS" ]] || PROJECTS="$(ask "Current projects (comma-separated)" "")"
[[ -n "$PEOPLE" ]] || PEOPLE="$(ask "People / companies to remember (comma-separated)" "")"
[[ -n "$PREFS" ]] || PREFS="$(ask "How should agents behave around you?" "")"
echo

if ((NIGHTLY == 0)); then
  if ask_yes_no "Enable optional nightly distillation timer? [y/N]" "n"; then
    NIGHTLY=1
  fi
fi

qb_detect
echo "Detected harnesses: ${DETECTED[*]:-(none)}"
echo

mkdir -p "$DATA/rules" "$DATA/skills/brain-keeper" "$DATA/bin" "$CONF_DIR"

# Render templates with the chosen wiki path.
render() {
  local src="$1" dest="$2"
  python3 - "$src" "$dest" "$WIKI" "$DATA" <<'PY'
from pathlib import Path
import sys
src, dest, wiki, data = sys.argv[1:5]
text = Path(src).read_text(encoding="utf-8")
text = text.replace("__WIKI_PATH__", wiki).replace("__QUICKBRAIN_HOME__", data)
Path(dest).parent.mkdir(parents=True, exist_ok=True)
Path(dest).write_text(text, encoding="utf-8")
PY
}

render "$ROOT/templates/rules/brain.md" "$DATA/rules/brain.md"
render "$ROOT/templates/skills/brain-keeper/SKILL.md" "$DATA/skills/brain-keeper/SKILL.md"
cp "$ROOT/templates/skills/brain-keeper/find-sessions.sh" "$DATA/skills/brain-keeper/find-sessions.sh"
chmod +x "$DATA/skills/brain-keeper/find-sessions.sh"
cp "$ROOT/templates/bin/brain-keeper-nightly.sh" "$DATA/bin/brain-keeper-nightly.sh"
chmod +x "$DATA/bin/brain-keeper-nightly.sh"
printf 'wiki=%s\n' "$WIKI" >"$DATA/skills/brain-keeper/paths.md"

python3 "$ROOT/lib/wiki.py" init "$WIKI" --skeleton "$ROOT/templates/wiki"
python3 "$ROOT/lib/wiki.py" onboard "$WIKI" \
  --name "$NAME" --work "$WORK" --projects "$PROJECTS" --people "$PEOPLE" --prefs "$PREFS"

qb_wire_rules "$DATA/rules/brain.md" "$WIKI"
qb_wire_skill "$DATA/skills/brain-keeper"

{
  echo "wiki=$WIKI"
  echo "data=$DATA"
  echo "root=$ROOT"
  echo "nightly=$NIGHTLY"
} >"$CONF"

if ((NIGHTLY)); then
  if command -v systemctl >/dev/null 2>&1; then
    mkdir -p "$HOME/.config/systemd/user"
    cp "$ROOT/templates/systemd/quickbrain-keeper.service" "$HOME/.config/systemd/user/quickbrain-keeper.service"
    cp "$ROOT/templates/systemd/quickbrain-keeper.timer" "$HOME/.config/systemd/user/quickbrain-keeper.timer"
    systemctl --user daemon-reload
    systemctl --user enable --now quickbrain-keeper.timer
    echo "  enabled user timer quickbrain-keeper.timer (around 03:07)"
  else
    echo "  systemd not found; nightly not enabled"
  fi
else
  echo "  nightly timer left off (re-run with --nightly to enable)"
fi

echo
echo "Installed."
echo "  wiki:  $WIKI"
echo "  rule:  $DATA/rules/brain.md"
echo "  skill: $DATA/skills/brain-keeper"
if [[ -n "${DETECTED[*]:-}" ]]; then
  echo "  harnesses: ${DETECTED[*]}"
else
  echo "  no harnesses detected — install Grok / Claude Code / etc. and re-run."
fi
echo
echo "Open $WIKI in Obsidian, or: git -C \"$WIKI\" init"
echo "In any wired harness say: Update the brain."
echo "Restart each TUI once (Pi: /reload)."
