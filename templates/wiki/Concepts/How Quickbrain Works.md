---
title: "How Quickbrain Works"
aliases:
  - quickbrain
  - brain-keeper
  - update the brain
tags:
  - brain
  - brain/concept
type: concept
created: __TODAY__
updated: __TODAY__
description: "Quickbrain is a portable markdown wiki that every local coding harness consults and lightly updates while doing real work, with an on-demand dream cycle that distills closed transcripts."
---
# How Quickbrain Works

Quickbrain is shared memory for coding agents on one machine. The wiki is the data. Harness wiring is installed separately so Grok, Claude Code, Codex, and the rest all read and write the same folder.

## How to run it later

In any wired harness:

**Update the brain.**

Aliases: "run a brain dream", "run brain-keeper", "distill last night's sessions into the vault."

Do not invoke `brain-keeper` during ordinary coding. Daily agents already load the Quickbrain rule and merge durable facts as a side effect.

## Where it lives

- **Wiki (data):** this folder. Projects, Concepts, Entities, Preferences, Learnings. This page is `Concepts/How Quickbrain Works.md`.
- **Wiring:** rendered copies under `~/.local/share/quickbrain/`, symlinked or appended into each detected harness. Re-run `install.sh` after installing a new harness.
- **Config:** `~/.config/quickbrain/config`, or the corresponding `XDG_CONFIG_HOME` path, remembers this machine's wiki path, sync choice, selected agents, and nightly setting.

## How it works

- **Always-on versus dream** — The rule tells every agent to read matching notes and merge durable facts while doing real work. The `brain-keeper` skill runs only for a full distillation, when you ask, or if you enabled the optional nightly timer.
- **Do not make every agent the Brain Keeper** — Daily agents keep a real task. The Brain is a side effect.
- **Cite or omit** — Every durable claim footnotes a source the agent actually read. Secrets, tokens, and raw transcripts never go in the wiki.
- **Privacy**. Run `quickbrain dream --preview` to inspect local candidates. Only selected sources participate. The chosen model provider receives filtered excerpts and note titles when a dream runs. Review proposals with `quickbrain status`.
- **Portable wiki** — Move or sync this folder however you want. Tell install.sh the new path if you relocate it.
- **Sync choice**. Setup supports local storage, Obsidian Sync, a private GitHub repository, or another synced folder. Obsidian Sync is connected inside Obsidian. GitHub commits and pushes stay manual.
- **Reruns preserve notes**. Setup adds missing seed files and onboarding notes. It keeps existing notes and refuses to replace another installation's rules or skill links.
- **Keeper tools**. The installed skill includes read-only source inventory and wiki lint. A coding agent reads eligible sessions and curates the notes. No private configuration repository is needed.

## See also

- [[Brain Index]] — catalog of every note
