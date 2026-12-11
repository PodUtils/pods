#!/bin/sh
# SPDX-License-Identifier: 0BSD
# Read archive members into fixed files. Never give tar a filesystem path to extract.
# shellcheck disable=SC2154 # The other core files set the installer state.

inst_bundle_python() {
    python3 -I - "$inst_offline" "$inst_tmp.bundle" "$inst_tmp.members" "$INST_NAME-$INST_VERSION" "$INST_NAME-install.sh" <<'PY'
import gzip
import hashlib
import io
from pathlib import Path
import sys
import tarfile

try:
    source, output, manifest, root, installer = sys.argv[1:]
    pins = {}
    for line in Path(manifest).read_text().splitlines():
        name, size, digest = line.split()
        pins[name] = (int(size), digest)
    allowed = set(pins) | {installer}
    limit = sum(size for size, _ in pins.values()) + 1048576 + 1024 * (len(allowed) + 12)
    with gzip.open(source, "rb") as compressed:
        raw = compressed.read(limit + 1)
    if len(raw) > limit:
        raise ValueError("the bundle exceeds its size limit")
    with tarfile.open(fileobj=io.BytesIO(raw), mode="r:") as archive:
        seen, data = set(), {}
        for member in archive:
            if member.name in seen or member.pax_headers or member.linkname or member.sparse is not None:
                raise ValueError("the bundle has duplicate or unsupported members")
            seen.add(member.name)
            if member.name == root:
                if not member.isdir() or member.size:
                    raise ValueError("the bundle root is not an empty directory")
                continue
            if not member.name.startswith(root + "/") or not member.isreg():
                raise ValueError("the bundle has an unsupported member")
            name = member.name[len(root) + 1:]
            if name not in allowed or len(member.name) > 100:
                raise ValueError("the bundle has an unexpected member")
            if name not in pins:
                if member.size > 1048576:
                    raise ValueError("the installer exceeds its size limit")
                continue
            size, digest = pins[name]
            if member.size != size:
                raise ValueError("a bundle member has the wrong size")
            body = archive.extractfile(member).read(size + 1)
            if len(body) != size or hashlib.sha256(body).hexdigest() != digest:
                raise ValueError("a bundle member has the wrong SHA-256")
            data[name] = body
        if seen != {root} | {root + "/" + name for name in allowed}:
            raise ValueError("the bundle inventory does not match the release")
        for name, body in data.items():
            with (Path(output) / name).open("xb") as destination:
                destination.write(body)
except (OSError, ValueError, tarfile.TarError, EOFError) as error:
    print("bundle: " + " ".join(str(error).split()), file=sys.stderr)
    sys.exit(1)
PY
}

inst_bundle_tar() {
    { inst_have gzip && inst_have tar && inst_have head; } ||
        inst_die 'no safe archive reader: install python3, or give --offline DIR'
    [ "$(printf x | head -c 1 2> /dev/null)" = x ] ||
        inst_die 'head cannot limit bytes: install python3, or give --offline DIR'
    inst_limit=$(awk '{n += $2; count++} END {printf "%.0f", n + 1048576 + 1024 * (count + 13)}' "$inst_tmp.members")
    gzip -dc < "$inst_offline" 2> /dev/null | head -c "$((inst_limit + 1))" > "$inst_tmp.tar"
    [ "$(wc -c < "$inst_tmp.tar")" -le "$inst_limit" ] || inst_die 'the bundle exceeds its size limit'
    LC_ALL=C tar -tf "$inst_tmp.tar" > "$inst_tmp.names" 2> /dev/null || inst_die 'the bundle inventory cannot be read'
    LC_ALL=C tar -tvf "$inst_tmp.tar" > "$inst_tmp.types" 2> /dev/null || inst_die 'the bundle types cannot be read'
    inst_root=$INST_NAME-$INST_VERSION
    # The listing must map each name to one type. Unknown listing forms fail closed.
    awk -v root="$inst_root" '
        FILENAME == ARGV[1] {allowed[root "/" $1] = 1; expected++; next}
        FILENAME == ARGV[2] {names[++n] = $0; next}
        {name = names[++t]; kind = substr($0, 1, 1)
         if (seen[name]++ || (name == root "/" && kind != "d") ||
             (name != root "/" && (!(name in allowed) || kind != "-"))) bad = 1}
        END {if (n != t || n != expected + 1 || !seen[root "/"]) bad = 1
             for (name in allowed) if (!seen[name]) bad = 1
             exit bad}' "$inst_tmp.allowed" "$inst_tmp.names" "$inst_tmp.types" ||
        inst_die 'the bundle has unexpected names, types or duplicate members'
    while read -r inst_member inst_bytes inst_digest; do
        tar -xOf "$inst_tmp.tar" "$inst_root/$inst_member" 2> /dev/null |
            head -c "$((inst_bytes + 1))" > "$inst_tmp.bundle/$inst_member"
        if [ "$(wc -c < "$inst_tmp.bundle/$inst_member")" -ne "$inst_bytes" ] ||
            [ "$(inst_sha256 "$inst_tmp.bundle/$inst_member")" != "$inst_digest" ]; then
            inst_die 'a bundle member has the wrong size or SHA-256'
        fi
    done < "$inst_tmp.members"
}

inst_bundle() {
    [ -z "${inst_bdir:-}" ] || return 0
    [ ! -d "$inst_offline" ] || { inst_bdir=$inst_offline && return 0; }
    [ -f "$inst_offline" ] || inst_die 'no bundle file: give --offline FILE with the bundle of a release'
    mkdir -m 700 "$inst_tmp.bundle" || inst_die 'cannot make the private bundle directory'
    : > "$inst_tmp.members"
    for inst_bundle_target in $INST_TARGETS; do
        case $inst_bundle_target in *windows*) inst_bundle_exe=.exe ;; *) inst_bundle_exe='' ;; esac
        inst_files "$inst_bundle_target" "$inst_bundle_exe" | while read -r _ inst_bundle_asset; do
            printf '%s %s %s\n' "$inst_bundle_asset" "$(inst_size "$inst_bundle_asset")" "$(inst_pin "$inst_bundle_asset")"
        done >> "$inst_tmp.members"
    done
    cp "$inst_tmp.members" "$inst_tmp.allowed"
    printf '%s 1048576 -\n' "$INST_NAME-install.sh" >> "$inst_tmp.allowed"
    inst_limit=$(awk '{n += $2} END {printf "%.0f", 2 * n / 1024 + 2048}' "$inst_tmp.members")
    inst_check_space "$((inst_limit + inst_need))"
    if inst_have python3; then
        inst_bundle_python || inst_die 'the bundle failed validation; no program was installed'
    else
        inst_bundle_tar
    fi
    inst_bdir=$inst_tmp.bundle
}
