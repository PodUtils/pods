#!/bin/sh
# SPDX-License-Identifier: 0BSD
# Catch host selection, credential, transport and status regressions without enrollment.
set -eu
HERE=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)
ROOT=$(CDPATH='' cd -- "$HERE/../.." && pwd)
TOOL=${TAILBRIDGE_TEST_TOOL:-${TAILBRIDGE_SCRIPT:-$ROOT/scripts/tailbridge}}
TEST=$(mktemp -d "${TMPDIR:-/tmp}/tb-host-test.XXXXXXXX")
trap 'rm -rf "$TEST"' 0
umask 077
mkdir "$TEST/bin"
export TAILBRIDGE_HOST_PREFIX=$TEST/profile
export FAKE_CAPTURE=$TEST/capture FAKE_ARGS=$TEST/args FAKE_API_CAPTURE=$TEST/api-config
export FAKE_API_JSON=$TEST/api.json FAKE_PODNET=$TEST/podnet
cat > "$TEST/bin/ssh" <<'SH'
#!/bin/sh
if [ "${1:-}" = -Q ]; then
    if [ "$2" = key ]; then printf '%s\n' ssh-ed25519
    elif [ "${FAKE_NO_PQ:-0}" = 0 ]; then printf '%s\n' mlkem768x25519-sha256; fi
    exit 0
fi
printf '%s\n' "$@" > "$FAKE_ARGS"
[ "${1:-}" != -G ] || exit 0
cat > "$FAKE_CAPTURE"
printf 'output\r\n'; printf 'error\r\n' >&2
exit "${FAKE_SSH_RC:-0}"
SH
cat > "$TEST/bin/ssh-keygen" <<'SH'
#!/bin/sh
printf '%s\n' 'ssh-ed25519 Zml4dHVyZQ=='
SH
cat > "$TEST/bin/curl" <<'SH'
#!/bin/sh
if [ "${1:-}" = --config ]; then
    cp "$2" "$FAKE_API_CAPTURE"
    out=$(sed -n 's/^output = "\(.*\)"$/\1/p' "$2")
    cp "$FAKE_API_JSON" "$out"
    printf '%s' "${FAKE_HTTP_CODE:-200}"
    exit 0
fi
exit "${FAKE_CURL_RC:-0}"
SH
cat > "$TEST/bin/podnet" <<'SH'
#!/bin/sh
printf '%s\n' "$@" > "$FAKE_PODNET"
exit 0
SH
chmod 755 "$TEST/bin/ssh" "$TEST/bin/ssh-keygen" "$TEST/bin/curl" "$TEST/bin/podnet"
export PATH=$TEST/bin:$PATH
printf '%s\n' 'ssh-ed25519 Zml4dHVyZQ==' > "$TEST/host.pub"
printf '%s\n' 'fixture-private-key' > "$TEST/key"
printf '%s\n' '{"id":"fixture","key":"fixture-auth-secret","expires":"2099-01-01T00:00:00Z"}' > "$FAKE_API_JSON"
COUNT=0
expect() {
    wanted=$1; shift
    if "$@" > "$TEST/out" 2> "$TEST/err"; then actual=0; else actual=$?; fi
    if [ "$actual" -ne "$wanted" ]; then printf 'FAIL expected %s, got %s: %s\n' "$wanted" "$actual" "$1" >&2; cat "$TEST/err" >&2; exit 1; fi
    COUNT=$((COUNT+1))
}
setup_key() {
    sh "$TOOL" host setup --target target.example.invalid --user task --transport platform --ssh-auth key --key-file "$TEST/key" --host-key-file "$TEST/host.pub" "$@"
}
expect 0 sh "$TOOL" host --help
expect 2 sh "$TOOL" host invalid-command
expect 0 sh "$TOOL" host sh --help
expect 2 sh "$TOOL" host setup
expect 2 sh "$TOOL" host setup --target 'bad target' --user task
expect 2 sh "$TOOL" host setup --target target --user task --unknown value
expect 2 setup_key --transport invalid
expect 2 setup_key --connect-proxy 'bad:0'
expect 0 setup_key
grep -q 'StrictHostKeyChecking yes' "$TAILBRIDGE_HOST_PREFIX/ssh_config"
grep -q 'KexAlgorithms mlkem' "$TAILBRIDGE_HOST_PREFIX/ssh_config"
[ "$(ls -ld "$TAILBRIDGE_HOST_PREFIX" | cut -c5-10)" = '------' ]
COUNT=$((COUNT+3))
# Pin each endpoint. Never reuse a master after a new setup.
config=$TAILBRIDGE_HOST_PREFIX/ssh_config
pins=$TAILBRIDGE_HOST_PREFIX/known_hosts
profile=$TAILBRIDGE_HOST_PREFIX/profile
grep -qx '    Port 22' "$config"
grep -qx '    IdentityAgent none' "$config"
grep -qx '    GlobalKnownHostsFile none' "$config"
grep -qx '    UpdateHostKeys no' "$config"
grep -q '^target.example.invalid ssh-ed25519 ' "$pins"
for bad_port in '' 0 01 +1 -1 3.5 65536 123456789123456789123456789 '22 extra'; do
    expect 2 setup_key --port "$bad_port"
done
expect 2 setup_key --port
BRIDGE_SSH_MUX=invalid expect 2 setup_key
expect 0 setup_key --target 2001:db8::1 --port 65535 --no-ssh-mux --connect-proxy proxy:8080 --no-pq
grep -qF 'KexAlgorithms ^mlkem' "$config"
grep -qF '[2001:db8::1]:65535 ssh-ed25519 ' "$pins"
grep -qx '    Port 65535' "$config"
grep -q 'http-connect .* %h %p' "$config"
grep -qx '    ControlMaster no' "$config"
grep -qx '    ControlPath none' "$config"
grep -qx '    ControlPersist no' "$config"
grep -qx "TBH_PORT='65535'" "$profile"
grep -qx "TBH_MUX='0'" "$profile"
chmod 644 "$profile"
expect 1 sh "$TOOL" host env
chmod 600 "$profile"
printf "%s\n" "TBH_PORT='0'" >> "$profile"
expect 1 sh "$TOOL" host env
mkdir "$TEST/probe"
cat > "$TEST/probe/python3" <<'SH'
#!/bin/sh
exit "${FAKE_PROBE_RC:-0}"
SH
chmod 755 "$TEST/probe/python3"
PATH=$TEST/probe:$PATH FAKE_PROBE_RC=1 expect 0 setup_key --ssh-mux
grep -qx '    ControlPath none' "$config"
PATH=$TEST/probe:$PATH BRIDGE_SSH_PORT=1 expect 0 setup_key --ssh-mux
grep -qx '    Port 1' "$config"
if [ "${#TAILBRIDGE_HOST_PREFIX}" -le 40 ]; then
    grep -qx '    ControlMaster auto' "$config"
    old=$(grep ' ControlPath ' "$config")
    PATH=$TEST/probe:$PATH expect 0 setup_key --port 1 --connect-proxy proxy:8080
    grep -qx '    ControlMaster auto' "$config"
    [ "$(grep ' ControlPath ' "$config")" != "$old" ]
fi
cat > "$TEST/bin/peer" <<'SH'
#!/bin/sh
printf '%s\n' '{"Peer":{"peer":{"TailscaleIPs":["2001:db8::1"],"sshHostKeys":["ssh-ed25519 Zml4dHVyZQ=="]}}}'
SH
chmod 755 "$TEST/bin/peer"
expect 0 sh "$TOOL" host setup --transport own --ssh-auth tailscale --tailscale "$TEST/bin/peer" --target 2001:db8::1 --user task --port 2200
grep -qF '[2001:db8::1]:2200 ssh-ed25519 ' "$pins"
grep -q ' nc %h %p' "$config"
printf '%s\n' '[2001:db8::1]:2200 ssh-ed25519 b2xk' > "$pins"
expect 0 sh "$TOOL" host setup --transport own --ssh-auth tailscale --tailscale "$TEST/bin/peer" --target 2001:db8::1 --user task --port 2200 --trust-on-first-use
grep -qxF '[2001:db8::1]:2200 ssh-ed25519 b2xk' "$pins"
grep -qx '    StrictHostKeyChecking yes' "$config"
expect 0 setup_key
expect 0 sh "$TOOL" host env
grep -q TAILBRIDGE_HOST_PREFIX "$TEST/out"
grep -q BRIDGE_MNT "$TEST/out"
cp "$TAILBRIDGE_HOST_PREFIX/ssh_config" "$TEST/external-config"
expect 0 env TAILBRIDGE_HOST_PREFIX="$TEST/no-profile" BRIDGE_SSH_CONFIG="$TEST/external-config" sh "$TOOL" host sh 'true'
(
    a=$TEST/first; b=$TEST/second
    export BRIDGE_ENV_FILE=$TEST/startup
    BRIDGE_MOUNT_DIR=$TEST/mount-a setup_key --prefix "$a" --no-ssh-mux
    # shellcheck disable=SC1090
    . "$a/env"
    setup_key --prefix "$b" --no-ssh-mux
    export TAILBRIDGE_HOST_PREFIX=$b
    sh "$TOOL" host env > "$TEST/switched"
    grep -qxF "export BRIDGE_SSH_CONFIG='$b/ssh_config'" "$TEST/switched"
    grep -qxF "export BRIDGE_MNT=''" "$TEST/switched"
    unset TAILBRIDGE_ENV_PREFIX
    sh "$TOOL" host sh true 2> "$TEST/switch-err"
    grep -qxF "$b/ssh_config" "$FAKE_ARGS"
    if TAILBRIDGE_HOST_PREFIX=$TEST/missing sh "$TOOL" host env 2>/dev/null; then exit 1; fi
    setup_key --prefix "$a" --no-ssh-mux
    cp "$BRIDGE_ENV_FILE" "$TEST/once"
    setup_key --prefix "$a" --no-ssh-mux
    cmp "$BRIDGE_ENV_FILE" "$TEST/once"
    # shellcheck disable=SC1090
    . "$BRIDGE_ENV_FILE"
    [ "$TAILBRIDGE_HOST_PREFIX" = "$a" ] && [ "$BRIDGE_SSH_CONFIG" = "$a/ssh_config" ]
) > "$TEST/switch-out"
COUNT=$((COUNT+1))
chmod 644 "$TEST/external-config"
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/no-profile" BRIDGE_SSH_CONFIG="$TEST/external-config" sh "$TOOL" host sh 'true'
expect 0 sh "$TOOL" host install-tools
mkdir -p "$TEST/stock-record/stock"
cp "$TEST/bin/ssh" "$TEST/stock-record/stock/tailscaled"
printf '1 1\n' > "$TEST/stock-record/stock.pid"
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/stock-record" sh "$TOOL" host stop-stock
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/stock-record" sh "$TOOL" host start-stock
printf '1 1 previous-boot\n' > "$TEST/stock-record/stock.pid"
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/stock-record" sh "$TOOL" host stop-stock
printf '1 0 %s\n' "$(cat /proc/sys/kernel/random/boot_id)" > "$TEST/stock-record/stock.pid"
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/stock-record" sh "$TOOL" host stop-stock
mkdir -p "$TEST/failed/stock"
printf '%s\n' '#!/bin/sh' 'sleep 1' 'exit 1' > "$TEST/failed/stock/tailscaled"
chmod 700 "$TEST/failed/stock/tailscaled"
expect 1 env TAILBRIDGE_HOST_PREFIX="$TEST/failed" sh "$TOOL" host start-stock
test ! -e "$TEST/failed/stock.pid"
grep -q 'stock daemon exited' "$TEST/err"
expect 0 sh "$TOOL" host sh 'printf fixture'
grep -q 'printf fixture' "$FAKE_CAPTURE"
expect 19 env FAKE_SSH_RC=19 sh "$TOOL" host sh 'exit 19'
expect 255 env FAKE_SSH_RC=255 sh "$TOOL" host sh 'true'
printf '%s\n' 'printf file-fixture' > "$TEST/code.sh"
expect 0 sh "$TOOL" host sh -f "$TEST/code.sh"
grep -q 'file-fixture' "$FAKE_CAPTURE"
expect 2 sh "$TOOL" host sh -f "$TEST/missing"
expect 0 sh "$TOOL" host ps 'Write-Output fixture-secret'
! grep -q 'fixture-secret' "$FAKE_ARGS"
grep -q 'FromBase64String' "$FAKE_CAPTURE"
! grep -q "$(printf '\r')" "$TEST/out"
! grep -q "$(printf '\r')" "$TEST/err"
COUNT=$((COUNT+4))
expect 23 env FAKE_SSH_RC=23 sh "$TOOL" host ps 'exit 23'
awk 'BEGIN{for(i=0;i<2500;i++)print "Write-Output fixture"}' > "$TEST/long.ps1"
expect 0 sh "$TOOL" host ps -f "$TEST/long.ps1"
[ "$(wc -c < "$FAKE_CAPTURE")" -gt 24000 ]
expect 1 env FAKE_NO_PQ=1 sh "$TOOL" host setup --target target --user task --transport platform --key-file "$TEST/key" --host-key-file "$TEST/host.pub"
expect 0 env FAKE_NO_PQ=1 sh "$TOOL" host setup --target target --user task --transport platform --key-file "$TEST/key" --host-key-file "$TEST/host.pub" --no-pq
expect 2 sh "$TOOL" host setup --target target --user task --transport platform --ssh-auth tailscale
# A configured pin and an empty trust store have different first-use behavior.
expect 0 sh "$TOOL" host setup --target target --user task --transport platform --ssh-auth tailscale --trust-on-first-use
grep -q 'StrictHostKeyChecking yes' "$config"
rm "$pins"
expect 0 sh "$TOOL" host setup --target target --user task --transport platform --ssh-auth tailscale --trust-on-first-use
grep -q 'StrictHostKeyChecking accept-new' "$TAILBRIDGE_HOST_PREFIX/ssh_config"
printf '%s\n' 'target ssh-ed25519 Zml4dHVyZQ==' > "$TAILBRIDGE_HOST_PREFIX/known_hosts"
expect 0 sh "$TOOL" host setup --target target --user task --transport platform --ssh-auth tailscale --trust-on-first-use
grep -q Zml4dHVyZQ "$TAILBRIDGE_HOST_PREFIX/known_hosts"
grep -q 'StrictHostKeyChecking yes' "$config"
COUNT=$((COUNT+3))
expect 0 sh -c '. "$1/tools/tailbridge/host-common.sh"; . "$1/tools/tailbridge/host-install.sh"; WORK=$2; TBHI_VERSION=10.6p2; tb_host_fetch() { printf "%s\n" "- SHA256 (openssh-10.6p2.tar.gz) = YWJjZA==" > "$2"; }; [ "$(tb_host_ssh_checksum)" = YWJjZA== ]' sh "$ROOT" "$TEST"
expect 0 sh -c '. "$1/tools/tailbridge/host-common.sh"; . "$1/tools/tailbridge/host-install.sh"; WORK=$2; TBHI_VERSION=10.6p1; tb_host_fetch() { case $1 in *release-10.6p1*) return 1;; esac; printf "%s\n" "- SHA256 (openssh-10.6p1.tar.gz) = YWJjZA==" > "$2"; }; [ "$(tb_host_ssh_checksum)" = YWJjZA== ]' sh "$ROOT" "$TEST"
expect 1 sh -c '. "$1/tools/tailbridge/host-common.sh"; . "$1/tools/tailbridge/host-install.sh"; WORK=$2; TBHI_VERSION=10.6p2; tb_host_fetch() { printf "%s\n" "- SHA256 (openssh-10.6p2.tar.gz) = YWJjZA==" "- SHA256 (openssh-10.6p2.tar.gz) = YWJjZA==" > "$2"; }; tb_host_ssh_checksum' sh "$ROOT" "$TEST"
mkdir "$TEST/real"
ln -s "$TEST/real" "$TEST/link"
expect 1 setup_key --prefix "$TEST/link/profile"
mkdir "$TEST/writable"; chmod 777 "$TEST/writable"
expect 1 setup_key --prefix "$TEST/writable/profile"
expect 0 sh "$TOOL" host up --best-effort --target 'bad target' --user task
expect 0 env BRIDGE_MODE=off sh "$TOOL" host up
expect 0 setup_key --transport own --socket "$TEST/private.sock" --tailscale "$TEST/bin/ssh"
expect 0 env FAKE_CURL_RC=7 sh "$TOOL" host curl http://service.example.invalid/
grep -q "tailscale:$TEST/private.sock" "$FAKE_PODNET"
expect 22 env FAKE_CURL_RC=22 sh "$TOOL" host curl http://service.example.invalid/
expect 0 sh "$TOOL" host install-ssh --source system
expect 2 sh "$TOOL" host install-ssh --source invalid
expect 0 env BRIDGE_TAILNET=platform sh "$TOOL" host install-stock
expect 2 sh "$TOOL" host http-connect bad target 22
expect 2 sh "$TOOL" host http-connect proxy:8080 target 0
expect 0 sh "$TOOL" host keys warn
expect 2 sh "$TOOL" host keys mint-key --days 91
export TS_API_KEY=tskey-api-fixture-secret
expect 0 sh "$TOOL" host keys mint-key --out "$TEST/keys/authkey"
[ "$(cat "$TEST/keys/authkey")" = fixture-auth-secret ]
! grep -q 'fixture-auth-secret\|tskey-api-fixture-secret' "$TEST/out"
[ "$(ls -l "$TEST/keys/authkey" | cut -c5-10)" = '------' ]
COUNT=$((COUNT+3))
expect 1 env FAKE_HTTP_CODE=302 sh "$TOOL" host keys status
printf '%s\n' '{"devices":[{"id":"fixture-device","nodeId":"fixture-node","tags":["tag:cloud-agents"]}]}' > "$FAKE_API_JSON"
expect 0 sh "$TOOL" host keys kill
! grep -q 'fixture-device\|fixture-node' "$TEST/out"
expect 2 sh "$TOOL" host keys kill --yes
expect 2 sh "$TOOL" host keys kill --yes --all-tagged
expect 0 sh "$TOOL" host keys kill --yes --all-tagged --tag tag:cloud-agents
printf '%s\n' fixture-node > "$TEST/device"
expect 0 sh "$TOOL" host keys kill --yes --device-file "$TEST/device"
printf '%s\n' other-node > "$TEST/device"
expect 2 sh "$TOOL" host keys kill --yes --device-file "$TEST/device"
printf '%s\n' '{"auth_key":{"expires":"2000-01-01"}}' > "$TEST/expired.json"
expect 0 sh "$TOOL" host keys --meta "$TEST/expired.json" warn
grep -q 'expired' "$TEST/out"
COUNT=$((COUNT+2))
expect 1 sh -c '. "$1/tools/tailbridge/host-install.sh"; WORK=$2; tb_host_static_elf /bin/sh' sh "$ROOT" "$TEST"
expect 137 sh -c '. "$1/tools/tailbridge/host-common.sh"; tb_host_bounded 1 sh -c '\''trap "" TERM; while :; do :; done'\' sh "$ROOT"
cat > "$TEST/fake-tool" <<'SH'
#!/bin/sh
printf '%s\n' "$@" > "$FAKE_ARGS"
SH
expect 0 sh -c '. "$1/tools/tailbridge/host-install.sh"; TBH_PREFIX=$2; BRIDGE_SESSION_ID=cse_A-b_42; PODNET_VERSION=v9; tb_host_install_node --ephemeral' "$TEST/fake-tool" "$ROOT" "$TEST/profile"
grep -q '^agent-ab42$' "$FAKE_ARGS"
grep -q '^v9$' "$FAKE_ARGS"
COUNT=$((COUNT+3))
if command -v python3 >/dev/null 2>&1; then
    python3 "$HERE/host-connect.py" "$ROOT"
    python3 "$HERE/host-stream.py" "$TOOL"
    python3 "$HERE/host-archive.py" "$ROOT"
else printf '%s\n' 'SKIP optional CONNECT and streaming tests: python3 is absent'; fi
printf 'PASS %s host checks\n' "$COUNT"
