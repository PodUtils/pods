#!/bin/sh
# SPDX-License-Identifier: 0BSD
set -eu
[ "$#" -gt 0 ] || { echo 'usage: check-static.sh FILE...' >&2; exit 2; }
for file do
    header=$(readelf -hW "$file")
    printf '%s\n' "$header" | grep -q 'ELF' || exit 1
    program=$(readelf -lW "$file")
    dynamic=$(readelf -dW "$file")
    if printf '%s\n' "$program" | grep -q 'INTERP' || printf '%s\n' "$dynamic" | grep -q '(NEEDED)'; then
        echo "check-static: $file: dynamic linking is not allowed" >&2
        exit 1
    fi
    echo "check-static: $file: no PT_INTERP or DT_NEEDED"
done
