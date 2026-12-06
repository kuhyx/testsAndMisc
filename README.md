# This repo holds my own apps, scripts, and tests

`testsAndMisc` holds my own apps, scripts, and things I try out.
They span a GPS phone focus tool and scripts that set up Arch Linux.
CI, style checks, and `pre-commit` hooks guard all of them.

## These three parts do the most work

### The [phone focus tool](phone_focus_mode/) locks apps near home

Phone Focus Mode blocks apps by place on an Android phone with root.
It turns off each app that is not on the white list.
It does this when the phone sits less than `500 m` from home.
It does this through ADB and Magisk.
It works out the gap to home with the Haversine math.
It keeps hysteresis at the edge, so the lock won't flip back and forth.
If a step fails, the tool lifts the lock.
So a fault can't lock you out.
It writes its state to disk.
So it keeps its state when the phone starts up.
Its code needs Bash and Android ADB.

### The [Linux config](linux_configuration/) sets up Arch Linux on its own

Its scripts set up a fresh Arch Linux install with no hand work.
It holds the config for i3, the app that lays out each window.
It sets up the LaTeX tools.
Its tests check the whole box.
It has docs, and it logs what each test run finds.

### The [scripts](scripts/) speed up the work flow

These scripts check the build files.
They catch keys and passwords that leak.
They add our own small tools for `makepkg`.

## The repo has these parts

- `python_pkg/` holds the Python code.
  It holds each package that I still keep up.
- `billsplit/` holds a Flutter app that splits the bill on a shop slip.
  It tracks folks, groups, and who gets each thing on the slip.
  It reads `e-paragon` slips and writes `xlsx` sheets.
  Its code is Dart, and a gate keeps line coverage at 100 %.
- `linux_configuration/` holds the Arch Linux set up and the i3 config.
  It also holds scripts that tend the box.
- `focus_owner/` holds a Device Owner app for the `Pixel 6a`, which has no root.
  It locks the phone in focus mode in a fence round home.
  It also locks the phone at night.
  It hides apps that the phone can't bring back on its own.
  It holds Dart and Kotlin code.
- `phone_focus_mode/` holds the GPS focus tool for Android.
  I wrote its scripts back when the phone had root.
  Its `config.sh` still holds the one true set of rules for `focus_owner/`.
- `reverse_survivors/` holds Reverse Survivors, a game in React and Vite.
  In it, you play the mob and fight an AI that tries to live.
  Its code is TypeScript, and a gate keeps coverage at 100 %.
- `scripts/` holds small scripts and `pre-commit` hooks for the whole repo.
- `docs/` holds docs to look things up, plus old notes on past work.
- `third_party/` holds a copy of skills and agents from their source repos.
- `meta/` holds the tools for the whole repo.
  It holds `pyproject.toml`, `requirements.txt`, and `.pre-commit-config.yaml`.
  It also holds `run.sh`, `lint_python.sh`, and `.fvmrc`.
  The root holds links to these files.
  So the tools that look in the root still find them.

The twin repo [`testsAndMisc-archive`](https://github.com/kuhyx/testsAndMisc-archive) holds the old apps that I don't keep up.

## These tools keep the code in shape

- [Ruff](https://docs.astral.sh/ruff/) checks the Python code with all of its rules on.
  The file `meta/pyproject.toml` holds those rules.
- You get each Python package with `pip install -r meta/requirements.txt`.
  That one file lists the code to run and to build the repo.
- CI runs on GitHub Actions: it checks style, builds, and tests on each push.
- Pytest tests the Python code.
- We test the scripts with our own test rig in shell.
