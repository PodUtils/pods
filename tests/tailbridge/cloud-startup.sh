# SPDX-License-Identifier: 0BSD
# Source this file from cloud.sh. No test uses a real daemon or login.
startup_bundle(){
    pkg tailscale "$1" "$2"
    sh "$SCRIPT" cloud prepare --tailscale-tag "$1" --output "$T/startup-$2"
}
startup_install(){
    sf_bundle=$1;shift
    PATH=${sf_path:-$PATH} sh "$SCRIPT" cloud install --prefix "$sf_node" --bundle "$sf_bundle" --offline \
        --persistence none --no-ssh --no-login "$@"
}
startup_failure(){
    sf_rc=0
    sf_path=$T/startup-tools:$T/posix
    startup_install "$1" > "$T/failure-out" 2> "$T/failure-err" || sf_rc=$?
    IFS='.' read -r sf_end _ < /proc/uptime
    test "$sf_rc" = 1
    sf_attempts=$(wc -l < "$sf_node/run/failed-attempts")
    test "$sf_attempts" -eq 1 || { printf 'expected one daemon launch, got %s\n' "$sf_attempts";return 1; }
    read -r sf_start sf_daemon sf_supervisor < "$sf_node/run/failed-attempts"
    sf_elapsed=$((sf_end-sf_start))
    test "$sf_elapsed" -lt 15 || { printf 'startup result took %s seconds after daemon exit\n' "$sf_elapsed";return 1; }
    test "$(grep -ic 'tailscaled exited' "$T/failure-err")" -eq 1
    grep -i 'tailscaled exited' "$T/failure-err" | grep -iq "$2"
    if grep -E 'private-fixture-detail|login\.invalid' "$T/failure-err" "$T/failure-out";then return 1;fi
    for sf_record in operation.lock startup-wait startup-exit;do test ! -e "$sf_node/run/$sf_record";done
    # A departed process may remain a zombie if PID 1 does not reap it.
    for sf_pid in "$sf_daemon" "$sf_supervisor";do
        if test -r "/proc/$sf_pid/stat";then
            test "$(sed 's/.*) //' "/proc/$sf_pid/stat" | cut -d' ' -f1)" = Z
        fi
    done
}

t_startup_exit_fresh(){
    sf_node=$T/fault-new
    mkdir -p "$sf_node/bin"
    printf '%s\n' 'unrelated local file' > "$sf_node/bin/owner-note"
    startup_bundle tailscale-ws-0.0.61 netlink
    startup_failure "$T/startup-netlink" "route monitor reported permission denied"
    if grep -i 'restoring previous' "$T/failure-err";then return 1;fi
    for sf_file in active installation bridge.sh bin/cloud-agent bin/tailbridge bin/tailscale bin/podnet bin/tailnet-exec run/supervisor run/child;do
        test ! -e "$sf_node/$sf_file"
    done
    grep -qx 'unrelated local file' "$sf_node/bin/owner-note"
}
t_startup_unknown(){
    sf_node=$T/unknown-node
    startup_bundle tailscale-ws-0.0.63 unknown
    mkdir -p "$sf_node/logs"
    printf '%s\n' 'netmon.New: route ip+net: netlinkrib: permission denied' > "$sf_node/logs/daemon.log"
    startup_failure "$T/startup-unknown" 'local API'
    if grep -i 'reported permission denied' "$T/failure-err";then return 1;fi
}
t_startup_warning(){
    sf_node=$T/warning-node
    startup_bundle tailscale-ws-0.0.60 warning
    mkdir -p "$sf_node/logs"
    printf '%s\n' 'netmon.New: route ip+net: netlinkrib: operation not permitted' > "$sf_node/logs/daemon.log"
    sf_path=$T/startup-tools:$T/posix
    startup_install "$T/startup-warning"
    grep -q 'falling back to polling' "$sf_node/logs/daemon.log"
    "$sf_node/bin/cloud-agent" up
    "$sf_node/bin/cloud-agent" status | grep -qx 'backend=Running'
    "$sf_node/bin/cloud-agent" stop
}
t_startup_exit_rollback(){
    sf_node=$T/fault-upgrade
    sf_path=$T/startup-tools:$T/posix
    startup_bundle tailscale-ws-0.0.62 socket
    startup_install "$T/bundle"
    "$sf_node/bin/cloud-agent" up
    mkdir "$T/before-fault"
    printf '%s\n' '# previous wrapper version' >> "$sf_node/bin/tailscale"
    sf_files='active config.sh environment.sh installation bridge.sh state/tailscaled.state bin/cloud-agent bin/tailbridge bin/tailscale bin/podnet bin/tailnet-exec'
    for sf_file in $sf_files;do
        cp "$sf_node/$sf_file" "$T/before-fault/${sf_file##*/}"
    done
    startup_failure "$T/startup-socket" "Unix socket reported permission denied"
    for sf_file in $sf_files;do
        cmp "$sf_node/$sf_file" "$T/before-fault/${sf_file##*/}"
    done
    "$sf_node/bin/cloud-agent" status | grep -qx 'backend=Running'
    "$sf_node/bin/cloud-agent" stop
}

t_startup_socket_preflight(){
    sf_node=$T/probe-node
    sf_path=$T/startup-tools:$T/posix
    startup_install "$T/bundle"
    cp "$sf_node/run/supervisor" "$T/probe-supervisor"
    cp "$sf_node/config.sh" "$T/probe-config"
    cp "$sf_node/state/tailscaled.state" "$T/probe-state"
    mkdir "$T/denied-probe"
    cat > "$T/denied-probe/python3" <<'PROBE'
#!/bin/sh
# Raise EPERM in the real probe without creating any socket.
[ -n "$MOCK_REAL_PYTHON" ] || exit 73
while [ "$#" -gt 0 ] && [ "$1" != -c ];do shift;done
[ "$#" -ge 3 ] || exit 1
shift
exec "$MOCK_REAL_PYTHON" -I -S -c '
import errno, socket, sys
class Denied:
    def __init__(self, *args): pass
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def bind(self, path): raise PermissionError(errno.EPERM, "private-fixture-detail")
socket.socket = Denied
exec(sys.argv.pop(1))
' "$@"
PROBE
    chmod 700 "$T/denied-probe/python3"
    sf_path=$T/denied-probe:$sf_path
    sf_rc=0
    startup_install "$T/bundle" --ephemeral > "$T/probe-out" 2> "$T/probe-err" || sf_rc=$?
    test "$sf_rc" = 1
    test "$(wc -l < "$T/probe-err")" -eq 1
    grep -i 'Unix socket.*permission denied' "$T/probe-err"
    test ! -s "$T/probe-out"
    test ! -e "$sf_node/run/operation.lock"
    cmp "$sf_node/run/supervisor" "$T/probe-supervisor"
    cmp "$sf_node/config.sh" "$T/probe-config"
    cmp "$sf_node/state/tailscaled.state" "$T/probe-state"
    test "$(cat "$sf_node/run/starts")" = 1
    "$sf_node/bin/cloud-agent" stop
}

# Test the native daemon path even when the host has Python.
mkdir "$T/startup-tools"
for sf_tool in sha256sum grep tail dd;do
    sf_bin=$(command -v "$sf_tool") || continue
    ln -s "$sf_bin" "$T/startup-tools/$sf_tool"
done

check fresh-fatal-daemon-exit-no-retry t_startup_exit_fresh
check unknown-exit-does-not-use-stale-errors t_startup_unknown
check warning-and-stale-log-do-not-block-startup t_startup_warning
check fatal-candidate-restores-running-release t_startup_exit_rollback
check socket-preflight-preserves-live-install t_startup_socket_preflight
