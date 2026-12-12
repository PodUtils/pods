# shellcheck shell=sh
# Pin the remote server before any script or mount operation.
tb_host_public_key() {
    awk 'NF>=2 && $1 ~ /^(ssh-|ecdsa-sha2-|sk-)/ && $2 ~ /^[A-Za-z0-9+\/=]+$/ {if (++n>1) exit 1; print $1 " " $2} END {if(n!=1) exit 1}' "$1"
}
tb_host_pq() {
    "$TBH_SSH" -Q kex 2>/dev/null | tr -d '\r' > "$WORK/kex"
    tb_hp_result=
    for tb_hp_alg in mlkem768x25519-sha256 sntrup761x25519-sha512 sntrup761x25519-sha512@openssh.com; do
        if grep -qxF "$tb_hp_alg" "$WORK/kex"; then tb_hp_result=${tb_hp_result:+$tb_hp_result,}$tb_hp_alg; fi
    done
    printf '%s' "$tb_hp_result"
}
tb_host_peer_keys() {
    "$TBH_TS" "--socket=$TBH_SOCKET" status --json > "$WORK/status.json" 2>/dev/null || return 1
    awk -f "$WORK/json.awk" "$WORK/status.json" > "$WORK/status.tsv" || return 1
    awk -F '\t' -v ip="$TBH_TARGET" '
        $1~/^\/Peer\/[^/]+\/TailscaleIPs\/[0-9]+$/ && $3==ip {split($1,a,"/");peer[a[3]]=1}
        $1~/^\/Peer\/[^/]+\/sshHostKeys\/[0-9]+$/ {split($1,a,"/");keys[a[3]]=keys[a[3]] $3 "\n"}
        END {for(p in peer)printf "%s", keys[p]}' "$WORK/status.tsv"
}
# A failed probe never repeats a remote command.
tb_socket_probe() {
    tb_sp_path=$1; shift
    "$@" python3 -I -S -c '
import errno, os, socket, sys
path = sys.argv[1]
try:
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(path)
        try:
            listener.listen(1)
            with socket.socket(socket.AF_UNIX) as client:
                client.connect(path)
        finally:
            os.unlink(path)
except OSError as exc:
    if exc.errno in (errno.EACCES, errno.EPERM):
        sys.exit(73)
    if exc.errno in (errno.EAFNOSUPPORT, errno.EPROTONOSUPPORT):
        sys.exit(74)
    sys.exit(1)
' "$tb_sp_path" </dev/null >/dev/null 2>&1
}
tb_host_mux() {
    [ "$TBH_MUX" = 1 ] || return 1
    # %C separates users and ports. A fresh name isolates each setup and its pins.
    tb_hm_base=$TBH_PREFIX/${WORK##*.}
    tb_hm_socket=$tb_hm_base.0000000000000000000000000000000000000000
    # OpenSSH also appends a dot and twelve random characters while binding.
    [ "${#tb_hm_socket}" -le 90 ] || return 1
    if command -v python3 >/dev/null 2>&1; then
        tb_socket_probe "$tb_hm_socket" || return 1
    else
        # On minimal hosts, check for the expected error from a missing socket.
        LC_ALL=C "$TBH_SSH" -O check -S "$tb_hm_socket" -F /dev/null host </dev/null >/dev/null 2>"$WORK/mux.err" || :
        grep -qF "($tb_hm_socket): No such file or directory" "$WORK/mux.err" || return 1
    fi
    printf '    ControlMaster auto\n    ControlPath %s.%%C\n    ControlPersist 10m\n' "$tb_hm_base"
}
tb_host_setup() {
    if [ "${tb_hd_command:-setup}" = up ] && [ "${BRIDGE_MODE:-on}" != on ]; then
        printf '%s\n' 'tailbridge host: disabled by BRIDGE_MODE'; return 0
    fi
    tb_host_parse "$@" || { tb_hs_rc=$?; [ "$tb_hs_rc" -eq 3 ] && return 0; return "$tb_hs_rc"; }
    tb_host_scope
    tb_host_options || return $?
    tb_host_path "$TBH_PREFIX" || { tb_host_error 'prefix must be an absolute safe path'; return 2; }
    tb_host_safe "$TBH_TARGET" && tb_host_safe "$TBH_USER" || { tb_host_error 'select a valid target and user'; return 2; }
    case $TBH_TARGET$TBH_USER in -*|*%*|*@*) tb_host_error 'invalid host or user'; return 2;; esac
    case $TBH_TRANSPORT in own|platform) :;; *) tb_host_error 'invalid transport'; return 2;; esac
    case $TBH_AUTH in key|tailscale) :;; *) tb_host_error 'invalid SSH authentication'; return 2;; esac
    case $TBH_HEALTH:$TBH_ACCEPT_ROUTES in 0:false|0:true|1:false|1:true) :;; *) tb_host_error 'invalid health or route setting'; return 2;; esac
    for tb_hs_bin in "$TBH_SSH" "$TBH_TS"; do
        tb_host_safe "$tb_hs_bin" || tb_host_path "$tb_hs_bin" || { tb_host_error 'unsafe client path'; return 2; }
        case $tb_hs_bin in -*) return 2;; esac
    done
    command -v "$TBH_SSH" >/dev/null 2>&1 || { tb_host_error 'OpenSSH client is missing; use host install-ssh'; return 1; }
    tb_host_private "$TBH_PREFIX" || return 1
    if [ "$TBH_TRANSPORT" = own ]; then
        [ -n "$TBH_SOCKET" ] || TBH_SOCKET=$TBH_PREFIX/node/run/ts.sock
        tb_host_path "$TBH_SOCKET" || { tb_host_error 'unsafe socket path'; return 2; }
        [ ! -x "$TBH_PREFIX/node/bin/tailscale" ] || TBH_TS=$TBH_PREFIX/node/bin/tailscale
        if [ ! -S "$TBH_SOCKET" ] && [ -f "$TBH_PREFIX/node/config.sh" ] && [ -x "$TBH_PREFIX/node/bin/cloud-agent" ]; then
            "$TBH_PREFIX/node/bin/cloud-agent" start > "$WORK/node-start.out" 2> "$WORK/node-start.err" || { tb_host_error 'cannot start the selected private node'; return 1; }
        fi
        command -v "$TBH_TS" >/dev/null 2>&1 || { tb_host_error 'Tailscale is missing; use cloud install first'; return 1; }
        if [ -n "$TBH_AUTHKEY" ] || [ -n "${BRIDGE_TS_AUTHKEY:-}" ]; then
            if [ -n "$TBH_AUTHKEY" ]; then cat "$TBH_AUTHKEY" > "$WORK/authkey" || return 1
            else printf '%s' "$BRIDGE_TS_AUTHKEY" > "$WORK/authkey"; fi
            case $TBH_TAG in tag:[A-Za-z0-9]* ) :;; *) tb_host_error 'invalid enrollment tag'; return 2;; esac
            tb_host_safe "$TBH_TAG" || return 2
            set -- up "--auth-key=file:$WORK/authkey" "--advertise-tags=$TBH_TAG" --accept-dns=false "--accept-routes=$TBH_ACCEPT_ROUTES" --timeout=90s
            if [ -f "$TBH_PREFIX/stock.hostname" ] && [ "$TBH_SOCKET" = "$TBH_PREFIX/stock.sock" ]; then
                tb_hs_hostname=$(cat "$TBH_PREFIX/stock.hostname")
                tb_host_safe "$tb_hs_hostname" || return 1
                set -- "$@" "--hostname=$tb_hs_hostname"
            fi
            if ! "$TBH_TS" "--socket=$TBH_SOCKET" "$@" > "$WORK/up.out" 2> "$WORK/up.err"; then
                tb_host_error 'node enrollment failed; check the private node status'; return 1
            fi
            rm -f "$WORK/authkey"
        fi
    else
        [ -z "$TBH_AUTHKEY${BRIDGE_TS_AUTHKEY:-}" ] || { tb_host_error 'platform transport does not enroll a private node'; return 2; }
        TBH_SOCKET=
    fi
    if [ -n "$TBH_PROXY" ]; then
        [ "$TBH_TRANSPORT" = platform ] || { tb_host_error 'CONNECT proxy requires platform transport'; return 2; }
        tb_host_proxy_address "$TBH_PROXY" || { tb_host_error 'invalid CONNECT proxy'; return 2; }
    fi
    tb_hs_endpoint=$TBH_TARGET
    [ "$TBH_PORT" = 22 ] || tb_hs_endpoint=[$TBH_TARGET]:$TBH_PORT
    : > "$WORK/known_hosts" || return 1
    if [ "$TBH_AUTH" = tailscale ] && [ "$TBH_TOFU" = 1 ]; then
        tb_hs_pins=$TBH_PREFIX/known_hosts
        if [ -e "$tb_hs_pins" ] || [ -L "$tb_hs_pins" ]; then
            [ -f "$tb_hs_pins" ] && [ ! -L "$tb_hs_pins" ] && cp "$tb_hs_pins" "$WORK/previous" || {
                tb_host_error 'cannot read previous host pins'; return 1
            }
        fi
    fi
    if [ -n "$TBH_HOSTKEY" ]; then
        tb_hs_hostkey=$(tb_host_public_key "$TBH_HOSTKEY") || { tb_host_error 'host key file is invalid'; return 2; }
        printf '%s %s\n' "$tb_hs_endpoint" "$tb_hs_hostkey" > "$WORK/known_hosts"
    elif [ -n "${BRIDGE_SSH_HOSTKEY:-}" ]; then
        printf '%s\n' "$BRIDGE_SSH_HOSTKEY" > "$WORK/public-key"
        tb_hs_hostkey=$(tb_host_public_key "$WORK/public-key") || { tb_host_error 'BRIDGE_SSH_HOSTKEY is invalid'; return 2; }
        printf '%s %s\n' "$tb_hs_endpoint" "$tb_hs_hostkey" > "$WORK/known_hosts"
    elif [ -f "$WORK/previous" ] && awk -v h="$tb_hs_endpoint" 'tolower($1)==tolower(h){found=1} END{exit !found}' "$WORK/previous"; then
        mv "$WORK/previous" "$WORK/known_hosts" || return 1
    elif [ "$TBH_AUTH" = tailscale ] && [ "$TBH_TRANSPORT" = own ]; then
        tb_host_peer_keys > "$WORK/peer-keys" || :
        while IFS= read -r tb_hs_k; do
            [ -z "$tb_hs_k" ] || printf '%s %s\n' "$tb_hs_endpoint" "$tb_hs_k"
        done < "$WORK/peer-keys" > "$WORK/known_hosts"
    fi
    tb_hs_strict=yes
    if [ ! -s "$WORK/known_hosts" ]; then
        [ "$TBH_AUTH" = tailscale ] && [ "$TBH_TOFU" -eq 1 ] || { tb_host_error 'supply a trusted host key or explicit first-use consent'; return 2; }
        tb_hs_strict=accept-new
        [ ! -f "$WORK/previous" ] || mv "$WORK/previous" "$WORK/known_hosts" || return 1
    fi
    tb_hs_kex=$(tb_host_pq)
    if [ "$TBH_AUTH" = key ]; then
        if [ -n "$TBH_KEY" ]; then cp "$TBH_KEY" "$WORK/ssh_key" || return 1
        elif [ -n "${BRIDGE_SSH_KEY_B64:-}" ]; then
            printf '%s' "$BRIDGE_SSH_KEY_B64" | base64 -d > "$WORK/ssh_key" 2>/dev/null || { tb_host_error 'invalid encoded SSH key'; return 2; }
        else tb_host_error 'key authentication requires a private key file'; return 2; fi
        tb_hs_keygen=$(dirname "$TBH_SSH")/ssh-keygen
        [ -x "$tb_hs_keygen" ] || tb_hs_keygen=ssh-keygen
        "$tb_hs_keygen" -y -P '' -f "$WORK/ssh_key" > "$WORK/user-key" 2>/dev/null || { tb_host_error 'private SSH key is invalid or encrypted'; return 2; }
        if [ "$TBH_PQ" -eq 1 ] && [ -z "$tb_hs_kex" ]; then tb_host_error 'SSH client has no supported post-quantum key exchange'; return 1; fi
        tb_hs_alg=$(awk 'NR==1{print $2}' "$WORK/known_hosts")
        "$TBH_SSH" -Q key 2>/dev/null | tr -d '\r' | grep -qxF "$tb_hs_alg" || { tb_host_error 'SSH client does not support the host key type'; return 1; }
    fi
    {
        printf 'Host host\n    HostName %s\n    User %s\n' "$TBH_TARGET" "$TBH_USER"
        printf '    Port %s\n    GlobalKnownHostsFile none\n    UpdateHostKeys no\n' "$TBH_PORT"
        printf '    BatchMode yes\n    IdentitiesOnly yes\n    ConnectTimeout 20\n'
        printf '    UserKnownHostsFile %s/known_hosts\n    StrictHostKeyChecking %s\n' "$TBH_PREFIX" "$tb_hs_strict"
        if [ "$TBH_AUTH" = key ]; then
            printf '    IdentityAgent none\n    IdentityFile %s/ssh_key\n    HostKeyAlgorithms %s\n' "$TBH_PREFIX" "$tb_hs_alg"
            tb_hs_user_alg=$(awk 'NR==1{print $1}' "$WORK/user-key")
            [ "$tb_hs_user_alg" = ssh-rsa ] || printf '    PubkeyAcceptedAlgorithms %s\n' "$tb_hs_user_alg"
        else printf '    PubkeyAuthentication no\n'; fi
        if [ -n "$tb_hs_kex" ]; then
            [ "$TBH_AUTH:$TBH_PQ" = key:1 ] || tb_hs_kex=^$tb_hs_kex
            printf '    KexAlgorithms %s\n' "$tb_hs_kex"
        fi
        printf '    ServerAliveInterval 30\n'
        if ! tb_host_mux; then
            TBH_MUX=0
            printf '    ControlMaster no\n    ControlPath none\n    ControlPersist no\n'
        fi
        if [ "$TBH_TRANSPORT" = own ]; then
            printf '    ProxyCommand '; tb_host_quote "$TBH_TS"; printf ' '; tb_host_quote "--socket=$TBH_SOCKET"; printf ' nc %%h %%p\n'
        elif [ -n "$TBH_PROXY" ]; then
            printf '    ProxyCommand sh '; tb_host_quote "$0"; printf ' host http-connect '; tb_host_quote "$TBH_PROXY"; printf ' %%h %%p\n'
        fi
    } > "$WORK/ssh_config"
    "$TBH_SSH" -G -F "$WORK/ssh_config" host >/dev/null 2>&1 || { tb_host_error 'SSH client rejected the generated configuration'; return 1; }
    for tb_hs_f in known_hosts ssh_config; do cp "$WORK/$tb_hs_f" "$TBH_PREFIX/$tb_hs_f.new" && mv "$TBH_PREFIX/$tb_hs_f.new" "$TBH_PREFIX/$tb_hs_f" || return 1; done
    if [ "$TBH_AUTH" = key ]; then cp "$WORK/ssh_key" "$TBH_PREFIX/ssh_key.new" && mv "$TBH_PREFIX/ssh_key.new" "$TBH_PREFIX/ssh_key" || return 1
    else rm -f "$TBH_PREFIX/ssh_key"; fi
    tb_host_save || return 1
    # shellcheck disable=SC2034
    TBH_CONFIG=$TBH_PREFIX/ssh_config
    tb_host_env > "$TBH_PREFIX/env.new" && mv "$TBH_PREFIX/env.new" "$TBH_PREFIX/env" || return 1
    for tb_hs_f in "${BRIDGE_ENV_FILE:-}" "${CLAUDE_ENV_FILE:-}"; do
        [ -n "$tb_hs_f" ] || continue
        # Keep exports together when a startup file selects A, then B, then A.
        if [ -f "$tb_hs_f" ] && tail -n "$(awk 'END{print NR}' "$TBH_PREFIX/env")" "$tb_hs_f" | cmp -s - "$TBH_PREFIX/env"; then
            continue
        fi
        { printf '\n'; cat "$TBH_PREFIX/env"; } >> "$tb_hs_f" || return 1
    done
    [ "$TBH_HEALTH" -eq 0 ] || tb_host_doctor || return 1
    if [ -n "$TBH_MOUNT_PATH" ] && [ "${BRIDGE_MOUNT:-1}" != 0 ]; then tb_host_mount || return 1; fi
    printf '%s\n' 'tailbridge host: configured the selected host'
}
