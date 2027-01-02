#!/bin/bash
# The full checks, run each night on this PC (no GitHub Actions). Every check
# runs even when an earlier one is red; the exit status names the red ones.
#
# The scripts under test change the system, and `sudo` asks for no password
# here. So the checks run on a throwaway clone of HEAD, in a sandbox: read-only
# system, private /tmp and /run, no network, no other processes, no real HOME.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
failed=()

check() {
	local name="$1"
	shift
	echo "== $name"
	"$@" || failed+=("$name")
}

command -v bwrap >/dev/null || {
	echo "RED: bwrap is missing (no test may run outside the sandbox)" >&2
	exit 1
}

utils="${UTILS_ROOT:-$HOME/src/utils}"
scratch="${XDG_CACHE_HOME:-$HOME/.cache}/testsAndMisc-nightly"
repo="$scratch/repo"
hooks_home="${PRE_COMMIT_HOME:-$HOME/.cache/pre-commit}"

# ---- setup, with the network; runs no test ----
rm -rf "$repo"
mkdir -p "$scratch" "$hooks_home"
git clone -q "$root" "$repo"
git -C "$repo" checkout -q -B main
[[ -x "$scratch/venv/bin/python" ]] || uv venv -q "$scratch/venv"
uv pip install -q --python "$scratch/venv/bin/python" \
	-r meta/requirements-test.txt pre-commit pyyaml packaging
(cd "$repo" && PRE_COMMIT_HOME="$hooks_home" "$scratch/venv/bin/pre-commit" install-hooks)
# The duplicate check installs jscpd when it is not there. The sandbox has no
# network and no real HOME, so install it now, where the sandbox can read it.
JSCPD_PREFIX="$scratch/jscpd" meta/scripts/check_shell_duplicates.sh --install
# The shared Dart gates likewise: dart cannot run in the sandbox. One that does
# not compile here is run as its Python twin there.
gates="${UTILS_GATE_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/kuhy-utils/gates}"
UTILS_GATE_CACHE="$gates" "$utils/scripts/dart_gate.sh" --warm || true

sealed=(bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --tmpfs /run
	--bind "$scratch" "$scratch" --bind "$hooks_home" "$hooks_home"
	--unshare-net --unshare-pid --unshare-ipc --die-with-parent --chdir "$repo"
	--setenv HOME /tmp --setenv TMPDIR /tmp --setenv UTILS_ROOT "$utils"
	--setenv PRE_COMMIT_HOME "$hooks_home"
	--setenv UTILS_GATE_CACHE "$gates"
	--setenv PATH "$scratch/venv/bin:/usr/local/bin:/usr/bin")
# The jail mirrors every directory under /var, and the scratch disk there holds
# millions: hidden, one suite takes seconds instead of minutes.
[[ ! -d /var/disktmp ]] || sealed+=(--tmpfs /var/disktmp)

# ---- tests ----
check "pytest" "${sealed[@]}" python -m pytest -n 4 -q -p no:sugar
check "bats" "${sealed[@]}" bash -c 'bats linux_configuration/tests/*.bats'
for t in i3blocks_gaming_budget i3blocks_leisure_shadow i3blocks_persist_common \
	i3blocks_shutdown_hint i3blocks_morning_session setup_dns_blocker i3blocks_efficiency security_hardening; do
	check "test_$t.sh" "${sealed[@]}" timeout 600 bash "linux_configuration/tests/test_$t.sh"
done
# A suite with a jail_args file runs inside the coverage jail, the others bare.
while IFS= read -r runner; do
	args_file="${runner%/run_all.sh}/jail_args"
	if [[ -f "$args_file" ]]; then
		mapfile -t args < <(grep -v '^#\|^$' "$args_file" | tr ' ' '\n')
		check "jailed $runner" "${sealed[@]}" env JAIL_SHOW_OUTPUT=1 \
			bash meta/scripts/shell_coverage_jail.sh --subject "$runner" \
			"${args[@]}" --min 0 --fail-on-case-error -- ""
	else
		# As uid 0 of a user namespace (no real privilege): a suite may reach a
		# require_root step, and the sandbox blocks the sudo it would call.
		check "$runner" "${sealed[@]}" unshare --map-root-user timeout 600 "./$runner"
	fi
done < <(git ls-files '*/lib/tests/run_all.sh')
check "shell duplicates" "${sealed[@]}" env \
	JSCPD_PREFIX="$scratch/jscpd" meta/scripts/check_shell_duplicates.sh

# pytest ran above. dependency-freshness asks the network and is run by hand.
# Last, because some hooks rewrite the clone.
check "pre-commit" "${sealed[@]}" env SKIP=pytest-coverage,dependency-freshness \
	pre-commit run --all-files --show-diff-on-failure
check "stale TODOs" "${sealed[@]}" env PYTHONPATH="$utils" python3 "$utils/md_naming/stale.py"
check "repo contract" "${sealed[@]}" bash scripts/check_repo_contract.sh

if ((${#failed[@]})); then
	printf 'RED: %s\n' "${failed[*]}" >&2
	exit 1
fi
echo "all checks green"
