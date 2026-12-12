#!/bin/sh
# SPDX-License-Identifier: 0BSD
relay_origin=https://tcp.ssh.relay.ajam.dev
t_native_relay(){
    prefix=$T/native-$1
    MOCK_CAPS='other daemon-relay-mint-v1 more'
    HTTPS_PROXY=https://upstream.invalid:8080
    unset https_proxy HTTP_PROXY http_proxy ALL_PROXY all_proxy
    export MOCK_CAPS HTTPS_PROXY
    boot_install --control-relay "$relay_origin$2"
    grep -Fxq -- '--tun=userspace-networking' "$prefix/run/daemon-args"
    grep -Fxq -- '--control-relay-auto-mint=wss://tcp.ssh.relay.ajam.dev' "$prefix/run/daemon-args"
    printf '%s\n' "$HTTPS_PROXY" '' '' '' '' '' > "$T/proxy-expected"
    cmp "$T/proxy-expected" "$prefix/run/daemon-proxies"
    test ! -e "$prefix/transport-run"
    test ! -e "$prefix/transport.yaml"
    test ! -e "$prefix/run/control-relay.ready"
    "$prefix/bin/cloud-agent" stop
    boot_install --no-control-relay
    if grep -q 'control-relay' "$prefix/run/daemon-args";then return 1;fi
    test ! -e "$prefix/transport-run"
    "$prefix/bin/cloud-agent" stop
}
t_legacy_relay(){
    prefix=$T/legacy-$1
    MOCK_CAPS=$2;MOCK_CAPS_RC=$3;export MOCK_CAPS MOCK_CAPS_RC
    boot_install --control-relay "$relay_origin$4"
    if grep -q 'control-relay' "$prefix/run/daemon-args";then return 1;fi
    test -f "$prefix/run/control-relay.ready"
    [ "$(sort -u "$prefix/run/daemon-proxies")" = http://127.0.0.1:18099 ]
    "$prefix/bin/cloud-agent" stop
}
t_permanent_relay(){
    prefix=$T/permanent-$1
    boot_install
    MOCK_CAPS=daemon-relay-mint-v1;MOCK_BOOT=$1
    export MOCK_CAPS MOCK_BOOT
    boot_failure boot_install --control-relay "$relay_origin"
    grep -q 'control relay: permanent failure' "$T/boot-error"
    # The previous files must be present. The previous service must stay down.
    grep -q "CONTROL_RELAY=''" "$prefix/config.sh"
    [ "$(cat "$prefix/run/starts")" = 2 ]
    test ! -e "$prefix/transport-run"
}
t_renewal_denied(){
    prefix=$T/renewal-denied
    MOCK_CAPS=daemon-relay-mint-v1
    MOCK_SYSTEMD=1;MOCK_UNIT_PREFIX=$prefix;XDG_CONFIG_HOME=$T/renewal-unit
    export MOCK_CAPS MOCK_SYSTEMD MOCK_UNIT_PREFIX XDG_CONFIG_HOME
    sh "$SCRIPT" cloud --bundle "$T/bundle" --offline --prefix "$prefix" --persistence required \
        --no-login --control-relay "$relay_origin"
    touch "$prefix/run/renewal-denied"
    for _attempt in 1 2 3 4 5;do
        [ -e "$prefix/run/supervisor" ] || break
        sleep 1
    done
    test ! -e "$prefix/run/supervisor"
    test ! -e "$prefix/run/child"
    [ "$(cat "$prefix/run/start-failure")" = relay ]
    [ "$(cat "$prefix/run/starts")" = 1 ]
    test ! -e "$prefix/transport-run"
    "$prefix/bin/cloud-agent" uninstall
}
check service-renewal-denial t_renewal_denied
check native-control-relay t_native_relay base ''
check native-control-relay-slash t_native_relay slash /
check old-daemon-control-relay t_legacy_relay old '' 2 ''
check failed-capability-probe t_legacy_relay error daemon-relay-mint-v1 1 ''
check exact-capability-word t_legacy_relay partial 'daemon-relay-mint-v10 pre-daemon-relay-mint-v1' 0 ''
check relay-path-selects-sidecar t_legacy_relay path daemon-relay-mint-v1 0 /other
check relay-denial-stops-restarts t_permanent_relay permanent
check relay-permanent-status-stops-restarts t_permanent_relay certificate
