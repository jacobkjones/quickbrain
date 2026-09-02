#!/usr/bin/env python3
"""Scaffold the Quickbrain wiki and optional onboarding notes."""
from __future__ import annotations

import argparse
import datetime as dt
import re
import shutil
from pathlib import Path

TODAY = dt.date.today().isoformat()


def slug_filename(name: str) -> str:
    cleaned = re.sub(r"[^\w\s\-.]+", "", name, flags=re.UNICODE).strip()
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned[:80] or "Untitled"


def write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text if text.endswith("\n") else text + "\n", encoding="utf-8")


def note(
    title: str,
    ntype: str,
    body: str,
    aliases: list[str] | None = None,
    extra_sections: str = "",
) -> str:
    alias_lines = ""
    if aliases:
        alias_lines = "aliases:\n" + "".join(f"  - {a}\n" for a in aliases)
    return f"""---
title: "{title}"
{alias_lines}tags:
  - brain
  - brain/{ntype}
type: {ntype}
created: {TODAY}
updated: {TODAY}
description: "{body.splitlines()[0].replace('"', "'")[:220]}"
---
# {title}

{body}
{extra_sections}
"""


def copy_skeleton(src: Path, dest: Path) -> None:
    dest.mkdir(parents=True, exist_ok=True)
    for item in src.iterdir():
        target = dest / item.name
        if item.is_dir():
            if target.exists():
                for child in item.iterdir():
                    cdest = target / child.name
                    if not cdest.exists():
                        if child.is_dir():
                            shutil.copytree(child, cdest)
                        else:
                            shutil.copy2(child, cdest)
            else:
                shutil.copytree(item, target)
        else:
            if not target.exists():
                shutil.copy2(item, target)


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
) -> list[str]:
    created: list[str] = []

    if name:
        fn = slug_filename(name)
        path = wiki / "Entities" / f"{fn}.md"
        bits = [f"{name} is the owner of this wiki."]
        if work:
            bits.append(work.rstrip(".") + ".")
        extra = "## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n"
        write(path, note(name, "entity", " ".join(bits), extra_sections=extra))
        update_index(wiki, "Entities", f"- [[{fn}]] — {work or 'wiki owner'}")
        created.append(str(path))

    for proj in split_csv(projects):
        fn = slug_filename(proj)
        path = wiki / "Projects" / f"{fn}.md"
        write(
            path,
            note(
                proj,
                "project",
                f"{proj} is an active project recorded during Quickbrain setup.",
                extra_sections="## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n",
            ),
        )
        update_index(wiki, "Projects", f"- [[{fn}]] — recorded at install")
        created.append(str(path))

    for person in split_csv(people):
        fn = slug_filename(person)
        path = wiki / "Entities" / f"{fn}.md"
        write(
            path,
            note(
                person,
                "entity",
                f"{person} is someone to remember across coding sessions.",
                extra_sections="## How it works\n\n- **Recorded at install** — captured by the Quickbrain onboarding flow.\n",
            ),
        )
        update_index(wiki, "Entities", f"- [[{fn}]] — recorded at install")
        created.append(str(path))

    if prefs:
        title = "Agent defaults"
        path = wiki / "Preferences" / "Agent defaults.md"
        write(
            path,
            note(
                title,
                "preference",
                prefs.rstrip(".") + ".",
                aliases=["agent-defaults"],
                extra_sections="## How it works\n\n- **Recorded at install** — agents should treat this as a standing preference.\n",
            ),
        )
        update_index(wiki, "Preferences", f"- [[Agent defaults]] — standing agent preference from install")
        created.append(str(path))

    return created


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("command", choices=["init", "onboard"])
    p.add_argument("wiki")
    p.add_argument("--skeleton")
    p.add_argument("--name", default="")
    p.add_argument("--work", default="")
    p.add_argument("--projects", default="")
    p.add_argument("--people", default="")
    p.add_argument("--prefs", default="")
    args = p.parse_args()
    wiki = Path(args.wiki).expanduser().resolve()

    if args.command == "init":
        if not args.skeleton:
            raise SystemExit("--skeleton is required for init")
        copy_skeleton(Path(args.skeleton), wiki)
        (wiki / "Projects").mkdir(exist_ok=True)
        (wiki / "Concepts").mkdir(exist_ok=True)
        (wiki / "Entities").mkdir(exist_ok=True)
        (wiki / "Preferences").mkdir(exist_ok=True)
        (wiki / "Learnings").mkdir(exist_ok=True)
        append_changelog(wiki, f"- {TODAY} — Quickbrain wiki initialized.")
        print(wiki)
        return

    created = onboard(wiki, args.name, args.work, args.projects, args.people, args.prefs)
    if created:
        append_changelog(wiki, f"- {TODAY} — onboarding notes: {len(created)} page(s).")
    for c in created:
        print(c)


if __name__ == "__main__":
    main()
