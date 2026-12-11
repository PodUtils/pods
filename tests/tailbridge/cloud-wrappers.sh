# SPDX-License-Identifier: 0BSD
# Check the real wrapper argument vector before the fake client parses it.
t_tailscale_socket_wrapper(){
    prefix=$T/socket-wrapper
    sh "$SCRIPT" --bundle "$T/bundle" --offline --prefix "$prefix" --persistence none --no-login
    argv=$T/socket-argv
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" status --json
    printf '%s\n' "--socket=$prefix/run/ts.sock" status --json > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" "--socket=$prefix/run/ts.sock" status --json
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" --socket "$T/custom.sock" status --json
    printf '%s\n' --socket "$T/custom.sock" status --json > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" --verbose --socket="$T/custom.sock" status --json
    printf '%s\n' --verbose "--socket=$T/custom.sock" status --json > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" ssh task@host printf --socket=remote-literal
    printf '%s\n' "--socket=$prefix/run/ts.sock" ssh task@host printf --socket=remote-literal > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" ssh task@host printf --socket remote-literal
    printf '%s\n' "--socket=$prefix/run/ts.sock" ssh task@host printf --socket remote-literal > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    env MOCK_TAILSCALE_ARGV="$argv" "$prefix/bin/tailscale" -- --socket=remote-literal
    printf '%s\n' "--socket=$prefix/run/ts.sock" -- --socket=remote-literal > "$T/socket-expected"
    cmp "$argv" "$T/socket-expected"
    "$prefix/bin/cloud-agent" stop
}
check tailscale-wrapper-default-explicit-and-remote-sockets t_tailscale_socket_wrapper
