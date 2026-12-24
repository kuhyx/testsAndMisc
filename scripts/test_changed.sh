#!/bin/bash

# ============================================================================
# Run only the tests related to files changed vs HEAD, or vs
# $TEST_CHANGED_BASE (staged, unstaged and untracked). Quiet: failures plus a
# one-line summary. Python falls back to the full suite when a change cannot
# be mapped to tests. Shell: a changed .bats file, the .bats file named after a
# changed script, and the lib/tests suite next to it (not one that needs the
# kcov jail: over a minute, nightly.sh runs it). Coverage is NOT measured
# here (the full gate is meta/scripts/pytest_changed_packages.py); addopts is
# overridden to drop the -v/--cov flags from meta/pyproject.toml.
# ============================================================================

set -euo pipefail

readonly OPTS='--strict-markers --strict-config'

# Prints the shell suites of the changed files given as arguments.
shell_suites() {
	local f base dir
	for f in "$@"; do
		case "$f" in
		linux_configuration/tests/*.bats) echo "$f" ;;
		*.sh)
			base="$(basename "$f" .sh)"
			git ls-files "linux_configuration/tests/test_${base//-/_}.bats"
			dir="${f%%/lib/*}"
			[[ $dir == "$f" ]] && dir="$(dirname "$f")"
			if [[ -x $dir/lib/tests/run_all.sh && ! -e $dir/lib/tests/jail_args ]]; then
				echo "$dir/lib/tests/run_all.sh"
			fi
			;;
		esac
	done | sort -u
}

run_shell_suites() {
	local suite rc=0
	while IFS= read -r suite; do
		echo "== $suite"
		case "$suite" in
		*.bats) bats "$suite" </dev/null || rc=1 ;;
		*) "./$suite" </dev/null || rc=1 ;;
		esac
	done < <(shell_suites "$@")
	return "$rc"
}

main() {
	cd "$(git rev-parse --show-toplevel)"
	local base_ref="${TEST_CHANGED_BASE:-HEAD}"
	local changed=() tests=() full=0 f base t
	while IFS= read -r f; do
		[[ -n "$f" && -e "$f" ]] && changed+=("$f")
	done < <({
		git diff --name-only "$base_ref" 2>/dev/null || true
		git ls-files --others --exclude-standard
	} | sort -u)

	for f in "${changed[@]}"; do
		case "$f" in
		*/conftest.py | conftest.py | meta/pyproject.toml | pyproject.toml | meta/requirements*.txt) full=1 ;;
		python_pkg/*.py | linux_configuration/tests/*.py | tests/*.py)
			base="$(basename "$f" .py)"
			if [[ "$base" == test_* || "$base" == *_test ]]; then
				tests+=("$f")
			else
				while IFS= read -r t; do tests+=("$t"); done \
					< <(git ls-files "*test_${base}.py" "*${base}_test.py")
			fi
			;;
		esac
	done

	if [[ $full -eq 0 && ${#changed[@]} -eq 0 ]]; then
		echo "no changes vs $base_ref: nothing to test"
		exit 0
	fi
	run_shell_suites "${changed[@]}"
	if [[ $full -eq 0 && ${#tests[@]} -gt 0 ]]; then
		python3 -m pytest -q --tb=short -o addopts="$OPTS" "${tests[@]}"
		exit $?
	fi
	if [[ $full -eq 0 ]] && [[ ! " ${changed[*]} " =~ \.py\  ]]; then
		echo "no python changes: nothing to test"
		exit 0
	fi
	echo "no mapped tests: running full suite"
	python3 -m pytest -q --tb=short -o addopts="$OPTS"
}

main "$@"
exit $?
