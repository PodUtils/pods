# shellcheck shell=sh disable=SC2034
# Host commands require an explicit destination and a private configuration.
tb_host_error() { tb_he_text=$(printf '%s' "$*" | LC_ALL=C tr '\000-\037\177' ' '); printf 'tailbridge host: %s\n' "$tb_he_text" >&2; return 1; }
tb_host_quote() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
tb_host_cleanup() {
    for tb_hc_child in "${TBH_SSH_PID:-}" "${TBH_OUT_PID:-}" "${TBH_ERR_PID:-}"; do
        [ -n "$tb_hc_child" ] || continue
        kill -TERM "$tb_hc_child" 2>/dev/null || :
        kill -KILL "$tb_hc_child" 2>/dev/null || :
        wait "$tb_hc_child" 2>/dev/null || :
    done
    rm -rf "$WORK"
}
tb_host_bounded() {
    tb_hb_limit=$1; shift
    for tb_hb_timeout in timeout gtimeout; do
        if command -v "$tb_hb_timeout" >/dev/null 2>&1 && "$tb_hb_timeout" --help 2>&1 | grep -q 'kill-after'; then "$tb_hb_timeout" -k 2 "$tb_hb_limit" "$@"; return $?; fi
    done
    [ -d /proc/self ] || { tb_host_error 'bounded operations need timeout or Linux proc'; return 1; }
    "$@" & tb_hb_child=$!
    tb_hb_ticks=$(tb_host_stock_identity "$tb_hb_child" 2>/dev/null || :)
    (
        tb_hb_timer=
        trap '[ -z "$tb_hb_timer" ] || kill "$tb_hb_timer" 2>/dev/null; [ -z "$tb_hb_timer" ] || wait "$tb_hb_timer" 2>/dev/null; exit 0' TERM INT
        [ -n "$tb_hb_ticks" ] && [ "$(tb_host_stock_identity "$tb_hb_child" 2>/dev/null)" = "$tb_hb_ticks" ] || exit 0
        sleep "$tb_hb_limit" & tb_hb_timer=$!; wait "$tb_hb_timer"
        [ -n "$tb_hb_ticks" ] && [ "$(tb_host_stock_identity "$tb_hb_child" 2>/dev/null)" = "$tb_hb_ticks" ] && kill -TERM "$tb_hb_child" 2>/dev/null || :
        sleep 2 & tb_hb_timer=$!; wait "$tb_hb_timer"
        [ -n "$tb_hb_ticks" ] && [ "$(tb_host_stock_identity "$tb_hb_child" 2>/dev/null)" = "$tb_hb_ticks" ] && kill -KILL "$tb_hb_child" 2>/dev/null || :
    ) & tb_hb_guard=$!
    if wait "$tb_hb_child"; then tb_hb_rc=0; else tb_hb_rc=$?; fi
    kill -TERM "$tb_hb_guard" 2>/dev/null || :
    wait "$tb_hb_guard" 2>/dev/null || :
    return "$tb_hb_rc"
}
tb_host_safe() { case $1 in ''|*[!A-Za-z0-9_.:@%+-]*) return 1;; esac; }
tb_host_path() { case $1 in /*) :;; *) return 1;; esac; case $1 in *[!A-Za-z0-9_./:@%+-]*|*/../*|*/..|*/./*|*/.) return 1;; esac; }
tb_host_ancestors() {
    tb_ha_path=$1
    set --
    while [ -n "$tb_ha_path" ] && [ "$tb_ha_path" != / ]; do
        [ ! -L "$tb_ha_path" ] || { tb_host_error 'private path has a link ancestor'; return 1; }
        [ ! -d "$tb_ha_path" ] || set -- "$@" "$tb_ha_path"
        tb_ha_path=${tb_ha_path%/*}
    done
    [ "$#" -gt 0 ] || return 0
    tb_ha_info=$(ls -ldn "$@") || return 1
    while read -r tb_ha_mode _ tb_ha_uid _; do
        case $tb_ha_mode:$tb_ha_uid in
            d????-??-?*:*|d????????[tT]*:0) :;;
            *) tb_host_error 'private path has a writable ancestor'; return 1;;
        esac
    done <<EOF
$tb_ha_info
EOF
}
tb_host_private_entry() {
    tb_hpe_info=$(ls -ldn "$1") || return 1
    read -r tb_hpe_mode _ tb_hpe_uid _ <<EOF
$tb_hpe_info
EOF
    [ "$tb_hpe_uid" = "$tb_hl_uid" ] || return 1
    case $tb_hpe_mode in "$2"???------*) :;; *) return 1;; esac
}
tb_host_port() {
    case $1 in ''|0*|*[!0-9]*|??????*) return 1;; esac
    [ "$1" -le 65535 ]
}
tb_host_options() {
    tb_host_port "$TBH_PORT" || { tb_host_error 'SSH port must be a decimal number from 1 to 65535 without leading zeros'; return 2; }
    case $TBH_MUX in 0|1) :;; *) tb_host_error 'SSH connection sharing must be 0 or 1'; return 2;; esac
}
tb_host_private() {
    tb_host_path "$1" && tb_host_ancestors "$1" || return 1
    [ ! -L "$1" ] || { tb_host_error 'private directory is a link'; return 1; }
    mkdir -p "$1" || return 1
    [ "$(ls -nd "$1" | awk '{print $3}')" = "$(id -u)" ] || { tb_host_error 'private directory has another owner'; return 1; }
    chmod 700 "$1" || return 1
}
tb_host_help() {
    cat <<'HELP'
Usage: tailbridge host COMMAND [OPTIONS]
Commands:
  install        Install the verified Linux node. Pass cloud install options.
  install-ssh    Select system SSH or build a checked static musl client.
  install-tools  Show optional tools; --install-deps installs apt prerequisites.
  install-stock Install checked stock Tailscale clients as an optional fallback.
  start-stock, stop-stock   Manage an explicitly installed stock private node.
  setup, up      Configure an explicit host. Enroll with an optional auth key.
  sh CODE|-|-f FILE   Run shell code on the configured host.
  ps CODE|-|-f FILE   Run PowerShell code on the configured Windows host.
  curl [--] URL      Send curl traffic through the selected host transport.
  doctor         Check the selected node, SSH, optional LAN URL and mount.
  mount          Mount the selected host path read-only with sshfs.
  unmount        Unmount only the configured mount point.
  env            Print exports for the selected private host profile.
  http-connect PROXY HOST PORT   Open an HTTP CONNECT tunnel.
  keys COMMAND   Manage tagged enrollment keys. Use keys --help.
Setup options:
  --target HOST --user USER      Required host and account.
  --port PORT                   SSH port, default 22.
  --no-ssh-mux                  Open a new SSH connection for each command.
  --ssh-mux                     Share SSH connections when possible (default).
  --prefix DIR                  Private host profile directory.
  --transport own|platform      Private node or platform network.
  --socket PATH --tailscale BIN  Existing private node socket and client.
  --ssh BIN                     OpenSSH client, default ssh.
  --ssh-auth key|tailscale       Key authentication or Tailscale SSH.
  --key-file FILE                Private SSH user key for key mode.
  --host-key-file FILE           Trusted public SSH host key.
  --trust-on-first-use           Explicit first-use pin for Tailscale SSH.
  --connect-proxy HOST:PORT      HTTP CONNECT proxy for platform SSH.
  --auth-key-file FILE           Enroll the private node without browser login.
  --tag TAG                      Enrollment tag, default tag:cloud-agents.
  --mount-path PATH --mount-dir DIR   Optional read-only host files.
  --health                      Check SSH after setup.
  --no-health                   Skip setup health probes.
  --accept-routes               Accept approved routes during key enrollment.
  --no-pq                       Permit classical key exchange explicitly.
Use TAILBRIDGE_HOST_PREFIX to select the same profile in later commands.
Keep credentials in private files. Omit them from logs.
Exit: 0 success; 1 failure; 2 invalid input; 7 no HTTP transport;
      255 SSH failure. sh and ps keep the remote script exit status.
HELP
}
tb_host_defaults() {
    TBH_PREFIX=${TAILBRIDGE_HOST_PREFIX:-${BRIDGE_RUN_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/tailbridge-host}}
    TBH_TARGET=${BRIDGE_HOST_IP:-}; TBH_USER=${BRIDGE_HOST_USER:-}
    TBH_TRANSPORT=${BRIDGE_TAILNET:-own}; TBH_SOCKET=${BRIDGE_SOCKET:-}
    TBH_TS=${TAILBRIDGE_TAILSCALE_BIN:-tailscale}; TBH_SSH=${BRIDGE_SSH_BIN:-${BRIDGE_SSH:-ssh}}
    TBH_AUTH=${BRIDGE_SSH_AUTH:-key}; TBH_KEY=; TBH_HOSTKEY=; TBH_TOFU=0
    TBH_CONFIG=${BRIDGE_SSH_CONFIG:-}
    TBH_EXPLICIT_SSH=0; TBH_EXPLICIT_SOCKET=0; TBH_EXPLICIT_MOUNT=0
    TBH_PORT=${BRIDGE_SSH_PORT-22}; TBH_MUX=${BRIDGE_SSH_MUX-1}
    TBH_PROXY=${BRIDGE_CONNECT_PROXY:-}; TBH_AUTHKEY=; TBH_TAG=${BRIDGE_TAG:-tag:cloud-agents}
    TBH_MOUNT_PATH=${BRIDGE_MOUNT_PATH:-}; TBH_MOUNT_DIR=${BRIDGE_MOUNT_DIR:-${BRIDGE_MNT:-}}
    TBH_HEALTH=${BRIDGE_HEALTH:-0}; TBH_PQ=1; TBH_ACCEPT_ROUTES=${BRIDGE_ACCEPT_ROUTES:-false}
}
tb_host_scope() {
    # Older env files identify their profile through the generated config path.
    tb_hsc_source=${TAILBRIDGE_ENV_PREFIX:-}
    case $TBH_CONFIG in
        */ssh_config)
            tb_hsc_dir=${TBH_CONFIG%/*}
            if [ -f "$tb_hsc_dir/profile" ] || [ -f "$tb_hsc_dir/env" ]; then
                tb_hsc_source=$tb_hsc_dir
            fi;;
    esac
    [ -n "$tb_hsc_source" ] && [ "$tb_hsc_source" != "$TBH_PREFIX" ] || return 0
    # Explicit setup arguments and independent external configs still apply.
    if [ "$TBH_CONFIG" = "$tb_hsc_source/ssh_config" ]; then
        TBH_CONFIG=
        unset BRIDGE_SSH_CONFIG
    fi
    [ "$TBH_EXPLICIT_SSH" -eq 1 ] || TBH_SSH=${BRIDGE_SSH_BIN:-ssh}
    [ "$TBH_EXPLICIT_SOCKET" -eq 1 ] || TBH_SOCKET=
    [ "$TBH_EXPLICIT_MOUNT" -eq 1 ] || TBH_MOUNT_DIR=${BRIDGE_MOUNT_DIR:-}
    unset BRIDGE_SSH BRIDGE_SOCKET BRIDGE_MNT TAILBRIDGE_ENV_PREFIX
}
tb_host_parse() {
    while [ "$#" -gt 0 ]; do
        case $1 in
            --trust-on-first-use) TBH_TOFU=1; shift; continue;;
            --health) TBH_HEALTH=1; shift; continue;;
            --no-health) TBH_HEALTH=0; shift; continue;;
            --accept-routes) TBH_ACCEPT_ROUTES=true; shift; continue;;
            --no-ssh-mux) TBH_MUX=0; shift; continue;;
            --ssh-mux) TBH_MUX=1; shift; continue;;
            --no-pq) TBH_PQ=0; shift; continue;;
            -h|--help) tb_host_help; return 3;;
        esac
        [ "$#" -ge 2 ] || { tb_host_error 'option needs a value'; return 2; }
        case $1 in
            --port) TBH_PORT=$2;;
            --prefix) TBH_PREFIX=$2;; --target) TBH_TARGET=$2;; --user) TBH_USER=$2;;
            --transport) TBH_TRANSPORT=$2;; --socket) TBH_SOCKET=$2; TBH_EXPLICIT_SOCKET=1;; --tailscale) TBH_TS=$2;;
            --ssh) TBH_SSH=$2; TBH_EXPLICIT_SSH=1;; --ssh-auth) TBH_AUTH=$2;; --key-file) TBH_KEY=$2;;
            --host-key-file) TBH_HOSTKEY=$2;; --connect-proxy) TBH_PROXY=$2;;
            --auth-key-file) TBH_AUTHKEY=$2;; --tag) TBH_TAG=$2;;
            --mount-path) TBH_MOUNT_PATH=$2;; --mount-dir) TBH_MOUNT_DIR=$2; TBH_EXPLICIT_MOUNT=1;;
            *) tb_host_error 'unknown setup option'; return 2;;
        esac
        shift 2
    done
}
tb_host_save() {
    for tb_hs_name in TARGET USER PORT MUX TRANSPORT SOCKET TS SSH AUTH PROXY MOUNT_PATH MOUNT_DIR; do
        tb_hs_value=
        eval 'tb_hs_value=$TBH_'"$tb_hs_name"
        printf 'TBH_%s=' "$tb_hs_name"; tb_host_quote "$tb_hs_value"; printf '\n'
    done > "$TBH_PREFIX/profile.new" || return 1
    mv "$TBH_PREFIX/profile.new" "$TBH_PREFIX/profile"
}
tb_host_load() {
    tb_host_scope
    tb_host_path "$TBH_PREFIX" || { tb_host_error 'profile path must be an absolute safe path'; return 2; }
    tb_host_ancestors "$TBH_PREFIX" || return 1
    tb_hl_uid=$(id -u) || return 1
    [ ! -L "$TBH_PREFIX/profile" ] || { tb_host_error 'profile is a link'; return 1; }
    if [ ! -e "$TBH_PREFIX/profile" ] && [ "${BRIDGE_MODE:-off}" = on ]; then tb_host_setup || return $?; fi
    if [ -e "$TBH_PREFIX/profile" ]; then
        tb_host_private_entry "$TBH_PREFIX" d && tb_host_private_entry "$TBH_PREFIX/profile" - || { tb_host_error 'profile must be a private file in a private directory'; return 1; }
        TBH_PORT=22; TBH_MUX=1
        . "$TBH_PREFIX/profile" || return 1
    elif [ -z "$TBH_CONFIG" ]; then tb_host_error 'no host profile; run host setup'; return 1; fi
    [ -n "$TBH_CONFIG" ] || TBH_CONFIG=$TBH_PREFIX/ssh_config
    tb_host_options || return 1
    tb_host_path "$TBH_CONFIG" || return 1
    [ "${TBH_CONFIG%/*}" = "$TBH_PREFIX" ] || tb_host_ancestors "${TBH_CONFIG%/*}" || return 1
    [ -r "$TBH_CONFIG" ] && tb_host_private_entry "$TBH_CONFIG" - || { tb_host_error 'selected SSH config must be a readable private file'; return 1; }
    [ -z "${BRIDGE_MNT:-}" ] || TBH_MOUNT_DIR=$BRIDGE_MNT
}
tb_host_env() {
    printf 'export TAILBRIDGE_HOST_PREFIX='; tb_host_quote "$TBH_PREFIX"; printf '\n'
    printf 'export TAILBRIDGE_ENV_PREFIX='; tb_host_quote "$TBH_PREFIX"; printf '\n'
    printf 'export BRIDGE_SSH_CONFIG='; tb_host_quote "${TBH_CONFIG:-$TBH_PREFIX/ssh_config}"; printf '\n'
    printf 'export BRIDGE_SSH='; tb_host_quote "$TBH_SSH"; printf '\n'
    printf 'export BRIDGE_SOCKET='; tb_host_quote "$TBH_SOCKET"; printf '\n'
    printf 'export BRIDGE_MNT='; tb_host_quote "$TBH_MOUNT_DIR"; printf '\n'
}
tailbridge_host_dispatch() {
    umask 077
    tb_host_defaults
    tb_hd_command=${1:---help}; [ "$#" -eq 0 ] || shift
    case $tb_hd_command in -h|--help|help) tb_host_help; return 0;; esac
    WORK=$(mktemp -d "${TMPDIR:-/tmp}/tailbridge-host.XXXXXXXX") || return 1
    trap 'tb_host_cleanup' EXIT
    trap 'exit 130' INT; trap 'exit 143' TERM
    emit_helpers
    case $tb_hd_command in
        setup|up)
            if [ "${1:-}" = --best-effort ]; then shift; if tb_host_setup "$@"; then :; else tb_host_error 'setup failed in best-effort mode' || :; fi; return 0; fi
            tb_host_setup "$@"; return $?;;
        install) tb_host_install_node "$@"; return $?;;
        install-ssh) tb_host_install_ssh "$@"; return $?;;
        install-tools) tb_host_install_tools "$@"; return $?;;
        install-stock) tb_host_install_stock "$@"; return $?;;
        start-stock) tb_host_start_stock "$@"; return $?;;
        stop-stock) tb_host_stop_stock "$@"; return $?;;
        keys) tb_host_keys "$@"; return $?;;
        http-connect) tb_host_connect "$@"; return $?;;
    esac
    case $tb_hd_command in sh|ps|curl|doctor|mount|unmount|env) :;; *) tb_host_error 'unknown host command'; return 2;; esac
    case ${1:-} in -h|--help) tb_host_help; return 0;; esac
    tb_host_load || return $?
    case $tb_hd_command in
        sh|ps) tb_host_script "$tb_hd_command" "$@";;
        curl) tb_host_curl "$@";; doctor) tb_host_doctor "$@";;
        mount) tb_host_mount;; unmount) tb_host_unmount;; env) tb_host_env;;
        *) tb_host_error 'unknown host command'; return 2;;
    esac
}
