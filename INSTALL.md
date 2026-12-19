# Set up Quickbrain for a person or an agent

Start by asking whether this computer should join an existing Brain or create a new one. A working local install tells you nothing about whether another computer can see the same notes.

You need Bash and Python 3.10+ on Unix. Run these commands as the person who will use the notes. Put `~/.local/bin` on that account’s PATH. Keep the source checkout separate from the notes.

## 1. Find the notes

From the Quickbrain checkout, run this before installing.

```sh
./install.sh --discover --json
```

After installation, use `quickbrain discover --json`. Both commands check the saved config, local Obsidian registrations, ~/Quickbrain, Documents and the home folder. Discovery checks filenames without reading note bodies. It skips hidden folders, symlinked children and Git subtrees and searches up to three levels deep with a 512-directory queue. A vault may contain several Brains. A registered folder alone does not prove sync is running.

Use `./install.sh --discover --root "/path/to/notes" --json` to search a specific folder instead. Check the configured path separately if it has moved. Keep the results private. They contain local paths.

- **One match** Confirm that the user intended this Brain and sync method.
- **Several matches** Ask which to use. Never merge or overwrite candidates automatically.
- **No match on a new computer** Connect the selected [sync provider](docs/sync.md) first. Wait for the initial download, then repeat discovery. Do not search cloud drives, private repositories or accounts without permission.
- **No match and a new Brain requested** Choose a dedicated folder outside Git and use the new installation below.

## 2. Preview and install

For an existing Brain in a folder managed by a sync app, replace the example path with the local folder containing Brain Index.md.

```sh
./install.sh --dry-run --json --require-brain --sync folder --wiki "$HOME/Notes/Brain"
./install.sh --yes --json --require-brain --sync folder --wiki "$HOME/Notes/Brain"
```

For a new local Brain, use these commands instead.

```sh
./install.sh --dry-run --json --mode new --sync local --wiki "$HOME/Quickbrain"
./install.sh --yes --json --mode new --sync local --wiki "$HOME/Quickbrain"
```

Check `wiki_writes` for starter files and onboarding notes, `local_writes` for installer and agent files, and `managed_links` for selected skill and rule links. Paths may include private project or person names. Keep the preview local. A GitHub clone can bring down other files that the local preview cannot see.

With `--mode existing` or an existing Brain Index.md, setup skips all starter files and onboarding notes. It leaves missing files missing. An empty `wiki_writes` list means the installer plans no note changes. Use `--require-brain` to refuse a missing or empty index. To initialize an empty folder, choose `--mode new`.

The preview also reports the runner, sources and timer. It skips network, authentication and provider checks. Review the plan before using `--yes`. An unattended install without confirmation stops. Errors return a nonzero exit code. Keep stderr for diagnosis.

Use `--harnesses none` to skip coding-agent rules, or list specific agents such as `--harnesses grok,cursor`. Quickbrain still installs its shared Brain Keeper skill. Do not enable nightly processing without permission to send selected chats to a model provider.

## 3. Check the result on the intended computer

```sh
quickbrain agent verify --json
quickbrain sync status --json
quickbrain doctor --json
```

The first command opens the index and reports a location ID derived from the path. The ID catches path changes on one machine. It cannot prove two computers have the same files. Confirm a known, non-sensitive note has arrived on both sides. For write access, run `quickbrain agent verify --write` from the agent’s own environment with permission. It creates and removes a temporary file. Sync services may observe it.

Doctor reports runner availability and login status where the CLI supports it. Grok authentication can remain unknown. Use `grok login --device-auth` if needed. Keep login codes out of chats and notes. Only run `quickbrain doctor --probe` with permission for a live, potentially billable model request. It sends an empty sample. Missing model access does not prevent normal note use.

If a previous install created an empty local Brain, leave it in place. Run the existing-Brain preview and install with the correct path. Review any local notes separately. Restart wired agents and regenerate personal skills after changing paths.

## 4. Connect a personal agent

Run one of these commands on the computer where the agent can access the Brain. Each creates a new directory containing SKILL.md and instructions.md. Use a fresh directory outside the wiki and Git. Review both files before sharing. They contain a location ID and instructions, without note content or the absolute path.

### Grok Bot

```sh
quickbrain agent setup grok-bot --output "$HOME/quickbrain-bot"
```

Ask Grok Bot to save the generated SKILL.md as a private skill named Quickbrain. Review the files and check which Bots can use the skill. Send the standing preference paragraph from instructions.md to the intended Bot. Ask it to confirm that it saved the preference. In a fresh chat, ask about a known project and confirm it uses the skill. See [Grok Bot skills](https://docs.grok.com/grok-bot/skills-routines-and-automations).

Grok CLI rules do not configure Grok Bot. Dreams can review supported local CLI transcripts. They cannot fetch hosted Bot chats. For a durable decision from a Bot chat, explicitly ask a write-enabled Bot to save a short, cited note.

### ChatGPT Dots

```sh
quickbrain agent setup dots --output "$HOME/.agents/skills/quickbrain"
```

[Connect the computer to your dot](https://help.openai.com/en/articles/20001530-getting-started-with-your-dot). Review the local skill and copy the standing preference paragraph from instructions.md into the dot’s custom instructions. Ask it to use the Quickbrain skill in a local task. If it cannot see the skill, give it the reviewed instructions directly. Connecting Codex alone does not grant the dot computer access.

### Check access

Ask the agent to run `quickbrain agent verify --json` locally, compare the location ID in its instructions and report only whether it matched. On a match, the returned `wiki` field gives the local folder containing Brain Index.md. If the check fails, use `quickbrain discover --json` to diagnose the path before regenerating the skill. If it cannot run the command, leave the setup unverified. Never upload a vault to work around missing access.

The default is `--access read`. Use `--access write` for cited updates or `--access maintain` for maintenance on explicit request. These are instructions. Enforce actual restrictions with operating system and platform permissions. Generated skills do not install a timer or give Quickbrain access to hosted chat history. Remove the dedicated package and disable any saved skill or instructions in the platform to disconnect it.
