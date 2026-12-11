#!/bin/sh
# SPDX-License-Identifier: 0BSD
INST_NAME=pods
INST_ENV=PODS
INST_REPO=PodUtils/pods

# BEGIN PINS (scripts/install/pins.py writes this block; do not edit it)
INST_VERSION=""
INST_TARGETS=""
# END PINS

# BEGIN CORE (scripts/install/pins.py puts scripts/install/core.sh here)
# shellcheck source=scripts/install/core.sh
. "$(dirname "$0")/core.sh"
# shellcheck source=scripts/install/core-net.sh
. "$(dirname "$0")/core-net.sh"
# shellcheck source=scripts/install/core-bundle.sh
. "$(dirname "$0")/core-bundle.sh"
# END CORE

inst_selfcheck() {
    if "$1/pods$inst_exe" man --json > /dev/null 2>&1; then
        inst_say 'self-check: pods man --json: ok'
        return 0
    fi
    return 1
}

inst_main "$@"
