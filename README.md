# Quickbrain

Shared memory for local coding agents. One markdown wiki; every harness on the machine consults it and lightly updates it while doing real work. A named `brain-keeper` skill runs a batch “dream” only when you ask.

**A dream cycle reads every local transcript it can find** (Grok, Claude Code, Codex, OpenCode, Pi, Warp, Cursor, Gemini). Those files can contain API keys, customer names, and private data. The standing rule is cite-or-omit: durable facts go in the wiki, secrets do not.

This repo is the wiring. It does **not** ship anyone’s personal notes.

## Install

```bash
git clone https://github.com/jacobkjones/quickbrain.git
cd quickbrain
./install.sh
```

The script asks optional questions (name, work, projects, people, agent preferences). Every answer can be skipped with Enter. It then:

1. Creates a wiki folder (default `~/Quickbrain`, or any path you type — Obsidian vault, git repo, iCloud, Syncthing, whatever)
2. Seeds it with **How Quickbrain Works** plus empty Projects / Entities / Preferences / Learnings
3. Writes onboarding notes for any answers you gave
4. Detects coding harnesses already on this machine and installs the always-on rule + `brain-keeper` skill into each
5. Leaves the nightly timer **off** unless you opt in

Non-interactive:

```bash
./install.sh --yes --wiki ~/Notes/brain \
  --name "Ada" --work "independent developer" \
  --projects "personal site, invoice tool" \
  --people "Nico" \
  --prefs "Prefer small diffs and cite sources"
```

Re-run after you install a new harness. Existing `AGENTS.md` / `WARP.md` / `CLAUDE.md` files are **not** replaced; Quickbrain appends a marked block.

```bash
./uninstall.sh   # removes wiring; keeps the wiki
```

## Day to day

Work as usual. Agents read matching notes and merge durable facts as a side effect.

To distill closed sessions into the wiki, say in any wired harness:

**Update the brain.**

## Wiki location

The wiki is just markdown. Point install at:

- a new folder (`~/Quickbrain`)
- an existing Obsidian vault (or a subfolder of one)
- a git repository you already sync

Config lives at `~/.config/quickbrain/config`. Relocate the wiki, update that path, re-run `./install.sh`.

## Harnesses

Detected by home directory or binary on `PATH`:

Grok · Claude Code · Codex · OpenCode · Pi · Warp · Cursor · Gemini CLI

Missing or cloud-only transcript stores are skipped during a dream, not invented.

## Nightly timer

Off by default. `./install.sh --nightly` enables a systemd user timer around 03:07 that runs `grok -p` (or `claude -p`) with the dream prompt. Only do this on a machine you control.

## License

MIT. Tip jar / sponsorship links belong on the GitHub repo when you publish; they are not required to use this.
