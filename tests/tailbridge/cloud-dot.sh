# SPDX-License-Identifier: 0BSD
# Source this file from cloud.sh. Checks for sealed rootless containers.
t_derp_ws_stock(){
    prefix=$T/derp-stock
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --derp-ws-stock --no-login
    grep -q "^DERP_WS_STOCK='true'$" "$prefix/config.sh"
    [ "$(cat "$prefix/run/daemon-derp-ws")" = true ]
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --refresh-environment --no-login
    grep -q "^DERP_WS_STOCK='true'$" "$prefix/config.sh"
    "$prefix/bin/cloud-agent" repair --persistence none
    [ "$(cat "$prefix/run/daemon-derp-ws")" = true ]
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-derp-ws-stock --no-login
    grep -q "^DERP_WS_STOCK='false'$" "$prefix/config.sh"
    [ -z "$(cat "$prefix/run/daemon-derp-ws")" ]
    "$prefix/bin/cloud-agent" stop
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$T/derp-default" --persistence none --no-login
    [ -z "$(cat "$T/derp-default/run/daemon-derp-ws")" ]
    "$T/derp-default/bin/cloud-agent" stop
}
t_controller_default_prefix(){
    prefix=$T/controller-prefix
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    (cd "$T" && sh "$prefix/bridge.sh" env) > "$T/controller-env"
    grep -Fq "$prefix/run/ts.sock" "$T/controller-env"
    rc=0;sh "$prefix/bridge.sh" status > "$T/controller-status" || rc=$?
    [ "$rc" = 2 ];grep -q '^backend=NeedsLogin$' "$T/controller-status"
    mkdir "$T/loose-controller"
    cp "$prefix/bridge.sh" "$T/loose-controller/bridge.sh"
    (HOME=$T/loose-home XDG_DATA_HOME=;export HOME XDG_DATA_HOME;must_fail sh "$T/loose-controller/bridge.sh" env)
    grep -q 'not an initialized v2 installation' "$T/expected-error"
    "$prefix/bin/cloud-agent" stop
}
t_auth_key_file(){
    prefix=$T/key-node
    printf '%s\n' tskey-auth-kMOCK-0123456789abcdef > "$T/enroll.key"
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --tags tag:dot-cloud-workers \
        --auth-key-file "$T/enroll.key" > "$T/key-out" 2>&1
    "$prefix/bin/cloud-agent" status | grep -q '^backend=Running$'
    [ "$(cat "$prefix/run/seen-key")" = tskey-auth-kMOCK-0123456789abcdef ]
    grep -q -- '^--advertise-tags=tag:dot-cloud-workers$' "$prefix/run/up-argv"
    grep -q -- '^--auth-key=file:' "$prefix/run/up-argv"
    ! grep -q tskey "$prefix/run/up-argv"
    ! grep -q -e tskey -e login.invalid "$T/key-out"
    copy=$(sed -n 's/^--auth-key=file://p' "$prefix/run/up-argv")
    test ! -e "$copy"
    test -f "$T/enroll.key"
    "$prefix/bin/cloud-agent" up --auth-key-file "$T/enroll.key" 2> "$T/key-again"
    grep -q 'already connected' "$T/key-again"
    must_fail sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --no-login --auth-key-file "$T/enroll.key"
    grep -q 'choose --no-login or --auth-key-file' "$T/expected-error"
    must_fail "$prefix/bin/cloud-agent" status --auth-key-file "$T/enroll.key"
    "$prefix/bin/cloud-agent" stop
    rejected=$T/key-rejected
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$rejected" --persistence none --no-login
    must_fail "$rejected/bin/cloud-agent" up --auth-key-file "$T/missing.key"
    grep -q 'not a readable file' "$T/expected-error"
    (MOCK_KEY_REJECT=1;export MOCK_KEY_REJECT;must_fail "$rejected/bin/cloud-agent" up --auth-key-file "$T/enroll.key")
    grep -q 'auth key enrollment failed' "$T/expected-error"
    ! grep -q -e MOCKSECRET -e tskey-auth "$T/expected-error"
    test ! -e "$rejected/run/mock-state"
    "$rejected/bin/cloud-agent" stop
}
t_rootless_ssh_groups(){
    [ "$(id -u)" != 0 ] || return 0
    prefix=$T/ssh-groups
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    helper=$prefix/ssh-user-bin/id
    test -x "$helper"
    test ! -e "$prefix/ssh-user-bin/getent"
    want=$(sed -n 's/^Groups:[[:space:]]*//p' /proc/self/status | tr -s ' \t' '\n\n' | sed '/^$/d' | sort | tr '\n' ' ')
    for who in "$(id -un)" "$(id -u)";do
        got=$(PATH=$prefix/ssh-user-bin:$PATH "$helper" -Gz "$who" | tr '\000' '\n' | sed '/^$/d' | sort | tr '\n' ' ')
        [ "$got" = "$want" ]
    done
    [ "$(PATH=$prefix/ssh-user-bin:$PATH id -u)" = "$(id -u)" ]
    [ "$(PATH=$prefix/ssh-user-bin:$PATH id -un)" = "$(id -un)" ]
    PATH=$prefix/ssh-user-bin:$PATH "$helper" -Gz root | tr '\000' '\n' | grep -qx 0
    "$prefix/bin/cloud-agent" stop
}
t_supervisor_new_session(){
    command -v setsid >/dev/null 2>&1 || return 0
    prefix=$T/own-session
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    supervisor=$(awk '{print $1}' "$prefix/run/supervisor")
    daemon=$(awk '{print $1}' "$prefix/run/child")
    session(){ sed 's/.*) //' "/proc/$1/stat" | awk '{print $4}'; }
    [ "$(session "$supervisor")" = "$supervisor" ]
    [ "$(session "$daemon")" = "$supervisor" ]
    [ "$(session "$supervisor")" != "$(session $$)" ]
    "$prefix/bin/cloud-agent" stop
}
check supervisor-in-own-session t_supervisor_new_session
check stock-derp-websocket-option-saved t_derp_ws_stock
check installed-controller-default-prefix t_controller_default_prefix
check auth-key-file-enrollment-private t_auth_key_file
check rootless-ssh-reports-process-groups t_rootless_ssh_groups
