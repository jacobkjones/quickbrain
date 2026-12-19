# Running a dream

Quickbrain installs a command in `~/.local/bin`. Add that directory to your PATH or call the command by its full path. The controller uses Python 3.10+ on Unix. Nightly scheduling requires a Linux systemd user manager with mount namespaces enabled.

## Choose what reads what

The runner is the program that calls the model. Sources are the local conversations it may learn from. Agent wiring controls which applications get the everyday memory rule. Set these independently.

```bash
quickbrain configure --runner codex --model default --sources codex,claude \
  --exclude private-client,personal-research --since 2026-12-01 --review yes
quickbrain doctor --probe
quickbrain dream --preview
quickbrain dream --review
quickbrain status
```

Use an exact model ID your account supports in place of `default`. To change only the model, use `quickbrain configure --model MODEL_ID`. Changing runners resets the model to the new runner's default unless you supply one. The command resolves and pins the executable on selection. Set `--binary /absolute/path` to override it. No automatic provider fallback occurs.

```bash
quickbrain configure --runner claude --model sonnet
quickbrain configure --runner grok --model default
quickbrain configure --runner codex --model default
```

A new selection affects both manual and scheduled runs. The live probe sends a small empty extraction request, uses your account and can incur charges. Run it after changing CLI versions, accounts or models. The local doctor checks configuration and wiki integrity without a model call.

## Scope and privacy

- Automatic extraction supports Codex rollout JSONL, Claude Code project JSONL, Grok chat history JSONL and Pi session JSONL. The installed helper also inventories additional sources for manual review. Compressed files, app databases and cloud conversations require separate review. No claim of full coverage is made for arbitrary agent versions.
- The starting date filters file modification times. A changed older file can include earlier messages on its first pass. Afterward the controller remembers processed sizes and timestamps locally for each wiki. Appended conversations resume at the saved byte offset. Use `--since` to widen the initial window. Previously processed files remain checkpointed.
- Each file must have been idle for at least 15 minutes. Codex needs a completed turn. Other adapters use the last speaker as a heuristic. Incomplete or changing files remain eligible next time. Exclusions match case-insensitive substrings of transcript paths and available working directories. Use `--exclude ''` with configure to clear them. When exclusions are set, sessions without a recorded working directory are skipped. Exclusions also apply to note titles. They do not remove mentions from message text.
- Preview lists session IDs, counts, runner, model and outbound titles by batch. Use `quickbrain dream --preview-text` in a private terminal to see the filtered payloads locally. The model receives up to 1,200 characters per message across as many batches as needed, titles mentioned in each batch and the generic Learnings destination. It may receive sensitive information. Review happens **after** processing by the configured provider. Filtering is best effort. Omit confidential sources and avoid mixing clients in one wiki if their titles are sensitive. CLI providers may keep their own history or logs.
- The controller requests read-only Codex execution or disables built-in tools on Claude and Grok. It validates structured proposals, restricts destination pages, and checks citations against the batch. The scheduler uses a private temporary directory and limits filesystem writes to the wiki and state directories. Manual runs rely on CLI settings and local permissions. Use trusted CLIs, plugins and accounts. A runner that needs to refresh credentials may require a separate interactive login.
- The default is review. `quickbrain status` shows the private JSON file. Inspect the proposed facts, remove unwanted entries from the facts array or edit text, and keep source and checkpoint metadata intact. `quickbrain apply` applies the reviewed set. `quickbrain discard` leaves the files eligible for another attempt. Set `--review no` for automatic small updates. Large batches, new topics and some sensitive wording still require review. A pending review pauses subsequent runs.
- Only the controller edits the wiki. It compares claims against existing bullets, applies citations and runs lint before and after changes. No new facts means no wiki entry. Local state advances on successful processing only. Keep a separate backup and avoid concurrent editing during application.

## Inspect and recover

```bash
quickbrain status
quickbrain lint
quickbrain compact
quickbrain sync status
systemctl --user list-timers quickbrain-keeper.timer
journalctl --user -u quickbrain-keeper.service -n 30
```

Status includes the last local scan and failure count. Desktop notifications require notify-send and a session bus. If login fails, sign in using the configured executable, run the probe and retry the dream. There is no need to move the date forward. A failed scan retains previous checkpoints. Each machine needs its own config, state and login. Stagger timers on shared wikis.

Compact is a read-only editorial report. Move historical detail into dated archives with links from current notes. Keep the index under 30 words per summary and split pages over 1,500 body words by subject. Preserve citations. Only promote decisions that change future work. Never create notes for routine checks.

Lint checks the active wiki, inline and fenced code exclusions, links, metadata, index coverage and footnote pairs. Historical archive and changelog text are outside active-page lint. Learning pages may omit the description and update date. Lint cannot establish factual accuracy or guarantee secret removal.

For a broader, local metadata inventory run the installed helper. Do not send the inventory to a provider without reviewing scope.

```bash
python3 "${XDG_DATA_HOME:-$HOME/.local/share}/quickbrain/skills/brain-keeper/keeper.py" inventory --days 14
```
