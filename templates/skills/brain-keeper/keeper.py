#!/usr/bin/env python3
"""Read-only source inventory and wiki integrity checks. Python standard library only."""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
from pathlib import Path
import re
import sqlite3
import sys

NOTE_DIRS = ('Projects', 'Concepts', 'Entities', 'Preferences', 'Learnings')


def inventory(since: float) -> dict:
    home = Path.home()
    data = Path(os.environ.get('XDG_DATA_HOME', home / '.local/share'))
    roots = {
        'Grok': home / '.grok/sessions',
        'Claude Code': home / '.claude/projects',
        'Codex': home / '.codex/sessions',
        'Pi': home / '.pi/agent/sessions',
        'Cursor': home / '.cursor',
        'Gemini CLI': home / '.gemini',
        'Warp': data / 'warp-terminal',
    }
    result = {}
    for harness, root in roots.items():
        paths = []
        errors = []
        if root.is_dir():
            for parent, dirs, files in os.walk(root, onerror=lambda e: errors.append(str(e))):
                dirs[:] = [d for d in dirs if d not in ('node_modules', 'Cache', 'cache', '.git')]
                for name in files:
                    # Gemini stores conversations as session-*.json.
                    if not (name.endswith(('.jsonl', '.jsonl.zst')) or name == 'summary.json'
                            or (harness == 'Gemini CLI' and name.startswith('session-') and name.endswith('.json'))):
                        continue
                    path = Path(parent) / name
                    try:
                        if path.stat().st_mtime >= since:
                            paths.append(str(path))
                    except OSError as error:
                        errors.append(str(error))
        result[harness] = {'status': 'scanned' if root.is_dir() else 'missing',
                           'artifacts': sorted(paths), 'errors': errors}
    for harness, path, table, wanted in (
        ('Codex index', home / '.codex/state_5.sqlite', 'threads', ('id', 'rollout_path', 'updated_at')),
        ('OpenCode', data / 'opencode/opencode.db', 'session', ('id', 'time_updated', 'updated_at')),
    ):
        entry = {'status': 'missing', 'database': str(path), 'rows': []}
        if path.is_file():
            try:
                with sqlite3.connect(path.resolve().as_uri() + '?mode=ro', uri=True) as db:
                    columns = {row[1] for row in db.execute(f'PRAGMA table_info("{table}")')}
                    fields = [field for field in wanted if field in columns]
                    if not fields:
                        raise ValueError(f'Unrecognized {table} schema; inspect this database manually.')
                    selected = ', '.join(f'"{field}"' for field in fields)
                    for row in db.execute(f'SELECT {selected} FROM "{table}"'):
                        item = dict(zip(fields, row))
                        stamp = item.get('updated_at', item.get('time_updated'))
                        if isinstance(stamp, (int, float)):
                            seconds = stamp / 1000 if stamp > 10**11 else stamp
                            if seconds < since:
                                continue
                        entry['rows'].append(item)
                entry['status'] = 'scanned'
            except (sqlite3.Error, ValueError) as error:
                entry.update(status='unreadable', error=str(error))
        result[harness] = entry
    result['limitations'] = [
        'Artifacts are candidates, not proof that a session is closed. Exclude active sessions before reading.',
        'Cursor, Warp, and app-owned conversations may use other databases or cloud storage. Report those gaps.',
        'Unknown database timestamps are included for manual inspection. No transcript content is copied here.',
    ]
    return result


def without_code(text: str) -> str:
    return re.sub(r'^```[^\n]*\n.*?^```\s*$', '', text, flags=re.M | re.S)


def lint(wiki: Path) -> list[str]:
    issues = []
    if not wiki.is_dir():
        return [f'Wiki directory does not exist: {wiki}']
    pages = {p: p.read_text(encoding='utf-8') for folder in NOTE_DIRS
             for p in (wiki / folder).rglob('*.md') if not p.is_symlink()}
    index = wiki / 'Brain Index.md'
    changelog = wiki / 'Brain Changelog.md'
    for required in (index, changelog):
        if not required.is_file():
            issues.append(f'Missing {required.name}')
    documents = dict(pages)
    for path in (index, changelog):
        if path == index and path.is_file():
            documents[path] = path.read_text(encoding='utf-8')
    names = {p.stem for p in documents} | {'Brain Changelog'}
    for folder in ('Archive', 'System'):
        names.update(p.stem for p in (wiki / folder).rglob('*.md') if not p.is_symlink())
    names.update(str(p.relative_to(wiki).with_suffix('')) for p in documents)
    for path, text in pages.items():
        relative = str(path.relative_to(wiki))
        match = re.match(r'\A---\s*\n(.*?)\n---(?:\n|$)', text, re.S)
        if not match:
            issues.append(f'{relative}: missing frontmatter')
        else:
            header = match.group(1)
            for field in ('title', 'type', 'tags', 'created', 'updated', 'description'):
                if path.is_relative_to(wiki / 'Learnings') and field in ('description', 'updated'):
                    continue
                if not re.search(rf'^{field}:\s*\S', header, re.M) and field != 'tags':
                    issues.append(f'{relative}: missing frontmatter field {field}')
                if field == 'tags' and not re.search(r'^tags:', header, re.M):
                    issues.append(f'{relative}: missing frontmatter field tags')
            # Resolve the block and inline aliases used by the supplied note format.
            alias = re.search(r'^aliases:\s*\[([^\n]*)\]', header, re.M)
            if alias:
                names.update(a.strip().strip('\"\'') for a in alias.group(1).split(',') if a.strip())
            block = re.search(r'^aliases:[ \t]*\n((?:[ \t]+-[^\n]*\n?)+)', header, re.M)
            if block:
                names.update(a.strip().removeprefix('-').strip().strip('\"\'') for a in block.group(1).splitlines())
        if '__TODAY__' in text:
            issues.append(f'{relative}: unresolved date placeholder')
    index_text = without_code(documents.get(index, ''))
    indexed = {m.split('|', 1)[0].split('#', 1)[0].removesuffix('.md')
               for m in re.findall(r'\[\[([^\]]+)\]\]', index_text)}
    for path in pages:
        if path.stem not in indexed and str(path.relative_to(wiki).with_suffix('')) not in indexed:
            issues.append(f'{path.relative_to(wiki)}: absent from Brain Index.md')
    for path, text in documents.items():
        relative = str(path.relative_to(wiki))
        text = re.sub(r'`[^`\n]*`', '', without_code(text))
        for link in re.findall(r'\[\[([^\]]+)\]\]', text):
            target = link.split('|', 1)[0].split('#', 1)[0].removesuffix('.md')
            if target and target not in names:
                issues.append(f'{relative}: unresolved link [[{target}]]')
        definitions = set(re.findall(r'^\[\^([^\]]+)\]:', text, re.M))
        body = re.sub(r'^\[\^[^\]]+\]:[^\n]*', '', text, flags=re.M)
        references = set(re.findall(r'\[\^([^\]]+)\]', body))
        for label in sorted(references - definitions):
            issues.append(f'{relative}: missing footnote definition {label}')
        for label in sorted(definitions - references):
            issues.append(f'{relative}: unused footnote definition {label}')
    return issues


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    sources = commands.add_parser('inventory', help='List candidate artifacts without reading transcripts')
    cutoff = sources.add_mutually_exclusive_group()
    cutoff.add_argument('--days', type=int, default=14)
    cutoff.add_argument('--since', help='ISO date or datetime, inclusive; dates use local midnight')
    cutoff.add_argument('--all', action='store_true', help='Include all candidate artifacts')
    check = commands.add_parser('lint', help='Check links, frontmatter fields, index coverage, and footnotes')
    check.add_argument('wiki', type=Path)
    args = parser.parse_args()
    if args.command == 'inventory':
        try:
            if args.all:
                since = 0
            elif args.since:
                since = dt.datetime.fromisoformat(args.since).timestamp()
            else:
                if args.days < 0:
                    raise ValueError('--days must be nonnegative')
                since = (dt.datetime.now() - dt.timedelta(days=args.days)).timestamp()
        except ValueError as error:
            parser.error(str(error))
        print(json.dumps(inventory(since), indent=2))
    else:
        issues = lint(args.wiki.expanduser().resolve())
        for issue in issues:
            print(issue)
        print(f'{len(issues)} issue(s)')
        sys.exit(bool(issues))


if __name__ == '__main__':
    main()
