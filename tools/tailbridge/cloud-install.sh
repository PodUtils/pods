save_environment(){
    se_present=;se_value=
    if [ -f "$PREFIX/environment.sh" ] && [ "$REFRESH_ENV" -eq 0 ];then
        cp "$PREFIX/environment.sh" "$WORK/new-environment" || die 'cannot preserve environment'
    else
        : > "$WORK/new-environment"
        for se_name in HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy SSL_CERT_FILE SSL_CERT_DIR;do
            # Only fixed variable names above enter eval; values are never eval'd.
            eval 'se_value=${'"$se_name"'-}'
            eval 'se_present=${'"$se_name"'+yes}'
            if [ "$se_present" = yes ];then
                printf 'export %s=' "$se_name" >> "$WORK/new-environment"
                quote "$se_value" >> "$WORK/new-environment";printf '\n' >> "$WORK/new-environment"
            fi
        done
    fi
}
valid_loopback_listener(){
    printf '%s\n' "$1" | awk '
        NR==1 && /^(127\.0\.0\.1|localhost|\[::1\]):[0-9]+$/ {
            port=$0;sub(/^.*:/,"",port);ok=(port+0>=1&&port+0<=65535)
        }
        END{exit !(NR==1&&ok)}'
}
check_listener_config(){
    [ -z "$HTTP_PROXY_LISTEN" ] || valid_loopback_listener "$HTTP_PROXY_LISTEN" || die 'HTTP proxy listener must be loopback with a port from 1 to 65535'
    [ -z "$SOCKS5_LISTEN" ] || valid_loopback_listener "$SOCKS5_LISTEN" || die 'SOCKS5 listener must be loopback with a port from 1 to 65535'
}
load_config(){
    HOSTNAME_SAVED=;TAGS=tag:cloud-agents;SSH_ENABLED=true;ACCEPT_DNS=false;EXIT_NODE=false
    WS_REGIONS=;PREFERRED_REGION=;WS_FALLBACK=off;DERP_WS_STOCK=false
    CONTROL_RELAY=
    EPHEMERAL=false
    HTTP_PROXY_LISTEN=;SOCKS5_LISTEN=
    [ ! -f "$PREFIX/config.sh" ] || . "$PREFIX/config.sh"
}
write_config(){
    load_config
    if [ -z "$HOSTNAME_SAVED" ];then
        wc_label=$(uname -n | tr 'A-Z' 'a-z' | tr -c 'a-z0-9-' '-' | cut -c1-32)
        wc_random=$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')
        HOSTNAME_SAVED=agent-${wc_label:-session}-$wc_random
    fi
    [ -z "$OPT_HOSTNAME" ] || HOSTNAME_SAVED=$OPT_HOSTNAME
    [ -z "$OPT_TAGS" ] || TAGS=$OPT_TAGS
    [ -z "$OPT_SSH" ] || SSH_ENABLED=$OPT_SSH
    [ -z "$OPT_DNS" ] || ACCEPT_DNS=$OPT_DNS
    [ -z "$OPT_EXIT" ] || EXIT_NODE=$OPT_EXIT
    [ -z "$OPT_WS" ] || WS_REGIONS=$OPT_WS
    [ -z "$OPT_REGION" ] || PREFERRED_REGION=$OPT_REGION
    [ -z "$OPT_FALLBACK" ] || WS_FALLBACK=$OPT_FALLBACK
    [ -z "$OPT_DERP_WS_STOCK" ] || DERP_WS_STOCK=$OPT_DERP_WS_STOCK
    [ -z "$OPT_EPHEMERAL" ] || EPHEMERAL=$OPT_EPHEMERAL
    case $OPT_CONTROL_RELAY in off) CONTROL_RELAY=;; '') :;; *) CONTROL_RELAY=$OPT_CONTROL_RELAY;; esac
    case $OPT_HTTP_PROXY_LISTEN in off) HTTP_PROXY_LISTEN=;; '') :;; *) HTTP_PROXY_LISTEN=$OPT_HTTP_PROXY_LISTEN;; esac
    case $OPT_SOCKS5_LISTEN in off) SOCKS5_LISTEN=;; '') :;; *) SOCKS5_LISTEN=$OPT_SOCKS5_LISTEN;; esac
    check_listener_config
    if [ -n "$CONTROL_RELAY" ];then
        printf '%s\n' "$CONTROL_RELAY" | awk '/^https:\/\/[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?(\/[A-Za-z0-9._\/-]*)?$/{ok=1}END{exit !(ok && NR==1)}' || die 'control relay must be an HTTPS base URL with no credential, query or fragment'
    fi
    printf '%s\n' "$HOSTNAME_SAVED" | awk 'length($0)<=63&&/^[a-z0-9]([a-z0-9-]*[a-z0-9])?$/{ok=1}END{exit !ok}' || die 'hostname must be a lowercase DNS label'
    printf '%s\n' "$TAGS" | awk '/^tag:[A-Za-z0-9][A-Za-z0-9-]*(,tag:[A-Za-z0-9][A-Za-z0-9-]*)*$/{ok=1}END{exit !ok}' || die 'invalid tags'
    if [ -n "$WS_REGIONS" ];then
        printf '%s\n' "$WS_REGIONS" | awk 'BEGIN{FS=","}/^[0-9]+(,[0-9]+)*$/{ok=1;for(i=1;i<=NF;i++)if($i<900)ok=0}END{exit !ok}' || die 'WebSocket DERP regions must be private IDs >=900'
    fi
    if [ -n "$PREFERRED_REGION" ];then
        printf '%s\n' "$WS_REGIONS" | awk -F, -v v="$PREFERRED_REGION" '{for(i=1;i<=NF;i++)if($i==v&&v~/^[0-9]+$/)ok=1}END{exit !ok}' || die 'preferred region must be in the WebSocket list'
    fi
    case $WS_FALLBACK in off) :;; on|auto) [ -n "$PREFERRED_REGION" ] || die 'DERP fallback needs a private preferred region';; *) die 'invalid fallback';; esac
    case $DERP_WS_STOCK in true|false) :;; *) die 'invalid stock DERP WebSocket setting';; esac
    {
        wc_value=
        for wc_key in HOSTNAME_SAVED TAGS SSH_ENABLED ACCEPT_DNS EXIT_NODE WS_REGIONS PREFERRED_REGION WS_FALLBACK DERP_WS_STOCK CONTROL_RELAY EPHEMERAL HTTP_PROXY_LISTEN SOCKS5_LISTEN;do
            eval 'wc_value=${'"$wc_key"'}'
            printf '%s=' "$wc_key";quote "$wc_value";printf '\n'
        done
        printf 'export TS_DERP_WS_REGIONS=';quote "$WS_REGIONS";printf '\n'
        printf 'export TS_PREFER_DERP_REGION=';quote "$PREFERRED_REGION";printf '\n'
        printf 'export TS_DERP_WS_FALLBACK=';quote "$WS_FALLBACK";printf '\n'
        # A proxy that passes only WebSocket upgrades needs DERP over WebSocket in each region.
        wc_stock=;[ "$DERP_WS_STOCK" = false ] || wc_stock=true
        printf 'export TS_DEBUG_DERP_WS_CLIENT=';quote "$wc_stock";printf '\n'
    } > "$WORK/new-config"
    save_environment
}
ssh_helpers(){
    sh_account=0
    if [ -r /etc/passwd ] && awk -F: -v uid="$UID_NUM" '$3==uid{ok=1}END{exit !ok}' /etc/passwd;then sh_account=1;fi
    # A root daemon sets the groups of a session itself.
    if [ "$sh_account" -eq 1 ] && [ "$UID_NUM" = 0 ];then return;fi
    mkdir -p "$PREFIX/ssh-user-bin" || die 'cannot create SSH user helpers'
    if [ "$sh_account" -eq 1 ];then
        sh_user=$(awk -F: -v uid="$UID_NUM" '$3==uid{print $1;exit}' /etc/passwd)
    else
        sh_user=${USER:-agent$UID_NUM}
        case $sh_user in ''|*[!a-z0-9_-]*) sh_user=agent$UID_NUM;; esac
    fi
    rm -f "$PREFIX/ssh-user-bin/getent" || die 'cannot replace SSH user helpers'
    if [ "$sh_account" -eq 0 ];then
        sh_home=${HOME:-$PREFIX/home};sh_shell=${SHELL:-/bin/sh}
        case $sh_home:$sh_shell in *'
'*) die 'invalid account home/shell';; esac
        sh_entry=$sh_user:x:$UID_NUM:$GID_NUM:$sh_user:$sh_home:$sh_shell
        {
            printf '%s\n' '#!/bin/sh'
            printf 'entry=';quote "$sh_entry";printf '\nname=';quote "$sh_user";printf '\nuid=';quote "$UID_NUM";printf '\ngid=';quote "$GID_NUM";printf '\n'
            cat <<'SHGETENT'
table=${1:-};[ "$#" -eq 0 ] || shift
[ "${1:-}" != -- ] || shift
case ${1:-$name} in "$name"|"$uid"|"$gid") :;; *) exit 2;; esac
case $table in passwd) printf '%s\n' "$entry";; group) printf '%s:x:%s:\n' "$name" "$gid";; *) exit 2;; esac
SHGETENT
        } > "$PREFIX/ssh-user-bin/getent"
        chmod 700 "$PREFIX/ssh-user-bin/getent" || die 'cannot set helper permissions'
    fi
    {
        printf '%s\n' '#!/bin/sh'
        printf 'name=';quote "$sh_user";printf '\nuid=';quote "$UID_NUM";printf '\ngid=';quote "$GID_NUM";printf '\naccount=';quote "$sh_account";printf '\n'
        cat <<'SHID'
# Tailscale SSH asks `id -Gz USER` for the session groups. A rootless
# daemon cannot call setgroups, and Tailscale accepts that refusal only
# when the list equals the current groups. The account database can list
# groups that the sandbox did not give, so report the groups of this process.
if [ "${1:-}" = -Gz ] && [ "$#" -le 2 ];then
    case ${2-$name} in
        "$name"|"$uid")
            if [ -r /proc/self/status ];then
                sed -n 's/^Groups:[[:space:]]*//p' /proc/self/status | tr -s ' \t' '\n\n' | sed '/^$/d' | tr '\n' '\000'
                exit 0
            fi
            [ "$account" = 1 ] || { printf '%s\000' "$gid";exit 0; };;
    esac
fi
[ "$account" = 1 ] && [ -z "${TAILBRIDGE_ID_HELPER:-}" ] || exit 2
TAILBRIDGE_ID_HELPER=1;export TAILBRIDGE_ID_HELPER
helper_dir=$(CDPATH='' cd -P "$(dirname "$0")" && pwd) || exit 2
PATH=${PATH#"$helper_dir:"}
exec id "$@"
SHID
    } > "$PREFIX/ssh-user-bin/id"
    chmod 700 "$PREFIX/ssh-user-bin/id" || die 'cannot set helper permissions'
    if [ "$sh_account" -eq 0 ];then log "private SSH account: $sh_user (uid $UID_NUM only)";fi
}
write_wrappers(){
    mkdir -p "$PREFIX/bin" || die 'cannot create wrapper directory'
    cp "$SELF" "$PREFIX/.bridge.$$" && mv -f "$PREFIX/.bridge.$$" "$PREFIX/bridge.sh" || die 'cannot install controller'
    for ww_name in cloud-agent tailbridge tailscale podnet tailnet-exec;do
        {
            printf '%s\n' '#!/bin/sh' "$MARKER"
            cat <<'WRAPPER'
set -u
base=$(CDPATH= cd -P "$(dirname "$0")/.." && pwd) || exit 1
WRAPPER
            case $ww_name in
                cloud-agent|tailbridge)
                    printf '%s\n' 'case ${1:-} in cloud|agent) shift;; esac' \
                        'case ${1:-} in host|skill|man|version|--version|-V) exec sh "$base/bridge.sh" "$@";; esac' \
                        'exec sh "$base/bridge.sh" --prefix "$base" "$@"';;
                *)
                    printf '%s\n' 'IFS= read -r active < "$base/active" || exit 1' 'case $active in *[!0-9a-f]*|"") exit 1;; esac' '[ "${#active}" -eq 64 ] || exit 1'
                    case $ww_name in
                        tailscale)
                            cat <<'TSWRAPPER'
socket_override=0
for socket_arg do
    case $socket_arg in
        --socket|--socket=*) socket_override=1;break;;
        --) break;;
        -*) :;;
        *) break;;
    esac
done
if [ "$socket_override" -eq 1 ];then
    exec "$base/releases/$active/bin/tailscale" "$@"
fi
exec "$base/releases/$active/bin/tailscale" "--socket=$base/run/ts.sock" "$@"
TSWRAPPER
                            ;;
                        podnet) printf '%s\n' 'exec "$base/releases/$active/bin/podnet" "$@"';;
                        tailnet-exec) printf '%s\n' 'exec "$base/releases/$active/bin/podnet" pod -x "tailscale:$base/run/ts.sock" -- "$@"';;
                    esac;;
            esac
        } > "$PREFIX/bin/$ww_name" || die 'cannot write wrapper'
        chmod 700 "$PREFIX/bin/$ww_name" || die 'cannot set wrapper mode'
    done
    chmod 700 "$PREFIX/bridge.sh" || die 'cannot set controller mode'
    ssh_helpers
}
emit_env(){
    printf 'export PATH=';quote "$PREFIX/bin";printf ':"$PATH"\nexport TS_SOCKET=';quote "$PREFIX/run/ts.sock";printf '\n'
}
auth_key_copy(){
    [ -f "$AUTH_KEY_FILE" ] && [ -r "$AUTH_KEY_FILE" ] || die 'auth key file is not a readable file'
    # The key reaches Tailscale only as a private file. It never enters argv or output.
    tr -d '\r\n' < "$AUTH_KEY_FILE" > "$WORK/auth-key" || die 'cannot copy the auth key'
    [ -s "$WORK/auth-key" ] || { rm -f "$WORK/auth-key";die 'auth key file is empty'; }
}
configure_up(){
    load_config
    cu_state=$(backend)
    set -- "--hostname=$HOSTNAME_SAVED" "--advertise-tags=$TAGS" "--ssh=$SSH_ENABLED" \
        "--accept-dns=$ACCEPT_DNS" --accept-routes=false --shields-up=false "--advertise-exit-node=$EXIT_NODE"
    if [ "$cu_state" = Running ];then
        [ -z "$AUTH_KEY_FILE" ] || log 'node is already connected; the auth key was not used'
        ts set "$@" || die 'tailscale set failed'
    elif [ -n "$AUTH_KEY_FILE" ];then
        auth_key_copy
        if ts up "$@" "--auth-key=file:$WORK/auth-key" "--timeout=${AUTH_TIMEOUT}s" > "$WORK/up.out" 2>&1;then cu_rc=0;else cu_rc=$?;fi
        rm -f "$WORK/auth-key"
        cu_state=$(backend)
        if [ "$cu_state" != Running ];then
            cu_reason=$(tail -n 1 "$WORK/up.out" | sed 's/tskey-[A-Za-z0-9_-]*/<key>/g;s#https://[^ ]*#<url>#g' | cut -c1-160)
            log "auth key enrollment failed ($cu_rc): $cu_state${cu_reason:+: $cu_reason}"
            return 1
        fi
    else
        log 'Open the browser login URL below and approve the node/tag.'
        if ts up "$@" "--timeout=${AUTH_TIMEOUT}s";then cu_rc=0;else cu_rc=$?;fi
        cu_state=$(backend)
        if [ "$cu_state" != Running ];then
            jget "$WORK/status.tsv" /AuthURL 2>/dev/null || :
            log "tailnet is not connected: $cu_state"
            case $cu_state in NeedsLogin|NeedsMachineAuth|Starting) return 2;; *) return 1;; esac
        fi
        [ "$cu_rc" = 0 ] || die 'tailscale up failed; inspect its output'
    fi
    log "connected as $HOSTNAME_SAVED"
}
stage_release(){
    awk -F '\t' '$1=="arch"||$1=="podnet"||$1=="tailscale"||$1=="binary"{print}' "$PAYLOAD/manifest.tsv" > "$WORK/release-input" || die 'cannot read release identity'
    sort "$WORK/release-input" > "$WORK/release-identity" || die 'cannot sort release identity'
    NEW_ACTIVE=$(sha256 "$WORK/release-identity")
    valid_sha "$NEW_ACTIVE" || die 'cannot calculate release identity'
    NEW_RELEASE=$PREFIX/releases/$NEW_ACTIVE
    if [ ! -d "$NEW_RELEASE" ];then
        mkdir "$PREFIX/releases/.stage.$$" || die 'cannot stage installation'
        sr_stage=$PREFIX/releases/.stage.$$
        mkdir "$sr_stage/bin" "$sr_stage/podnet" "$sr_stage/tailscale" || die 'cannot stage release directories'
        # A bundle can share a directory with unrelated private files.
        cp "$PAYLOAD/BUNDLE.sha256" "$sr_stage/" || die 'cannot stage release lock'
        while read -r sr_digest sr_path;do
            cp "$PAYLOAD/$sr_path" "$sr_stage/$sr_path" || die 'cannot stage release file'
            verify "$sr_stage/$sr_path" "$sr_digest"
        done < "$WORK/lock-records"
        while read -r sr_bin sr_source sr_sha;do
            verify "$sr_stage/$sr_source" "$sr_sha"
            chmod 700 "$sr_stage/$sr_source" || die 'cannot make binary executable'
            ln "$sr_stage/$sr_source" "$sr_stage/bin/$sr_bin" || die 'cannot link staged binary'
            case $sr_bin in
                tailscale) "$sr_stage/bin/$sr_bin" version > "$WORK/version-$sr_bin" 2>&1 || die 'version check failed: tailscale (wrong CPU/noexec?)';;
                *) "$sr_stage/bin/$sr_bin" --version > "$WORK/version-$sr_bin" 2>&1 || die "version check failed: $sr_bin (wrong CPU/noexec?)";;
            esac
            [ -s "$WORK/version-$sr_bin" ] || die 'empty binary version output'
        done < "$WORK/binary-records"
        mv "$sr_stage" "$NEW_RELEASE" || die 'cannot commit staged release'
        sr_stage=
    else
        while read -r sr_bin sr_source sr_sha;do verify "$NEW_RELEASE/bin/$sr_bin" "$sr_sha";done < "$WORK/binary-records"
    fi
}
controller_files(){
    for cf_path in bridge.sh bin/cloud-agent bin/tailbridge bin/tailscale bin/podnet bin/tailnet-exec ssh-user-bin/id ssh-user-bin/getent;do
        cf_file=$PREFIX/$cf_path
        cf_backup=$WORK/old-$cf_path
        if [ "$1" = save ];then
            [ ! -L "$cf_file" ] || die 'controller symlink refused'
            [ -e "$cf_file" ] || continue
            [ -f "$cf_file" ] && cp -p "$cf_file" "$cf_backup" || die 'cannot save previous controller files'
        elif [ -f "$cf_backup" ];then
            cp -p "$cf_backup" "$cf_file" || die 'cannot restore previous controller files'
        else
            rm -f "$cf_file" || die 'cannot remove new controller files'
        fi
    done
}
rollback(){
    if [ "$HAD_INSTALL" -eq 1 ];then log 'activation failed; restoring previous managed installation'
    else log 'activation failed; removing new service and controller files';fi
    # Cleanup uses the new service record before restoring the old one.
    if [ -f "$PREFIX/installation" ];then stop_runtime failed;fi
    controller_files restore
    if [ "$HAD_INSTALL" -eq 1 ];then
        rb_old_mode=$(sed -n '1p' "$WORK/old-installation")
        [ "$SERVICE_MODE" = "$rb_old_mode" ] || remove_unit
        cp "$WORK/old-config" "$PREFIX/config.sh"
        cp "$WORK/old-environment" "$PREFIX/environment.sh"
        cp "$WORK/old-active" "$PREFIX/active"
        cp "$WORK/old-installation" "$PREFIX/installation"
        load_install
        write_unit
        if [ "$WAS_RUNNING" -eq 1 ];then start_runtime;fi
    else
        remove_unit
        rm -f "$PREFIX/active" "$PREFIX/installation" "$PREFIX/config.sh" "$PREFIX/environment.sh"
    fi
}
cleanup(){
    cl_rc=$?
    trap - 0
    if [ "${sr_stage:-}" = "$PREFIX/releases/.stage.$$" ];then rm -rf "$sr_stage";fi
    if [ "$COMMAND" = _daemon ] && [ "$cl_rc" -ne 0 ] && [ -d "$PREFIX/run" ];then
        printf '%s\n' supervisor > "$PREFIX/run/start-failure"
    fi
    if [ "$TRANSACTION" -eq 1 ];then
        TRANSACTION=0
        (rollback) || log 'rollback was incomplete; inspect the preserved installation/logs'
    fi
    if [ "$LOCKED" -eq 1 ];then
        if [ "$(cat "$PREFIX/run/operation.lock" 2>/dev/null || :)" = "$OWN_ID" ];then rm -f "$PREFIX/run/operation.lock";fi
    fi
    [ -z "$PREFIX" ] || rm -f "$PREFIX/run/claim.$$"
    [ -z "$WORK" ] || rm -rf "$WORK"
    exit "$cl_rc"
}
install_node(){
    NEW_SERVICE_MODE=$SERVICE_MODE
    if [ -f "$PREFIX/installation" ];then
        HAD_INSTALL=1;load_install
        OLD_SERVICE_MODE=$SERVICE_MODE
        daemon_running && WAS_RUNNING=1
        cp "$PREFIX/config.sh" "$WORK/old-config" && cp "$PREFIX/environment.sh" "$WORK/old-environment" \
            && cp "$PREFIX/active" "$WORK/old-active" && cp "$PREFIX/installation" "$WORK/old-installation" || die 'cannot snapshot the previous installation'
    else
        SERVICE_NAME=cloud-agent-$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n').service
    fi
    write_config
    stage_release
    in_changed=1
    if [ "$HAD_INSTALL" -eq 1 ] && [ "$ACTIVE" = "$NEW_ACTIVE" ] && [ "$OLD_SERVICE_MODE" = "$NEW_SERVICE_MODE" ] \
        && cmp -s "$PREFIX/config.sh" "$WORK/new-config" && cmp -s "$PREFIX/environment.sh" "$WORK/new-environment" \
        && cmp -s "$SELF" "$PREFIX/bridge.sh";then in_changed=0;fi
    if [ "$in_changed" -eq 1 ];then
        mkdir "$WORK/old-bin" "$WORK/old-ssh-user-bin" || die 'cannot prepare controller backup'
        for in_dir in bin ssh-user-bin;do
            [ ! -L "$PREFIX/$in_dir" ] || die 'controller directory symlink refused'
        done
        controller_files save
        if [ "$HAD_INSTALL" -eq 1 ];then
            stop_runtime
            [ "$OLD_SERVICE_MODE" = "$NEW_SERVICE_MODE" ] || remove_unit
        fi
        TRANSACTION=1
        SERVICE_MODE=$NEW_SERVICE_MODE
        printf '%s\n%s\n' "$SERVICE_MODE" "$SERVICE_NAME" > "$WORK/new-installation"
        mv "$WORK/new-installation" "$PREFIX/installation" || die 'cannot save service record'
        mv "$WORK/new-config" "$PREFIX/config.sh" && mv "$WORK/new-environment" "$PREFIX/environment.sh" || die 'cannot save settings'
        printf '%s\n' "$NEW_ACTIVE" > "$PREFIX/.active.$$"
        mv -f "$PREFIX/.active.$$" "$PREFIX/active" || die 'cannot activate release'
        write_wrappers
        write_unit
    fi
    start_runtime
    TRANSACTION=0
    log "installed $PODNET_TAG, $TAILSCALE_TAG; persistence=$SERVICE_MODE"
    case $SERVICE_MODE in
        process) log 'detached supervisor only; use the platform startup hook after session destruction/reboot';;
        systemd-user) log 'user service; survival after logout requires user lingering';;
    esac
    printf 'CLI: ';quote "$PREFIX/bin/cloud-agent";printf '\n'
    [ "$NO_LOGIN" -eq 1 ] || configure_up
}
