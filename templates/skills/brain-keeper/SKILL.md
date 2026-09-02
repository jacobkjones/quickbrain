---
name: brain-keeper
description: >
  Batch-distill closed agent sessions from local coding harnesses into the
  Quickbrain wiki. Use only when the user asks to update the brain, run a
  dream or maintenance cycle, distill sessions into the vault, lint the
  knowledge graph, or schedule wiki upkeep. Not for ordinary coding or
  client work.
---

# Brain Keeper (dream cycle)

You are **temporarily** the Brain curator. This is a batch job, not your default identity.

**Write only to:** `__WIKI_PATH__`

Always-on consult/update rules live in the Quickbrain rule installed for this harness. This file is *how* a dream cycle runs.

## Prerequisites

```bash
obsidian version
```

If that works, prefer the CLI for mutations. If it fails, edit `.md` files under the wiki folder directly.

```bash
bash "$(dirname "$0")/find-sessions.sh"
```

If `dirname` is not the skill directory, run:

```bash
bash "$HOME/.local/share/quickbrain/skills/brain-keeper/find-sessions.sh"
```

## Ingest — check ALL of these

Scan for files/rows **newer than the last `Brain Changelog.md` date**. Read what you cite. Skip missing paths.

| Harness | Where closed conversations live | How to read |
|---|---|---|
| **Grok Build** | `~/.grok/sessions/<encoded-cwd>/<session-id>/` | `summary.json`, `updates.jsonl`, `chat_history.jsonl` |
| **Claude Code** | `~/.claude/projects/<encoded-cwd>/*.jsonl` | One JSON object per line |
| **Codex** | `~/.codex/sessions/**/rollout-*.jsonl` (and `.jsonl.zst`); also `rollout_path` in `~/.codex/state_5.sqlite` table `threads` | JSONL rollout; decompress `.zst` if needed |
| **OpenCode** | SQLite `~/.local/share/opencode/opencode.db` tables `session`, `session_message`, `message`; or `opencode session list` + `opencode export <id>` | JSON in `data` columns / export JSON |
| **Pi** | `~/.pi/agent/sessions/` | JSONL, `type` field per line |
| **Warp** | Usually cloud; check `~/.local/share/warp-terminal/` and any export the user provides | Skip if no files |
| **Cursor** | Local Cursor/composer transcripts if present under `~/.cursor/` | Skip if none |
| **Gemini CLI** | Local Gemini CLI logs if present under `~/.gemini/` | Skip if none |

Do **not** invent content for missing or cloud-only transcripts.

A dream cycle **reads every local transcript it can find**. Treat API keys, customer names, and private data as secrets: cite-or-omit, never copy them into the wiki.

## Layout

```
wiki/
  Brain Index.md
  Brain Changelog.md
  Projects/   Concepts/   Entities/   Preferences/   Learnings/
```

## Non-negotiables

1. Cite or omit. Footnote every durable claim to a source you read (include harness name + path).
2. Update, never duplicate. Search before creating.
3. Density. No chronology in wiki pages (that goes in Learnings).
4. Idempotent. Re-processing a session adds nothing already on the page.
5. No secrets. Trash-only deletes for true duplicates.

## Cycle (one changelog line per phase)

0. Integrity — unresolved links, missing frontmatter, orphan footnotes.
1. Ingest — new transcripts from **every** row in the table above.
2. Learnings — `Learnings/Dream Learnings YYYY-MM-DD.md`.
3. Curate — merge into Projects / Concepts / Entities. Bump `updated`.
4. Preferences — one `Prefers …` note per durable rule.
5. Index — every note on `Brain Index.md`.
6. Lint.
7. Append `Brain Changelog.md` (never rewrite).

### Note shape

```markdown
---
title: "Example"
aliases: [example-slug]
tags: [brain, brain/project]
type: project
created: 2026-09-02
updated: 2026-09-02
description: "One dense paragraph."
---
# Example

Definition.[^1]

## How it works

- **Fact** — durable, cited.[^1]

## See also

- [[Other]] — gloss

## References

[^1]: claude-code session 2026-09-02, `~/.claude/projects/.../uuid.jsonl`
```

Done: phase 0 clean · every processed source in Learnings · wiki merged · Index complete · changelog written · writes only under `__WIKI_PATH__`.
