# app_icons — shared launcher icons for the Flutter apps

One icon family across every Flutter/Dart app: a charcoal `#211D1B` field with
a single glyph in the shared `unified-design-system` accent (`#B8862E`),
drawn at one stroke weight and optically centred so a row of them lines up.

## Commands

```bash
# what is registered
PYTHONPATH=~/src/testsAndMisc python3 -m python_pkg.app_icons list

# contact sheet for visual review: full size / circle-masked / 48dp
PYTHONPATH=~/src/testsAndMisc python3 -m python_pkg.app_icons preview -o /tmp/sheet.png

# write assets into every app repo and rebuild the Android mipmaps
PYTHONPATH=~/src/testsAndMisc python3 -m python_pkg.app_icons generate --android

# one app, plus the hicolor PNGs for a Linux desktop target
PYTHONPATH=~/src/testsAndMisc python3 -m python_pkg.app_icons \
    generate --app todo --android --linux-out ~/src/todo/linux/icons

# overwrite web/favicon.png + web/icons/Icon-*.png (apps with a web/ dir);
# the maskable ones are safe because INK_RADIUS (340px) sits inside the 40%
# (410px) maskable circle
PYTHONPATH=~/src/testsAndMisc python3 -m python_pkg.app_icons \
    generate --app tutor --android --web
```

## What gets written

Per app, into `<repo>/assets/icon/`:

| Layer             | Purpose                                                             |
| ----------------- | ------------------------------------------------------------------- |
| `icon`            | Charcoal field + glyph. Legacy square launcher icon and Linux icon. |
| `icon_foreground` | Glyph only, transparent. Adaptive-icon foreground layer.            |
| `icon_monochrome` | Glyph only, white. Android 13+ themed icons.                        |

Both an `.svg` source and a 1024px `.png` are written for each, so a build
never needs `rsvg-convert`. `flutter_launcher_icons` then turns the PNGs into
the density buckets and `mipmap-anydpi-v26/ic_launcher.xml`.

## Design constraints that bite

- **Negative space ≥ half the stroke weight.** Strokes closer than that merge
  into a solid blob at launcher size. A fork whose tines sat exactly one stroke
  width apart rendered as a tulip.
- **Every glyph fills the same circle.** `fit.placement` centres the ink and
  scales it so the furthest inked pixel sits `style.INK_RADIUS` (340px, 24.4dp)
  from the centre; the stroke width is divided by the scale so strokes stay
  72px. Check negative space at that final scale, since big drawings shrink.
- **Stroked outlines can read wrong.** A stroked three-tine fork reads as a
  trident; a filled fork-and-knife pair reads as cutlery. Prefer a filled
  silhouette when the outline is ambiguous.
- Glyph position and size inside the fragment are irrelevant. Only the shape
  matters.
- **Launcher names** live in `labels.py`: a capital first letter, ASCII letters
  only, ≤ 10 chars and ≤ 522 wide in the launcher font (`_label_widths.py`),
  because the Pixel app drawer cuts wider names.

## Adding an app

Each app needs an icon from this set: old, new, phone, web, Linux.
You never draw an icon by hand, and you never use some other tool.

The gate in `~/src/utils/repo_contract/launcher.py` checks each Flutter app with `android/`.
It fails the app when `assets/icon/icon_foreground.png` is not there.
It fails it too when the glyph does not fill the ink ring.
It fails a launcher name that breaks the name rule above.
An app like `focus_owner` can't ship the PNG.
Such an app sets `[launcher_icon]` `skip = "<why>"` in its `repo-contract.toml`.

The code needs `numpy`, so you run it with the repo's venv.
In the steps below, `PY` means `PYTHONPATH=~/src/testsAndMisc ~/src/testsAndMisc/.venv/bin/python`.

1. Each app gets `#B8862E`; the glyph's shape tells apps
   from each other.
2. You write the glyph as an SVG fragment in a `_glyph_art_*.py`
   file. You keep that file to 250 lines at most. You add the glyph to
   `GLYPHS` in `glyphs.py`. The glyph should show what the app does. It
   must meet the rules in the list above. `fit.py` scales the glyph, so you
   check the gaps at the end size. Each gap needs at least `36px` (half a
   stroke). A fragment with its own `scale(k)` must set
   `stroke-width="{STROKE/k}"`.
3. You put the app's entry in `apps.py` or
   `_apps_more.py`. The entry must set `key`, `repo`, `accent`, `glyph`,
   `icon_name` and `linux`. The `repo` field must name the folder with
   `pubspec.yaml`. You put the launcher name in `labels.py`. You add tests
   like `tests/test_registry_late_apps.py`; the tests must run each line.
4. You set the name in each place a user sees it. That means
   `android:label`, the `.desktop` file's `Name=` and the web manifest's
   `short_name`. The gate reads plain text, `@string/<name>` or
   `${placeholder}`. With a placeholder, it reads each
   `manifestPlaceholders["x"] = "..."` line in `build.gradle.kts`. Each such
   line must set plain text. So you split `if (demo) "A" else "B"` in two
   lines.
5. A phone app needs the icon tool. You add `flutter_launcher_icons: 0.14.4`
   to the `dev_dependencies` of `pubspec.yaml`. You first check the last
   `flutter_launcher_icons` on `pub.dev`, and pin that one. You copy the
   `flutter_launcher_icons:` block from an app that has one. The block sets
   the `#211D1B` field, the foreground and monochrome files, and
   `ios: false`.
6. You first run `flutter pub get` in the app.
   - Phone: you run `PY -m python_pkg.app_icons generate --app <key> --android`.
     That tool sets `android:icon` to `@mipmap/ic_launcher`. It drops a
     `${appIcon}` there (a test build may need its own icon). You then put
     the placeholder back.
   - Web (a `web/` folder): you add `--web`. You then list the two
     `icons/Icon-maskable-*.png` files in `web/manifest.json`. Each one gets
     `"purpose": "maskable"`.
   - Linux: you add `--linux-out <dir>`. The `.desktop` file's `Icon=` names
     the `icon_name`. A GTK build also calls
     `gtk_window_set_icon_name(window, "<icon_name>")` in
     `linux/runner/my_application.cc`. Its `StartupWMClass` is the
     `APPLICATION_ID` from `linux/CMakeLists.txt`; `xprop WM_CLASS` shows it.
     A web build in a Chrome app window has the `--class` it gives Chrome.
     You can see how in the `todo` and `home_inventory` apps.
7. You run
   `PY -m python_pkg.app_icons preview --app <key> -o ~/data/claude-scratch/sheet.png`.
   Its rows show full size, the round mask and `48dp`. You then run the
   test script on the app's root. The script must pass all six checks:

   ```bash
   ~/src/testsAndMisc/.venv/bin/python \
       ~/.claude/scripts/skill-scripts/app-icon/icon_qa.py <app root> [--check bw|px48|px16|bg|accent|svg]
   ```

   | Check    | Pass rule                                                         |
   | -------- | ----------------------------------------------------------------- |
   | `bw`     | grayscale `icon.png` glyph vs foreground alpha: IoU ≥ 0.90        |
   | `px48`   | same blob and hole count at 1024px and 48px (no merged strokes)   |
   | `px16`   | 16px ink share is 0.5x–1.5x the 1024px share                      |
   | `bg`     | foreground contrast ≥ 3:1 on white and on black                   |
   | `accent` | only `#B8862E` (plus `#211D1B` cut-outs) in the foreground        |
   | `svg`    | each `.svg` re-renders to its shipped `.png` within mean diff 1.0 |

   One app fails: you change just that app's glyph. One check fails in
   more apps: you change `style.py` and make each icon again.

8. You run `~/src/utils/scripts/install_repo_contract_gate.sh <repo>`.
   It writes a `## Commands` list, and its guess can be wrong. You fix
   each wrong line.
9. You run `adb install -r` and keep the old app on the phone. The
   launcher may show the old icon for a while. So you shut the app list
   and bring it back up. After that, you check the code.

## Tests

```bash
cd ~/src/testsAndMisc
python3 -m pytest python_pkg/app_icons --cov=python_pkg.app_icons \
    --cov-report=term-missing
```

External tools (`rsvg-convert`, `magick`, `dart`) are mocked; the suite needs
none of them installed.
