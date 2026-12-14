# SPDX-License-Identifier: 0BSD
# Source this file from cloud.sh. Checks for sealed rootless containers.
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
check installed-controller-default-prefix t_controller_default_prefix
check rootless-ssh-reports-process-groups t_rootless_ssh_groups
