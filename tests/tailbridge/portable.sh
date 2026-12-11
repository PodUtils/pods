#!/bin/sh
# SPDX-License-Identifier: 0BSD
# These commands need no Linux node, credentials or network.
set -eu
root=$(CDPATH='' cd -P "$(dirname "$0")/../.." && pwd)
tool=${TAILBRIDGE_SCRIPT:-$root/scripts/tailbridge}
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' 0
sh "$tool" --help > "$scratch/help"
sh "$tool" --version > "$scratch/version"
grep -qx 'tailbridge 0.1.0' "$scratch/version"
printf abc > "$scratch/input"
test "$(sh "$tool" hash "$scratch/input" --hash-backend awk)" = ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
sh "$tool" skill > "$scratch/skill"
cmp "$root/skills/tailbridge/SKILL.md" "$scratch/skill"
sh "$tool" man > "$scratch/man"
cmp "$root/docs/tailbridge.md" "$scratch/man"
for page in platforms patches features;do
    case $page in patches) source=tailbridge-upstream.md;; *) source=tailbridge-$page.md;; esac
    [ -f "$root/docs/$source" ] || continue
    sh "$tool" man "$page" > "$scratch/page"
    cmp "$root/docs/$source" "$scratch/page"
done
for command in skill man version;do
    rc=0
    sh "$tool" "$command" --unknown > "$scratch/error" 2>&1 || rc=$?
    [ "$rc" -eq 2 ]
done
printf '%s\n' 'ok portable help, version, hash, skill and manual'
