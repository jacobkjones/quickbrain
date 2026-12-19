#!/usr/bin/env python3
"""Scaffold the Quickbrain wiki and optional onboarding notes."""
from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import shutil
from pathlib import Path

TODAY = dt.date.today().isoformat()
NOTE_DIRS = ("Projects", "Concepts", "Entities", "Preferences", "Learnings")


def slug_filename(name: str) -> str:
    cleaned = re.sub(r"[^\w\s\-.]+", "", name, flags=re.UNICODE).strip()
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned[:80].strip(". ") or "Untitled"


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text if text.endswith("\n") else text + "\n", encoding="utf-8")


def write_new(path: Path, text: str) -> bool:
    """Onboarding never replaces notes, including symlinks to existing notes."""
    path.parent.mkdir(parents=True, exist_ok=True)
    try:
        with path.open("x", encoding="utf-8") as out:
            out.write(text if text.endswith("\n") else text + "\n")
        return True
    except FileExistsError:
        print(f"Kept existing note: {path}")
        return False


def note(
    title: str,
    ntype: str,
    body: str,
    aliases: list[str] | None = None,
    extra_sections: str = "",
) -> str:
    alias_lines = ""
    if aliases:
        alias_lines = "aliases:\n" + "".join(f"  - {json.dumps(a, ensure_ascii=False)}\n" for a in aliases)
    return f"""---
title: {json.dumps(title, ensure_ascii=False)}
{alias_lines}tags:
  - brain
  - brain/{ntype}
type: {ntype}
created: {TODAY}
updated: {TODAY}
description: {json.dumps(body.splitlines()[0][:220], ensure_ascii=False)}
---
# {title}

{body}
{extra_sections}
"""


def stamp_placeholders(path: Path) -> None:
    if path.suffix.lower() != ".md":
        return
    text = path.read_text(encoding="utf-8")
    if "__TODAY__" not in text:
        return
    path.write_text(text.replace("__TODAY__", TODAY), encoding="utf-8")


def copy_skeleton(src: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    for item in src.rglob("*"):
        target = dest / item.relative_to(src)
        if item.is_dir():
            target.mkdir(parents=True, exist_ok=True)
        elif not target.exists() and not target.is_symlink():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(item, target)
            stamp_placeholders(target)


def append_changelog(wiki: Path, line: str) -> None:
    path = wiki / "Brain Changelog.md"
    existing = path.read_text(encoding="utf-8") if path.exists() else "# Brain Changelog\n\n"
    if line not in existing:
        write(path, existing.rstrip() + "\n\n" + line + "\n")


def update_index(wiki: Path, section: str, bullet: str) -> None:
    path = wiki / "Brain Index.md"
    text = path.read_text(encoding="utf-8")
    marker = f"## {section}\n"
    if marker not in text:
        text = text.rstrip() + f"\n\n{marker}\n{bullet}\n"
        write(path, text)
        return
    before, after = text.split(marker, 1)
    after = after.replace("_(none yet)_\n", "", 1)
    if bullet in after:
        return
    parts = after.split("\n## ", 1)
    body = parts[0].lstrip("\n")
    if body and not body.endswith("\n"):
        body += "\n"
    new_body = bullet + "\n" + body
    if len(parts) == 2:
        new_after = "\n" + new_body + "\n## " + parts[1]
    else:
        new_after = "\n" + new_body
    write(path, before + marker + new_after)


def split_csv(value: str) -> list[str]:
    return [p.strip() for p in re.split(r"[,;\n]+", value) if p.strip()]


def onboard(
    wiki: Path,
    name: str,
    work: str,
    projects: str,
    people: str,
    prefs: str,
    preview: bool = False,
) -> list[str]:
    created: list[str] = []

    def add(path: Path, content: str) -> bool:
        if preview:
            return not (path.exists() or path.is_symlink() or str(path) in created)
        return write_new(path, content)

    def index(section: str, bullet: str) -> None:
        if not preview:
            update_index(wiki, section, bullet)

    if name:
        fn = slug_filename(name)
        path = wiki / "Entities" / f"{fn}.md"
        bits = [f"{name} is the owner of this wiki."]
        if work:
            bits.append(work.rstrip(".") + ".")
        extra = "## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n"
        if add(path, note(name, "entity", " ".join(bits), extra_sections=extra)):
            index("Entities", f"- [[{fn}]] — {work or 'wiki owner'}")
            created.append(str(path))

    for proj in split_csv(projects):
        fn = slug_filename(proj)
        path = wiki / "Projects" / f"{fn}.md"
        added = add(
            path,
            note(
                proj,
                "project",
                f"{proj} is an active project recorded during Quickbrain setup.",
                extra_sections="## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n",
            ),
        )
        if added:
            index("Projects", f"- [[{fn}]] — recorded at install")
            created.append(str(path))

    for person in split_csv(people):
        fn = slug_filename(person)
        path = wiki / "Entities" / f"{fn}.md"
        added = add(
            path,
            note(
                person,
                "entity",
                f"{person} is someone to remember across coding sessions.",
                extra_sections="## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n",
            ),
        )
        if added:
            index("Entities", f"- [[{fn}]] — recorded at install")
            created.append(str(path))

    if prefs:
        title = "Agent defaults"
        path = wiki / "Preferences" / "Agent defaults.md"
        added = add(
            path,
            note(
                title,
                "preference",
                prefs.rstrip(".") + ".",
                aliases=["agent-defaults"],
                extra_sections="## How it works\n\n- **Recorded at install** — agents should treat this as a standing preference.\n",
            ),
        )
        if added:
            index("Preferences", f"- [[Agent defaults]] — standing agent preference from install")
            created.append(str(path))

    return created


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("command", choices=["init", "plan", "onboard"])
    p.add_argument("wiki")
    p.add_argument("--skeleton")
    p.add_argument("--name", default="")
    p.add_argument("--work", default="")
    p.add_argument("--projects", default="")
    p.add_argument("--people", default="")
    p.add_argument("--prefs", default="")
    args = p.parse_args()
    wiki = Path(args.wiki).expanduser().resolve()

    if args.command in ("init", "plan"):
        if (wiki / "Brain Index.md").exists():
            if args.command == "plan":
                print("[]")
            return
        if not args.skeleton:
            raise SystemExit("--skeleton is required for init")
        for relative in ("Brain Index.md", "Brain Changelog.md", *NOTE_DIRS):
            if (wiki / relative).is_symlink():
                raise SystemExit(f"Wiki scaffolding path cannot be a symlink: {wiki / relative}")
        if args.command == "plan":
            skeleton = Path(args.skeleton)
            files = {wiki / item.relative_to(skeleton) for item in skeleton.rglob("*") if item.is_file()}
            planned = {str(f) for f in files if not f.exists() and not f.is_symlink()}
            planned.add(str(wiki / "Brain Changelog.md"))
            planned.update(onboard(wiki, args.name, args.work, args.projects, args.people, args.prefs, preview=True))
            print(json.dumps(sorted(planned)))
            return
        copy_skeleton(Path(args.skeleton), wiki)
        (wiki / "Projects").mkdir(exist_ok=True)
        (wiki / "Concepts").mkdir(exist_ok=True)
        (wiki / "Entities").mkdir(exist_ok=True)
        (wiki / "Preferences").mkdir(exist_ok=True)
        (wiki / "Learnings").mkdir(exist_ok=True)
        append_changelog(wiki, f"- {TODAY} — Quickbrain wiki initialized.")
        print(wiki)

    created = onboard(wiki, args.name, args.work, args.projects, args.people, args.prefs)
    if created:
        append_changelog(wiki, f"- {TODAY} — onboarding notes: {len(created)} page(s).")
    for c in created:
        print(c)


if __name__ == "__main__":
    main()
