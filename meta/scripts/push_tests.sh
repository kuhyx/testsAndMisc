#!/bin/bash

# ============================================================================
# The tests of what a push changes, boxed to a few seconds. The base is the
# remote side of the push (pre-commit's PRE_COMMIT_FROM_REF), else main.
# ============================================================================

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
base="${PRE_COMMIT_FROM_REF:-$(git merge-base origin/main HEAD)}"

# A test that makes a throwaway repo must not get this repo's GIT_DIR.
while IFS= read -r name; do unset "$name"; done < <(git rev-parse --local-env-vars)

TEST_CHANGED_BASE="$base" exec meta/scripts/boxed.sh scripts/test_changed.sh
