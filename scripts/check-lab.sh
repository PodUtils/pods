#!/bin/sh
# SPDX-License-Identifier: 0BSD
set -eu
cd "$(dirname "$0")/.."
case $# in 0|2) ;; *) echo 'usage: check-lab.sh [INSTALLER BUNDLE]' >&2; exit 2;; esac
lab=${PODS_LAB_BIN:-target/debug/pods-lab}
cli=${PODS_LAB_CLI:-target/debug/pods}
profiles=${PODS_LAB_PROFILES:-userns-off inherited-fds chroot-denied}
if [ -z "${PODS_LAB_PROFILES:-}" ] && [ "$(id -u)" != 0 ]; then
    profiles="$profiles nonroot-nocaps"
fi
case $lab in /*) ;; *) lab=$PWD/$lab ;; esac
case $cli in /*) ;; *) cli=$PWD/$cli ;; esac
for profile in $profiles; do
    "$lab" run "$profile" -- "$cli" man --json > /dev/null
    if [ "$#" -gt 0 ]; then
        "$lab" run "$profile" -- sh scripts/lab-install.sh "$1" "$2"
    fi
done
