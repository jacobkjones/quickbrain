# Contributing to Quickbrain

Open a pull request against `main`. Describe the problem, the change and how you tested it. The repository owner reviews contributions. New commits invalidate earlier approvals.

Use made-up examples. Leave real chat logs, note titles, account details, local paths and screenshots of private sessions out of issues, fixtures and pull requests. For a security concern, follow [the reporting guide](SECURITY.md).

Run these checks from the repository root as a regular user with Bash, Git and Python 3.10 or newer.

```sh
bash tests/install-dry-run.sh
python3 -m unittest discover -s tests
python3 tests/check_secrets.py
```

The tests use temporary homes and simulated agent commands. Add a regression test for a bug fix. If you change what a runner receives or where setup writes files, update the README and the relevant [guide](docs/brain-keeping.md).
