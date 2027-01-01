#!/bin/bash
# The saved pages under docs/ hold WCAG 2.2 AAA. The shared gate in
# ~/src/utils opens each of them in a browser.
set -euo pipefail
cd "$(dirname "$0")/.."

exec "${UTILS_ROOT:-$HOME/src/utils}/scripts/check_wcag.sh" --dist "$PWD/docs" "$@"
