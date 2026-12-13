#!/bin/bash
# Kill flutter_tester processes whose `flutter test` parent is gone.
#
# A tester is driven by its flutter tool over a socket. When the tool dies
# early -- `flutter test 2>&1 | head -40` (head exits, the tool dies of
# SIGPIPE), a timeout, a kill -- its testers reparent to PID 1 and idle
# forever (one lived 3 h on 2026-12-13). A live tester's parent is always its
# tool, so PPID 1 is a safe test. Run every minute by
# reap-orphan-flutter-testers.timer (install_reap_orphan_flutter_testers.sh).
set -euo pipefail

for pid in $(pgrep -x flutter_tester || true); do
	ppid="$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')" || continue
	[[ "$ppid" == 1 ]] || continue
	echo "reaping orphaned flutter_tester $pid (cwd $(readlink "/proc/$pid/cwd" 2>/dev/null || echo '?'))"
	kill "$pid" 2>/dev/null || true
done
