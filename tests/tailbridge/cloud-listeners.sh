# SPDX-License-Identifier: 0BSD
# Source this file after cloud-extra.sh. Use only fake node binaries.
t_listener_address_table(){
    sed '/^main$/d' "$SCRIPT" > "$T/listener-functions"
    (
        set --
        . "$T/listener-functions"
        for address in 127.0.0.1:1 127.0.0.1:9999 localhost:1056 localhost:65535 '[::1]:1055' '[::1]:65535';do
            valid_loopback_listener "$address" || return 1
        done
        for address in '' 0.0.0.0:1056 127.0.0.2:1056 proxy.invalid:1056 localhost:0 localhost:65536 localhost:100000 '[::]:1055' '[::1]:0' 'http://localhost:1056' 'user@localhost:1056' 'localhost:1056/path';do
            if valid_loopback_listener "$address";then return 1;fi
        done
        address=$(printf 'localhost:1056\n127.0.0.1:1056')
        if valid_loopback_listener "$address";then return 1;fi
    )
}
t_listener_invalid_cli(){
    for option in --http-proxy-listen --socks5-listen;do
        for address in '' off 0.0.0.0:1056 localhost:0 localhost:65536 '[::]:1055' user@localhost:1056;do
            must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/invalid-listener" --persistence none --no-login "$option" "$address"
            test ! -f "$T/invalid-listener/active"
        done
    done
}
t_managed_listener_lifecycle(){
    prefix=$T/managed-listeners
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    grep -qx "HTTP_PROXY_LISTEN=''" "$prefix/config.sh"
    grep -qx "SOCKS5_LISTEN=''" "$prefix/config.sh"
    ! grep -q -- '--outbound-http-proxy-listen=' "$prefix/run/daemon-args"
    ! grep -q -- '--socks5-server=' "$prefix/run/daemon-args"
    cp "$prefix/environment.sh" "$T/listener-environment"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login \
        --http-proxy-listen localhost:9999 --socks5-listen '[::1]:1055'
    grep -qx -- '--outbound-http-proxy-listen=localhost:9999' "$prefix/run/daemon-args"
    grep -qx -- '--socks5-server=\[::1\]:1055' "$prefix/run/daemon-args"
    grep -qx "HTTP_PROXY_LISTEN='localhost:9999'" "$prefix/config.sh"
    grep -qx "SOCKS5_LISTEN='\[::1\]:1055'" "$prefix/config.sh"
    cmp "$prefix/environment.sh" "$T/listener-environment"
    cp "$prefix/run/supervisor" "$T/listener-supervisor"
    cp "$prefix/config.sh" "$T/listener-config"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    cmp "$prefix/run/supervisor" "$T/listener-supervisor"
    cmp "$prefix/config.sh" "$T/listener-config"
    must_fail env MOCK_SYSTEMD=1 MOCK_START_FAIL=1 XDG_CONFIG_HOME="$T/listener-service-config" \
        sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence required --no-login \
        --http-proxy-listen 127.0.0.1:1056 --no-socks5
    cmp "$prefix/config.sh" "$T/listener-config"
    cmp "$prefix/environment.sh" "$T/listener-environment"
    grep -qx -- '--outbound-http-proxy-listen=localhost:9999' "$prefix/run/daemon-args"
    grep -qx -- '--socks5-server=\[::1\]:1055' "$prefix/run/daemon-args"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login --no-http-proxy --no-socks5
    grep -qx "HTTP_PROXY_LISTEN=''" "$prefix/config.sh"
    grep -qx "SOCKS5_LISTEN=''" "$prefix/config.sh"
    ! grep -q -- '--outbound-http-proxy-listen=' "$prefix/run/daemon-args"
    ! grep -q -- '--socks5-server=' "$prefix/run/daemon-args"
    "$prefix/bin/cloud-agent" stop
}
check loopback-listener-address-table t_listener_address_table
check unsafe-listener-cli-refused t_listener_invalid_cli
check managed-listener-save-reuse-rollback-disable t_managed_listener_lifecycle
