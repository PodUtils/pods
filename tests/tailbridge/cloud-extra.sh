# SPDX-License-Identifier: 0BSD
# Source this file from cloud.sh after its compatibility checks.
# shellcheck disable=SC2034 # Sourced controller functions read these variables.
relock(){
    rb_dir=$1
    : > "$rb_dir/BUNDLE.sha256"
    (cd "$rb_dir" && find . -type f ! -name BUNDLE.sha256 | sed 's,^./,,' | sort) > "$T/relock-names"
    while IFS= read -r rb_name;do
        printf '%s  %s\n' "$(hash "$rb_dir/$rb_name")" "$rb_name" >> "$rb_dir/BUNDLE.sha256"
    done < "$T/relock-names"
}
t_namespaces(){
    sh "$SCRIPT" --help | grep -Fq 'man [platforms|features|patches]'
    sh "$SCRIPT" cloud --help | grep -q 'Host commands:'
    sh "$SCRIPT" agent hash "$T/abc" | grep -q ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
    sh "$SCRIPT" cloud plan --podnet-tag v1 --tailscale-tag tailscale-ws-1 > "$T/alias-plan"
    grep -q podnet=v1 "$T/alias-plan"
}
t_single_file_bundle(){
    test -f "$T/bundle/tailbridge"
    cmp "$T/bundle/tailbridge" "$T/bundle/install-cloud-agent.sh"
    before=$(count_requests)
    sh "$T/bundle/tailbridge" cloud --prefix "$T/named-bundle" --persistence none --no-login
    [ "$(count_requests)" = "$before" ]
    "$T/named-bundle/bin/tailbridge" cloud env | grep -q TS_SOCKET
    "$T/named-bundle/bin/tailbridge" cloud --version | grep -q '^tailbridge 0.1.0$'
    "$T/named-bundle/bin/cloud-agent" --version | grep -q '^tailbridge 0.1.0$'
    "$T/named-bundle/bin/tailbridge" skill > "$T/wrapper-skill"
    sh "$SCRIPT" skill > "$T/standalone-skill"
    cmp "$T/wrapper-skill" "$T/standalone-skill"
    "$T/named-bundle/bin/tailbridge" stop
}
t_legacy_bundle(){
    cp -R "$T/bundle" "$T/legacy-bundle"
    rm "$T/legacy-bundle/tailbridge"
    relock "$T/legacy-bundle"
    before=$(count_requests)
    sh "$SCRIPT" --bundle "$T/legacy-bundle" --offline --prefix "$T/legacy-node" --persistence none --no-login
    [ "$(count_requests)" = "$before" ]
    "$T/legacy-node/bin/cloud-agent" stop
}
t_offline_plan(){
    before=$(count_requests)
    pin=$(hash "$T/bundle/BUNDLE.sha256")
    sh "$SCRIPT" cloud plan --offline --bundle "$T/bundle" --lock-sha256 "$pin" --prefix "$T/plan-only" > "$T/media-plan"
    grep -qx 'podnet=v0.4.0-beta.25' "$T/media-plan"
    grep -qx 'tailscale=tailscale-ws-1.106.4.4' "$T/media-plan"
    grep -qx 'state_changed=false' "$T/media-plan"
    grep -qx 'selection=pinned' "$T/media-plan"
    test ! -e "$T/plan-only"
    must_fail sh "$SCRIPT" plan --offline
    must_fail sh "$SCRIPT" plan --offline --bundle "$T/bundle" --lock-sha256 "$(hash "$T/abc")"
    grep -q 'SHA-256 mismatch' "$T/expected-error"
    must_fail sh "$SCRIPT" plan --offline --bundle "$T/bundle" --arch arm64
    grep -q 'architecture mismatch' "$T/expected-error"
    [ "$(count_requests)" = "$before" ]
}
t_bundle_records(){
    media=$T/media-records
    cp -R "$T/bundle" "$media"
    lock=$media/BUNDLE.sha256
    for fault in trailing duplicate missing;do
        case $fault in
            trailing) cp "$T/bundle/BUNDLE.sha256" "$lock";printf 'bad' >> "$lock";;
            duplicate) sed '1p' "$T/bundle/BUNDLE.sha256" > "$lock";;
            missing) sed '$d' "$T/bundle/BUNDLE.sha256" > "$lock";;
        esac
        must_fail sh "$SCRIPT" plan --offline --bundle "$media"
        grep -q 'inventory mismatch' "$T/expected-error"
    done
    printf '%s' "$(cat "$T/bundle/BUNDLE.sha256")" > "$lock"
    sh "$SCRIPT" plan --offline --bundle "$media"
    sed '$d' "$T/bundle/BUNDLE.sha256" > "$lock"
    printf '%064d  %s' 0 "$(awk 'END{print $2}' "$T/bundle/BUNDLE.sha256")" >> "$lock"
    must_fail sh "$SCRIPT" plan --offline --bundle "$media"
    grep -q 'SHA-256 mismatch' "$T/expected-error"
    for fault in trailing duplicate missing extra;do
        case $fault in
            trailing) cp "$T/bundle/manifest.tsv" "$media/manifest.tsv";printf 'binary\tbad' >> "$media/manifest.tsv";;
            duplicate) sed '5p;6d' "$T/bundle/manifest.tsv" > "$media/manifest.tsv";;
            missing) sed '$d' "$T/bundle/manifest.tsv" > "$media/manifest.tsv";;
            extra) awk 'NR==1{$0=$0 "\textra"}{print}' "$T/bundle/manifest.tsv" > "$media/manifest.tsv";;
        esac
        relock "$media"
        must_fail sh "$SCRIPT" plan --offline --bundle "$media"
        grep -q 'invalid bundle manifest' "$T/expected-error"
    done
}
t_bundle_special_files(){
    media=$T/media-special
    cp -R "$T/bundle" "$media"
    for file in manifest.tsv BUNDLE.sha256 podnet/release.json;do
        rm "$media/$file"
        ln -s "$T/bundle/$file" "$media/$file"
        must_fail sh "$SCRIPT" plan --offline --bundle "$media"
        grep -q 'unsafe bundle file' "$T/expected-error"
        rm "$media/$file"
        mkfifo "$media/$file"
        must_fail timeout 10 sh "$SCRIPT" plan --offline --bundle "$media"
        grep -q 'unsafe bundle file' "$T/expected-error"
        rm "$media/$file"
        cp "$T/bundle/$file" "$media/$file"
    done
}
t_publication_field(){
    cp -R "$T/bundle" "$T/unpublished-bundle"
    sed 's/,"published_at":"[^"]*"//' "$T/unpublished-bundle/podnet/release.json" > "$T/publication-json"
    mv "$T/publication-json" "$T/unpublished-bundle/podnet/release.json"
    relock "$T/unpublished-bundle"
    must_fail sh "$SCRIPT" --bundle "$T/unpublished-bundle" --offline --prefix "$T/unpublished-node" --no-login
    test ! -f "$T/unpublished-node/active"
}
t_architecture_table(){
    for arch in x86_64 amd64 aarch64 arm64 armv7l armv6l i686 i386 i586 loongarch64 ppc64le powerpc64le riscv64 riscv64gc;do
        sh "$SCRIPT" cloud plan --arch "$arch" --podnet-tag v1 --tailscale-tag tailscale-ws-1 > "$T/arch-plan"
        grep -q 'state_changed=false' "$T/arch-plan"
    done
    must_fail sh "$SCRIPT" plan --arch unknown --podnet-tag v1 --tailscale-tag tailscale-ws-1
}
t_signature_modes(){
    cat > "$T/tools/cosign" <<'COSIGN'
#!/bin/sh
printf '%s\n' "$*" >> "$MOCK_ROOT/cosign.log"
exit "${MOCK_SIG_RC:-0}"
COSIGN
    chmod 700 "$T/tools/cosign"
    sh "$SCRIPT" prepare --latest --require-signature --output "$T/signed-bundle"
    grep -q -- '--certificate-identity https://github.com/PodUtils/podnet/.github/workflows/release.yml@refs/tags/' "$MOCK_ROOT/cosign.log"
    sh "$SCRIPT" plan --offline --bundle "$T/signed-bundle" --require-signature > "$T/signed-plan"
    grep -qx 'podnet=v0.4.0-beta.26' "$T/signed-plan"
    [ "$(grep -c 'verify-blob --offline' "$MOCK_ROOT/cosign.log")" = 2 ]
    sh "$SCRIPT" --bundle "$T/signed-bundle" --offline --require-signature --prefix "$T/signed-node" --persistence none --no-login
    grep -q -- 'verify-blob --offline' "$MOCK_ROOT/cosign.log"
    "$T/signed-node/bin/cloud-agent" stop
    MOCK_SIG_RC=1;export MOCK_SIG_RC
    must_fail sh "$SCRIPT" plan --offline --bundle "$T/signed-bundle" --require-signature
    grep -q 'signature verification failed' "$T/expected-error"
    must_fail sh "$SCRIPT" prepare --latest --output "$T/bad-signature-bundle"
    must_fail sh "$SCRIPT" --bundle "$T/signed-bundle" --offline --require-signature --prefix "$T/bad-signature-node" --no-login
    test ! -e "$T/bad-signature-node/active"
    rm "$T/tools/cosign"
}
t_redownload_verified_reuse(){
    prefix=$T/moved\ node
    sh "$SCRIPT" --latest --prefix "$prefix" --persistence none --no-login
    before=$(grep -c '/podnet-x86_64-unknown-linux-musl?' "$MOCK_LOG")
    sh "$SCRIPT" --latest --prefix "$prefix" --persistence none --no-login
    [ "$(grep -c '/podnet-x86_64-unknown-linux-musl?' "$MOCK_LOG")" = "$before" ]
    sh "$SCRIPT" --latest --redownload --prefix "$prefix" --persistence none --no-login
    [ "$(grep -c '/podnet-x86_64-unknown-linux-musl?' "$MOCK_LOG")" -gt "$before" ]
    "$prefix/bin/cloud-agent" stop
}
t_api_digest_mismatch(){
    cp "$MOCK_ROOT/podnet/v0.4.0-beta.26/release.json" "$T/original-release"
    sed 's/"digest":"sha256:[0-9a-f]*"/"digest":"sha256:0000000000000000000000000000000000000000000000000000000000000000"/' "$T/original-release" > "$MOCK_ROOT/podnet/v0.4.0-beta.26/release.json"
    must_fail sh "$SCRIPT" prepare --latest --output "$T/digest-mismatch-bundle"
    cp "$T/original-release" "$MOCK_ROOT/podnet/v0.4.0-beta.26/release.json"
}
t_freshness_headers(){
    grep -q bridge_fresh= "$MOCK_LOG"
    grep -q 'Cache-Control: no-cache, no-store' "$SCRIPT"
    grep -q 'Pragma: no-cache' "$SCRIPT"
}
t_reviewed_default_pins(){
    sh "$SCRIPT" plan > "$T/default-pins"
    grep -q '^podnet=v0.4.0-beta.25$' "$T/default-pins"
    grep -q '^tailscale=tailscale-ws-1.106.4.4$' "$T/default-pins"
    grep -q '^selection=pinned$' "$T/default-pins"
    sh "$SCRIPT" plan --latest > "$T/dynamic-pins"
    grep -q '^podnet=v0.4.0-beta.26$' "$T/dynamic-pins"
    sh "$SCRIPT" --version | grep -q '^tailbridge 0.1.0$'
    sh "$SCRIPT" cloud version | grep -q '^tailbridge 0.1.0$'
}
t_bounded_term_ignored(){
    sed '/^main$/d' "$SCRIPT" > "$T/controller-functions.sh"
    set --
    . "$T/controller-functions.sh"
    start=$(uptime_seconds)
    rc=0
    bounded 1 sh -c 'trap "" TERM;while :;do :;done' || rc=$?
    [ "$rc" -ne 0 ]
    [ "$(($(uptime_seconds)-start))" -le 5 ]
}
t_relay_readiness_ports(){
    # Exercise the controller helper without the 30-second install readiness wait.
    sed '/^main$/d' "$SCRIPT" > "$T/controller-functions.sh"
    for port in 0 65536 999999;do
        (
            set --
            . "$T/controller-functions.sh"
            PREFIX=$T/controlled-relay
            UID_NUM=$(id -u)
            WORK=$T/relay-port-$port
            mkdir "$WORK"
            emit_helpers
            load_config
            CONTROL_RELAY=https://relay.invalid
            MOCK_RELAY_LISTEN=tcp://127.0.0.1:$port;export MOCK_RELAY_LISTEN
            if start_control_relay;then exit 1;fi
            test ! -e "$PREFIX/run/control-relay.ready"
        ) || return 1
    done
}
t_single_line_errors(){
    bad=$(printf 'unknown\noption\033[2J')
    must_fail sh "$SCRIPT" "$bad"
    [ "$(wc -l < "$T/expected-error" | tr -d ' ')" = 1 ]
    if LC_ALL=C grep '[[:cntrl:]]' "$T/expected-error";then return 1;fi
}
check cloud-command-namespaces t_namespaces
check standalone-bundle-and-tailbridge-wrapper t_single_file_bundle
check verified-offline-plan t_offline_plan
check malformed-bundle-records t_bundle_records
check bundle-links-and-fifos t_bundle_special_files
check previous-bundle-inventory t_legacy_bundle
check missing-bundle-publication-refused t_publication_field
check published-architecture-aliases t_architecture_table
check online-offline-signature-and-failure t_signature_modes
check verified-reuse-and-redownload t_redownload_verified_reuse
check api-digest-mismatch-refused t_api_digest_mismatch
check metadata-cache-controls t_freshness_headers
check reviewed-pins-and-dynamic-latest t_reviewed_default_pins
check bounded-client-ignores-term t_bounded_term_ignored
check relay-readiness-port-range t_relay_readiness_ports
check single-line-terminal-safe-errors t_single_line_errors
