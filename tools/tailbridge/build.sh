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
    for page in skill man platforms patches features;do
        case $page in
            skill) source=../../skills/tailbridge/SKILL.md;;
            man) source=../../docs/tailbridge.md;;
            platforms) source=../../docs/tailbridge-platforms.md;;
            patches) source=../../docs/tailbridge-upstream.md;;
            features) source=../../docs/tailbridge-features.md;;
        esac
        case $page in skill|man) :;; *) [ -f "$source" ] || continue;; esac
        [ -s "$source" ] && [ -z "$(tail -c 1 "$source")" ] || {
            printf 'tailbridge: %s must be a nonempty file with a final newline\n' "$source" >&2
            exit 1
        }
        if grep -qx "TAILBRIDGE_PAGE_$page" "$source";then
            printf 'tailbridge: page delimiter found in %s\n' "$source" >&2;exit 1
        fi
        printf 'tailbridge_emit_%s() {\n' "$page"
        printf "cat <<'TAILBRIDGE_PAGE_%s'\n" "$page"
        cat "$source"
        printf 'TAILBRIDGE_PAGE_%s\n}\n' "$page"
    done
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
