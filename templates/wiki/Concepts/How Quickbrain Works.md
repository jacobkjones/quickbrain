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
created: 2026-09-02
updated: 2026-09-02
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
- **Config:** `~/.config/quickbrain/config` points at this wiki so the path can be any directory — an Obsidian vault, a git repo, a cloud-synced folder.

## How it works

- **Always-on versus dream** — The rule tells every agent to read matching notes and merge durable facts while doing real work. The `brain-keeper` skill runs only for a full distillation, when you ask, or if you enabled the optional nightly timer.
- **Do not make every agent the Brain Keeper** — Daily agents keep a real task. The Brain is a side effect.
- **Cite or omit** — Every durable claim footnotes a source the agent actually read. Secrets, tokens, and raw transcripts never go in the wiki.
- **Crawl local harnesses only** — A dream cycle scans local Grok, Claude Code, Codex, OpenCode, Pi, Warp, Cursor, and Gemini stores. Missing or cloud-only stores are skipped, not invented.
- **Portable wiki** — Move or sync this folder however you want. Tell install.sh the new path if you relocate it.

## See also

- [[Brain Index]] — catalog of every note
