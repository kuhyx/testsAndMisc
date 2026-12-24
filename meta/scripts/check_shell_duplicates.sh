#!/bin/bash

# ============================================================================
# Fail when more than 2 % of the repo's shell code is a copy (jscpd).
# Run by the pre-commit hook when a shell file is in the commit, and by
# scripts/nightly.sh.
#
# A clone is at least 14 lines and 25 tokens, so small boilerplate is ignored.
# Left out of the scan, and why:
#   .venv/, .ci-mirror-venv/  third-party shell (virtualenv, tqdm completions).
#   .claude/worktrees/        full checkouts of this repo: every file would
#                             clone itself.
#   tests/                    a fixture repeats by design; the rule is for
#                             production logic.
# ============================================================================

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
readonly IGNORE="**/node_modules/**,**/.git/**,**/misc/**,**/*.txt,**/.venv/**,**/.ci-mirror-venv/**,**/tests/**,**/.claude/worktrees/**"
readonly JSCPD_VERSION=4.0.5

prefix="${JSCPD_PREFIX:-$HOME/.local}"
jscpd="$prefix/node_modules/.bin/jscpd"
if [[ ! -x $jscpd ]]; then
	echo "jscpd not found, installing it"
	npm install --silent --prefix "$prefix" "jscpd@$JSCPD_VERSION"
fi
# scripts/nightly.sh installs while it still has the network.
[[ ${1:-} != --install ]] || exit 0

if ! out="$("$jscpd" --pattern "**/*.sh" --min-lines 14 --min-tokens 25 \
	--threshold 2 --reporters console --ignore "$IGNORE" . 2>&1)"; then
	printf '%s\n' "$out"
	echo "Duplicate shell code is over 2 %: move the common part to a lib/ file." >&2
	exit 1
fi
echo "duplicate shell code is under 2 %"
