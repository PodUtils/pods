#!/bin/sh
# SPDX-License-Identifier: 0BSD
# Check the generated artifact gate in a private copy.
set -eu
root=$(CDPATH='' cd -P "$(dirname "$0")/../.." && pwd)
fixture=$(mktemp -d "${TMPDIR:-/tmp}/tailbridge-build-check.XXXXXX")
trap 'rm -rf "$fixture"' 0
mkdir -p "$fixture/tools" "$fixture/scripts" "$fixture/docs" "$fixture/skills/tailbridge"
cp -R "$root/tools/tailbridge" "$fixture/tools/"
cp "$root/scripts/tailbridge" "$fixture/scripts/"
cp "$root/docs/tailbridge.md" "$fixture/docs/"
cp "$root/skills/tailbridge/SKILL.md" "$fixture/skills/tailbridge/"
for page in platforms upstream features;do
    [ ! -f "$root/docs/tailbridge-$page.md" ] || cp "$root/docs/tailbridge-$page.md" "$fixture/docs/"
done
build=$fixture/tools/tailbridge/build.sh
artifact=$fixture/scripts/tailbridge
sh "$build" --check
printf '%s\n' '# stale' >> "$artifact"
cp "$artifact" "$fixture/before"
if sh "$build" --check > "$fixture/output" 2>&1;then
    printf '%s\n' 'FAIL stale artifact accepted';exit 1
fi
cmp "$fixture/before" "$artifact"
if sh "$build" --unknown > "$fixture/output" 2>&1;then
    printf '%s\n' 'FAIL unknown build option accepted';exit 1
fi
cmp "$fixture/before" "$artifact"
sh "$build"
sh "$build" --check
printf '%s\n' 'ok generated artifact check and rebuild'
