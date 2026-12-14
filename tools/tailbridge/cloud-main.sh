main(){
    [ "$COMMAND" = hash ] || [ "$(uname -s)" = Linux ] || die 'Linux is required (podnet is Linux-only)'
    UID_NUM=$(id -u);GID_NUM=$(id -g)
    case $0 in /*) SELF=$0;; *) SELF=$PWD/$0;; esac
    [ -f "$SELF" ] || die 'run the downloaded script as a file'
    if [ "$COMMAND" = install ] && [ -z "$BUNDLE$PODNET_TAG$TAILSCALE_TAG" ] && [ "$FORCE_LATEST" -eq 0 ];then
        main_source_dir=$(CDPATH='' cd -P "$(dirname "$SELF")" && pwd) || die 'cannot locate bootstrap'
        if [ -f "$main_source_dir/BUNDLE.sha256" ];then
            BUNDLE=$main_source_dir
            [ "$REFRESH_SUMS" -ne 0 ] || OFFLINE=1
            log 'using the adjacent pinned payload bundle (use --latest to refresh versions)'
        fi
    fi
    FETCH_COUNT=0
    HASH_TOOL='awk'
    case $HASH_BACKEND in auto)
        for hb_tool in sha256sum shasum openssl;do if command -v "$hb_tool" >/dev/null 2>&1;then HASH_TOOL=$hb_tool;break;fi;done;;
        awk) :;; *) die 'invalid hash backend';; esac
    TRANSPORT=
    if command -v curl >/dev/null 2>&1;then TRANSPORT=curl
    elif command -v wget >/dev/null 2>&1;then TRANSPORT=wget;fi
    case $AUTH_TIMEOUT in ''|*[!0-9]*) die 'invalid auth timeout';; esac
    [ "$AUTH_TIMEOUT" -ge 1 ] && [ "$AUTH_TIMEOUT" -le 3600 ] || die 'auth timeout must be 1..3600'
    case $FORCE_LATEST:$OFFLINE:$REFRESH_SUMS in 1:1:*|*:1:1) die 'latest/checksum refresh requires online mode';; esac
    if [ -n "$AUTH_KEY_FILE" ];then
        case $COMMAND in install|up) :;; *) die '--auth-key-file applies only to install and up';; esac
        [ "$NO_LOGIN" -eq 0 ] || die 'choose --no-login or --auth-key-file'
    fi
    [ "$FORCE_LATEST" -ne 1 ] || [ -z "$LOCK_SHA" ] || die '--latest conflicts with an external bundle lock pin'
    [ "$REFRESH_SUMS" -ne 1 ] || [ -z "$LOCK_SHA" ] || die '--refresh-checksums conflicts with an external lock pin'
    if [ "$FORCE_LATEST" -eq 1 ];then
        PODNET_TAG=;TAILSCALE_TAG=;BUNDLE=;REFRESH_SUMS=0
        log 'forcing latest published releases and fresh checksum manifests'
    fi
    if [ -n "$BUNDLE" ] && [ -n "$PODNET_TAG$TAILSCALE_TAG" ];then
        die 'choose --bundle or explicit version tags; --latest can override both'
    fi
    ARCH=${ARCH_OPTION:-$(uname -m)}
    case $ARCH in amd64) ARCH=x86_64;; arm64) ARCH=aarch64;; i386|i586) ARCH=i686;; riscv64gc) ARCH=riscv64;; powerpc64le) ARCH=ppc64le;; esac
    case $ARCH in
        x86_64|aarch64|i686|loongarch64) RUST_ARCH=$ARCH-unknown-linux-musl;;
        armv7l) RUST_ARCH=armv7-unknown-linux-musleabihf;;armv6l) RUST_ARCH=arm-unknown-linux-musleabihf;;
        ppc64le) RUST_ARCH=powerpc64le-unknown-linux-musl;;riscv64) RUST_ARCH=riscv64gc-unknown-linux-musl;;
        *) die "unsupported architecture: $ARCH";;
    esac
    if [ -n "$ARCH_OPTION" ];then case $COMMAND in prepare|plan|hash) :;; *) [ "$ARCH" = "$(uname -m)" ] || die 'cannot install foreign binaries';; esac;fi
    main_tmp=${TMPDIR:-/tmp}/cloud-agent-$$
    main_try=0
    while ! mkdir "$main_tmp-$main_try" 2>/dev/null;do main_try=$((main_try+1));[ "$main_try" -lt 100 ] || die 'cannot create private temporary directory';done
    WORK=$main_tmp-$main_try
    trap cleanup 0
    trap 'exit 130' INT
    trap 'exit 143' TERM
    emit_helpers
    if [ "$COMMAND" = hash ];then sha256 "$OPERAND";return;fi
    if [ "$COMMAND" = prepare ] || [ "$COMMAND" = plan ];then
        if [ "$COMMAND" = plan ] && [ -n "$BUNDLE" ] && [ "$REFRESH_SUMS" -eq 0 ];then
            verify_bundle "$BUNDLE"
        else
            [ "$COMMAND" != plan ] || [ "$OFFLINE" -eq 0 ] || die 'offline plan requires --bundle DIR'
            [ "$OFFLINE" -eq 0 ] || die 'prepare requires online mode'
            [ -n "$TRANSPORT" ] || die 'curl or wget is required for downloads'
            if [ "$COMMAND" = plan ] && [ -n "$BUNDLE" ];then load_bundle_tags "$BUNDLE"
            else select_default_tags;fi
            if [ "$COMMAND" = plan ];then resolve_podnet;resolve_tailscale;fi
        fi
        if [ "$COMMAND" = plan ];then
            printf 'arch=%s\npodnet=%s\ntailscale=%s\nstate_changed=false\n' "$ARCH" "$PODNET_TAG" "$TAILSCALE_TAG"
            if [ "$FORCE_LATEST" -eq 1 ];then printf 'selection=latest\n';else printf 'selection=pinned\n';fi
        else
            [ -n "$OUTPUT" ] || die 'prepare needs --output DIR'
            [ ! -e "$OUTPUT" ] && [ ! -L "$OUTPUT" ] || die 'output already exists'
            PAYLOAD=$WORK/payload;prepare_payload
            cp -R "$PAYLOAD" "$OUTPUT" || die 'cannot copy prepared bundle'
            log "pinned relocatable bundle ready: $OUTPUT"
            printf 'BUNDLE.sha256 pin: %s\n' "$(sha256 "$OUTPUT/BUNDLE.sha256")"
        fi
        return
    fi
    # The installed controller manages its own node when no prefix is given.
    if [ -z "$PREFIX" ] && [ "${SELF##*/}" = bridge.sh ];then
        main_self_dir=$(CDPATH='' cd -P "$(dirname "$SELF")" && pwd) || main_self_dir=
        if [ -n "$main_self_dir" ] && [ -f "$main_self_dir/installation" ] && [ -f "$main_self_dir/active" ];then
            PREFIX=$main_self_dir
        fi
    fi
    if [ -z "$PREFIX" ];then
        if [ "$UID_NUM" = 0 ];then PREFIX=/opt/cloud-agent-bridge
        else PREFIX=${XDG_DATA_HOME:-$HOME/.local/share}/cloud-agent-bridge;fi
    fi
    PREFIX=$(absolute_dir "$PREFIX") || exit 1
    [ "${#PREFIX}" -lt 88 ] || die 'prefix is too long for a Unix socket'
    check_ancestors "$PREFIX"
    if [ "$COMMAND" = install ];then
        [ ! -f "$PREFIX/bridge.py" ] || die 'v1 Python installation found; stop it with its old controller and choose a new prefix or migrate its state explicitly'
        mkdir -p "$PREFIX" || die 'cannot create prefix'
    fi
    owned_dir "$PREFIX"
    chmod 700 "$PREFIX" || die 'cannot make prefix private'
    for main_dir in run state logs releases;do owned_dir "$PREFIX/$main_dir";chmod 700 "$PREFIX/$main_dir" || die 'cannot set private mode';done
    if [ "$COMMAND" = _daemon ];then load_install;supervise;return;fi
    acquire_lock
    case $COMMAND in
        install)
            if [ -n "$BUNDLE" ] && [ "$REFRESH_SUMS" -eq 1 ];then load_bundle_tags "$BUNDLE";BUNDLE=;fi
            if [ "$REFRESH_SUMS" -eq 1 ] && [ -f "$PREFIX/active" ];then
                main_pod_pin=$PODNET_TAG;main_ts_pin=$TAILSCALE_TAG
                load_install;load_bundle_tags "$PREFIX/releases/$ACTIVE"
                [ -z "$main_pod_pin" ] || PODNET_TAG=$main_pod_pin
                [ -z "$main_ts_pin" ] || TAILSCALE_TAG=$main_ts_pin
            fi
            choose_service
            if [ -n "$BUNDLE" ];then PAYLOAD=$BUNDLE
            else
                [ "$OFFLINE" -eq 0 ] || die 'offline install requires --bundle DIR'
                [ -n "$TRANSPORT" ] || die 'curl or wget is required'
                # Check before a large download. A systemd service has its own context.
                if [ "$SERVICE_MODE" = process ] && command -v python3 >/dev/null 2>&1;then
                    if tb_socket_probe "$PREFIX/run/.p.$$" bounded 3;then :;else
                        case $? in
                            73) die 'host denied a local Unix socket in the node directory';;
                            74) die 'host does not support local Unix sockets';;
                        esac
                    fi
                fi
                select_default_tags
                PAYLOAD=$WORK/payload;prepare_payload
            fi
            verify_bundle "$PAYLOAD"
            install_node;;
        start) load_install;start_runtime;;
        stop) load_install;stop_runtime;;
        up)
            load_install;write_config
            if ! cmp -s "$PREFIX/config.sh" "$WORK/new-config" || ! cmp -s "$PREFIX/environment.sh" "$WORK/new-environment";then
                stop_runtime;mv "$WORK/new-config" "$PREFIX/config.sh";mv "$WORK/new-environment" "$PREFIX/environment.sh"
            fi
            start_runtime;configure_up;;
        repair)
            load_install;stop_runtime
            if [ "$PERSIST_EXPLICIT" -eq 1 ];then
                OLD_SERVICE_MODE=$SERVICE_MODE;choose_service;NEW_SERVICE_MODE=$SERVICE_MODE;SERVICE_MODE=$OLD_SERVICE_MODE
                [ "$OLD_SERVICE_MODE" = "$NEW_SERVICE_MODE" ] || remove_unit
                SERVICE_MODE=$NEW_SERVICE_MODE
                printf '%s\n%s\n' "$SERVICE_MODE" "$SERVICE_NAME" > "$PREFIX/installation"
            fi
            write_wrappers;write_unit;start_runtime;;
        status)
            load_install;load_config
            main_state=$(backend)
            printf 'hostname=%s\npersistence=%s\nbackend=%s\n' "$HOSTNAME_SAVED" "$SERVICE_MODE" "$main_state"
            [ "$main_state" = Running ] || return 2;;
        env) load_install;emit_env;;
        uninstall)
            load_install;stop_runtime;remove_unit
            printf 'process\n%s\n' "$SERVICE_NAME" > "$PREFIX/installation"
            log "autostart removed; identity and files retained at $PREFIX";;
    esac
}
main
