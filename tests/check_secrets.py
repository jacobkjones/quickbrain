"""Offline release check for accidentally packaged local data and common tokens."""
from pathlib import Path
import re
import subprocess

root = Path(__file__).resolve().parents[1]
pattern = re.compile(rb'-----BEGIN (?:RSA |OPENSSH |EC )?PRIVATE KEY-----|(?:gh[pousr]_|github_pat_|sk-|AKIA|xox[baprs]-)[\w-]{16,}|/(?:home|Users)/[\w.-]+/')
if (root / '.git').exists():
    names = subprocess.check_output(['git','ls-files','-z','--cached','--others','--exclude-standard'],cwd=root)
else:
    names = b'\0'.join(str(f.relative_to(root)).encode() for f in root.rglob('*')
                       if f.is_file() and '__pycache__' not in f.parts)
errors = []
for raw in names.split(b'\0'):
    if not raw:
        continue
    path = root / raw.decode()
    if path.is_symlink() or path.suffix in ('.jsonl','.sqlite','.db','.env') or path.name in ('.env','auth.json'):
        errors.append(path.relative_to(root))
    elif path.is_file() and pattern.search(path.read_bytes()):
        errors.append(path.relative_to(root))
if errors:
    raise SystemExit('Check these files before release: ' + ', '.join(map(str,errors)))
print('No matching token or local-data patterns.')
