# Sync your Brain

Choose where your Markdown files live separately from how they sync. Obsidian can edit the Brain with any sync method.

## Keep the Brain on one machine

Choose `local`, or run:

```bash
./install.sh --sync local --wiki ~/Quickbrain
```

No sync service is configured.

## Use Obsidian Sync

Choose `obsidian` and the path to your vault or Brain subfolder. Quickbrain wires agents to that folder and prints the remaining steps.

In Obsidian, sign in, enable **Sync** in **Core plugins**, then connect or create a remote vault in **Settings > Sync**. Complete encryption setup in Obsidian. Quickbrain does not handle your Obsidian login or encryption password. See the [official Obsidian Sync setup guide](https://help.obsidian.md/sync/setup).

On another machine, connect the remote vault in Obsidian and let the initial sync finish. Run Quickbrain with `--mode existing` and that machine's local Brain path. For a Brain subfolder, Obsidian syncs the containing vault.

## Use Obsidian Headless on a remote computer

[Obsidian Headless](https://obsidian.md/help/sync/headless) needs an Obsidian Sync subscription and Node.js 22 or newer. Back up the vault first. Use one sync client per device. Quickbrain checks for known conflicting registrations, but it cannot detect every running sync client.

A remote service with filesystem access may see the entire downloaded vault. Choose a trusted computer and consider a dedicated vault for shared notes. Authenticate in the provider’s terminal prompts. Keep passwords and encryption keys out of scripts and chat.

```sh
npm install -g obsidian-headless
ob login
ob sync-list-remote
```

Choose the intended remote vault. Replace both example names below. Start with an empty local folder. Stop if any command fails. Skip setup for an already linked vault.

```sh
vault="$HOME/Vaults/Work"
mkdir -p "$vault"
ob sync-setup --vault "Work" --path "$vault"
ob sync --path "$vault"
./install.sh --discover --root "$vault"
```

Check the initial download against a known note. The vault root and the Brain subfolder can differ. Use the same path for both when the Brain is the whole vault.

```sh
./install.sh --dry-run --sync obsidian-headless --vault "$vault" --wiki "$vault/Brain" --mode existing
./install.sh --yes --sync obsidian-headless --vault "$vault" --wiki "$vault/Brain" --mode existing
quickbrain sync status --json
```

Setup checks the local registration, login and Brain index. A configured client does not prove the remote is current. Run `quickbrain sync run` for a single provider sync of the **whole vault**, which may upload local changes. For continuous sync, supervise `ob sync --continuous --path "$vault"` instead. Keep one sync process per vault. Quickbrain does not start one automatically.

If this machine cannot use Obsidian, choose a private GitHub repository or an externally synced folder. Do not layer two sync providers on the same folder.

## Use a private GitHub repository

Authenticate first:

```bash
gh auth login --hostname github.com
```

To clone an existing private repository into an empty or nonexistent folder:

```bash
./install.sh --sync github --github-repo OWNER/private-brain \
  --mode existing --wiki ~/Quickbrain
```

An existing clone can be reused if the wiki is the repository root and `origin` matches the selected GitHub repository. Quickbrain leaves branches, local changes, and remotes intact. It does not pull into an existing clone.

To create an empty private remote for a new or existing local folder:

```bash
./install.sh --sync github --github-repo OWNER/private-brain \
  --create-github-repo --mode new --wiki ~/Quickbrain
```

Creation is explicit. Quickbrain uses `gh repo create --private` and verifies privacy before configuring the local repository. It rejects public repositories and folders nested in other Git repositories. It never makes commits or pushes. The implementation uses the documented [GitHub CLI create](https://cli.github.com/manual/gh_repo_create) and [view](https://cli.github.com/manual/gh_repo_view) commands.

Review the files before your first upload:

```bash
cd ~/Quickbrain
git status --short
git add -- '*.md' Projects Concepts Entities Preferences Learnings
git diff --cached
```

If the staged notes contain only what you intend to sync, commit them and push the current branch:

```bash
git commit -m "Save Brain notes"
git push -u origin HEAD
```

Before the next work session, commit or otherwise preserve local changes, then run `git pull --ff-only`. If Git reports diverged history, resolve it manually. Never force-push to fix a sync conflict. Verify the repository remains private before future uploads.

On another machine, clone through the installer and select the agents on that machine. Paths and agent wiring are local, so the two machines can use different wiki paths.

## Use a synced folder

Choose `folder` and a folder already managed by iCloud, Dropbox, Syncthing, or another sync tool. Quickbrain does not configure that service. Let initial sync finish before connecting agents on another machine.

Use one sync mechanism per Brain folder. Let sync finish between machines, and avoid running two keeper cycles against the same wiki at once. The nightly lock protects only wrapper runs on one machine.
