# shellcheck shell=sh
# Keep transport changes local to one selected command.
tb_host_proxy_address() {
    printf '%s\n' "$1" | awk '
        /^\[[0-9A-Fa-f:]+\]:[0-9]+$/ {n=split($0,a,":");p=a[n];ok=1}
        /^[A-Za-z0-9_.-]+:[0-9]+$/ {split($0,a,":");p=a[2];ok=1}
        END {exit !(NR==1 && ok && p>=1 && p<=65535)}'
}
tb_host_connect() {
    [ "$#" -eq 3 ] || { tb_host_error 'http-connect needs proxy, host and port'; return 2; }
    tb_host_proxy_address "$1" && tb_host_safe "$2" || { tb_host_error 'invalid CONNECT destination'; return 2; }
    case $2 in -*|*@*|*%*) return 2;; esac
    case $3 in ''|*[!0-9]*) return 2;; esac
    [ "$3" -ge 1 ] && [ "$3" -le 65535 ] || return 2
    if command -v ncat >/dev/null 2>&1; then ncat --proxy "$1" --proxy-type http "$2" "$3"; return $?; fi
    if command -v nc >/dev/null 2>&1 && nc -h 2>&1 | grep -q 'proxy_protocol'; then
        nc -X connect -x "$1" "$2" "$3"; return $?
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c '
import os, select, socket, sys
def write_all(fd, data):
    while data:
        n = os.write(fd, data)
        if n == 0: raise OSError("closed output")
        data = data[n:]
try:
    proxy, host, port = sys.argv[1:]
    phost, _, pport = proxy.rpartition(":")
    if phost.startswith("[") and phost.endswith("]"): phost = phost[1:-1]
    target = ("[" + host + "]" if ":" in host else host) + ":" + port
    with socket.create_connection((phost, int(pport)), timeout=30) as sock:
        sock.sendall(("CONNECT " + target + " HTTP/1.1\r\nHost: " + target + "\r\n\r\n").encode("ascii"))
        buf = b""
        while b"\r\n\r\n" not in buf:
            chunk = sock.recv(4096)
            if not chunk: raise OSError("closed proxy")
            buf += chunk
            if len(buf) > 65536: raise OSError("long proxy response")
        head, _, rest = buf.partition(b"\r\n\r\n")
        fields = head.split(b"\r\n", 1)[0].split()
        if len(fields) < 2 or fields[1] != b"200": raise OSError("refused proxy")
        sock.settimeout(None)
        if rest: write_all(1, rest)
        stdin_open = True
        while True:
            ready, _, _ = select.select([sock] + ([0] if stdin_open else []), [], [])
            if sock in ready:
                chunk = sock.recv(65536)
                if not chunk: break
                write_all(1, chunk)
            if stdin_open and 0 in ready:
                chunk = os.read(0, 65536)
                if chunk: sock.sendall(chunk)
                else:
                    stdin_open = False
                    try: sock.shutdown(socket.SHUT_WR)
                    except OSError: pass
except (OSError, ValueError):
    print("tailbridge host: CONNECT transport failed", file=sys.stderr)
    sys.exit(1)
' "$1" "$2" "$3"
        return $?
    fi
    tb_host_error 'CONNECT needs ncat, OpenBSD nc, or optional Python 3'; return 1
}
tb_host_script() {
    tb_hs_kind=$1; shift
    case ${1:-} in -h|--help) tb_host_help; return 0;; esac
    [ "$#" -gt 0 ] || return 2
    case $1 in
        -f) [ "$#" -eq 2 ] || return 2; cat "$2" > "$WORK/code" || return 2;;
        -) [ "$#" -eq 1 ] || return 2; cat > "$WORK/code" || return 2;;
        *) printf '%s\n' "$*" > "$WORK/code";;
    esac
    [ -s "$WORK/code" ] || return 2
    if [ "$tb_hs_kind" = sh ]; then
        "$TBH_SSH" -F "$TBH_CONFIG" host 'if command -v bash >/dev/null 2>&1; then exec bash -s; else exec sh -s; fi' < "$WORK/code"
        return $?
    fi
    command -v base64 >/dev/null 2>&1 || { tb_host_error 'PowerShell transfer needs base64'; return 1; }
    { printf '%s\n' "\$ProgressPreference='SilentlyContinue'"; cat "$WORK/code"; } | base64 | tr -d '\r\n' > "$WORK/code.b64"
    tb_hs_b64=$(cat "$WORK/code.b64")
    tb_hs_iex="iex ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$tb_hs_b64')))"
    # FIFO readers keep output live and preserve the SSH status on POSIX shells.
    printf '%s\n' "$tb_hs_iex" > "$WORK/ps-command"
    mkfifo "$WORK/stdout" "$WORK/stderr" || return 1
    tb_host_filter < "$WORK/stdout" & TBH_OUT_PID=$!
    tb_host_filter < "$WORK/stderr" >&2 & TBH_ERR_PID=$!
    "$TBH_SSH" -F "$TBH_CONFIG" host '& ([Diagnostics.Process]::GetCurrentProcess().Path) -NoProfile -NonInteractive -Command -; exit $LASTEXITCODE' < "$WORK/ps-command" > "$WORK/stdout" 2> "$WORK/stderr" & TBH_SSH_PID=$!
    if wait "$TBH_SSH_PID"; then tb_hs_rc=0; else tb_hs_rc=$?; fi
    TBH_SSH_PID=
    wait "$TBH_OUT_PID" || :; TBH_OUT_PID=
    wait "$TBH_ERR_PID" || :; TBH_ERR_PID=
    return "$tb_hs_rc"
}
tb_host_filter() {
    if command -v stdbuf >/dev/null 2>&1; then exec stdbuf -o0 tr -d '\r'
    else exec tr -d '\r'; fi
}
tb_host_curl() {
    [ "$#" -gt 0 ] || return 2
    if [ "$TBH_TRANSPORT" = platform ]; then
        if [ -n "$TBH_PROXY" ]; then curl --noproxy '' --proxytunnel --proxy "http://$TBH_PROXY" "$@"
        else curl "$@"; fi
        return $?
    fi
    tb_hc_proxy=${BRIDGE_HTTP_PROXY:-http://${BRIDGE_HTTP_ADDR:-127.0.0.1:1056}}
    case $tb_hc_proxy in http://127.0.0.1:*|http://localhost:*|'http://[::1]:'*) :;; *) tb_host_error 'own-node HTTP proxy must listen on loopback'; return 2;; esac
    # A failed TCP connection has no application side effect. Other failures do not retry.
    if curl --connect-timeout 3 --noproxy '' --proxy "$tb_hc_proxy" "$@"; then return 0; else tb_hc_rc=$?; fi
    [ "$tb_hc_rc" -eq 7 ] || return "$tb_hc_rc"
    tb_hc_podnet=${TAILBRIDGE_PODNET_BIN:-podnet}
    [ ! -x "$TBH_PREFIX/node/bin/podnet" ] || tb_hc_podnet=$TBH_PREFIX/node/bin/podnet
    if command -v "$tb_hc_podnet" >/dev/null 2>&1 && [ -n "$TBH_SOCKET" ]; then
        "$tb_hc_podnet" pod -x "tailscale:$TBH_SOCKET" -- curl --noproxy '*' "$@"; return $?
    fi
    tb_host_error 'no private HTTP proxy or podnet fallback'; return 7
}
tb_host_mount_ok() {
    command -v mountpoint >/dev/null 2>&1 && tb_host_bounded 5 mountpoint -q "$TBH_MOUNT_DIR" && tb_host_bounded 5 ls "$TBH_MOUNT_DIR" >/dev/null 2>&1
}
tb_host_unmount() {
    [ -n "$TBH_MOUNT_DIR" ] || { tb_host_error 'no selected mount point'; return 2; }
    tb_host_path "$TBH_MOUNT_DIR" && tb_host_ancestors "$TBH_MOUNT_DIR" || { tb_host_error 'unsafe selected mount point'; return 2; }
    if command -v fusermount3 >/dev/null 2>&1; then tb_host_bounded 10 fusermount3 -uz "$TBH_MOUNT_DIR"
    elif command -v fusermount >/dev/null 2>&1; then tb_host_bounded 10 fusermount -uz "$TBH_MOUNT_DIR"
    else tb_host_bounded 10 umount "$TBH_MOUNT_DIR"; fi
}
tb_host_mount() {
    [ -n "$TBH_MOUNT_PATH" ] || { tb_host_error 'select --mount-path in host setup'; return 2; }
    [ -n "$TBH_MOUNT_DIR" ] || { TBH_MOUNT_DIR=$TBH_PREFIX/mount; tb_host_save || return 1; }
    tb_host_path "$TBH_MOUNT_DIR" || { tb_host_error 'unsafe mount point'; return 2; }
    command -v sshfs >/dev/null 2>&1 || { tb_host_error 'sshfs is missing; use SFTP with the private SSH config'; return 1; }
    tb_host_mount_ok && return 0
    if awk -v m="$TBH_MOUNT_DIR" '$2==m{f=1}END{exit !f}' /proc/mounts 2>/dev/null; then tb_host_unmount || return 1; fi
    mkdir -p "$TBH_MOUNT_DIR" || return 1
    tb_host_bounded 30 sshfs -F "$TBH_CONFIG" -o "ro,reconnect,BatchMode=yes,ConnectTimeout=20,ssh_command=$TBH_SSH" "host:$TBH_MOUNT_PATH" "$TBH_MOUNT_DIR" < /dev/null
}
tb_host_doctor() {
    [ "$#" -eq 0 ] || return 2
    tb_hd_failed=0
    if [ "$TBH_TRANSPORT" = own ]; then
        if tb_host_bounded 15 "$TBH_TS" "--socket=$TBH_SOCKET" status --json > "$WORK/check.json" 2>/dev/null && awk -f "$WORK/json.awk" "$WORK/check.json" > "$WORK/check.tsv"; then
            if [ "$(awk -F '\t' '$1=="/BackendState"{print $3}' "$WORK/check.tsv")" = Running ]; then printf '%s\n' 'ok node: running'
            else printf '%s\n' 'FAIL node: not connected'; tb_hd_failed=1; fi
        else printf '%s\n' 'FAIL node: cannot read private status'; tb_hd_failed=1; fi
        if tb_host_bounded 15 "$TBH_TS" "--socket=$TBH_SOCKET" ping --until-direct=false -c 1 --timeout=10s "$TBH_TARGET" > "$WORK/ping" 2>/dev/null; then
            if grep -q ' via DERP(' "$WORK/ping"; then printf '%s\n' 'ok path: DERP relay'; else printf '%s\n' 'ok path: peer reachable'; fi
        else printf '%s\n' 'FAIL path: peer not reachable'; tb_hd_failed=1; fi
    else printf '%s\n' 'skip node: platform transport'; fi
    tb_hd_start=$(date +%s)
    if tb_host_bounded 25 "$TBH_SSH" -F "$TBH_CONFIG" -o BatchMode=yes host exit < /dev/null > "$WORK/login.out" 2> "$WORK/login.err"; then
        printf 'ok ssh: login in %s seconds\n' "$(( $(date +%s) - tb_hd_start ))"
    else printf '%s\n' 'FAIL ssh: check server, account, host key and tailnet rule'; tb_hd_failed=1; fi
    if [ -f "$TBH_PREFIX/known_hosts" ] && grep -q ' ssh-mldsa' "$TBH_PREFIX/known_hosts" && [ "$TBH_TRANSPORT" = own ]; then
        tb_host_bounded 8 "$TBH_TS" "--socket=$TBH_SOCKET" nc "$TBH_TARGET" "$TBH_PORT" < /dev/null > "$WORK/banner" 2>/dev/null || :
        "$TBH_SSH" -V < /dev/null > "$WORK/client-version" 2>&1 || :
        tb_hd_server=$(sed -nE 's/.*OpenSSH_(for_Windows_)?([0-9]+\.[0-9]+).*/\2/p' "$WORK/banner" | head -n1)
        tb_hd_client=$(sed -nE 's/.*OpenSSH_(for_Windows_)?([0-9]+\.[0-9]+).*/\2/p' "$WORK/client-version" | head -n1)
        if [ -n "$tb_hd_server" ] && [ -n "$tb_hd_client" ] && [ "$tb_hd_server" != "$tb_hd_client" ]; then printf '%s\n' 'warn ssh-version: ML-DSA client and server versions differ'; fi
    fi
    if [ -n "${BRIDGE_LAN_URL:-}" ]; then
        if tb_host_curl --silent --output /dev/null --fail --max-time 10 "$BRIDGE_LAN_URL"; then printf '%s\n' 'ok lan: selected service reachable'
        else printf '%s\n' 'FAIL lan: check approved subnet route and service rule'; tb_hd_failed=1; fi
    fi
    if [ -n "$TBH_MOUNT_PATH" ] && [ "${BRIDGE_MOUNT:-1}" != 0 ]; then
        if tb_host_mount_ok; then printf '%s\n' 'ok mount: readable'; else printf '%s\n' 'warn mount: absent or stale; use host mount'; fi
    fi
    if [ -n "${TAILBRIDGE_INTERNET_CHECK_URL:-}" ]; then
        if curl --silent --output /dev/null --fail --max-time 10 "$TAILBRIDGE_INTERNET_CHECK_URL"; then printf '%s\n' 'ok internet: original application transport'
        else printf '%s\n' 'warn internet: selected endpoint unavailable'; fi
    fi
    if command -v podnet >/dev/null 2>&1; then printf '%s\n' 'info podnet: available'; else printf '%s\n' 'skip podnet: optional'; fi
    return "$tb_hd_failed"
}
