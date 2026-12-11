#!/bin/sh
# SPDX-License-Identifier: 0BSD
# Build the standalone file. Run this command after a source change.
set -eu
mode=build
case $#:${1:-} in
    0:) :;;
    1:--check) mode=check;;
    *) printf '%s\n' 'Usage: sh tools/tailbridge/build.sh [--check]' >&2;exit 1;;
esac
cd "$(dirname "$0")"
output=../../scripts/tailbridge
staged=$output.tmp.$$
trap 'rm -f "$staged"' 0
{
    printf '%s\n' '#!/bin/sh' '# SPDX-License-Identifier: 0BSD' '# Standalone tailbridge. Edit tools/tailbridge and run its build.sh.'
    printf '%s\n' 'emit_helpers() {' 'cat > "$WORK/sha256.awk" << '\''BRIDGE_SHA_AWK'\'
    cat sha256.awk
    printf '%s\n' 'BRIDGE_SHA_AWK' 'cat > "$WORK/json.awk" << '\''BRIDGE_JSON_AWK'\'
    cat json.awk
    printf '%s\n' 'BRIDGE_JSON_AWK' '}'
    for module in host-*.sh;do
        [ -f "$module" ] || continue
        cat "$module"
        printf '\n'
    done
    cat dispatch.sh cloud-options.sh cloud-release.sh cloud-service.sh cloud-install.sh cloud-main.sh
} > "$staged"
sh -n "$staged"
if [ "$mode" = check ];then
    if ! cmp -s "$staged" "$output";then
        printf '%s\n' 'tailbridge: generated script differs; run tools/tailbridge/build.sh' >&2
        exit 1
    fi
    exit 0
fi
chmod 755 "$staged"
mv -f "$staged" "$output"
