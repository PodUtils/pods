#!/bin/sh
# Isolated POSIX-only tests. Every network payload and daemon is a local fake.
# shellcheck disable=SC2123 # PATH restrictions test absent tools.
set -u
KIT=$(CDPATH='' cd -P "$(dirname "$0")" && pwd)
SCRIPT=${TAILBRIDGE_SCRIPT:-$KIT/../../scripts/tailbridge}
T=${TMPDIR:-/tmp}/bridge-v2-tests-$$
mkdir "$T" || exit 1
chmod 700 "$T"
MOCK_ROOT=$T/remote
MOCK_LOG=$T/requests
export MOCK_ROOT MOCK_LOG
mkdir -p "$MOCK_ROOT" "$T/tools" "$T/posix"
PATH_ORIGINAL=$PATH
PASS=0;FAIL=0

finish(){
    # Tests never invoke a real daemon or systemctl; stop any remaining fake node.
    find "$T" -name installation -type f -print > "$T/remaining"
    while IFS= read -r p;do
        parent=$(dirname "$p")
        PATH=$T/tools:$PATH_ORIGINAL sh "$SCRIPT" stop --prefix "$parent" >/dev/null 2>&1 || :
    done < "$T/remaining"
    rm -rf "$T"
}
trap finish 0
trap 'exit 130' INT TERM

cat > "$T/tools/curl" <<'TRANSPORT'
#!/bin/sh
set -u
out=;url=;want_status=0
while [ "$#" -gt 0 ];do
 case $1 in
  -o|-O) out=$2;shift 2;;
  -w) want_status=1;shift 2;;
  -H|-T|--proto|--proto-redir|--retry|--connect-timeout|--max-time) shift 2;;
  https://*) url=$1;shift;;
  *) shift;;
 esac
done
printf '%s\n' "$url" >> "$MOCK_LOG"
url=${url%%\?*}
case $url in
 https://api.github.com/repos/PodUtils/podnet/releases) file=$MOCK_ROOT/pod-releases.json;;
 https://api.github.com/repos/PodUtils/static-pkgs/git/matching-refs/tags/tailscale-ws-) file=$MOCK_ROOT/refs.json;;
 https://api.github.com/repos/PodUtils/podnet/releases/tags/*) tag=${url##*/};file=$MOCK_ROOT/podnet/$tag/release.json;;
 https://api.github.com/repos/PodUtils/static-pkgs/releases/tags/*) tag=${url##*/};file=$MOCK_ROOT/tailscale/$tag/release.json;;
 https://github.com/PodUtils/podnet/releases/download/*) file=$MOCK_ROOT/podnet/${url#https://github.com/PodUtils/podnet/releases/download/};;
 https://github.com/PodUtils/static-pkgs/releases/download/*) file=$MOCK_ROOT/tailscale/${url#https://github.com/PodUtils/static-pkgs/releases/download/};;
 *) file=$MOCK_ROOT/nonexistent;;
esac
if [ "${MOCK_DENY:-0}" = 1 ];then code=403
elif [ -f "$file" ];then code=200
else code=404;fi
if [ "${0##*/}" = wget ];then printf '  HTTP/1.1 %s mock\n' "$code" >&2;fi
if [ "$want_status" = 1 ];then printf '%s' "$code";fi
[ "$code" = 200 ] || exit 22
cp "$file" "$out"
TRANSPORT
cp "$T/tools/curl" "$T/tools/wget"
cat > "$T/tools/systemctl" <<'SYSTEMCTL'
#!/bin/sh
printf '%s\n' "$*" >> "$MOCK_ROOT/systemctl.log"
case $* in
 *show-environment*) [ "${MOCK_SYSTEMD:-0}" = 1 ];;
 *start*)
    [ "${MOCK_START_FAIL:-0}" != 1 ] || exit 1
    if [ -n "${MOCK_UNIT_PREFIX:-}" ];then
        sh "$MOCK_UNIT_PREFIX/bridge.sh" --prefix "$MOCK_UNIT_PREFIX" _daemon </dev/null >"$MOCK_ROOT/unit-log" 2>&1 &
    fi;;
 *) exit 0;;
esac
SYSTEMCTL
cat > "$T/tools/journalctl" <<'JOURNAL'
#!/bin/sh
case $* in *--since*"_PID="*) cat "$MOCK_ROOT/unit-log";; *) exit 1;; esac
JOURNAL
chmod 700 "$T/tools/journalctl"
chmod 700 "$T/tools/curl" "$T/tools/wget" "$T/tools/systemctl"

for tool in awk cat chmod cmp cp cut date dirname find id ln ls mkdir mv nohup od pwd rm rmdir sed sh sleep sort tr uname wc;do
    path=$(command -v "$tool") || exit 1
    ln -s "$path" "$T/posix/$tool" || exit 1
done
cp "$T/tools/curl" "$T/posix/curl"

hash(){
    if command -v sha256sum >/dev/null 2>&1;then sha256sum "$1" | awk '{print $1}'
    else sh "$SCRIPT" hash "$1" --hash-backend awk;fi
}
pkg(){
    group=$1;tag=$2;variant=$3
    dest=$MOCK_ROOT/$group/$tag
    mkdir -p "$dest"
    case $group in
        podnet) repo=PodUtils/podnet;names="podnet-x86_64-unknown-linux-musl";;
        tailscale) repo=PodUtils/static-pkgs;names="tailscale-x86_64-Linux-full tailscaled-x86_64-Linux-full";;
    esac
    : > "$dest/SHA256SUMS"
    for name in $names;do
        case $name in podnet-*) kind=podnet;; tailscaled-*) kind=tailscaled;; *) kind=tailscale;; esac
        {
            printf '%s\n' '#!/bin/sh'
            printf "kind='%s'\nvariant='%s'\n" "$kind" "$variant"
            cat <<'BINARY'
if [ "${1:-}" = --version ] || { [ "$kind" = tailscale ] && [ "${1:-}" = version ]; };then printf 'mock-%s-%s\n' "$kind" "$variant";exit 0;fi
if [ "$kind" = podnet ] && [ "${1:-}" = route ];then
    printf '%s\n' "${HTTPS_PROXY:-}" > "$PODNET_RUN_DIR/upstream-proxy"
    printf '%s\n' "${https_proxy:-}" "${HTTP_PROXY:-}" "${http_proxy:-}" "${ALL_PROXY:-}" "${all_proxy:-}" > "$PODNET_RUN_DIR/upstream-other-proxies"
    printf '{"listen":"%s"}\n' "${MOCK_RELAY_LISTEN:-tcp://127.0.0.1:18099}";exit 0
fi
if [ "$kind" = podnet ] && [ "${1:-}" = stop ];then
    printf stopped > "$PODNET_RUN_DIR/stopped";exit 0
fi
if [ "$kind" = podnet ];then printf '%s\n' "$*";exit 0;fi
if [ "$kind" = tailscale ] && [ -n "${MOCK_TAILSCALE_ARGV:-}" ];then
    printf '%s\n' "$@" > "$MOCK_TAILSCALE_ARGV";exit 0
fi
socket=
for arg do case $arg in --socket=*) socket=${arg#--socket=};; esac;done
base=${socket%/*}
if [ "$kind" = tailscaled ];then
    if [ "$*" = "userspace --capabilities" ];then
        printf '%s\n' "${MOCK_CAPS:-}"
        exit "${MOCK_CAPS_RC:-0}"
    fi
    [ -n "$base" ] || exit 2
    printf '%s\n' "$@" > "$base/daemon-args"
    printf '%s\n' "${HTTPS_PROXY:-}" "${https_proxy:-}" "${HTTP_PROXY:-}" "${http_proxy:-}" "${ALL_PROXY:-}" "${all_proxy:-}" > "$base/daemon-proxies"
    printf '%s\n' "${TS_DEBUG_DERP_WS_CLIENT:-}" > "$base/daemon-derp-ws"
    [ -f "$base/../state/tailscaled.state" ] || printf '%s\n' persistent-mock-identity > "$base/../state/tailscaled.state"
    count=0;[ ! -f "$base/starts" ] || count=$(cat "$base/starts")
    printf '%s\n' "$((count+1))" > "$base/starts"
    case ${MOCK_BOOT:-} in
        permanent) echo 'private-detail control relay: permanent failure' >&2;exit 1;;
        certificate) exit 78;;
        deny|warn|exit|retry)
            echo 'monitor: monitor_linux: AF_NETLINK RTMGRP failed, falling back to polling' >&2
            case $MOCK_BOOT in
                deny) echo 'private-detail netmon.New: route ip+net: netlinkrib: operation not permitted' >&2;exit 1;;
                exit) exit 1;;
                retry) [ "$count" -gt 0 ] || exit 1;;
            esac;;
        create) echo 'safesocket.Listen: listen unix private-detail socket: operation not permitted' >&2;exit 1;;
        socket)
            if [ ! -f "$base/denied" ];then
                : > "$base/denied"
                echo 'listen unix private-detail: bind: operation not permitted' >&2;exit 1
            fi;;
        hang) trap '' TERM;exec sleep 120;;
    esac
    printf '%s\n' ready > "$base/mock-ready"
    sleeper=
    trap 'rm -f "$base/mock-ready";[ -z "$sleeper" ] || kill "$sleeper" 2>/dev/null;exit 0' TERM INT
    while :;do
        if [ -f "$base/renewal-denied" ];then rm -f "$base/mock-ready";exit 78;fi
        sleep 1 & sleeper=$!;wait "$sleeper"
    done
fi
shift
case ${1:-} in
 status)
    if [ "${MOCK_BOOT:-}" = hang ];then trap '' TERM;exec sleep 120;fi
    [ -f "$base/mock-ready" ] || exit 1
    state=NeedsLogin;[ ! -f "$base/mock-state" ] || state=$(cat "$base/mock-state")
    printf '{"BackendState":"%s","AuthURL":"https://login.invalid/mock"}\n' "$state";;
 up)
    for arg do case $arg in --auth-key=file:*) cp "${arg#--auth-key=file:}" "$base/seen-key";printf '%s\n' "$@" > "$base/up-argv";; esac;done
    if [ "${MOCK_KEY_REJECT:-0}" = 1 ];then echo 'backend error: invalid key: tskey-auth-kMOCKSECRET0123456789 not valid' >&2;exit 1;fi
    printf '%s\n' https://login.invalid/mock
    [ "${MOCK_PENDING:-0}" != 1 ] || exit 1
    printf '%s\n' Running > "$base/mock-state";;
 set) printf '%s\n' "$*" > "$base/preferences";;
 *) exit 0;;
esac
BINARY
        } > "$dest/$name"
        printf '%s  %s\n' "$(hash "$dest/$name")" "$name" >> "$dest/SHA256SUMS"
    done
    printf '{}\n' > "$dest/SHA256SUMS.sigstore.json"
    {
        printf '{"tag_name":"%s","draft":false,"published_at":"2026-12-11T00:00:00Z","assets":[' "$tag"
        sep=
        for name in $names SHA256SUMS SHA256SUMS.sigstore.json;do
            printf '%s{"name":"%s","digest":"sha256:%s","browser_download_url":"https://github.com/%s/releases/download/%s/%s"}' "$sep" "$name" "$(hash "$dest/$name")" "$repo" "$tag" "$name"
            sep=,
        done
        printf ']}\n'
    } > "$dest/release.json"
}
pkg podnet v0.4.0-beta.25 1
pkg tailscale tailscale-ws-1.106.5.6 1
printf '%s\n' '[{"tag_name":"v0.4.0-beta.25","draft":false,"published_at":"2026-12-09T00:00:00Z"},{"tag_name":"v99","draft":true,"published_at":"2099-01-01"}]' > "$MOCK_ROOT/pod-releases.json"
printf '%s\n' '[{"ref":"refs/tags/tailscale-ws-1.106.5.6"},{"ref":"refs/tags/tailscale-ws-1.106.5.10"},{"ref":"refs/tags/unrelated-99"}]' > "$MOCK_ROOT/refs.json"
# The fixture signatures are synthetic. Never pass them to the host verifier.
cat > "$T/tools/cosign" <<'COSIGN'
#!/bin/sh
printf '%s\n' "$*" >> "$MOCK_ROOT/cosign.log"
exit "${MOCK_SIG_RC:-0}"
COSIGN
chmod 700 "$T/tools/cosign"
PATH=$T/tools:$PATH_ORIGINAL
export PATH

check(){
    test_name=$1;shift
    (set -e;"$@") > "$T/result" 2>&1
    test_rc=$?
    if [ "$test_rc" = 0 ];then PASS=$((PASS+1));printf 'ok %s\n' "$test_name"
    else FAIL=$((FAIL+1));printf 'FAIL %s\n' "$test_name";cat "$T/result";fi
}
must_fail(){
    if "$@" > "$T/expected-error" 2>&1;then printf 'unexpected success\n';return 1;fi
}
count_requests(){ wc -l < "$MOCK_LOG" | tr -d ' '; }

t_help(){ sh "$SCRIPT" --help | awk '/No Python/{ok=1}END{exit !ok}'; }
t_hash_vectors(){
    : > "$T/empty";printf abc > "$T/abc"
    [ "$(sh "$SCRIPT" hash "$T/empty" --hash-backend awk)" = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855 ]
    [ "$(sh "$SCRIPT" hash "$T/abc" --hash-backend awk)" = ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad ]
    printf abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq > "$T/nist-long"
    [ "$(sh "$SCRIPT" hash "$T/nist-long" --hash-backend awk)" = 248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1 ]
}
t_hash_boundaries(){
    for length in 1 55 56 63 64 65 127 128 257 4096;do
        dd if=/dev/urandom of="$T/vector" bs=1 count="$length" 2>/dev/null
        [ "$(sh "$SCRIPT" hash "$T/vector" --hash-backend awk)" = "$(hash "$T/vector")" ]
    done
}
t_plan(){ sh "$SCRIPT" plan --latest > "$T/plan";grep -q 'tailscale=tailscale-ws-1.106.5.6' "$T/plan";grep -q 'podnet=v0.4.0-beta.25' "$T/plan"; }
t_conflicts(){
    must_fail sh "$SCRIPT" plan --latest --offline
    must_fail sh "$SCRIPT" plan --latest --lock-sha256 abc
    must_fail sh "$SCRIPT" plan --offline --refresh-checksums
    must_fail sh "$SCRIPT" plan --tailscale-tag stock-99
}
t_prepare(){ sh "$SCRIPT" prepare --output "$T/bundle" > "$T/prepared";test -f "$T/bundle/BUNDLE.sha256"; }
t_offline_install(){
    before=$(count_requests)
    : > "$T/bundle/unrelated"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/node" --persistence none --no-login
    test ! -e "$T/node/releases/$(cat "$T/node/active")/unrelated"
    rm "$T/bundle/unrelated"
    [ "$(count_requests)" = "$before" ]
    test -f "$T/node/state/tailscaled.state"
}
t_repeat(){
    cp "$T/node/run/supervisor" "$T/old-supervisor"
    cp "$T/node/active" "$T/old-active"
    cp "$T/node/config.sh" "$T/old-config"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/node" --persistence none --no-login
    cmp "$T/node/run/supervisor" "$T/old-supervisor"
    cmp "$T/node/active" "$T/old-active"
    cmp "$T/node/config.sh" "$T/old-config"
    [ "$(cat "$T/node/state/tailscaled.state")" = persistent-mock-identity ]
}
t_pending(){
    MOCK_PENDING=1;export MOCK_PENDING
    rc=0;sh "$SCRIPT" up --prefix "$T/node" > "$T/auth" || rc=$?
    [ "$rc" = 2 ];grep -q https://login.invalid/mock "$T/auth"
}
t_login(){ sh "$SCRIPT" up --prefix "$T/node";sh "$SCRIPT" status --prefix "$T/node" | grep -q backend=Running; }
t_running_set(){ sh "$SCRIPT" up --prefix "$T/node";grep -q -- '--advertise-tags=tag:cloud-agents' "$T/node/run/preferences";! grep -q -- '--reset' "$T/node/run/preferences"; }
t_checksum_tamper(){
    cp -R "$T/bundle" "$T/corrupt"
    printf 'corrupt\n' >> "$T/corrupt/podnet/podnet-x86_64-unknown-linux-musl"
    must_fail sh "$SCRIPT" --bundle "$T/corrupt" --offline --prefix "$T/corrupt-node" --no-login
    test ! -f "$T/corrupt-node/active"
}
t_lock_pin(){
    pin=$(hash "$T/bundle/BUNDLE.sha256")
    sh "$SCRIPT" --bundle "$T/bundle" --offline --lock-sha256 "$pin" --prefix "$T/node" --persistence none --no-login
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --lock-sha256 0000000000000000000000000000000000000000000000000000000000000000 --prefix "$T/node" --no-login
}
t_symlink(){
    cp -R "$T/bundle" "$T/symlink-bundle"
    rm "$T/symlink-bundle/podnet/podnet-x86_64-unknown-linux-musl"
    ln -s "$T/bundle/podnet/podnet-x86_64-unknown-linux-musl" "$T/symlink-bundle/podnet/podnet-x86_64-unknown-linux-musl"
    must_fail sh "$SCRIPT" --bundle "$T/symlink-bundle" --offline --prefix "$T/node" --no-login
}
t_inventory(){
    cp -R "$T/bundle" "$T/bad-inventory"
    printf '%s  ../outside\n' 0000000000000000000000000000000000000000000000000000000000000000 >> "$T/bad-inventory/BUNDLE.sha256"
    must_fail sh "$SCRIPT" --bundle "$T/bad-inventory" --offline --prefix "$T/node" --no-login
}
t_rootless_service_required(){
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/service-required" --persistence required --no-login
    test ! -f "$T/service-required/installation"
}
t_refresh_checksums(){
    before=$(count_requests)
    sh "$SCRIPT" --bundle "$T/bundle" --refresh-checksums --prefix "$T/node" --persistence none --no-login
    [ "$(count_requests)" -gt "$before" ]
    grep -q 'tailscale-ws-1.106.5.6/SHA256SUMS' "$MOCK_LOG"
    cmp "$T/node/active" "$T/old-active"
}
t_refresh_failure(){
    MOCK_DENY=1;export MOCK_DENY
    must_fail sh "$SCRIPT" --latest --prefix "$T/node" --no-login
    cmp "$T/node/active" "$T/old-active"
}
t_new_latest(){
    pkg podnet v0.4.0-beta.26 2
    pkg tailscale tailscale-ws-1.106.5.10 2
    printf '%s\n' '[{"tag_name":"v0.4.0-beta.26","draft":false,"published_at":"2026-12-11T00:00:00Z"}]' > "$MOCK_ROOT/pod-releases.json"
    sh "$SCRIPT" --latest --refresh-checksums --bundle "$T/bundle" --podnet-tag stale --tailscale-tag stale --prefix "$T/node" --persistence none --no-login
    test "$(cat "$T/node/active")" != "$(cat "$T/old-active")"
    grep -q 'podnet.*v0.4.0-beta.26' "$T/node/releases/$(cat "$T/node/active")/manifest.tsv"
}
t_relocation(){
    sh "$SCRIPT" stop --prefix "$T/node"
    cp "$T/node/state/tailscaled.state" "$T/saved-node-state"
    mv "$T/node" "$T/moved node"
    "$T/moved node/bin/cloud-agent" repair --persistence none
    "$T/moved node/bin/cloud-agent" start
    "$T/moved node/bin/cloud-agent" status | grep -q backend=Running
    cmp "$T/moved node/state/tailscaled.state" "$T/saved-node-state"
    "$T/moved node/bin/podnet" --version | grep -q mock-podnet-2
    "$T/moved node/bin/cloud-agent" env | grep -q 'moved node/run/ts.sock'
    "$T/moved node/bin/cloud-agent" stop
}
t_without_python_jq_hash_tools(){
    PATH=$T/posix
    export PATH
    test -z "$(command -v python3 || :)"
    test -z "$(command -v jq || :)"
    test -z "$(command -v sha256sum || :)"
    test -z "$(command -v openssl || :)"
    sh "$SCRIPT" prepare --output "$T/minimal-online-bundle"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/minimal" --persistence none --no-login
    "$T/minimal/bin/cloud-agent" stop
}
t_adjacent_bundle(){
    cp -R "$T/bundle" "$T/relocated payload"
    before=$(count_requests)
    sh "$T/relocated payload/install-cloud-agent.sh" --prefix "$T/adjacent-node" --persistence none --no-login
    [ "$(count_requests)" = "$before" ]
    "$T/adjacent-node/bin/cloud-agent" stop
}
t_wget_only(){
    cp -R "$T/posix" "$T/wget-tools"
    rm "$T/wget-tools/curl"
    cp "$T/tools/wget" "$T/wget-tools/wget"
    if command -v sha256sum >/dev/null 2>&1;then ln -s "$(command -v sha256sum)" "$T/wget-tools/sha256sum";fi
    PATH=$T/wget-tools;export PATH
    sh "$SCRIPT" prepare --output "$T/wget-bundle"
    test -f "$T/wget-bundle/BUNDLE.sha256"
}
t_signature_required(){
    (PATH=$T/posix; must_fail \
        sh "$SCRIPT" --bundle "$T/bundle" --offline --require-signature --prefix "$T/signature-node" --no-login)
    grep -q 'needs cosign' "$T/expected-error"
}
t_cross_arch(){ must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --arch aarch64 --prefix "$T/node" --no-login; }
t_shell_quoting(){
    prefix=$T/quote\'\ node
    HTTPS_PROXY="https://user:pa'ss@proxy.invalid/";export HTTPS_PROXY
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    (unset HTTPS_PROXY;. "$prefix/environment.sh";test "$HTTPS_PROXY" = "https://user:pa'ss@proxy.invalid/")
    "$prefix/bin/cloud-agent" stop
}
t_systemd_failure_rollback(){
    XDG_CONFIG_HOME=$T/service-config;MOCK_SYSTEMD=1;MOCK_START_FAIL=1
    export XDG_CONFIG_HOME MOCK_SYSTEMD MOCK_START_FAIL
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/unit-failure" --no-login
    test ! -f "$T/unit-failure/active"
    test ! -f "$T/unit-failure/run/operation.lock"
    test "$(find "$XDG_CONFIG_HOME" -name '*.service' -type f | wc -l | tr -d ' ')" = 0
}
t_previous_release_rollback(){
    prefix=$T/moved\ node
    "$prefix/bin/cloud-agent" start
    cp "$prefix/active" "$T/before-rollback-active"
    XDG_CONFIG_HOME=$T/rollback-config;MOCK_SYSTEMD=1;MOCK_START_FAIL=1
    export XDG_CONFIG_HOME MOCK_SYSTEMD MOCK_START_FAIL
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --no-login
    cmp "$prefix/active" "$T/before-rollback-active"
    test "$(sed -n '1p' "$prefix/installation")" = process
    test "$(find "$XDG_CONFIG_HOME" -name '*.service' -type f | wc -l | tr -d ' ')" = 0
    "$prefix/bin/cloud-agent" status | grep -q backend=Running
    "$prefix/bin/cloud-agent" stop
}
t_stale_operation_lock(){
    prefix=$T/moved\ node
    printf '99999999 0 dead-beef\n' > "$prefix/run/operation.lock"
    "$prefix/bin/cloud-agent" env > "$T/recovered-env"
    test ! -f "$prefix/run/operation.lock"
}
t_json_strict(){
    # Extract embedded helper from the self-contained script, with no source dependency.
    sed -n "/^cat > .*json.awk.*BRIDGE_JSON_AWK/,/^BRIDGE_JSON_AWK/p" "$SCRIPT" | sed '1d;$d' > "$T/json.awk"
    printf '%s\n' '{"body":"quoted \\\"tag_name\\\": fake","list":[true,null,"v1.2"]}' > "$T/json-good"
    awk -f "$T/json.awk" "$T/json-good" > "$T/json-records"
    grep -q '/list/2.*string.*v1.2' "$T/json-records"
    printf '%s\n' '{"a":[true,]}' > "$T/json-bad"
    must_fail awk -f "$T/json.awk" "$T/json-bad"
    printf '%s\n' '{} trailing' > "$T/json-bad"
    must_fail awk -f "$T/json.awk" "$T/json-bad"
}
t_separate_tmp_filesystem(){
    if [ ! -d /dev/shm ] || [ ! -w /dev/shm ];then return 0;fi
    TMPDIR=/dev/shm;export TMPDIR
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/separate-fs" --persistence none --no-login
    "$T/separate-fs/bin/cloud-agent" stop
}
t_bounded_status_process(){
    sed '/^main$/d' "$SCRIPT" > "$T/controller-functions.sh"
    set --
    . "$T/controller-functions.sh"
    rc=0
    bounded 1 sleep 15 || rc=$?
    [ "$rc" -ne 0 ]
}

t_ephemeral(){
    prefix=$T/ephemeral
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --ephemeral --no-login
    grep -q '^--state=mem:$' "$prefix/run/daemon-args"
    grep -q "EPHEMERAL='true'" "$prefix/config.sh"
    before=$(cat "$prefix/run/supervisor")
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --ephemeral --no-login
    [ "$(cat "$prefix/run/supervisor")" = "$before" ]
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --persistent-identity --no-login
    grep -q "^--state=$prefix/state/tailscaled.state$" "$prefix/run/daemon-args"
    "$prefix/bin/cloud-agent" stop
}
t_control_relay(){
    prefix=$T/controlled-relay
    unset https_proxy HTTP_PROXY http_proxy ALL_PROXY all_proxy
    HTTPS_PROXY=https://upstream.invalid:8080;export HTTPS_PROXY
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --control-relay https://relay.invalid --no-login
    [ "$(cat "$prefix/transport-run/upstream-proxy")" = https://upstream.invalid:8080 ]
    [ "$(sort -u "$prefix/run/daemon-proxies")" = http://127.0.0.1:18099 ]
    [ "$(wc -l < "$prefix/run/daemon-proxies" | tr -d ' ')" = 6 ]
    kill -TERM "$(awk '{print $1}' "$prefix/run/child")"
    count=0
    while [ "$(cat "$prefix/run/starts")" -lt 2 ];do
        count=$((count+1));[ "$count" -lt 12 ];sleep 1
    done
    [ "$(cat "$prefix/transport-run/upstream-proxy")" = https://upstream.invalid:8080 ]
    [ -z "$(cat "$prefix/transport-run/upstream-other-proxies")" ]
    "$prefix/bin/cloud-agent" stop
    test ! -e "$prefix/run/control-relay.ready"
    test -f "$prefix/transport-run/stopped"
    "$prefix/bin/cloud-agent" start
    "$prefix/bin/cloud-agent" stop
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-control-relay --no-login
    grep -q "CONTROL_RELAY=''" "$prefix/config.sh"
    "$prefix/bin/cloud-agent" stop
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/invalid-relay" --control-relay 'https://relay.invalid/"bad' --no-login
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/invalid-relay" --control-relay 'https://relay.invalid/
extra' --no-login
}

check help t_help
check sha256-known-vectors t_hash_vectors
check sha256-padding-binary-boundaries t_hash_boundaries
check latest-betas-and-unpublished-tags t_plan
check incompatible-options t_conflicts
check prepare-relocatable-bundle t_prepare
check offline-rootless-install t_offline_install
check idempotent-identity-and-supervisor t_repeat
check pending-approval-exit-code t_pending
check browser-login-flow-with-fake t_login
check running-preferences-no-reset t_running_set
check corruption-fails-before-activation t_checksum_tamper
check external-lock-pin t_lock_pin
check bundle-symlink-refusal t_symlink
check bundle-traversal-inventory-refusal t_inventory
check persistence-required-fails-clearly t_rootless_service_required
check pinned-checksum-refresh t_refresh_checksums
check no-stale-fallback-on-refresh-failure t_refresh_failure
check force-latest-overrides-pins-and-bundle t_new_latest
check relocation-and-relative-wrappers t_relocation
check adjacent-relocated-bundle-auto-offline t_adjacent_bundle
check no-python-jq-or-native-hash-tools t_without_python_jq_hash_tools
check wget-only-transport t_wget_only
check signature-requirement t_signature_required
check foreign-architecture-refused t_cross_arch
check shell-and-proxy-quoting t_shell_quoting
check systemd-activation-failure-cleanup t_systemd_failure_rollback
check existing-release-rollback-and-service-cleanup t_previous_release_rollback
check stale-operation-lock-recovery t_stale_operation_lock
check strict-json-parser t_json_strict
check separate-tmp-and-state-filesystems t_separate_tmp_filesystem
check bounded-localapi-client t_bounded_status_process
check ephemeral-option-and-idempotency t_ephemeral
check control-relay-proxy-isolation-and-cleanup t_control_relay
. "$KIT/cloud-start.sh"
. "$KIT/cloud-relay.sh"
. "$KIT/cloud-extra.sh"
. "$KIT/cloud-listeners.sh"
. "$KIT/cloud-wrappers.sh"
. "$KIT/cloud-dot.sh"
printf '\n%s passed; %s failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
