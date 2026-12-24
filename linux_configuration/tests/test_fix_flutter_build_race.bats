#!/usr/bin/env bats
# Tests for fixes/fix_flutter_build_race.sh in a scratch Gradle home. The last
# one lets Gradle itself say where a stand-in for Flutter's plugin is built.
#
#   bats linux_configuration/tests/test_fix_flutter_build_race.bats

bats_require_minimum_version 1.5.0

setup() {
	REPO_DIR="$(cd -- "$(dirname -- "$BATS_TEST_FILENAME")/.." && pwd)"
	SCRIPT="$REPO_DIR/fixes/fix_flutter_build_race.sh"
	export GRADLE_USER_HOME="$BATS_TEST_TMPDIR/gradle"
	LINK="$GRADLE_USER_HOME/init.d/flutter-tools-own-build-dir.gradle"
}

@test "install links the tracked init script, twice is fine, uninstall removes it" {
	run ! "$SCRIPT" --check
	"$SCRIPT"
	"$SCRIPT"
	[[ "$(readlink -f "$LINK")" == "$REPO_DIR/scripts/flutter-tools-own-build-dir.gradle" ]]
	"$SCRIPT" --check
	"$SCRIPT" --uninstall
	[[ ! -e $LINK ]]
}

@test "a file of someone else is never overwritten" {
	mkdir -p "$(dirname "$LINK")"
	echo "theirs" >"$LINK"
	run ! "$SCRIPT"
	[[ "$(cat "$LINK")" == "theirs" ]]
}

@test "two Android projects build Flutter's plugin in two folders" {
	local gradle
	gradle="$(find ~/.gradle/wrapper/dists -path '*/bin/gradle' 2>/dev/null | sort -V | tail -1)"
	[[ -n $gradle ]] || skip "no Gradle here"
	"$SCRIPT"
	local tools="$BATS_TEST_TMPDIR/sdk/packages/flutter_tools/gradle" app
	mkdir -p "$tools"
	echo "rootProject.name = 'gradle'" >"$tools/settings.gradle"
	echo "tasks.register('where') { def d = layout.buildDirectory; doLast { println 'PLUGIN ' + d.get() } }" >"$tools/build.gradle"
	for app in one two; do
		mkdir -p "$BATS_TEST_TMPDIR/$app/android"
		cd "$BATS_TEST_TMPDIR/$app/android"
		echo "includeBuild('$tools')" >settings.gradle
		echo "tasks.register('own') { def d = layout.buildDirectory; dependsOn gradle.includedBuild('gradle').task(':where'); doLast { println 'APP ' + d.get() } }" >build.gradle
		run -0 "$gradle" --offline --no-daemon -q own
		[[ $output == *"PLUGIN $PWD/.gradle/flutter-tools"* ]]
		[[ $output == *"APP $PWD/build"* ]]
	done
}
