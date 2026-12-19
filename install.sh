#!/usr/bin/env bash
# Set up a shared wiki and selected local coding agents.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$ROOT/lib/harnesses.sh"
source "$ROOT/lib/sync.sh"

fail() { echo "$*" >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || fail 'python3 is required.'
[[ "${EUID:-$(id -u)}" -ne 0 ]] || fail 'Do not run as root. Quickbrain installs into a user profile.'
python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' || fail 'Python 3.10 or newer is required.'

HELPER="$ROOT/templates/skills/brain-keeper/onboarding.py"
if [[ "${1:-}" == --discover ]]; then
  shift
  exec python3 -B "$HELPER" discover "$@"
fi
DRY=0 JSON=0 REQUIRE_BRAIN=0
exec 3>&1
for arg in "$@"; do
  if [[ "$arg" == --json ]]; then
    JSON=1
    exec >/dev/null
    trap 'if (( $? != 0 )); then echo "{\"error\":\"Setup failed. See stderr for details.\"}" >&3; fi' EXIT
    break
  fi
done

DATA="${XDG_DATA_HOME:-$HOME/.local/share}/quickbrain"
CONF_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/quickbrain"
CONF="$CONF_DIR/config"
config_get() {
  python3 - "$CONF" "$1" "${2:-}" <<'PY'
from pathlib import Path
import sys
path, key, default = sys.argv[1:]
values = dict(line.split('=', 1) for line in Path(path).read_text().splitlines() if '=' in line) if Path(path).is_file() else {}
print(values.get(key, default))
PY
}

WIKI_ARG="$(config_get wiki "$HOME/Quickbrain")"
MODE="$(config_get mode new)"
SYNC="$(config_get sync local)"
VAULT="$(config_get vault)"
GITHUB_REPO="$(config_get github_repo)"
HARNESS_ARG="$(config_get harnesses auto)"
NIGHTLY="$(config_get nightly 0)"
RUNNER="$(config_get runner)"
MODEL="$(config_get model default)"
BINARY="$(config_get binary)"
SOURCES="$(config_get sources)"
EXCLUDE="$(config_get exclude)"
SINCE="$(config_get since "$(date +%F)")"
REVIEW="$(config_get review yes)"
RUNNER_SET=0 MODEL_SET=0 SOURCES_SET=0
ALLOW_GIT_WIKI=0
YES=0
CREATE_GITHUB=0
MODE_SET=0
SYNC_SET=0
WIKI_SET=0
HARNESS_SET=0
NIGHTLY_SET=0
NAME='' WORK='' PROJECTS='' PEOPLE='' PREFS=''

usage() {
  cat <<'HELP'
Usage: ./install.sh [options]

  --allow-git-wiki         Allow a non-GitHub wiki in a trusted Git checkout
  --discover [--root PATH] List local Brains and vaults, then exit (use first)
  --require-brain          Require an existing, readable Brain Index.md
  --dry-run                Preview setup without changing files
  --json                   Machine-readable output with --yes, --dry-run or --discover
  --vault PATH             Local vault root for obsidian-headless
  --wiki PATH              Wiki folder (saved path, or ~/Quickbrain)
  --mode new|existing      Create a Brain or connect an existing folder
  --sync METHOD            local, obsidian, obsidian-headless, github, or folder
  --github-repo OWNER/REPO  Private GitHub repository to clone or reuse
  --create-github-repo     Create that private repository (never pushes notes)
  --harnesses LIST         Comma-separated agents, auto, or none
  --runner NAME            codex, claude or grok (independent of sources)
  --model ID               Specific model or default
  --sources LIST           Comma-separated codex,claude,grok,pi
  --exclude LIST           Comma-separated path substrings
  --since DATE             Earliest file date (default today)
  --review yes|no          Require review before applying (default yes)
  --nightly                Enable the Linux systemd user timer
  --no-nightly             Disable the timer
  --yes, -y                Accept the displayed setup without prompts
  --name TEXT              Optional onboarding name
  --work TEXT              Optional description of your work
  --projects LIST          Optional comma-separated projects
  --people LIST            Optional comma-separated people or companies
  --prefs TEXT             Optional agent preferences
  -h, --help               Show help

Agents: grok, claude, codex, opencode, pi, warp, cursor, gemini.
Reruns preserve existing notes and saved settings. New agents are selected
when harnesses=auto. GitHub sync requires git and authenticated gh.
HELP
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --vault|--runner|--model|--sources|--exclude|--since|--review|--wiki|--mode|--sync|--github-repo|--harnesses|--name|--work|--projects|--people|--prefs)
      [[ $# -ge 2 && "$2" != --* && -n "$2" ]] || fail "Missing value for $1"
      case "$1" in
        --vault) VAULT="$2" ;;
        --runner) [[ "$RUNNER" == "$2" || "$MODEL_SET" == 1 ]] || MODEL=default; RUNNER="$2"; BINARY=''; RUNNER_SET=1 ;;
        --model) MODEL="$2"; MODEL_SET=1 ;;
        --sources) SOURCES="$2"; SOURCES_SET=1 ;;
        --exclude) EXCLUDE="$2" ;;
        --since) SINCE="$2" ;;
        --review) REVIEW="$2" ;;
        --wiki) WIKI_ARG="$2"; WIKI_SET=1 ;;
        --mode) MODE="$2"; MODE_SET=1 ;;
        --sync) SYNC="$2"; SYNC_SET=1 ;;
        --github-repo) GITHUB_REPO="$2" ;;
        --harnesses) HARNESS_ARG="$2"; HARNESS_SET=1 ;;
        --name) NAME="$2" ;;
        --work) WORK="$2" ;;
        --projects) PROJECTS="$2" ;;
        --people) PEOPLE="$2" ;;
        --prefs) PREFS="$2" ;;
      esac
      shift 2 ;;
    --wiki=*) WIKI_ARG="${1#--wiki=}"; WIKI_SET=1; shift ;;
    --allow-git-wiki) ALLOW_GIT_WIKI=1; shift ;;
    --require-brain) REQUIRE_BRAIN=1; shift ;;
    --dry-run) DRY=1; YES=1; shift ;;
    --json) shift ;;
    --yes|-y) YES=1; shift ;;
    --nightly) NIGHTLY=1; NIGHTLY_SET=1; shift ;;
    --no-nightly) NIGHTLY=0; NIGHTLY_SET=1; shift ;;
    --create-github-repo) CREATE_GITHUB=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Unknown option: $1 (see --help)" ;;
  esac
done

if ((!YES)) && { ((JSON)) || [[ ! -t 0 ]]; }; then
  fail 'Use --dry-run to preview, or pass --yes to install without prompts.'
fi

ask() {
  local prompt="$1" default="${2:-}" ans=''
  if ((YES)) || [[ ! -t 0 ]]; then printf '%s\n' "$default"; return; fi
  if command -v gum >/dev/null 2>&1; then
    ans="$(gum input --prompt "$prompt " --placeholder "$default")" || exit 130
  else
    read -r -p "$prompt [$default] " ans || exit 130
  fi
  printf '%s\n' "${ans:-$default}"
}
choose() {
  local prompt="$1" default="$2" answer item
  shift 2
  while true; do
    answer="$(ask "$prompt ($*)" "$default")" || exit 130
    for item in "$@"; do
      if [[ "$answer" == "$item" ]]; then printf '%s\n' "$answer"; return; fi
    done
    if ((YES)) || [[ ! -t 0 ]]; then fail "Invalid $prompt: $answer"; fi
    echo "Choose one of: $*" >&2
  done
}

cat <<'NOTICE'
Quickbrain
==========
A dream cycle reads local coding-agent transcripts. These can contain
credentials and private data. Durable facts need citations; secrets stay out.
The wiki belongs to you. Sync is optional, and GitHub pushes stay manual.
NOTICE

if ((REQUIRE_BRAIN)); then
  ((CREATE_GITHUB == 0)) || fail 'Cannot create a repository with --require-brain.'
  [[ "$MODE_SET" == 0 || "$MODE" == existing ]] || fail 'Use --mode existing with --require-brain.'
  MODE=existing MODE_SET=1
fi
((MODE_SET)) || MODE="$(choose 'Brain setup' "$MODE" new existing)"
((WIKI_SET)) || WIKI_ARG="$(ask 'Wiki folder (an Obsidian vault or any folder)' "$WIKI_ARG")"
[[ -n "$WIKI_ARG" ]] || fail 'Wiki folder cannot be empty.'
WIKI="$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).expanduser().resolve())' "$WIKI_ARG")"
[[ "$WIKI" != *$'\n'* && "$DATA" != *$'\n'* && "$CONF_DIR" != *$'\n'* ]] || fail 'Paths cannot contain newlines.'
[[ ! -e "$WIKI" || -d "$WIKI" ]] || fail 'Wiki path is not a directory.'
[[ "$WIKI" != / && "$WIKI" != "$HOME" && "$WIKI" != "$ROOT" ]] || fail 'Choose a dedicated wiki folder.'
python3 - "$WIKI" "$ROOT" <<'PY'
from pathlib import Path
import sys
wiki, source = (Path(value).resolve() for value in sys.argv[1:])
if wiki.is_relative_to(source) or source.is_relative_to(wiki):
    raise SystemExit('Keep the private wiki separate from the Quickbrain source repository.')
for name in ('Brain Index.md', 'Brain Changelog.md', 'Projects', 'Concepts', 'Entities', 'Preferences', 'Learnings'):
    path = wiki / name
    if path.is_symlink():
        raise SystemExit(f'Wiki scaffolding path cannot be a symlink: {path}')
PY
((SYNC_SET)) || SYNC="$(choose 'Sync method' "$SYNC" local obsidian obsidian-headless github folder)"
case "$SYNC" in local|obsidian|obsidian-headless|github|folder) ;; *) fail "Unknown sync method: $SYNC" ;; esac
python3 - "$WIKI" "$SYNC" "$ALLOW_GIT_WIKI" <<'PYTHON'
from pathlib import Path
import sys
wiki = Path(sys.argv[1])
for parent in (wiki, *wiki.parents):
    marker = parent / '.git'
    if marker.exists() or marker.is_symlink():
        if sys.argv[2] == 'github':
            if parent == wiki:
                continue  # qb_github_check verifies this clone and its push URL.
            sys.exit('Choose a wiki folder outside other Git repositories.')
        if sys.argv[3] != '1':
            sys.exit('Private notes could be committed to Git. Choose another folder or pass --allow-git-wiki for a trusted repository.')
PYTHON
if [[ "$SYNC" == obsidian-headless ]]; then
  VAULT="$(ask 'Local root of the synced vault' "$VAULT")"
  [[ -n "$VAULT" ]] || fail 'Specify --vault PATH for Obsidian Headless.'
  VAULT="$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).expanduser().resolve())' "$VAULT")"
  [[ "$MODE" == existing ]] || fail 'Use --mode existing after initial ob sync.'
  REQUIRE_BRAIN=1
else
  VAULT=''
fi
case "$MODE" in new|existing) ;; *) fail "Unknown Brain mode: $MODE" ;; esac
[[ "$NIGHTLY" == 0 || "$NIGHTLY" == 1 ]] || fail 'Invalid saved nightly setting.'
if [[ "$MODE" == existing && "$SYNC" != github ]]; then
  [[ -d "$WIKI" ]] || fail 'Existing Brain folder not found. Sync it to this machine first, or choose new.'
fi
if [[ "$SYNC" == github ]]; then
  GITHUB_REPO="$(ask 'Private GitHub repository (OWNER/REPO)' "$GITHUB_REPO")"
  if ((!CREATE_GITHUB && !YES)) && [[ -t 0 ]]; then
    if [[ "$(choose 'GitHub repository' existing existing create-private)" == create-private ]]; then CREATE_GITHUB=1; fi
  fi
  if ((DRY)); then
    [[ "$GITHUB_REPO" =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+$ ]] || fail 'Use OWNER/REPO.'
    echo 'Remote visibility and authentication will be checked at install time.'
  else
    qb_github_check
  fi
elif ((CREATE_GITHUB)); then
  fail '--create-github-repo requires --sync github.'
fi

qb_detect
printf 'Detected harnesses: %s\n' "${DETECTED[*]:-(none)}"
if ((!HARNESS_SET)); then
  HARNESS_ARG="$(ask 'Agents to wire (auto, none, or comma-separated names)' "$HARNESS_ARG")"
fi
SELECTED=()
case "$HARNESS_ARG" in
  auto) SELECTED=("${DETECTED[@]}") ;;
  none) ;;
  *)
    IFS=',' read -r -a requested <<< "$HARNESS_ARG"
    for agent in "${requested[@]}"; do
      qb_has "$agent" || fail "Agent is unknown or not detected: $agent"
      if [[ " ${SELECTED[*]:-} " != *" $agent "* ]]; then SELECTED+=("$agent"); fi
    done ;;
esac
if ((!NIGHTLY_SET)); then
  timer_default=no
  ((NIGHTLY)) && timer_default=yes
  [[ "$(choose 'Nightly distillation' "$timer_default" yes no)" == yes ]] && NIGHTLY=1 || NIGHTLY=0
fi
if [[ -z "$RUNNER" ]]; then
  for candidate in codex claude grok; do
    if qb_selected "$candidate" && command -v "$candidate" >/dev/null; then RUNNER=$candidate; break; fi
  done
fi
if ((NIGHTLY)); then
  command -v systemctl >/dev/null 2>&1 || fail 'Nightly setup needs Linux systemd. Use --no-nightly.'
  ((DRY)) || systemctl --user show-environment >/dev/null 2>&1 || fail 'No systemd user session. Use --no-nightly.'
  [[ -n "$RUNNER" ]] || fail 'Choose an available runner with --runner.'
  if ((!RUNNER_SET)); then
    choice="$(choose 'Dream runner' "$RUNNER" codex claude grok)"
    if [[ "$choice" != "$RUNNER" ]]; then BINARY=''; MODEL=default; fi
    RUNNER="$choice"
  fi
  ((MODEL_SET)) || MODEL="$(ask 'Model ID' "$MODEL")"
  ((SOURCES_SET)) || SOURCES="$(ask 'Transcript sources (comma-separated)' "${SOURCES:-$RUNNER}")"
fi
RUNNER="${RUNNER:-codex}"
SOURCES="${SOURCES:-$RUNNER}"
case "$RUNNER" in codex|claude|grok) ;; *) fail 'Invalid runner.' ;; esac
[[ -n "$BINARY" ]] || BINARY="$(type -P "$RUNNER" || true)"
if ((NIGHTLY)); then [[ "$BINARY" == /* && -x "$BINARY" ]] || fail 'Runner executable missing.'; fi
[[ "$REVIEW" == yes || "$REVIEW" == no ]] || fail 'Use --review yes or no.'
[[ "$SOURCES" =~ ^(codex|claude|grok)(,(codex|claude|grok|pi))*$ || "$SOURCES" =~ ^pi(,(codex|claude|grok|pi))*$ ]] || fail 'Invalid sources.'
[[ "$MODEL" =~ ^[[:alnum:]_][[:alnum:]_./:@+-]{0,119}$ ]] || fail 'Invalid model ID.'
python3 - "$SINCE" "$EXCLUDE" "$BINARY" "$HARNESS_ARG" "$GITHUB_REPO" "$WIKI" "$ROOT" "$DATA" "$VAULT" <<'CHECK'
import datetime, sys
datetime.datetime.fromisoformat(sys.argv[1])
if any(len(value.splitlines()) > 1 or '\n' in value or '\r' in value for value in sys.argv[1:]):
    sys.exit("Settings must be single-line.")
CHECK
CLI="$HOME/.local/bin/quickbrain"
if [[ -e "$CLI" || -L "$CLI" ]]; then
  [[ "$(readlink "$CLI" || true)" == "$DATA/bin/quickbrain" ]] || fail 'Existing quickbrain command preserved. Choose another install location.'
fi

# A synced index takes precedence over a fresh profile's default mode.
if [[ -f "$WIKI/Brain Index.md" ]]; then MODE=existing; fi
if [[ "$MODE" == new ]]; then
  echo 'Optional onboarding. Existing notes with the same filenames are kept.'
  [[ -n "$NAME" ]] || NAME="$(ask 'Your name' '')"
  [[ -n "$WORK" ]] || WORK="$(ask 'What do you do?' '')"
  [[ -n "$PROJECTS" ]] || PROJECTS="$(ask 'Current projects (comma-separated)' '')"
  [[ -n "$PEOPLE" ]] || PEOPLE="$(ask 'People or companies (comma-separated)' '')"
  [[ -n "$PREFS" ]] || PREFS="$(ask 'Agent preferences' '')"
fi
wiki_setup() {
  python3 -B "$ROOT/lib/wiki.py" "$1" "$WIKI" --skeleton "$ROOT/templates/wiki" \
    --name "$NAME" --work "$WORK" --projects "$PROJECTS" --people "$PEOPLE" --prefs "$PREFS"
}
WIKI_WRITES='[]'
if ((DRY)) && [[ "$MODE" == new ]]; then WIKI_WRITES="$(wiki_setup plan)"; fi
qb_preflight_links
printf '\nReview setup\n  Wiki: %s\n  Mode: %s\n  Sync: %s\n  Agents: %s\n  Nightly: %s\n' \
  "$WIKI" "$MODE" "$SYNC" "${SELECTED[*]:-(none)}" "$NIGHTLY"
if [[ "$SYNC" == github ]]; then
  printf '  GitHub: %s (private, create=%s; no commits or pushes)\n' "$GITHUB_REPO" "$CREATE_GITHUB"
fi
printf '  Runner: %s (%s), model %s\n  Sources: %s since %s, exclusions: %s, review: %s\n' "$RUNNER" "$BINARY" "$MODEL" "$SOURCES" "$SINCE" "${EXCLUDE:-none}" "$REVIEW"
echo "Dreams send filtered chat text and matching note titles to the model provider. Filtering can miss private data."
if ((NIGHTLY)); then
  if ((YES)) || [[ ! -t 0 ]]; then
    ((SOURCES_SET)) || fail 'For unattended nightly setup, explicitly pass --sources with the approved transcript sources.'
  else
    [[ "$(choose 'Allow nightly processing of these sources by this provider?' no yes no)" == yes ]] || fail 'Nightly processing declined. No changes made.'
  fi
fi
managed_links() {
  local name path target
  while IFS='|' read -r name path target; do
    if [[ "$name" == shared ]] || qb_selected "$name"; then printf '%s\n' "$path"; fi
  done < <(qb_link_manifest)
}
report() {
  python3 -B "$HELPER" report "$WIKI" "$SYNC" "$VAULT" "$RUNNER" "$BINARY" "${SELECTED[*]:-}" \
    "$MODE" "$NIGHTLY" "$DRY" "$JSON" "$CONF" "$DATA" "$GITHUB_REPO" "$MODEL" "$SOURCES" "$REVIEW" "$1" \
    "$(managed_links)" "$REQUEST_CREATE" "$REQUIRE_BRAIN" "$WIKI_WRITES"
}
REQUEST_CREATE="$CREATE_GITHUB"
if ((DRY)); then
  echo 'Dry run. No changes made. Remote and runner checks deferred.'
  report preview >&3
  exit 0
fi
report validate
[[ "$(choose 'Install this setup?' yes yes no)" == yes ]] || { echo 'Cancelled. No changes made.'; exit 0; }

if [[ "$SYNC" == github ]]; then
  qb_github_prepare
  CREATE_GITHUB=0
  qb_github_check
  if ((REQUIRE_BRAIN)); then report validate; fi
  for name in 'Brain Index.md' 'Brain Changelog.md' Projects Concepts Entities Preferences Learnings; do
    [[ ! -L "$WIKI/$name" ]] || fail "Unsafe symlink in cloned wiki."
  done
fi
umask 077
mkdir -p "$DATA/rules" "$DATA/skills/brain-keeper" "$DATA/bin" "$CONF_DIR"
render() {
  python3 - "$1" "$2" "$WIKI" "$DATA" "$CONF" <<'PY'
from datetime import date
from pathlib import Path
import sys
import os
import shlex
src, dest, wiki, data, config = sys.argv[1:]
text = Path(src).read_text(encoding='utf-8')
exec_path = str(Path(data) / 'bin/brain-keeper-nightly.sh')
exec_path = exec_path.replace('\\', '\\\\').replace('"', '\\"').replace('%', '%%').replace('$', '$$')
state = Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'quickbrain'
def unit_path(path):
    return str(path).replace(chr(92), chr(92)*2).replace('"', chr(92)+'"').replace('%','%%')
values = {
    '__STATE_UNIT__': unit_path(state),
    '__WIKI_UNIT__': unit_path(wiki),
    '__WIKI_PATH__': wiki,
    '__QUICKBRAIN_HOME__': data,
    '__CONFIG_PATH__': config,
    '__TODAY__': date.today().isoformat(),
    '__DREAM_SHELL__': shlex.quote(str(Path(data) / 'skills/brain-keeper/dream.py')),
    '__CONFIG_SHELL__': shlex.quote(config),
    '__SKILL_SHELL__': shlex.quote(str(Path(data) / 'skills/brain-keeper/SKILL.md')),
    '__STATE_SHELL__': shlex.quote(str(Path(os.environ.get('XDG_STATE_HOME', str(Path.home() / '.local/state'))) / 'quickbrain')),
    '__EXEC_PATH__': exec_path,
}
for key, value in values.items():
    text = text.replace(key, value)
Path(dest).parent.mkdir(parents=True, exist_ok=True)
Path(dest).write_text(text, encoding='utf-8')
PY
}
render "$ROOT/templates/rules/brain.md" "$DATA/rules/brain.md"
render "$ROOT/templates/skills/brain-keeper/SKILL.md" "$DATA/skills/brain-keeper/SKILL.md"
for helper in find-sessions.sh keeper.py dream.py onboarding.py; do
  cp "$ROOT/templates/skills/brain-keeper/$helper" "$DATA/skills/brain-keeper/$helper"
  chmod +x "$DATA/skills/brain-keeper/$helper"
done
render "$ROOT/templates/bin/brain-keeper-nightly.sh" "$DATA/bin/brain-keeper-nightly.sh"
render "$ROOT/templates/bin/quickbrain" "$DATA/bin/quickbrain"
chmod +x "$DATA/bin/brain-keeper-nightly.sh" "$DATA/bin/quickbrain"
mkdir -p "$HOME/.local/bin"
ln -sfn "$DATA/bin/quickbrain" "$CLI"
printf 'wiki=%s\n' "$WIKI" > "$DATA/skills/brain-keeper/paths.md"
# Check again after a GitHub clone or a sync that finished during setup.
if [[ "$MODE" == new && ! -e "$WIKI/Brain Index.md" ]]; then
  wiki_setup init
else
  MODE=existing
  echo 'Existing Brain selected. Skipping starter files and onboarding notes.'
fi

# Remove only Quickbrain-owned wiring, so deselected agents stop using it.
qb_unwire
qb_wire_rules "$DATA/rules/brain.md" "$WIKI"
qb_wire_skill "$DATA/skills/brain-keeper"
{
  printf 'vault=%s\n' "$VAULT"
  printf 'wiki=%s\ndata=%s\nroot=%s\nmode=existing\nsync=%s\ngithub_repo=%s\nharnesses=%s\nnightly=%s\n' \
    "$WIKI" "$DATA" "$ROOT" "$SYNC" "$GITHUB_REPO" "$HARNESS_ARG" "$NIGHTLY"
  printf 'runner=%s\nbinary=%s\nmodel=%s\nsources=%s\nexclude=%s\nsince=%s\nreview=%s\n' "$RUNNER" "$BINARY" "$MODEL" "$SOURCES" "$EXCLUDE" "$SINCE" "$REVIEW"
} > "$CONF"
chmod 600 "$CONF"

if ((NIGHTLY)); then
  mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/quickbrain" "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  render "$ROOT/templates/systemd/quickbrain-keeper.service" "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.service"
  cp "$ROOT/templates/systemd/quickbrain-keeper.timer" "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.timer"
  systemctl --user daemon-reload
  systemctl --user enable --now quickbrain-keeper.timer
elif [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.service" ]] && \
     grep -Fq '# Managed by Quickbrain' "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/quickbrain-keeper.service"; then
  systemctl --user disable --now quickbrain-keeper.timer
fi

report installed >&3
printf '\nInstalled.\n  Wiki: %s\n  Config: %s\n' "$WIKI" "$CONF"
case "$SYNC" in
  obsidian-headless) echo 'Use quickbrain sync run for one sync. No background process was started.' ;;
  local) echo 'Local only. No sync service is connected.' ;;
  obsidian) echo 'Next: open the vault in Obsidian, enable Sync in Core plugins, and connect a remote vault in Settings > Sync.'
    echo 'For a Brain subfolder, sync the containing vault. Finish login and encryption setup inside Obsidian.' ;;
  folder) echo 'Next: configure your folder-sync app on each machine and let sync finish before installing there.' ;;
  github) echo 'GitHub is connected. Review notes, then commit and push manually. See docs/sync.md.' ;;
esac
echo 'In a wired agent say: Update the brain. Restart agents to load their new rules.'
echo 'Run the read-only wiki check:'
printf '  python3 "%s/skills/brain-keeper/keeper.py" lint "%s"\n' "$DATA" "$WIKI"
