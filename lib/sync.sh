# shellcheck shell=bash
# GitHub setup never commits or pushes wiki content.
qb_github_check() {
  command -v git >/dev/null 2>&1 || { echo 'GitHub sync requires git.' >&2; return 1; }
  command -v gh >/dev/null 2>&1 || { echo 'GitHub sync requires gh. Install it and run gh auth login.' >&2; return 1; }
  gh auth status --hostname github.com >/dev/null 2>&1 || {
    echo 'Run gh auth login --hostname github.com before installing GitHub sync.' >&2
    return 1
  }
  if [[ ! "$GITHUB_REPO" =~ ^[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+$ ]]; then
    echo 'Use --github-repo OWNER/REPO, without a URL or credentials.' >&2
    return 1
  fi
  if ((CREATE_GITHUB)); then
    if gh repo view "$GITHUB_REPO" --json isPrivate >/dev/null 2>&1; then
      echo 'Repository already exists. Omit --create-github-repo to connect it.' >&2
      return 1
    fi
  else
    local private
    private="$(gh repo view "$GITHUB_REPO" --json isPrivate --jq .isPrivate)" || return 1
    [[ "$private" == true ]] || { echo 'The Brain repository must be private.' >&2; return 1; }
  fi

  # A wiki inside another repository could accidentally publish private notes.
  local top origin
  if top="$(git -C "$WIKI" rev-parse --show-toplevel 2>/dev/null)"; then
    top="$(cd "$top" && pwd -P)"
    [[ "$top" == "$WIKI" ]] || { echo 'The wiki must be its own Git repository, not a subfolder of another.' >&2; return 1; }
    origin="$(git -C "$WIKI" remote get-url origin 2>/dev/null || true)"
    case "$origin" in
      "https://github.com/$GITHUB_REPO" | "https://github.com/$GITHUB_REPO.git" | \
      "git@github.com:$GITHUB_REPO" | "git@github.com:$GITHUB_REPO.git" | \
      "ssh://git@github.com/$GITHUB_REPO" | "ssh://git@github.com/$GITHUB_REPO.git") ;;
      *) echo 'Existing Git repository has no matching GitHub origin; no remote was changed.' >&2; return 1 ;;
    esac
    local pushes
    pushes="$(git -C "$WIKI" remote get-url --push --all origin)" || return 1
    [[ "$pushes" == "$origin" ]] || { echo 'Push destination must exactly match the verified private origin.' >&2; return 1; }
    ((CREATE_GITHUB == 0)) || { echo 'Use an empty folder when creating a new Brain repository.' >&2; return 1; }
  elif [[ -d "$WIKI" ]] && [[ -n "$(ls -A "$WIKI")" ]]; then
    ((CREATE_GITHUB)) || { echo 'To connect an existing GitHub repo, choose an empty folder or its existing clone.' >&2; return 1; }
  fi

  # Check the nearest existing parent too, before creating a new wiki folder.
  local parent="$WIKI"
  while [[ ! -d "$parent" ]]; do parent="$(dirname "$parent")"; done
  if [[ "$parent" != "$WIKI" ]] && git -C "$parent" rev-parse --show-toplevel >/dev/null 2>&1; then
    echo 'Choose a wiki folder outside other Git repositories.' >&2
    return 1
  fi
}

qb_github_prepare() {
  if ((CREATE_GITHUB)); then
    gh repo create "$GITHUB_REPO" --private
    # Verify visibility again before associating any local notes.
    [[ "$(gh repo view "$GITHUB_REPO" --json isPrivate --jq .isPrivate)" == true ]] || return 1
    mkdir -p "$WIKI"
    git -C "$WIKI" init -b main
    git -C "$WIKI" remote add origin "https://github.com/$GITHUB_REPO.git"
  elif ! git -C "$WIKI" rev-parse --show-toplevel >/dev/null 2>&1; then
    mkdir -p "$(dirname "$WIKI")"
    gh repo clone "$GITHUB_REPO" "$WIKI"
  fi
}
