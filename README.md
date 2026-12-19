# Quickbrain

Shared memory for local coding agents. Quickbrain installs one Markdown wiki, a rule for using it during ordinary work, and a `brain-keeper` skill for distilling closed sessions.

The repository contains the installer and the full portable keeper workflow. Your notes and local transcripts stay outside this source tree.

## Install

Requires Bash and Python 3.10 or newer on Unix. Add `~/.local/bin` to your PATH. GitHub sync also requires Git and the authenticated [GitHub CLI](https://cli.github.com/). [gum](https://github.com/charmbracelet/gum) is optional.

```bash
cd quickbrain
./install.sh
```

The installer asks you to:

1. Create a Brain or connect an existing one.
2. Choose its folder, including an existing Obsidian vault or a subfolder.
3. Choose local storage, Obsidian Sync, a private GitHub repository, or another synced folder.
4. Select detected coding agents to wire.
5. Optionally enable nightly distillation on Linux.
6. Review the setup before installation.

Onboarding questions about your name, work, projects, people, and agent preferences are optional. Existing notes are kept, including notes with the same filenames as onboarding answers.

To install without prompts:

```bash
./install.sh --yes --wiki ~/Notes/brain --sync local \
  --harnesses claude,codex --name "Ada" --projects "personal site"
```

To connect another machine to an existing private GitHub Brain:

```bash
gh auth login --hostname github.com
./install.sh --yes --mode existing --wiki ~/Quickbrain \
  --sync github --github-repo OWNER/private-brain
```

To create a private repository, add `--create-github-repo`. This creates an empty remote and configures a local repository. The installer never commits or pushes your notes. Read [Sync your Brain](docs/sync.md) before the first push.

## Use the Brain

Work as usual. The installed rule tells agents to consult relevant notes and merge durable facts with citations.

For a batch distillation, say this in a wired agent:

**Update the brain.**

The runner, model and local sources are independent. Choose Codex, Claude Code or Grok to run a dream. Scheduled extraction reads selected Codex, Claude Code, Pi or Grok JSONL sessions. Other wired agents use the same wiki and can participate in manual curation.

```bash
quickbrain configure --runner codex --model default --sources codex,claude
quickbrain doctor --probe
quickbrain dream --preview
quickbrain dream --review
quickbrain status
```

The preview stays local. Real dreams send filtered excerpts and note titles to your chosen model provider. They can incur charges. Filters can miss sensitive information. Exclude private work before running. Review is enabled by default and controls which proposals get written to the wiki. See [Run and verify a dream](docs/brain-keeping.md).

## Change the installation

Run `./install.sh` again. It remembers the wiki path, sync method, agent selection, and nightly setting in `${XDG_CONFIG_HOME:-~/.config}/quickbrain/config`. The config is plain key-value data and is never executed as shell code.

Use `--harnesses auto` to detect agents on each rerun, a comma-separated list to choose agents, or `none` to remove agent rules while keeping the shared skill. Deselected agents lose Quickbrain-owned wiring. Existing instruction files keep their unrelated content. Conflicting rules or skills from another installation cause setup to stop before replacement.

To relocate a Brain, move or sync its folder first, then pass `--wiki NEW_PATH --mode existing`. To choose a fresh folder on a rerun, pass `--mode new`.

```bash
./uninstall.sh
```

Uninstall removes Quickbrain-owned links, marked instruction blocks, and its timer. It keeps the wiki, rendered files, config, and local logs.

## Nightly distillation

Scheduling is opt-in on Linux with systemd user services. The timer runs at 03:07 local time with up to ten minutes of jitter. To set it up with a specific runner, use:

```bash
./install.sh --nightly --runner codex --model default --sources codex --review yes
```

Use `--no-nightly` to turn it off. The controller keeps a local checkpoint for each file, serializes runs, validates proposed changes and reports failures. The scheduler restricts filesystem writes. No provider is silently substituted on failure.

## Verify changes

Tests use temporary profiles, local Git fixtures, and fake external commands. They do not install into your profile, call a paid model, or create remote repositories.

```bash
bash tests/install-dry-run.sh
python3 -m unittest discover -s tests -p 'test_*.py'
python3 tests/check_secrets.py
```

## License

MIT. See [LICENSE](LICENSE).
