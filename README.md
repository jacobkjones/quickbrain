# Quickbrain

Quickbrain lets coding agents share a folder of Markdown notes. When you start a new chat in Codex, it can read what Claude Code wrote about your project.

**Paste this into your agent to get started**

```text
Set up Quickbrain for me using https://github.com/jacobkjones/quickbrain.
Follow INSTALL.md. Ask whether to connect an existing Brain or start a new one.
Show me the dry run before installing, then verify access and report sync status.
```

[Agent setup guide](INSTALL.md) · [Walkthrough](https://quickbrain.dev/#how) · [Build a command](https://quickbrain.dev/#nightly) · [CLI reference](#cli-reference) · [MIT license](LICENSE)

## Why do the checkout tests keep failing?

Two test files use the same shopping cart. Each passes on its own. Run them in parallel and they overwrite each other's cart items.

You figure this out with Claude Code and ask it to save the command that worked. Here's what it might write in `Projects/Storefront.md`:

```markdown
# Storefront

**Checkout tests** Run `npx jest checkout --runInBand`.
Parallel tests overwrite each other's cart items.[^1]

[^1]: Claude Code, checkout debugging session
```

A week later, the tests fail in CI. You ask Codex why. It can read the note, suggest checking whether CI runs the tests in parallel, and point you to the original decision. It doesn't need access to your Claude chat.

Quickbrain installs instructions that tell each agent to look up the relevant project, update existing notes when something changes and cite the source. You can read or edit the files in any text editor. Obsidian is optional.

## Which agents can I use?

| What you want to do | Supported tools |
| --- | --- |
| Read and update the shared wiki during a chat | Claude Code, Codex, Cursor, Gemini CLI, Grok, OpenCode, Pi, Warp |
| Generate a skill and instructions for manual activation | Grok Bot, ChatGPT Dots with local computer access |
| Look back through saved chats automatically | Claude Code, Codex, Grok, Pi |
| Run the model that suggests edits | Codex, Claude Code, Grok |

Sharing notes works independently of chat history. For example, Cursor can use the wiki even though Quickbrain doesn't automatically read Cursor transcripts.

## Install

You'll need Bash and Python 3.10 or newer on Unix. Put `~/.local/bin` on your `PATH` so your shell can find `quickbrain`. [gum](https://github.com/charmbracelet/gum) is optional.

```bash
git clone https://github.com/jacobkjones/quickbrain.git
cd quickbrain
./install.sh
```

The installer asks where to keep your notes, how to sync them and which agents to set up. You can create a wiki or use an existing folder, including a folder inside an Obsidian vault. Check the setup summary before you confirm. Nightly runs are off by default. Keep the wiki outside Git checkouts. If you intentionally keep notes in a trusted Git checkout, pass `--allow-git-wiki` for local, folder or Obsidian setup. GitHub sync has separate [private repository checks](docs/sync.md).

New Brains can include starter notes about your work, projects, people and preferences. With `--mode existing` or an existing `Brain Index.md`, the installer leaves the notes alone, including files you deliberately removed. Check `wiki_writes` in `./install.sh --dry-run --json` before connecting a synced folder.

Run `./install.sh --discover --json` to find local Brains. Preview changes with `./install.sh --dry-run`. For unattended setup, pass `--yes`. Add `--require-brain` to stop if the selected folder lacks a readable Brain Index.md. A detected agent can use notes even if its dream runner is signed out.

For a noninteractive install with two agents:

```bash
./install.sh --yes --wiki ~/Notes/brain --sync local \
  --harnesses claude,codex --name "Ada" --projects "Storefront"
```

Restart the agents so they load the new instructions. The wiki has a `Brain Index.md` and folders for Projects, Concepts, Entities, Preferences and Learnings.

## What's a dream?

Sometimes you close a chat before anyone writes down the fix. A **dream** goes back through selected chats and asks a model to suggest edits to the wiki. You can ask a connected agent to "update the brain" or run `quickbrain dream` in your terminal.

The **runner** is the command-line tool that calls the model. The **sources** are the tools whose saved chats Quickbrain reads. You can use Codex to review Claude Code sessions, for example. Sign in to the runner on the machine where you'll run the dream.

### Preview your first run

This example uses the default Codex model to review Codex and Claude Code chats. Replace the example exclusion with a path or project name you want to skip.

```bash
quickbrain configure --runner codex --model default \
  --sources codex,claude --exclude private-client --review yes
quickbrain dream --preview
```

The preview shows the runner, model, session IDs, message and character counts, and the titles for each batch. To inspect the filtered text too, run `quickbrain dream --preview-text` in a private terminal. Both previews stay local. A later run scans again, so new chats can change the results.

**What leaves your machine?** When you run a dream, your model provider receives filtered chat excerpts and matching wiki page names. Quickbrain includes a page when its title appears in that batch, plus a generic `Learnings` destination. Your provider may charge for the request. Review happens **after** the provider processes the excerpts. Discarding a suggestion keeps it out of the wiki.

### How Quickbrain reads and filters chats

A transcript is the conversation log your coding tool saves on disk. Quickbrain reads local JSONL files for the sources you select. It skips recently active files and looks for signs that the conversation ended. It can't recover chats stored only in the cloud.

- **File selection.** Quickbrain waits for 15 minutes of inactivity. It checks exclusions against file paths and working directories when available. With exclusions set, Quickbrain skips chats without a recorded working directory and omits matching note titles. Exclusions do not redact words inside other chats.
- **Message filtering.** Quickbrain takes user and assistant text, skips messages with a private key header and drops lines matching patterns such as email addresses, API keys or password assignments. It takes up to 1,200 characters per message.
- **Note review.** The model suggests facts. Quickbrain checks the proposed destinations and citations, looks for duplicates and runs wiki checks before and after writing.

Filters can miss names, confidential code and credentials. Across batches, the provider can receive every retained message in a conversation. Leave sensitive sources out and check your wiki titles, too. Your coding tools may keep their own logs. Quickbrain has no hosted service that receives your wiki or transcripts.

### Review the suggested edits

```bash
quickbrain dream --review
quickbrain status
```

If there are suggestions, `status` shows the path to a local JSON file. Edit or remove entries in the `facts` array. Leave the source and progress metadata intact.

- Run `quickbrain apply` to save the reviewed edits.
- Run `quickbrain discard` to drop the suggestions. The chats remain eligible for another run.

A pending review pauses later dreams. Review is on by default. With `--review no`, Quickbrain can apply small updates automatically. New topics, larger batches and some sensitive wording still require review.

### Change the runner or model

```bash
quickbrain configure --runner claude --model sonnet
quickbrain configure --runner grok --model default
quickbrain configure --runner codex --model default
```

These are alternatives. Run one to save your choice for manual and scheduled dreams. To change just the model, use `quickbrain configure --model MODEL_ID` with an ID your account supports. Quickbrain keeps the same transcript sources when you switch runners.

[Build a command in your browser](https://quickbrain.dev/#nightly) or read the [guide to running and troubleshooting dreams](docs/brain-keeping.md).

## CLI reference

| Command | What it does |
| --- | --- |
| `quickbrain dream --preview` | List eligible chats without contacting a model. |
| `quickbrain dream` | Run a dream with your saved settings. |
| `quickbrain dream --review` | Require review for this run. |
| `quickbrain apply` | Write reviewed edits to the wiki. |
| `quickbrain discard` | Drop pending edits and allow a retry. |
| `quickbrain status` | Show the last scan, failures and pending edits. |
| `quickbrain doctor` | Check local settings and wiki integrity. |
| `quickbrain doctor --probe` | Also send a small live request to the selected model. |
| `quickbrain lint` | Check links, footnotes, metadata and index coverage. |
| `quickbrain compact` | List long notes and index entries for you to shorten. This command only reports. |
| `quickbrain discover --json` | Find local wikis and Obsidian vaults. |
| `quickbrain doctor --json` | Check notes, sync settings and runner access without calling a model. |
| `quickbrain sync status --json` | Check the selected provider and see the next step. |
| `quickbrain sync run` | Run Obsidian Headless once for the configured vault. |
| `quickbrain agent verify` | Test index access. Add `--write` for a temporary file check. |

## Schedule a nightly review

On Linux with a systemd user session and mount namespaces enabled, run:

```bash
./install.sh --nightly --runner codex --model default --sources codex --review yes
```

Confirm the sources before enabling the timer. Noninteractive nightly setup requires an explicit `--sources` list, even on reruns. The timer starts around 3:07 AM local time, with a random delay of up to ten minutes. The service restricts filesystem writes. Manual runs use your account permissions and agent settings. Only schedule reviews on machines you control.

Each machine tracks its own progress. If a scan fails, the next attempt resumes from the last successful scan. Quickbrain won't switch providers on failure. Run `./install.sh --no-nightly` to turn the timer off. On systems without systemd, run dreams manually.

## Share notes between computers

Keep the wiki local, use Obsidian Sync or another synced folder, or connect a private GitHub repository. Let your notes finish syncing before using them on another computer. Run the installer on each machine and sign in to its runner separately.

GitHub sync requires Git and the authenticated [GitHub CLI](https://cli.github.com/). To connect an existing private wiki:

```bash
gh auth login --hostname github.com
./install.sh --yes --mode existing --wiki ~/Quickbrain \
  --sync github --github-repo OWNER/private-brain
```

Add `--create-github-repo` to create an empty private repository. You decide what to commit and push. See [Sync your Brain](docs/sync.md) before uploading notes.

## Change or remove the installation

Run `./install.sh` again to change your setup. It reads plain key-value settings from `~/.config/quickbrain/config` or the equivalent under `XDG_CONFIG_HOME`. Each machine keeps its own settings, scan progress and pending edits.

- Use `--harnesses auto` to detect agents again, a comma-separated list to select them, or `none` to remove agent rules while keeping the shared skill. The installer preserves unrelated instructions and stops if it finds conflicting rules or skills.
- To relocate a wiki, move or sync the folder first. Run the installer with `--wiki NEW_PATH --mode existing`. Use `--mode new` for a fresh wiki.
- Run `./uninstall.sh` to remove Quickbrain's links, marked instructions and timer. Your notes, settings, generated files and local logs stay on disk.

## Run the tests

Tests use temporary profiles, local Git fixtures and simulated agent commands. They don't call a paid model or create remote repositories.

```bash
bash tests/install-dry-run.sh
python3 -m unittest discover -s tests -p 'test_*.py'
python3 tests/check_secrets.py
```

## License and site information

Quickbrain is free to use under the [MIT License](LICENSE). Model and sync providers may charge for their services.

[Privacy](https://quickbrain.dev/privacy) · [Terms](https://quickbrain.dev/terms) · [Disclaimer](https://quickbrain.dev/disclaimer)

## Contributing

See [how to test a change](CONTRIBUTING.md) or [report a security issue privately](SECURITY.md).
