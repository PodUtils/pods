#!/bin/sh
# SPDX-License-Identifier: 0BSD
boot_install(){
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login "$@"
}
boot_failure(){
    boot_start=$(date +%s)
    boot_rc=0
    "$@" > "$T/boot-error" 2>&1 || boot_rc=$?
    [ "$boot_rc" -eq 1 ]
    [ "$(($(date +%s)-boot_start))" -lt 18 ]
    if grep -q private-detail "$T/boot-error";then return 1;fi
    for marker in child supervisor operation.lock start-failure control-relay.ready;do
        test ! -e "$prefix/run/$marker"
    done
}
t_boot_failure(){
    prefix=$T/boot-$1
    MOCK_BOOT=$1;export MOCK_BOOT
    boot_failure boot_install --control-relay https://relay.invalid
    grep -q "$2" "$T/boot-error"
    test -f "$prefix/transport-run/stopped"
    for file in active installation bridge.sh bin/tailbridge bin/tailscale;do
        test ! -e "$prefix/$file"
    done
    if [ "$1" = exit ];then
        if grep -q netlink "$T/boot-error";then return 1;fi
    fi
}
t_boot_retry(){
    prefix=$T/retry-$1
    MOCK_BOOT=$1;export MOCK_BOOT
    boot_install
    [ "$(cat "$prefix/run/starts")" -eq "$2" ]
    "$prefix/bin/cloud-agent" stop
}
t_boot_restore(){
    prefix=$T/restore
    boot_install
    printf '%s\n' '# previous wrapper' >> "$prefix/bin/tailscale"
    cp "$prefix/bin/tailscale" "$T/previous-wrapper"
    cp "$prefix/config.sh" "$T/previous-config"
    MOCK_BOOT=socket;export MOCK_BOOT
    boot_rc=0
    boot_install --ephemeral > "$T/boot-error" 2>&1 || boot_rc=$?
    [ "$boot_rc" = 1 ]
    grep -q 'Unix socket bind' "$T/boot-error"
    cmp "$prefix/bin/tailscale" "$T/previous-wrapper"
    cmp "$prefix/config.sh" "$T/previous-config"
    test -f "$prefix/run/mock-ready"
    "$prefix/bin/cloud-agent" stop
    MOCK_BOOT=deny
    boot_failure "$prefix/bin/cloud-agent" start
    grep -q 'route netlink' "$T/boot-error"
    MOCK_BOOT=warn
    "$prefix/bin/cloud-agent" start
    "$prefix/bin/cloud-agent" stop
}
t_boot_supervisor(){
    prefix=$T/supervisor
    boot_install
    "$prefix/bin/cloud-agent" stop
    mv "$prefix/config.sh" "$T/saved-config"
    boot_failure "$prefix/bin/cloud-agent" start
    grep -q 'supervisor exited' "$T/boot-error"
}
t_boot_systemd(){
    prefix=$T/boot-unit
    XDG_CONFIG_HOME=$T/boot-unit-config;MOCK_SYSTEMD=1;MOCK_UNIT_PREFIX=$prefix;MOCK_BOOT=deny
    export XDG_CONFIG_HOME MOCK_SYSTEMD MOCK_UNIT_PREFIX MOCK_BOOT
    boot_failure sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence required --no-login
    grep -q 'route netlink' "$T/boot-error"
    test ! -e "$prefix/installation"
    test "$(find "$XDG_CONFIG_HOME" -name '*.service' -type f | wc -l)" -eq 0
}
t_boot_hang(){
    prefix=$T/boot-hang
    # Shorten the production deadline. Keep the real TERM and KILL timers.
    sed 's/st_deadline=$(($(uptime_seconds)+30))/st_deadline=$(($(uptime_seconds)+6))/' "$SCRIPT" > "$T/short-start"
    SCRIPT=$T/short-start
    MOCK_BOOT=hang;export MOCK_BOOT
    boot_failure boot_install
    grep -q 'readiness timed out' "$T/boot-error"
}
check fatal-route-netlink-denial t_boot_failure deny 'route netlink'
check unix-socket-creation-denial t_boot_failure create 'Unix socket creation'
check polling-warning-with-other-failure t_boot_failure exit 'exited twice'
check recoverable-polling-warning t_boot_retry warn 1
check temporary-daemon-failure t_boot_retry retry 2
check socket-denial-restores-previous-install t_boot_restore
check supervisor-exit-before-readiness t_boot_supervisor
check service-daemon-denial t_boot_systemd
check stuck-daemon-and-status-client t_boot_hang
