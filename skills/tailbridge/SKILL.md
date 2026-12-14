---
name: tailbridge
description: "Use tailbridge to connect to an SSH host, run shell or PowerShell scripts, transfer files, reach a private service, or manage a Linux Tailscale node. Includes host diagnostics, enrollment and key maintenance."
---

# tailbridge

Choose the command for the machine where you run it.

| Task | Where to run it | Command |
| --- | --- | --- |
| Use an existing SSH profile | Client | `host sh`, `host ps`, `host curl` or `host doctor` |
| Reach a host through an existing route or VPN | Client | `host setup --transport platform` |
| Reach a host through a private Tailscale node | Client | `host setup --transport own` |
| Install or manage a userspace node | Linux node | `cloud` |
| Manage tagged devices or enrollment keys | Administration machine | `host keys` |

Use the target, account and scope from the task or its private profile.
If the destination is ambiguous, ask which one to use. Keep credentials,
login URLs and device identifiers out of chat, logs and command arguments.

Set `TAILBRIDGE=./tailbridge` for a standalone copy. In a checkout, set
`TAILBRIDGE=scripts/tailbridge`. The examples use a POSIX shell.
Run `sh "$TAILBRIDGE" host --help` for client options. Use `man` or
`man platforms` in place of `host --help` for the embedded guides.

## Use an existing profile

Export `TAILBRIDGE_HOST_PREFIX` with the path to the profile directory.
Each command loads the saved settings.
Choose the example for the destination.

```sh
sh "$TAILBRIDGE" host sh 'uname -s'
sh "$TAILBRIDGE" host sh -f ./task.sh
sh "$TAILBRIDGE" host ps 'Get-Date'
sh "$TAILBRIDGE" host ps -f ./task.ps1
sh "$TAILBRIDGE" host curl --fail --max-time 15 "$SERVICE_URL"
```

Use `-` to read code from stdin. The remote script cannot also use that
stream for data. `host ps` needs a PowerShell default SSH shell. End a
PowerShell script with `exit $LASTEXITCODE` to return a native program's
status. Report the remote exit status. SSH failures use 255.

To switch targets, export the new profile directory and run `host doctor`.
For a direct file transfer, load the selected profile in a subshell.
Its exports then end with the transfer.

```sh
(
  . "$TAILBRIDGE_HOST_PREFIX/env" || exit 1
  sftp -F "$BRIDGE_SSH_CONFIG" host
)
```

SCP and rsync can use the same configuration. For a read-only mount,
set `--mount-path` and `--mount-dir` during setup. SSHFS needs FUSE.

## Create a client profile

Use a private directory for each destination. Set `TARGET` and
`TARGET_USER` for the SSH server. Set `PRIVATE_KEY_FILE` to the client's
private user key file. Set `TRUSTED_HOST_KEY_FILE` to one public host key
from a trusted source. Use file paths in the command.

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/bridge-work"
sh "$TAILBRIDGE" host setup --transport platform \
  --target "$TARGET" --user "$TARGET_USER" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
```

Platform mode uses an existing route to the SSH server. It starts no
daemon. On a restricted client, set `PORT` to the SSH port. Add
`--port "$PORT" --no-ssh-mux`. This avoids a local SSH control socket.
For a platform that requires HTTP CONNECT, add `--connect-proxy HOST:PORT`
with the permitted proxy.

For a private node, replace `--transport platform` with `--transport own`.
Supply `--socket PATH` and `--tailscale BIN` for a separate node. To
create a node in the profile on Linux, run these commands before setup.

```sh
sh "$TAILBRIDGE" host install --ephemeral
"$TAILBRIDGE_HOST_PREFIX/node/bin/tailbridge" cloud up
```

Complete browser login in a private session. For key enrollment, skip
`cloud up` and add `--auth-key-file FILE` to `host setup`. Use `--tag TAG`
if the key uses a tag other than `tag:cloud-agents`.

For a Linux Tailscale SSH server, replace `--ssh-auth key --key-file FILE`
with `--ssh-auth tailscale`. Own transport can obtain the host key from
the peer data. Supply a trusted host key if it cannot. The alternative
`--trust-on-first-use` pins the first key seen. Verify any changed key
through an independent channel before replacing a pin.

## Manage a Linux node

Set `NODE_PREFIX` to a private directory for the node. Use `--no-ssh`
if this node does not need to accept Tailscale SSH connections.

```sh
sh "$TAILBRIDGE" cloud --prefix "$NODE_PREFIX" --ephemeral
sh "$TAILBRIDGE" cloud status --prefix "$NODE_PREFIX"
```

For key enrollment, add `--auth-key-file FILE` to the install command or
to `cloud up`. If the proxy passes only WebSocket upgrades, add
`--derp-ws-stock`. The installed `$NODE_PREFIX/bridge.sh` selects its own
node.

Use `--persistent-identity` for enrollment that survives a restart.
Ephemeral nodes need a new login after a restart. Exit 2 can mean that
approval is pending or the node is disconnected. Check the node status
and the requested service separately.

The installer uses reviewed versions by default. Use `--latest` to
resolve current releases. For offline installation, use
`--offline --bundle DIR` with an independent `--lock-sha256 HEX` pin.
Use `cloud plan` with the same options to verify the bundle first. Enrollment
still needs network access. Use `--require-signature` for publisher
verification.

## Diagnose a failure

* Run `host doctor` for the saved profile. Check the route, port, host
  key, client algorithms and login account. Tailscale SSH needs both a
  network grant and an SSH rule. A LAN service can need a subnet route.
* Userspace mode needs no TUN device. Linux can still deny netlink or
  Unix sockets. If the daemon cannot start, use platform transport to
  reach an existing TCP service. This mode cannot create a route.
* Keep provider egress, proxy, CA and TLS settings. A control relay
  needs a permitted service. It cannot grant access to a blocked target.
* Use a provider start hook if it ends session processes. Before moving a
  prefix, use `cloud uninstall` to remove autostart. Run `cloud repair`
  at the new location.

## Maintain keys and remove test resources

Use `host keys warn` to check saved expiry data offline. Keep API tokens
on the administration machine. `host keys mint-key` saves a reusable
key for ephemeral nodes. Store it in the intended secret store.

`host keys kill` previews a count. Use `--device-file FILE --yes` for
one device. `--all-tagged --tag TAG --yes` deletes every matching device.
Check the tag scope before group removal. Stopping a daemon, revoking a
key and removing a device are separate operations. Clean up the resources
created for the task. Report which checks ran on a live host and which
used a test fixture.

## Install the skill

Save the output of `sh "$TAILBRIDGE" skill` in
`.agents/skills/tailbridge/SKILL.md` for a project. For personal use in
Codex, use `${CODEX_HOME:-$HOME/.codex}/skills/tailbridge/SKILL.md`.
Other agents can use their own skill directories.
