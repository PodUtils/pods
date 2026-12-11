acquire_lock(){
    OWN_ID=$(identity $$) || die 'Linux /proc process identity is required'
    printf '%s\n' "$OWN_ID" > "$PREFIX/run/claim.$$" || die 'cannot create lock claim'
    for _al_try in 1 2 3;do
        [ ! -d "$PREFIX/run/reclaim.lock" ] || die 'lock recovery in progress; retry'
        if ln "$PREFIX/run/claim.$$" "$PREFIX/run/operation.lock" 2>/dev/null;then
            if [ -d "$PREFIX/run/reclaim.lock" ];then
                [ "$(cat "$PREFIX/run/operation.lock" 2>/dev/null || :)" != "$OWN_ID" ] || rm -f "$PREFIX/run/operation.lock"
                die 'lock recovery raced this operation; retry'
            fi
            LOCKED=1
            rm -f "$PREFIX/run/claim.$$"
            return
        fi
        [ -f "$PREFIX/run/operation.lock" ] && [ ! -L "$PREFIX/run/operation.lock" ] || die 'unsafe operation lock'
        al_owner=$(cat "$PREFIX/run/operation.lock")
        alive "$al_owner" && die 'another operation is running'
        mkdir "$PREFIX/run/reclaim.lock" 2>/dev/null || die 'another operation is recovering a stale lock'
        al_owner=$(cat "$PREFIX/run/operation.lock" 2>/dev/null || :)
        if ! alive "$al_owner";then rm -f "$PREFIX/run/operation.lock";fi
        rmdir "$PREFIX/run/reclaim.lock" || die 'cannot finish lock recovery'
    done
    die 'could not acquire operation lock'
}
daemon_running(){
    [ -f "$PREFIX/run/supervisor" ] || return 1
    dr_owner=$(cat "$PREFIX/run/supervisor")
    alive "$dr_owner"
}
sc(){
    if [ "$SERVICE_MODE" = systemd-user ];then systemctl --user "$@";else systemctl "$@";fi
}
choose_service(){
    case $PERSISTENCE in auto|required|none) :;; *) die 'invalid persistence mode';; esac
    SERVICE_MODE=process
    [ "$PERSISTENCE" != none ] || return 0
    if command -v systemctl >/dev/null 2>&1;then
        if [ "$UID_NUM" = 0 ];then
            if systemctl show-environment >/dev/null 2>&1;then SERVICE_MODE=systemd-system;fi
        else
            if systemctl --user show-environment >/dev/null 2>&1;then SERVICE_MODE=systemd-user;fi
        fi
    fi
    [ "$PERSISTENCE" != required ] || [ "$SERVICE_MODE" != process ] || die 'no usable systemd manager; persistence required'
}
load_install(){
    [ -f "$PREFIX/installation" ] && [ -f "$PREFIX/active" ] || die 'not an initialized v2 installation'
    ACTIVE=$(cat "$PREFIX/active")
    valid_sha "$ACTIVE" || die 'invalid active-release pointer'
    SERVICE_MODE=$(sed -n '1p' "$PREFIX/installation")
    SERVICE_NAME=$(sed -n '2p' "$PREFIX/installation")
    case $SERVICE_MODE in process|systemd-user|systemd-system) :;; *) die 'invalid service record';; esac
    case $SERVICE_NAME in cloud-agent-*.service) :;; *) die 'invalid unit name';; esac
    case $SERVICE_NAME in *[!a-z0-9.-]*) die 'unsafe unit name';; esac
}
unit_location(){
    case $SERVICE_MODE in
        systemd-user) UNIT_PATH=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$SERVICE_NAME;;
        systemd-system) UNIT_PATH=/etc/systemd/system/$SERVICE_NAME;;
        *) UNIT_PATH=;;
    esac
}
sdquote(){ printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g;s/"/\\"/g;s/%/%%/g;s/\$/$$/g')"; }
write_unit(){
    [ "$SERVICE_MODE" != process ] || return 0
    unit_location
    [ ! -L "$UNIT_PATH" ] || die 'unit symlink refused'
    if [ -f "$UNIT_PATH" ];then
        sed -n '1p' "$UNIT_PATH" | awk -v m="$MARKER" '$0==m{ok=1}END{exit !ok}' || die 'unmanaged unit refused'
    fi
    mkdir -p "$(dirname "$UNIT_PATH")" || die 'cannot create unit directory'
    {
        printf '%s\n' "$MARKER" '[Unit]' 'Description=Cloud agent private tailnet bridge' 'After=network-online.target' 'Wants=network-online.target' '' '[Service]' 'Type=simple'
        printf 'ExecStart=/bin/sh ';sdquote "$PREFIX/bridge.sh";printf ' --prefix ';sdquote "$PREFIX";printf ' _daemon\n'
        printf '%s\n' 'Restart=on-failure' 'RestartSec=3' 'TimeoutStopSec=20' 'KillMode=control-group' 'UMask=0077' '' '[Install]'
        if [ "$SERVICE_MODE" = systemd-user ];then printf '%s\n' 'WantedBy=default.target';else printf '%s\n' 'WantedBy=multi-user.target';fi
    } > "$WORK/unit"
    cp "$WORK/unit" "$UNIT_PATH" || die 'cannot write unit'
    chmod 644 "$UNIT_PATH" || die 'cannot set unit mode'
    sc daemon-reload >/dev/null || die 'systemd daemon-reload failed'
    sc enable "$SERVICE_NAME" >/dev/null || die 'could not enable unit'
}
remove_unit(){
    [ "$SERVICE_MODE" != process ] || return 0
    unit_location
    [ ! -L "$UNIT_PATH" ] || die 'unit symlink refused'
    if [ -f "$UNIT_PATH" ];then
        [ "$(sed -n '1p' "$UNIT_PATH")" = "$MARKER" ] || die 'unmanaged unit refused'
        sc disable --now "$SERVICE_NAME" >/dev/null || die 'could not disable unit'
        rm -f "$UNIT_PATH" || die 'could not remove unit'
        sc daemon-reload >/dev/null || die 'systemd daemon-reload failed'
    fi
}
stop_runtime(){
    case $SERVICE_MODE in systemd-*) sc stop "$SERVICE_NAME" >/dev/null || die 'could not stop managed unit';; esac
    if daemon_running;then
        sr_id=$dr_owner
        set -- $sr_id
        kill -TERM "$1" 2>/dev/null || :
        sr_count=0
        while alive "$sr_id";do
            sr_count=$((sr_count+1));[ "$sr_count" -lt 20 ] || die 'supervisor did not stop; no duplicate started'
            sleep 1
        done
    fi
    stop_orphan
    stop_control_relay
}
stop_control_relay(){
    [ -f "$PREFIX/run/control-relay.ready" ] || return 0
    cr_active=$(cat "$PREFIX/active")
    if valid_sha "$cr_active";then
        PODNET_STATE_DIR="$PREFIX/transport-state" PODNET_RUN_DIR="$PREFIX/transport-run" \
            "$PREFIX/releases/$cr_active/bin/podnet" stop bridge-control >/dev/null 2>&1 || log 'control relay was already stopped or needs registry inspection'
    fi
    rm -f "$PREFIX/run/control-relay.ready"
}
start_control_relay(){
    [ -n "$CONTROL_RELAY" ] || return 0
    stop_control_relay
    owned_dir "$PREFIX/transport-state"
    owned_dir "$PREFIX/transport-run"
    cat > "$PREFIX/transport.yaml" <<YAML
networks:
  control: "relay:$CONTROL_RELAY"
doors:
  - listen: tcp://127.0.0.1:0
    via: control
YAML
    cr_active=$(cat "$PREFIX/active")
    : > "$PREFIX/run/control-relay.ready"
    if ! PODNET_STATE_DIR="$PREFIX/transport-state" PODNET_RUN_DIR="$PREFIX/transport-run" \
        "$PREFIX/releases/$cr_active/bin/podnet" route --config "$PREFIX/transport.yaml" --detach --name bridge-control \
        > "$WORK/control-relay.json";then
        stop_control_relay;log 'could not start the selected control relay';return 1
    fi
    if ! json_parse "$WORK/control-relay.json" "$WORK/control-relay.tsv";then
        stop_control_relay;log 'control relay returned invalid readiness';return 1
    fi
    cr_listen=$(jget "$WORK/control-relay.tsv" /listen) || cr_listen=
    if ! printf '%s\n' "$cr_listen" | awk -F: '/^tcp:\/\/127\.0\.0\.1:[0-9]+$/&&$3>=1&&$3<=65535{ok=1}END{exit !ok}';then
        stop_control_relay;log 'control relay returned an unsafe listener';return 1
    fi
    cp "$WORK/control-relay.json" "$PREFIX/run/control-relay.ready" || die 'cannot save relay readiness'
    # The podnet process above retains the captured upstream proxy and CA trust.
    # Only tailscaled receives this local byte-transport proxy; set both cases.
    HTTPS_PROXY=http://${cr_listen#tcp://};HTTP_PROXY=$HTTPS_PROXY;ALL_PROXY=$HTTPS_PROXY
    https_proxy=$HTTPS_PROXY;http_proxy=$HTTPS_PROXY;all_proxy=$HTTPS_PROXY
    export HTTPS_PROXY HTTP_PROXY ALL_PROXY https_proxy http_proxy all_proxy
}
stop_orphan(){
    if [ -f "$PREFIX/run/child" ];then
        so_id=$(cat "$PREFIX/run/child")
        if alive "$so_id";then
            set -- $so_id;kill -TERM "$1" 2>/dev/null || :
            so_count=0
            while alive "$so_id";do
                so_count=$((so_count+1));[ "$so_count" -lt 20 ] || die 'orphaned daemon did not stop'
                sleep 1
            done
        fi
        rm -f "$PREFIX/run/child"
    fi
}
ts(){
    ts_active=$(cat "$PREFIX/active")
    valid_sha "$ts_active" || die 'invalid active pointer'
    "$PREFIX/releases/$ts_active/bin/tailscale" "--socket=$PREFIX/run/ts.sock" "$@"
}
backend(){
    be_active=$(cat "$PREFIX/active")
    valid_sha "$be_active" || die 'invalid active pointer'
    if bounded 5 "$PREFIX/releases/$be_active/bin/tailscale" "--socket=$PREFIX/run/ts.sock" status --json > "$WORK/status.json" 2>/dev/null;then :;fi
    if awk -f "$WORK/json.awk" "$WORK/status.json" > "$WORK/status.tsv" 2>/dev/null;then
        jget "$WORK/status.tsv" /BackendState || printf '%s\n' Unreachable
    else printf '%s\n' Unreachable;fi
}
bounded(){
    bd_limit=$1;shift
    "$@" & bd_child=$!
    bd_identity=$(identity "$bd_child" 2>/dev/null || :)
    (
        bd_timer=
        trap '[ -z "$bd_timer" ] || kill "$bd_timer" 2>/dev/null;[ -z "$bd_timer" ] || wait "$bd_timer" 2>/dev/null;exit 0' TERM INT
        sleep "$bd_limit" & bd_timer=$!;wait "$bd_timer"
        [ -n "$bd_identity" ] && alive "$bd_identity" && kill -TERM "$bd_child" 2>/dev/null || :
        sleep 2 & bd_timer=$!;wait "$bd_timer"
        [ -n "$bd_identity" ] && alive "$bd_identity" && kill -KILL "$bd_child" 2>/dev/null || :
    ) & bd_guard=$!
    if wait "$bd_child";then bd_rc=0;else bd_rc=$?;fi
    kill -TERM "$bd_guard" 2>/dev/null || :
    wait "$bd_guard" 2>/dev/null || :
    return "$bd_rc"
}
# A systemd unit can have different permissions from the installer.
# Python is optional. Only known socket errors reject process mode.
check_runtime_socket(){
    [ "$SERVICE_MODE" = process ] && command -v python3 >/dev/null 2>&1 || return 0
    if bounded 3 python3 -I -S -c '
import errno, os, socket, sys
os.chdir(sys.argv[1])
path = ".tb." + str(os.getpid())
try:
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.bind(path)
except OSError as exc:
    if exc.errno in (errno.EACCES, errno.EPERM):
        sys.exit(73)
    if exc.errno in (errno.EAFNOSUPPORT, errno.EPROTONOSUPPORT):
        sys.exit(74)
else:
    os.unlink(path)
' "$PREFIX/run" >/dev/null 2>&1;then return 0;else
        case $? in
            73) die 'native mode cannot create its local Unix socket: permission denied';;
            74) die 'native mode cannot create its local Unix socket: not supported';;
        esac
    fi
}
clear_startup_wait(){
    rm -f "$PREFIX/run/startup-wait" "$PREFIX/run/startup-exit"
}
startup_exit_reason(){
    # Read only the last 8 KiB written after this process-mode launch.
    # Do not print raw logs. They can contain credentials and private paths.
    [ "$st_log_start" -ge 0 ] && [ -f "$PREFIX/logs/daemon.log" ] || return 0
    se_size=$(wc -c < "$PREFIX/logs/daemon.log") || return 0
    se_count=$((se_size-st_log_start))
    [ "$se_count" -gt 0 ] || return 0
    [ "$se_count" -le 8192 ] || se_count=8192
    tail -c "$se_count" "$PREFIX/logs/daemon.log" 2>/dev/null | awk '
        {line=tolower($0)}
        line ~ /netmon[.]new: route ip[+]net: netlinkrib: (operation not permitted|permission denied)/ {reason="route"}
        line ~ /listen unix .*: bind: (operation not permitted|permission denied)/ {reason="unix"}
        END {print reason}'
}
start_runtime(){
    # Link to the operation identity to scope an early exit to this wait.
    clear_startup_wait
    ln "$PREFIX/run/operation.lock" "$PREFIX/run/startup-wait" || die 'cannot record daemon readiness request'
    st_was_running=0;st_log_start=-1
    daemon_running && st_was_running=1
    case $SERVICE_MODE in
        systemd-*) sc start "$SERVICE_NAME" >/dev/null || die 'could not start managed unit';;
        process)
            if ! daemon_running;then
                stop_orphan
                rm -f "$PREFIX/run/supervisor" "$PREFIX/run/child"
                if [ -f "$PREFIX/logs/daemon.log" ] && [ "$(wc -c < "$PREFIX/logs/daemon.log")" -gt 4194304 ];then
                    mv -f "$PREFIX/logs/daemon.log" "$PREFIX/logs/daemon.log.1" || die 'log rotation failed'
                fi
                st_log_start=0
                if [ -f "$PREFIX/logs/daemon.log" ];then st_log_start=$(wc -c < "$PREFIX/logs/daemon.log") || st_log_start=-1;fi
                nohup sh "$PREFIX/bridge.sh" --prefix "$PREFIX" _daemon </dev/null >> "$PREFIX/logs/daemon.log" 2>&1 &
            fi;;
    esac
    st_deadline=$(($(uptime_seconds)+30))
    while [ "$(uptime_seconds)" -lt "$st_deadline" ];do
        if [ "$(backend)" != Unreachable ];then clear_startup_wait;return 0;fi
        if [ -f "$PREFIX/run/startup-exit" ] && [ "$(cat "$PREFIX/run/startup-exit")" = "$OWN_ID" ];then
            st_reason=$(startup_exit_reason)
            if [ "$TRANSACTION" -eq 0 ] && [ "$st_was_running" -eq 0 ];then stop_runtime;fi
            case $st_reason in
                route) die 'tailscaled exited before readiness: the route monitor reported permission denied';;
                unix) die 'tailscaled exited before readiness: the local Unix socket reported permission denied';;
                *) die 'tailscaled exited before its local API was ready; check route monitor and Unix socket support in the daemon log or unit journal';;
            esac
        fi
        sleep 1
    done
    clear_startup_wait
    die 'daemon readiness failed; inspect logs/daemon.log or the unit journal'
}
supervise(){
    if [ -f "$PREFIX/run/supervisor" ];then
        daemon_running && die 'a live supervisor already owns this node'
        mkdir "$PREFIX/run/daemon-recovery" 2>/dev/null || die 'supervisor recovery in progress'
        if daemon_running;then rmdir "$PREFIX/run/daemon-recovery";die 'supervisor became live during recovery';fi
        stop_orphan
        rm -f "$PREFIX/run/supervisor"
        rmdir "$PREFIX/run/daemon-recovery" || die 'cannot finish supervisor recovery'
    fi
    sp_claim=$PREFIX/run/.supervisor-claim.$$
    identity $$ > "$sp_claim" || die 'cannot record supervisor identity'
    ln "$sp_claim" "$PREFIX/run/supervisor" 2>/dev/null || die 'supervisor lock is already held'
    rm -f "$sp_claim"
    trap 'trap "" TERM INT; [ -z "$CHILD" ] || kill -TERM "$CHILD" 2>/dev/null; [ -z "$CHILD" ] || wait "$CHILD" 2>/dev/null; stop_control_relay; rm -f "$PREFIX/run/supervisor" "$PREFIX/run/child"; exit 0' TERM INT
    trap '' HUP
    sp_delay=1
    while :;do
        [ -r "$PREFIX/config.sh" ] || die 'private node configuration is missing'
        load_config
        check_listener_config
        unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
        [ ! -f "$PREFIX/environment.sh" ] || . "$PREFIX/environment.sh"
        TS_FORCE_NOISE_443=true
        export TS_FORCE_NOISE_443
        if [ -d "$PREFIX/ssh-user-bin" ];then PATH=$PREFIX/ssh-user-bin:$PATH;export PATH;fi
        if ! start_control_relay;then
            sleep 3 & CHILD=$!;wait "$CHILD";CHILD=
            continue
        fi
        sp_active=$(cat "$PREFIX/active");valid_sha "$sp_active" || die 'invalid release pointer'
        sp_start=$(uptime_seconds)
        sp_state=$PREFIX/state/tailscaled.state
        [ "$EPHEMERAL" != true ] || sp_state=mem:
        set -- --tun=userspace-networking \
            "--socket=$PREFIX/run/ts.sock" "--state=$sp_state" \
            "--statedir=$PREFIX/state" --no-logs-no-support
        [ -z "$HTTP_PROXY_LISTEN" ] || set -- "$@" "--outbound-http-proxy-listen=$HTTP_PROXY_LISTEN"
        [ -z "$SOCKS5_LISTEN" ] || set -- "$@" "--socks5-server=$SOCKS5_LISTEN"
        "$PREFIX/releases/$sp_active/bin/tailscaled" "$@" &
        CHILD=$!;identity "$CHILD" > "$PREFIX/run/child" || :
        wait "$CHILD";sp_rc=$?;CHILD=;rm -f "$PREFIX/run/child"
        if ln "$PREFIX/run/startup-wait" "$PREFIX/run/startup-exit" 2>/dev/null;then
            # Let the waiting caller stop this candidate before another launch.
            # A dead or stalled caller must not disable supervision.
            sp_waiter=$(cat "$PREFIX/run/startup-exit" 2>/dev/null || :)
            sp_ticks=0
            while [ "$sp_ticks" -lt 10 ] && [ -n "$sp_waiter" ] && [ "$(cat "$PREFIX/run/startup-wait" 2>/dev/null || :)" = "$sp_waiter" ] && alive "$sp_waiter";do
                sleep 1 & CHILD=$!;wait "$CHILD";CHILD=;sp_ticks=$((sp_ticks+1))
            done
        fi
        log "tailscaled exited ($sp_rc); retry in ${sp_delay}s"
        sleep "$sp_delay" & CHILD=$!;wait "$CHILD";CHILD=
        if [ "$(($(uptime_seconds)-sp_start))" -gt 60 ];then sp_delay=1
        elif [ "$sp_delay" -lt 16 ];then sp_delay=$((sp_delay*2));else sp_delay=30;fi
    done
}
