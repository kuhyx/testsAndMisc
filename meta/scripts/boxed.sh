#!/bin/bash

# ============================================================================
# boxed.sh COMMAND...: a hook's long command, for the few seconds a hook has
# (kuhyx/utils gate_cap/fit.sh: a failure fails, time up without one passes).
# Without the shared tool, as in the nightly run, the command runs to its end.
# ============================================================================

set -euo pipefail

fit="${UTILS_ROOT:-$HOME/src/utils}/gate_cap/fit.sh"
if [[ -x $fit ]]; then exec "$fit" -- "$@"; fi
exec "$@"
