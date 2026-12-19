"""Behavior checks against the real installer, using isolated profiles and fake services."""
import json
import os
from pathlib import Path
import pty
import select
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
KEEPER = ROOT / 'templates/skills/brain-keeper/keeper.py'


class SetupTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='quickbrain-integration-')
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.home = self.base / 'home'
        self.home.mkdir()
        (self.home / '.codex').mkdir()
        self.bin = self.base / 'bin'
        self.bin.mkdir()
        self.wiki = self.base / 'wiki'
        subprocess.run(['bash', str(ROOT/'tests/isolated-path.sh'), str(self.bin)], check=True)
        self.env = {**os.environ, 'HOME': str(self.home), 'PATH': str(self.bin),
                    'GIT_CONFIG_GLOBAL': '/dev/null', 'GIT_CONFIG_NOSYSTEM': '1',
                    'CALL_LOG': str(self.base / 'calls')}
        for key in ('XDG_CONFIG_HOME', 'XDG_DATA_HOME', 'XDG_STATE_HOME', 'BASH_ENV',
                    'QUICKBRAIN_CONFIG', 'QUICKBRAIN_STATE', 'GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE'):
            self.env.pop(key, None)

    def run_cmd(self, *args, ok=True, **kwargs):
        result = subprocess.run(args, env=self.env, text=True, capture_output=True, **kwargs)
        if ok:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def install(self, *args, ok=True):
        return self.run_cmd('bash', str(ROOT / 'install.sh'), '--yes', '--wiki', str(self.wiki), *args, ok=ok)

    def fake(self, name, body):
        path = self.bin / name
        path.write_text('#!/usr/bin/env bash\nset -euo pipefail\n' + body)
        path.chmod(0o755)

    def config(self):
        path = Path(self.env.get('XDG_CONFIG_HOME', self.home / '.config')) / 'quickbrain/config'
        return dict(line.split('=', 1) for line in path.read_text().splitlines())

    def data(self):
        return Path(self.env.get('XDG_DATA_HOME', self.home / '.local/share')) / 'quickbrain'

    def mock_github(self):
        remote = self.base / 'remote.git'
        self.run_cmd('git', 'init', '--bare', str(remote))
        self.env['FAKE_REMOTE'] = str(remote)
        self.env['FAKE_CREATED'] = str(self.base / 'created')
        self.fake('gh', '''
printf 'gh %s\\n' "$*" >> "$CALL_LOG"
case "$1 $2" in
  'auth status') [[ "${AUTH_FAIL:-0}" == 0 ]] ;;
  'repo view')
    if [[ "${MISSING_REPO:-0}" == 1 && ! -f "$FAKE_CREATED" ]]; then exit 1; fi
    printf '%s\\n' "${PRIVATE_REPO:-true}" ;;
  'repo create') [[ "$*" == *--private* ]]; touch "$FAKE_CREATED" ;;
  'repo clone') git clone "$FAKE_REMOTE" "$4"; git -C "$4" remote set-url origin "https://github.com/$3.git" ;;
  *) exit 99 ;;
esac
''')

    def test_agent_install_preview_and_headless_confirmation(self):
        installer = str(ROOT/'install.sh')
        before = list(self.home.rglob('*'))
        self.fake('codex', 'touch "$CALL_LOG"')
        result = self.run_cmd('bash', installer, '--dry-run', '--json', '--wiki', str(self.wiki))
        plan = json.loads(result.stdout)
        self.assertTrue(plan['dry_run'])
        self.assertEqual(plan['agents'], ['codex'])
        self.assertIn(str(self.home/'.codex/skills/brain-keeper'), plan['managed_links'])
        self.assertEqual(before, list(self.home.rglob('*')))
        self.assertFalse(Path(self.env['CALL_LOG']).exists())
        refused = self.run_cmd('bash', installer, '--json', ok=False, input='')
        self.assertIn('--yes', refused.stderr)
        self.assertIn('error', json.loads(refused.stdout))
        self.assertFalse(self.wiki.exists())
        self.wiki.mkdir()
        self.install('--require-brain', ok=False)
        self.assertEqual(list(self.wiki.iterdir()), [])
        self.fake('codex', '[[ "$*" == "login status" ]] || exit 99')
        live = json.loads(self.install('--json').stdout)
        self.assertEqual(live['authentication'], 'signed in')
        self.assertEqual(live['managed_links'], plan['managed_links'])

    def test_discover_registered_and_bounded(self):
        vault = self.base/'remote vault'
        brain = vault/'Brain'
        brain.mkdir(parents=True)
        (brain/'Brain Index.md').write_text('do not print this')
        registry = self.home/'.config/obsidian/obsidian.json'
        registry.parent.mkdir(parents=True)
        registry.write_text(json.dumps({'vaults': {'key': {'path': str(vault)}}}))
        (self.home/'shortcut').symlink_to(brain)
        result = self.run_cmd('bash', str(ROOT/'install.sh'), '--discover', '--json')
        self.assertNotIn('do not print', result.stdout)
        self.assertEqual(json.loads(result.stdout)['brains'], [str(brain)])
        self.install()
        cli = str(self.home/'.local/bin/quickbrain')
        self.assertEqual(json.loads(self.run_cmd(cli, 'discover', '--root', str(self.home),
                                                '--json').stdout)['brains'], [])
        report = json.loads(self.run_cmd(cli, 'discover', '--json').stdout)
        self.assertEqual(report['configured'], str(self.wiki))
        self.assertIn(str(vault), report['vaults'])
        self.assertIn(str(self.wiki), report['brains'])

    def test_headless_requires_initial_index_and_one_client(self):
        self.fake('ob', """
case "$1" in
  sync-status) [[ "$2" == --path && "$3" == "$TEST_VAULT" ]] || exit 3
    if [[ -f "$HOME/out" ]]; then echo 'Not logged in.'; fi
    echo 'Sync Configuration:' ;;
  sync-list-local) printf '{"vaults":[{"path":"%s"}]}' "$TEST_VAULT" ;;
  sync) [[ "$2" == --path && "$3" == "$TEST_VAULT" ]] || exit 1
    echo synced >> "$CALL_LOG" ;;
  *) exit 99 ;;
esac
""")
        self.env['TEST_VAULT'] = str(self.base)
        opts = ['--mode','existing','--sync','obsidian-headless','--vault',str(self.base)]
        self.wiki.mkdir()
        self.install(*opts, ok=False)
        self.assertEqual(list(self.wiki.iterdir()), [])
        (self.wiki/'Brain Index.md').write_text('# Brain Index')
        self.install(*opts, '--vault', str(self.home), ok=False)
        (self.home/'out').touch()
        self.assertIn('signed out', self.install(*opts, ok=False).stderr)
        (self.home/'out').unlink()
        self.install(*opts)
        cli = str(self.home/'.local/bin/quickbrain')
        report = json.loads(self.run_cmd(cli, 'sync', 'status', '--json').stdout)
        self.assertEqual(report['state'], 'configured')
        self.assertFalse(Path(self.env['CALL_LOG']).exists())
        self.run_cmd(cli, 'sync', 'run')
        self.assertEqual(Path(self.env['CALL_LOG']).read_text(), 'synced\n')
        self.assertTrue(json.loads(self.run_cmd(cli, 'sync', 'status', '--json').stdout)['last_quickbrain_sync'])
        self.install('--sync', 'obsidian', ok=False)
        registry = self.home/'.config/obsidian/obsidian.json'
        registry.parent.mkdir(parents=True, exist_ok=True)
        registry.write_text(json.dumps({'vaults': {'key': {'path': str(self.base)}}}))
        self.assertIn('desktop', self.install(*opts, ok=False).stderr)
        self.run_cmd(cli, 'sync', 'run', ok=False)

    def test_personal_agent_packages_and_access_check(self):
        self.install('--runner', 'grok', '--harnesses', 'none')
        cli = str(self.home/'.local/bin/quickbrain')
        status = json.loads(self.run_cmd(cli, 'doctor', '--json').stdout)
        self.assertEqual(status['authentication'], 'unavailable')
        self.assertEqual(status['sync']['state'], 'local only')
        self.run_cmd(cli, 'sync', 'run', ok=False)
        before = set(self.wiki.rglob('*'))
        verified = json.loads(self.run_cmd(cli,'agent','verify','--write','--json').stdout)
        self.assertEqual(verified['write'], 'verified')
        self.assertEqual(before, set(self.wiki.rglob('*')))
        for platform in ('grok-bot', 'dots'):
            dest = self.home/platform
            args = [cli, 'agent', 'setup', platform, '--output', str(dest), '--json']
            result = json.loads(self.run_cmd(*args).stdout)
            self.assertEqual(result['access'], 'read')
            skill = (dest/'SKILL.md').read_text()
            self.assertIn(verified['location'], skill)
            self.assertNotIn(str(self.wiki), skill)
            self.assertIn('description: Use whenever a task involves a known client', skill)
            self.assertIn('returned `wiki` field', skill)
            self.assertIn('quickbrain discover --json', skill)
            self.assertIn('local CLI transcripts', skill)
            guidance = (dest/'instructions.md').read_text()
            self.assertIn('standing preference', guidance)
            self.assertNotIn('Connect apps', guidance)
            self.assertNotIn(str(self.wiki), guidance)
            self.assertIn('Read only. Do not modify', (dest/'instructions.md').read_text())
            self.run_cmd(*args, ok=False)
            self.run_cmd(*args, '--output', str(self.wiki/platform), ok=False)
        for access in ('write', 'maintain'):
            self.run_cmd(cli, 'agent', 'setup', 'dots', '--access', access,
                         '--output', str(self.home/access))
            self.assertNotIn('Read only. Do not modify', (self.home/access/'SKILL.md').read_text())

    def test_existing_index_never_restores_starters(self):
        self.install()
        for relative in ('README.md', 'Concepts/How Quickbrain Works.md', 'Projects/.gitkeep',
                         'Entities/.gitkeep', 'Learnings/.gitkeep', 'Preferences/.gitkeep'):
            (self.wiki/relative).unlink()
        (self.wiki/'Projects').rmdir()
        def snapshot():
            return {p.relative_to(self.wiki): (p.stat().st_mtime_ns, p.read_bytes() if p.is_file() else None)
                    for p in self.wiki.rglob('*')}
        before = snapshot()
        for mode in ('existing', 'new'):
            args = ['--mode', mode, '--projects', 'Skip me', '--name', 'Skip me']
            preview = json.loads(self.install(*args, '--dry-run', '--json').stdout)
            self.assertEqual(preview['wiki_writes'], [])
            self.assertEqual(preview['mode'], 'existing')
            self.install(*args)
            self.assertEqual(snapshot(), before)

    def test_preview_files_match_new_install(self):
        args = ['--name', 'Ada', '--people', 'Ada,Charles', '--projects', 'Demo, Demo',
                '--prefs', 'Short replies']
        plan = json.loads(self.install(*args, '--dry-run', '--json').stdout)
        self.assertFalse(self.wiki.exists())
        self.install(*args)
        actual = sorted(str(p) for p in self.wiki.rglob('*') if p.is_file())
        self.assertEqual(plan['wiki_writes'], actual)
        self.assertIn(str(self.wiki/'Projects/.gitkeep'), actual)
        self.assertIn(str(self.wiki/'Entities/Charles.md'), actual)
        self.assertEqual(sorted(str(p) for p in self.home.rglob('*') if p.is_file() and not p.is_symlink()),
                         plan['local_writes'])

    def test_rerun_keeps_notes_and_saved_path(self):
        self.install('--name', 'Ada', '--prefs', 'precise', '--projects', 'Engine')
        note = self.wiki / 'Entities/Ada.md'
        note.write_text(note.read_text() + '\nDurable fact added later. __TODAY__ stays literal.\n')
        before = note.read_bytes()
        self.install('--mode', 'new', '--name', 'Ada', '--work', 'changed', '--prefs', 'changed')
        self.assertEqual(note.read_bytes(), before)
        self.assertIn('precise', (self.wiki / 'Preferences/Agent defaults.md').read_text())
        self.run_cmd('bash', str(ROOT / 'install.sh'), '--yes')
        self.assertEqual(self.config()['wiki'], str(self.wiki))
        self.assertEqual(self.config()['mode'], 'existing')
        self.assertEqual((self.home / '.codex/AGENTS.md').read_text().count('<!-- quickbrain:start -->'), 1)

    def test_sync_modes_and_existing_folder(self):
        self.wiki.mkdir()
        custom = self.wiki / 'personal.md'
        custom.write_text('Existing vault content')
        for sync in ('obsidian', 'folder', 'local'):
            self.install('--mode', 'existing', '--sync', sync)
            self.assertEqual(self.config()['sync'], sync)
            self.assertEqual(custom.read_text(), 'Existing vault content')
            self.assertEqual(list(self.wiki.iterdir()), [custom])

    def test_wiki_cannot_live_in_source_repository(self):
        self.wiki = ROOT / 'private-brain-not-created'
        self.install(ok=False)
        self.assertFalse(self.wiki.exists())

    def test_wiki_scaffolding_symlinks_are_rejected(self):
        self.wiki.mkdir()
        outside = self.base / 'outside'
        outside.mkdir()
        (self.wiki / 'Projects').symlink_to(outside)
        self.install(ok=False)
        self.assertFalse(self.data().exists())
        self.assertEqual(list(outside.iterdir()), [])

    def test_missing_existing_folder_fails_before_changes(self):
        self.install('--mode', 'existing', ok=False)
        self.assertFalse(self.data().exists())
        self.assertFalse(self.wiki.exists())

    def test_agent_selection_and_deselection(self):
        (self.home / '.claude').mkdir()
        original = '# Existing instructions\nKeep this.\n'
        (self.home / '.codex/AGENTS.md').write_text(original)
        self.install('--harnesses', 'codex')
        self.assertFalse((self.home / '.claude/rules/brain.md').exists())
        self.install('--harnesses', 'claude')
        self.assertNotIn('quickbrain:start', (self.home / '.codex/AGENTS.md').read_text())
        self.assertIn('Keep this.', (self.home / '.codex/AGENTS.md').read_text())
        self.assertTrue((self.home / '.claude/rules/brain.md').is_symlink())
        self.install('--harnesses', 'none')
        self.assertFalse((self.home / '.claude/rules/brain.md').exists())
        self.assertFalse((self.home / '.codex/skills/brain-keeper').exists())

    def test_auto_detects_new_agents_on_rerun(self):
        self.install()
        (self.home / '.gemini').mkdir()
        self.install()
        self.assertIn('quickbrain:start', (self.home / '.gemini/GEMINI.md').read_text())

    def test_unknown_agent_and_invalid_options_fail(self):
        for args in (('--harnesses', 'unknown'), ('--sync', 'invalid'), ('--mode', 'invalid'),
                     ('--wiki',), ('--create-github-repo',)):
            with self.subTest(args=args):
                self.install(*args, ok=False)
        self.assertFalse(self.data().exists())

    def test_other_installation_is_not_replaced_or_uninstalled(self):
        other = self.base / 'private-keeper'
        other.mkdir()
        destination = self.home / '.codex/skills/brain-keeper'
        destination.parent.mkdir()
        destination.symlink_to(other)
        self.install(ok=False)
        self.assertEqual(destination.resolve(), other)
        self.assertFalse(self.wiki.exists())
        self.run_cmd('bash', str(ROOT / 'uninstall.sh'))
        self.assertEqual(destination.resolve(), other)

    def test_conflicting_rule_file_is_preserved(self):
        (self.home / '.claude/rules').mkdir(parents=True)
        rule = self.home / '.claude/rules/brain.md'
        rule.write_text('Private rule')
        self.install('--harnesses', 'claude', ok=False)
        self.assertEqual(rule.read_text(), 'Private rule')

    def test_custom_paths_and_shell_characters(self):
        self.wiki = self.base / 'Brain $cash "quoted"'
        self.env['XDG_DATA_HOME'] = str(self.base / 'data $cash "quoted" %test')
        self.env['XDG_CONFIG_HOME'] = str(self.base / 'config with spaces')
        self.env['XDG_STATE_HOME'] = str(self.base / 'state with spaces')
        self.install('--sync', 'folder', '--name', 'Ada "A" \\ Notes')
        self.assertEqual(self.config()['wiki'], str(self.wiki))
        self.run_cmd('bash', '-n', str(self.data() / 'bin/brain-keeper-nightly.sh'))
        self.run_cmd('python3', str(KEEPER), 'lint', str(self.wiki))
        self.run_cmd('bash', str(ROOT / 'uninstall.sh'))
        self.assertFalse((self.home / '.codex/skills/brain-keeper').exists())

    def test_every_supported_agent_is_wired(self):
        for directory in ('.grok', '.claude', '.codex', '.config/opencode', '.pi/agent',
                          '.warp', '.cursor', '.gemini'):
            (self.home / directory).mkdir(parents=True, exist_ok=True)
        self.install('--harnesses', 'auto')
        for rule in ('.grok/rules/brain.md', '.claude/rules/brain.md', '.warp/rules/brain.md',
                     '.cursor/rules/quickbrain.mdc'):
            self.assertTrue((self.home / rule).is_symlink(), rule)
        for rule in ('.codex/AGENTS.md', '.config/opencode/AGENTS.md', '.pi/agent/AGENTS.md',
                     '.gemini/GEMINI.md'):
            self.assertIn(str(self.wiki), (self.home / rule).read_text())
        self.run_cmd('bash', str(ROOT / 'uninstall.sh'))
        self.assertTrue((self.wiki / 'Brain Index.md').is_file())
        self.assertFalse((self.home / '.cursor/rules/quickbrain.mdc').exists())

    def test_sqlite_inventory_is_read_only_and_filters_dates(self):
        import sqlite3
        import hashlib
        db_path = self.home / '.codex/state_5.sqlite'
        with sqlite3.connect(db_path) as db:
            db.execute('CREATE TABLE threads (id TEXT, rollout_path TEXT, updated_at INTEGER)')
            db.execute('INSERT INTO threads VALUES (?, ?, ?)', ('old', '/old.jsonl', 1))
            db.execute('INSERT INTO threads VALUES (?, ?, ?)', ('new', '/new.jsonl', int(time.time())))
        before = hashlib.sha256(db_path.read_bytes()).hexdigest()
        result = json.loads(self.run_cmd('python3', str(KEEPER), 'inventory', '--days', '1').stdout)
        self.assertEqual([r['id'] for r in result['Codex index']['rows']], ['new'])
        self.assertEqual(hashlib.sha256(db_path.read_bytes()).hexdigest(), before)
        self.assertFalse((db_path.parent / 'state_5.sqlite-journal').exists())

    def test_github_clone_and_reuse_no_upload(self):
        self.mock_github()
        self.install('--sync', 'github', '--github-repo', 'example/private-brain', '--mode', 'existing')
        self.assertTrue((self.wiki / '.git').is_dir())
        self.assertFalse((self.wiki / 'Brain Index.md').exists())
        (self.wiki / 'local.md').write_text('Uncommitted note')
        self.install()
        calls = (self.base / 'calls').read_text()
        self.assertEqual(calls.count('gh repo clone'), 1)
        self.assertNotIn('repo create', calls)
        self.assertNotIn('push', calls)
        self.assertEqual((self.wiki / 'local.md').read_text(), 'Uncommitted note')

    def test_github_creation_is_explicit_private_and_empty(self):
        self.mock_github()
        self.env['MISSING_REPO'] = '1'
        self.install('--sync', 'github', '--github-repo', 'example/new-brain', '--create-github-repo')
        self.assertIn('repo create example/new-brain --private', (self.base / 'calls').read_text())
        self.run_cmd('git', '-C', str(self.wiki), 'rev-parse', '--verify', 'HEAD', ok=False)
        self.assertEqual(self.run_cmd('git', '--git-dir', self.env['FAKE_REMOTE'], 'for-each-ref').stdout, '')

    def test_github_rejects_public_and_unauthenticated(self):
        self.mock_github()
        for variable in ('PRIVATE_REPO', 'AUTH_FAIL'):
            self.env[variable] = 'false' if variable == 'PRIVATE_REPO' else '1'
            self.install('--sync', 'github', '--github-repo', 'example/private-brain', ok=False)
            self.env.pop(variable)
            self.assertFalse(self.wiki.exists())

    def test_github_rejects_nonempty_clone_target_and_nested_repo(self):
        self.mock_github()
        self.wiki.mkdir()
        (self.wiki / 'keep.md').write_text('keep')
        self.install('--sync', 'github', '--github-repo', 'example/private-brain', ok=False)
        self.run_cmd('git', 'init', str(self.base))
        self.wiki = self.base / 'nested'
        self.install('--sync', 'github', '--github-repo', 'example/private-brain', ok=False)
        self.assertFalse(self.wiki.exists())

    def test_github_mismatched_remote_is_preserved(self):
        self.mock_github()
        self.run_cmd('git', 'init', str(self.wiki))
        self.run_cmd('git', '-C', str(self.wiki), 'remote', 'add', 'origin', 'https://github.com/example/other.git')
        self.install('--sync', 'github', '--github-repo', 'example/private-brain', ok=False)
        origin = self.run_cmd('git', '-C', str(self.wiki), 'remote', 'get-url', 'origin').stdout.strip()
        self.assertEqual(origin, 'https://github.com/example/other.git')

    def test_nightly_uses_selected_agent_cwd_skill_and_saved_paths(self):
        self.env['XDG_DATA_HOME'] = str(self.base / 'data with spaces %test')
        self.env['XDG_CONFIG_HOME'] = str(self.base / 'config with spaces')
        self.env['XDG_STATE_HOME'] = str(self.base / 'state with spaces')
        self.fake('systemctl', 'printf "systemctl %s\\n" "$*" >> "$CALL_LOG"\n')
        self.fake('grok', 'echo "unselected grok" >> "$CALL_LOG"\nexit 99\n')
        self.fake('claude', '''
[[ "$PWD" != "$EXPECTED_WIKI" ]]
[[ "$*" == *'--model sonnet'* ]]
[[ "$*" == *'--tools'* ]]
[[ "$(cat)" == *'fixture fact'* ]]
echo claude >> "$CALL_LOG"
echo '{"facts":[]}'
''')
        self.env['EXPECTED_WIKI'] = str(self.wiki)
        self.install('--harnesses', 'claude', '--runner', 'claude', '--model', 'sonnet', '--nightly', '--sources', 'claude', '--since', '2020-01-01')
        fixture = self.home / '.claude/projects/test.jsonl'
        fixture.parent.mkdir(parents=True, exist_ok=True)
        fixture.write_text(json.dumps({'message':{'role':'assistant','content':'fixture fact'}}))
        os.utime(fixture,(time.time()-1800,)*2)
        wrapper = self.data() / 'bin/brain-keeper-nightly.sh'
        self.run_cmd('bash', str(wrapper), cwd='/')
        logdir = Path(self.env['XDG_STATE_HOME']) / 'quickbrain'
        report = next(logdir.glob('*.json'))
        self.assertEqual(report.stat().st_mode & 0o777, 0o600)
        self.assertIn('claude', (self.base / 'calls').read_text())
        self.assertNotIn('unselected grok', (self.base / 'calls').read_text())
        unit = (Path(self.env.get('XDG_CONFIG_HOME', self.home / '.config')) / 'systemd/user/quickbrain-keeper.service').read_text()
        self.assertIn('%%test', unit)
        import shutil
        if shutil.which('systemd-analyze') and os.getenv('XDG_RUNTIME_DIR'):
            self.run_cmd('systemd-analyze', '--user', 'verify', str(Path(self.env.get('XDG_CONFIG_HOME', self.home / '.config')) / 'systemd/user/quickbrain-keeper.service'))
        self.install('--no-nightly')
        self.assertEqual(self.config()['nightly'], '0')
        self.assertIn('disable --now quickbrain-keeper.timer', (self.base / 'calls').read_text())

    def test_nightly_rejects_unselected_runner_before_changes(self):
        self.fake('systemctl', 'exit 0\n')
        self.fake('grok', 'exit 0\n')
        self.install('--harnesses', 'codex', '--nightly', ok=False)
        self.assertFalse(self.wiki.exists())

    def test_nightly_rejects_missing_selected_binary(self):
        (self.home / '.grok').mkdir()
        self.fake('systemctl', 'exit 0\n')
        self.fake('claude', 'exit 0\n')
        self.install('--harnesses', 'grok', '--nightly', ok=False)
        self.assertFalse(self.wiki.exists())

    def test_nightly_lock_refuses_overlap(self):
        self.fake('systemctl', 'exit 0\n')
        self.fake('grok', 'echo invoked >> "$CALL_LOG"\n')
        self.assertIn('--sources', self.install('--harnesses', 'grok', '--nightly', ok=False).stderr)
        self.install('--harnesses', 'grok', '--nightly', '--sources', 'grok')
        lock = self.home / '.local/state/quickbrain/keeper.lock'
        lock.parent.mkdir(parents=True, exist_ok=True)
        import fcntl
        with lock.open('w') as handle:
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
            result = self.run_cmd('bash', str(self.data() / 'bin/brain-keeper-nightly.sh'), ok=False)
        self.assertIn('Another Quickbrain dream', result.stderr)
        self.assertFalse((self.base / 'calls').exists())

    def test_inventory_is_read_only_and_reports_gaps(self):
        sessions = self.home / '.gemini/tmp/project/chats'
        sessions.mkdir(parents=True)
        artifact = sessions / 'session-example.json'
        artifact.write_text('{"message":"private content not printed"}')
        result = self.run_cmd('python3', str(KEEPER), 'inventory', '--all')
        inventory = json.loads(result.stdout)
        self.assertIn(str(artifact), inventory['Gemini CLI']['artifacts'])
        self.assertEqual(inventory['Warp']['status'], 'missing')
        self.assertNotIn('private content not printed', result.stdout)
        self.assertFalse((self.home / '.codex/state_5.sqlite').exists())

    def test_lint_finds_broken_links_footnotes_and_missing_index_entry(self):
        self.install('--name', 'Ada')
        self.run_cmd('python3', str(KEEPER), 'lint', str(self.wiki))
        (self.wiki / 'Projects/Broken.md').write_text('# Broken\n[[Missing]] and claim[^x]\n')
        report = self.run_cmd('python3', str(KEEPER), 'lint', str(self.wiki), ok=False).stdout
        for expected in ('missing frontmatter', 'absent from Brain Index', 'unresolved link', 'missing footnote'):
            self.assertIn(expected, report)

    def test_push_mismatch(self):
        self.mock_github()
        self.install('--sync','github','--github-repo','demo/notes')
        self.run_cmd('git','-C',str(self.wiki),'remote','set-url','--push','origin','https://github.com/demo/other.git')
        self.assertIn('Push destination',self.install(ok=False).stderr)

    def setup_dream(self):
        self.fake('codex', '''
if [[ "$*" == 'login status' ]]; then exit 0; fi
[[ "$*" == *'--model test-model'* && "$*" == *'--sandbox read-only'* ]]
while [[ "$1" != -o ]]; do shift; done
input=$(cat)
[[ "$input" != *'do-not-forward'* ]]
echo called >> "$CALL_LOG"
if [[ -f "$HOME/fail" ]]; then echo "Not signed in" >&2; exit 1; fi
cp "$HOME/response" "$2"
''')
        self.install('--runner','codex','--model','test-model','--since','2020-01-01',
                     '--exclude','privateproject','--projects','Demo')
        self.cli = str(self.home/'.local/bin/quickbrain')
        self.fixture = self.home/'.codex/sessions/rollout-example.jsonl'
        self.fixture.parent.mkdir(parents=True)
        self.answer = self.home/'response'
        self.fact = dict(source=0,page='Projects/Demo',label='Delivery',text='Keep deployments on staging.')
        self.answer.write_text(json.dumps({'facts':[self.fact]}))
        self.target = self.wiki/'Projects/Demo.md'

    def conversation(self, closed=True, cwd='/example', append=False):
        items = [('session_meta',dict(cwd=cwd)), ('event_msg',dict(type='task_started')),
                 ('response_item',dict(role='user',content=[{'type':'input_text','text':'Use staging for Demo.\npassword=do-not-forward'}]))]
        if closed:
            items.append(('event_msg',dict(type='task_complete',last_agent_message='Staging selected.')))
        with self.fixture.open('a' if append else 'w') as out:
            for typ, payload in items:
                print(json.dumps(dict(type=typ,payload=payload)),file=out)
        os.utime(self.fixture,(time.time()-3600,)*2)

    def test_git_parent_requires_consent(self):
        self.run_cmd('git', 'init', str(self.base))
        for sync in ('folder', 'local', 'obsidian'):
            self.assertIn('--allow-git-wiki', self.install('--sync', sync, ok=False).stderr)
            self.assertFalse(self.wiki.exists())
        self.install('--allow-git-wiki')

    def test_preview_scope(self):
        self.setup_dream()
        self.conversation(cwd='')
        self.assertIn('0 files', self.run_cmd(self.cli, 'dream', '--preview').stdout)
        self.conversation()
        (self.wiki/'Projects/Unrelated.md').touch()
        out = self.run_cmd(self.cli, 'dream', '--preview').stdout
        self.assertIn('Projects/Demo', out)
        self.assertNotIn('Use staging', out)
        out = self.run_cmd(self.cli, 'dream', '--preview-text').stdout
        self.assertIn('Use staging', out)
        self.assertNotIn('Unrelated', out)
        self.assertNotIn('do-not-forward', out)
        self.assertFalse((self.base/'calls').exists())

    def test_retry_review_resume_and_no_duplicate(self):
        self.setup_dream()
        self.conversation()
        self.run_cmd(self.cli,'dream','--preview')
        self.assertFalse((self.base/'calls').exists())
        (self.home/'fail').touch()
        self.run_cmd(self.cli,'dream',ok=False)
        self.assertIn('authentication failed',self.run_cmd(self.cli,'status').stdout)
        (self.home/'fail').unlink()
        self.run_cmd(self.cli,'dream')
        self.assertNotIn('Keep deployments',self.target.read_text())
        self.run_cmd(self.cli,'apply')
        self.assertIn('0 files',self.run_cmd(self.cli,'dream').stdout)
        self.conversation(append=True)
        self.run_cmd(self.cli,'dream')
        self.assertEqual(self.target.read_text().count('Keep deployments'),1)
        self.assertEqual((self.base/'calls').read_text().count('called'),3)
        self.run_cmd(self.cli,'lint')

    def test_defer_active_and_exclude_private(self):
        self.setup_dream()
        self.conversation(closed=False)
        self.run_cmd(self.cli,'dream')
        self.conversation(cwd='/privateproject')
        self.run_cmd(self.cli,'dream')
        self.assertFalse((self.base/'calls').exists())

    def test_only_known_pages_accept_plain_text(self):
        self.setup_dream()
        self.conversation()
        for change in (dict(page='../escape'),dict(source=999),dict(text='[[hidden]]'),dict(text='password=fake')):
            self.answer.write_text(json.dumps(dict(facts=[{**self.fact,**change}])))
            self.run_cmd(self.cli,'dream',ok=False)
        self.assertFalse((self.home/'escape.md').exists())
        self.assertIn('1 files', self.run_cmd(self.cli,'dream','--preview').stdout)

    def test_runner_change_does_not_mix_models(self):
        self.setup_dream()
        self.fake('grok', 'exit 2')
        self.run_cmd(self.cli,'configure','--runner','grok')
        self.assertEqual(self.config()['model'],'default')
        self.assertEqual(self.config()['sources'],'codex')
        self.run_cmd(self.cli,'configure','--model','bad\noption',ok=False)

    def test_separate_machine_checkpoints(self):
        self.setup_dream()
        self.conversation()
        self.run_cmd(self.cli,'configure','--review','no')
        self.run_cmd(self.cli,'dream')
        self.assertIn('Keep deployments',self.target.read_text())
        self.assertIn('0 files',self.run_cmd(self.cli,'dream','--preview').stdout)
        self.env['XDG_STATE_HOME'] = str(self.base/'second-machine')
        self.install()
        self.assertIn('1 files',self.run_cmd(self.cli,'dream','--preview').stdout)

    def test_review_cancel_makes_no_changes(self):
        # A real TTY exercises the review prompt. All preceding choices are explicit.
        self.fake('gum', 'read -r answer\nprintf "%s" "$answer"\n')
        master, slave = pty.openpty()
        args = ['bash', str(ROOT / 'install.sh'), '--wiki', str(self.wiki), '--mode', 'new',
                '--sync', 'local', '--harnesses', 'codex', '--no-nightly', '--name', 'Ada',
                '--work', 'math', '--projects', 'Engine', '--people', 'Charles', '--prefs', 'precise']
        process = subprocess.Popen(args, stdin=slave, stdout=slave, stderr=slave, env=self.env)
        os.close(slave)
        try:
            os.write(master, b'no\n')
            output = b''
            deadline = time.monotonic() + 15
            while process.poll() is None and time.monotonic() < deadline:
                ready, _, _ = select.select([master], [], [], 0.1)
                if ready:
                    try:
                        output += os.read(master, 65536)
                    except OSError:
                        break
            process.wait(timeout=3)
            self.assertEqual(process.returncode, 0, output.decode())
            self.assertFalse(self.wiki.exists())
            self.assertFalse(self.data().exists())
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)


if __name__ == '__main__':
    unittest.main()
