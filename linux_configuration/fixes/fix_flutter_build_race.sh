#!/bin/bash

# ============================================================================
# Let two Android builds of Flutter apps run at the same time.
#
# Every Flutter app includes Flutter's own Gradle plugin as a build of its
# own, and that build writes to one folder in the shared SDK:
# packages/flutter_tools/gradle/build. A build with a clean android/.gradle
# writes it again. Two of them at once deleted each other's files, and one or
# both ended with "Unable to delete directory" or "An exception occurred
# applying plugin request [id: 'dev.flutter.flutter-gradle-plugin']".
#
# THE FIX: a Gradle init script that gives each Android project its own copy
# of that folder. It lives in this repo; ~/.gradle/init.d holds a symlink.
# The SDK itself is not patched: the next `flutter upgrade` would undo it.
#
# Usage: fix_flutter_build_race.sh [--check | --uninstall]
# ============================================================================

set -euo pipefail

SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_NAME
SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
readonly SCRIPT_DIR
INIT_SCRIPT="$(readlink -f "${SCRIPT_DIR}/../scripts/flutter-tools-own-build-dir.gradle")"
readonly INIT_SCRIPT
readonly LINK="${GRADLE_USER_HOME:-${HOME}/.gradle}/init.d/flutter-tools-own-build-dir.gradle"

fail() {
	echo "$SCRIPT_NAME: $*" >&2
	exit 1
}

check() {
	[[ -f $INIT_SCRIPT ]] || fail "tracked init script missing: $INIT_SCRIPT"
	[[ "$(readlink -f "$LINK")" == "$INIT_SCRIPT" ]] || fail "$LINK does not point at $INIT_SCRIPT"
	echo "$SCRIPT_NAME: installed: $LINK -> $INIT_SCRIPT"
}

case "${1:-}" in
"")
	[[ ! -e $LINK || -L $LINK ]] || fail "$LINK exists and is not a symlink, refusing to overwrite it"
	mkdir -p "$(dirname "$LINK")"
	ln -sfn "$INIT_SCRIPT" "$LINK"
	check
	;;
--check) check ;;
--uninstall)
	[[ ! -L $LINK ]] || rm -f "$LINK"
	echo "$SCRIPT_NAME: uninstalled"
	;;
*) fail "unknown option: $1 (expected --check or --uninstall)" ;;
esac
