#!/bin/sh
# SPDX-License-Identifier: 0BSD
set -eu
[ "$#" = 2 ] || exit 2
installer=$1 bundle=$2
scratch=$(mktemp -d "${PODS_LAB_SCRATCH:-${TMPDIR:-/tmp}}/pods-lab.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT HUP INT TERM
prefix=$scratch/bin
sh "$installer" --prefix "$prefix" --offline "$bundle"
sh "$installer" --prefix "$prefix" --offline "$bundle"
"$prefix/pods" man --json > /dev/null
