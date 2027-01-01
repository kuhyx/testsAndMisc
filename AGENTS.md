# testsAndMisc

Mixed-language monorepo: Python packages, Bash automation, and several apps.

## Repository Layout

| Path                   | Description                                                                                               |
| ---------------------- | --------------------------------------------------------------------------------------------------------- |
| `python_pkg/`          | Python packages — every `.py` in the repo belongs here or in an allowlisted dir                           |
| `meta/`                | Repo-wide tooling: `pyproject.toml`, `requirements.txt`, `run.sh`, `lint_python.sh`, `.fvmrc`, `scripts/` |
| `linux_configuration/` | Arch setup, i3 config, system maintenance, and the tracked git hooks                                      |
| `bottles/`             | Small standalone project                                                                                  |
| `docs/`                | Reference docs; `docs/superpowers/` holds AI workflow artifacts                                           |
| `third_party/`         | Vendored upstream skills/agents                                                                           |

Root `pyproject.toml`, `requirements.txt`, `run.sh`, `lint_python.sh` and
`.fvmrc` are **symlinks into `meta/`** — edit the files in `meta/`, not the
symlinks.

`linux_configuration/` has no `scripts/` or `single_use/` level: those two were
pure taxonomy carrying no information, and the directory-depth cap does not
leave room for them. Categories sit directly under it — `features/`, `fixes/`,
`utils/`, `misc/`, `fresh-install/`, `installers/`, `diagnostics/`, `gaming/`,
`boot_recovery/`, `periodic_background/`, `lib/`, `meta/`, `tests/`. A script's
own `lib/` and `tests/` subdirectories are exempt from the cap, so those stay
where they are.

Extracted to their own repos:
[`screen-locker`](https://github.com/kuhyx/screen-locker),
[`diet-guard`](https://github.com/kuhyx/diet-guard),
[`wake-alarm`](https://github.com/kuhyx/wake-alarm),
[`dufs-cloud`](https://github.com/kuhyx/dufs-cloud),
[`build-your-x`](https://github.com/kuhyx/build-your-x) (lives at `~/build_your_x`),
[`reverse-survivors`](https://github.com/kuhyx/reverse-survivors),
[`kcd2-dice-solver`](https://github.com/kuhyx/archive/tree/main/kcd2-dice-solver) (in the `archive` repo, lives at `~/src/archive/kcd2-dice-solver`),
[`focus-owner`](https://github.com/kuhyx/focus-owner),
[`mtk-root`](https://github.com/kuhyx/mtk-root),
[`system-maintenance`](https://github.com/kuhyx/system-maintenance) (lives at
`~/src/system-maintenance`),
[`android-guardian`](https://github.com/kuhyx/android-guardian) (lives at
`~/android-guardian`),
[`phone-focus-mode`](https://github.com/kuhyx/phone-focus-mode) (with
`python_pkg/focus_policy`),
[`wsg-grabber`](https://github.com/kuhyx/wsg-grabber) (private; lives at
`~/src/wsg-grabber`),
[`hosts-blocker`](https://github.com/kuhyx/digital-wellbeing/tree/main/hosts-blocker) (lives at
`~/src/digital-wellbeing/hosts-blocker`),
[`digital-wellbeing`](https://github.com/kuhyx/digital-wellbeing) (lives at
`~/src/digital-wellbeing`; carries the six suites that used to sit in
`linux_configuration/tests/`). Monorepo callers resolve both via
`linux_configuration/lib/extracted_repos.sh`, which reads the invoking user's
home from `SUDO_USER` — never `$HOME`, which is `/root` under sudo and under
systemd.
Archived work: [`testsAndMisc-archive`](https://github.com/kuhyx/testsAndMisc-archive).

## Adding a Flutter app

There is currently no Flutter app here — `billsplit/` was archived, and with it
the only committed binaries. Adding one means repeating **both** halves or the
icons fail silently:

1. Add the icon globs to `.binary-allowlist`.
2. Add matching `!` overrides at the end of `.gitignore` — an ignored file
   fails silently on `git add` rather than erroring.

Icons come from the shared generator in `python_pkg/app_icons/`. Dart style
has no local hook and no nightly check. Keep app dirs free of
Python: the `check-python-location` hook requires every `.py` to sit under
`python_pkg/` (or `linux_configuration/`, `meta/scripts/`), so an app's coverage
gate lives in `python_pkg/`.

## Git Workflow

Work goes straight to `main`: no pull requests.

Several sessions share this repo, and `~/src/testsAndMisc` is the copy the PC
runs. Do not edit files there: an edit left uncommitted stops the deploy for
everyone. Instead:

1. Make your own copy:
   `git -C ~/src/testsAndMisc worktree add -b NAME ~/.cache/NAME origin/main`.
2. Commit there, then `git push origin HEAD:main`. If the push is refused, run
   `git pull --rebase origin main` and push again.
3. Run `~/src/testsAndMisc/scripts/deploy.sh`, then remove your copy.

If the deploy stops on another session's edit, never stash or discard it. Find
its author, or commit it as it is from your own copy, and deploy after that.

`core.hooksPath` points at the tracked `linux_configuration/.githooks/`, so
hooks travel with the repo. `.git/hooks/` is unused — **never run
`pre-commit install`**.

Both hooks stop at 10 s, 2 GiB and 3 threads (`kuhyx/utils` `gate_cap`; over
the cap = failed). They check only the change; `scripts/nightly.sh` runs
everything.

- **pre-commit**: shfmt + shellcheck, jscpd when a shell file is in the commit
  (fails above 2% duplication), then `pre-commit run --hook-stage pre-commit`.
- **pre-push**: `pre-commit run --hook-stage pre-push`: `prettier` and
  `tests-of-the-push` (`scripts/test_changed.sh` for a few seconds; out of time
  without a failure passes).
  `prettier` caches its verdict per file content + prettier version + config,
  so unchanged files never start Node.
- **nightly**: this PC runs `scripts/nightly.sh` each night; no GitHub Actions.

Bootstrap a clone or new machine:

```bash
./meta/scripts/install_hooks.sh          # wire hooks + install missing tools
./meta/scripts/install_hooks.sh --check  # verify only; exit 1 if incomplete
```

Both hooks fail closed: every external binary is verified each run and
auto-installed via pacman where possible. A missing tool aborts the commit —
it never means "skip the check". Extend `REQUIRED_TOOLS` in
`linux_configuration/.githooks/lib/common.sh` when adding a `language: system`
hook. `common.sh` also warns when local shellcheck/prettier/shfmt/zsh drift
from the versions pinned in that file.

## Development Workflow

- Do NOT run tests unless instructed, or before committing.
- If tests fail on the same issue twice in a row, STOP and ask.
- Confirm a change works by **running the program** and inspecting output —
  not by running tests. Then ask the user to confirm the behaviour.
- Fix coverage gaps; do not ignore them.

### AI evidence (enforced)

Every commit touching code needs an evidence artifact:

1. Copy `docs/superpowers/evidence/template.json` →
   `docs/superpowers/evidence/<task-slug>-<date>.json`.
2. Fill in intent, scope, changes, verification, risks, rollback.
3. Stage it with the code.

`validate_evidence.py` rejects empty `verification[]` and the phrases
"should work", "probably fine", "seems right".

**Staging ≥4 code files additionally requires a fresh
`docs/superpowers/contracts/*.json`** in the same commit.

Deletions in `docs/superpowers/sessions/*` abort the commit (append-only).

## Code Conventions

- **Offline-first sync.** Every app or script that syncs or shares data saves
  locally first and is usable at once; sync runs whenever the remote is
  reachable; everything fetched (details included) is cached locally; an
  unreachable remote is a retry-later skip, never "the remote is empty".

Anything already enforced by a hook is omitted here — run
`pre-commit run --all-files` and read `.pre-commit-config.yaml` for the
complete list. What follows is what a linter cannot check.

### Python

- `from __future__ import annotations` for forward references.
- Prefix private functions/modules with `_` (`_smart_plug.py`,
  `_process_game_event`).
- Mock external calls in tests; never hit real APIs or the filesystem.
- For branch coverage: prefer an explicit `while True` with
  `try`/`except StopIteration` over `for` when iterator exhaustion needs
  covering, and mock threads/subprocesses to keep tests fast.

Full linting/coverage configuration lives in `meta/pyproject.toml`
(ruff `select = ["ALL"]`, ty, pylint `enable = "all"`, coverage
`fail_under = 100` with branch coverage).

### Shell

- `set -euo pipefail` in every script.
- Prefer `/proc`, `/sys` and bash builtins over `$(...)` in hot paths — see
  the `efficient-polling-scripts` skill. The `no-polling-antipatterns` hook
  only inspects functions named `*_loop`, `*_daemon` or `poll*`, so a fork
  storm elsewhere passes clean.
- Use `jq`/`yq` for JSON/YAML, not `grep`/`awk`.

## Key Files

- `meta/pyproject.toml` — all Python tool configs
- `.pre-commit-config.yaml` — hook definitions
- `linux_configuration/.githooks/` — the tracked git hooks
- `meta/requirements.txt` — runtime + dev dependencies
- `docs/superpowers/evidence/template.json` — evidence template
- `scripts/nightly.sh` — the full checks, run each night

## Commands

- run: n/a: monorepo of independent scripts and apps, no single entry point (see Repository Layout)
- deploy: `scripts/deploy.sh` (fast-forwards the live `~/src/testsAndMisc` checkout to origin/main, keeping unrelated local edits; exits non-zero unless HEAD = origin/main and the tracked hooks are wired)
- test: `uv run --no-project --with-requirements meta/requirements-test.txt python -m pytest -n 4 -q -p no:sugar -o addopts="--strict-markers --strict-config"`
- test-changed: `scripts/test_changed.sh`
- nightly: `scripts/nightly.sh`
- lint: n/a: dropped (kuhy, 2026-11-27)
- coverage: `.venv/bin/python -m pytest -q --cov=python_pkg --cov-branch --cov-report=xml`
- coverage-gaps: `coverage-gaps coverage.xml`
