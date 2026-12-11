#!/bin/sh
# SPDX-License-Identifier: 0BSD
# Run only isolated checks. The suites use private temporary directories.
set -eu
root=$(CDPATH='' cd -P "$(dirname "$0")/../.." && pwd)
cd "$root"
sh tools/tailbridge/build.sh --check
for suite in portable.sh build.sh cloud.sh host-suite.sh;do
    [ -f "tests/tailbridge/$suite" ] || {
        printf 'tailbridge tests: missing suite %s\n' "$suite" >&2;exit 1
    }
    sh "tests/tailbridge/$suite"
done
if command -v python3 >/dev/null 2>&1; then
    python3 tests/tailbridge/host-platform-ssh.py "${TAILBRIDGE_TEST_TOOL:-${TAILBRIDGE_SCRIPT:-$root/scripts/tailbridge}}"
fi
printf '%s\n' 'tailbridge isolated suites passed'
