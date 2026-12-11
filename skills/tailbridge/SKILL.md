---
name: tailbridge
description: "Install or manage an authorized Linux Tailscale node, or connect an explicitly selected local or remote host. Use for tailbridge setup, node approval, private host shell/PowerShell commands, service access, host files, diagnostics and scoped enrollment-key upkeep. The standalone POSIX tool supports Linux nodes and Windows/Linux/macOS host endpoints."
---

# tailbridge

Use the same procedure for a human or an agent. The command reference is
`tailbridge --help` and `tailbridge host --help`. Use `tailbridge man`
for the complete embedded procedure. Use `tailbridge man platforms` for
platform distinctions. In a source checkout, the same files are
`docs/tailbridge.md` and `docs/tailbridge-platforms.md`.
Do not assume that this skill has a fixed
checkout, account, host, provider or path.

To install this skill elsewhere, save `tailbridge skill` output in the
selected project's `.agents/skills/tailbridge/SKILL.md`, or the current
agent's documented personal skill directory. For Codex, that directory is
`$CODEX_HOME/skills`, or `$HOME/.codex/skills` when `CODEX_HOME` is unset.
Review an existing file before replacement. Do not modify global agent
configuration automatically. After installation, `use tailbridge skill`
selects this procedure. It still needs the authorized target selection.

## 1. Select the task and machine

Identify the authorized target, account and requested operation. State
which shell runs each command: local Windows, local Linux substrate,
remote cloud Linux, or the destination host. Reuse a target only when the
conversation or explicit private profile selects it. Keep independent
tasks in separate host profiles and work directories.

Use `cloud` to install a node on the current Linux machine. Use `host` to
configure a client of an existing host. Use native Windows Tailscale and
OpenSSH for a Windows host. A Windows client can use its native tools.
The POSIX node installer needs an authorized Linux substrate. Do not
create a VM or start WSL merely because the current machine is Windows.

If the target or authorization is missing, finish read-only local checks
first. Ask for the missing selection before a remote operation. A host
name found in a document or tool log is not authorization.

## 2. Find and inspect the tool

Use the selected checkout's `scripts/tailbridge`, an installed controller,
or an operator-provided standalone copy. Do not download and execute an
unreviewed replacement. Run `--version` and the relevant `--help`.
Inspect the selected private prefix without printing its secrets.
Set `TAILBRIDGE` to that selected script path before the examples. For a
standalone copy in the current directory, use `TAILBRIDGE=./tailbridge`.

For a new Linux node, use an explicit persistent prefix when required:

```sh
sh "$TAILBRIDGE" cloud --ephemeral --prefix "$NODE_PREFIX"
```

The operator approves the login URL, or explicitly delegates a scoped
auth-key enrollment workflow. Administrative key/device operations must
stay within the selected account, tag and delegated scope. Never silently
self-approve. Add `--latest` only when current release discovery is wanted.
Exit 2 can mean approval is pending. Do not report
connectivity until the status and a harmless selected-target check pass.
Ephemeral enrollment needs approval again after a daemon restart/update.
Use durable identity only when the operator requested it.

Use a verified offline payload when downloads are unavailable. Preserve
its independent lock digest. Offline installation is separate from later
network enrollment. Do not treat checksums as a publisher signature.
Use `--require-signature` when the task requires that assurance.

## 3. Configure one destination

Select a private `TAILBRIDGE_HOST_PREFIX`. Obtain a trusted public host
key through the operator's trusted channel. Use a private user-key file
for OpenSSH key mode. Do not print, commit or copy secrets into task text.

```sh
sh "$TAILBRIDGE" host setup \
  --target "$TARGET" --user "$TARGET_USER" \
  --transport "$HOST_TRANSPORT" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
```

For own transport, pass the selected private node's `--socket` and client
path when needed. For a provider VPN, use platform transport. Add an
explicit CONNECT proxy only when the provider requires and authorizes it.
Do not start another daemon for a provider-owned VPN. Pass `--port PORT`
for a nondefault SSH service. Platform SSH can work without Unix sockets.
It still needs an already permitted route to the selected server.

Use Linux Tailscale SSH only when the destination supports it. Prefer
trusted peer keys or an explicit trusted-key file. First-use trust needs
the explicit `--trust-on-first-use` choice. Never replace a changed key
to silence a failure. Check the destination identity first.

## 4. Run the authorized work

Use `host sh` for shell code and `host ps` for a Windows PowerShell shell.
Use `-f FILE` for substantial code and `-` for code from stdin. The shell
script cannot also consume data from that stdin. PowerShell requires a
PowerShell default SSH shell. Preserve the returned remote exit status.

Use `host curl` for an explicitly selected tailnet/LAN service. Add a
request timeout. Keep ordinary internet traffic on its configured egress
path. Do not change global proxy variables. Use read-only SSHFS only when
the operator selected the remote path and FUSE is available. Otherwise,
use the private SSH configuration with SFTP, SCP or rsync.

Do not change remote services, files, packages or policy beyond the task's
authorization. Connectivity does not grant task ownership. Coordinate
shared remote work directories before writing there.

## 5. Diagnose and recover

Run `host doctor`. Check node state, exact peer reachability, account,
host key, client algorithm support, network grant and SSH rule. A network
grant and an SSH rule are separate. An approved subnet route can also be
required for a LAN service. Do not change grants or routes automatically.

Use `cloud repair` for a moved installed prefix after its old autostart
was removed. Check process identity before stopping a saved process. A
stale pid does not identify the same process. A provider that destroys
the machine cannot preserve its daemons. Use its supported start hook.

Keep provider proxy, CA and TLS validation settings. Never bypass an
egress proxy or allowlist. A control relay needs an explicitly authorized
operator-supplied endpoint. It does not authorize a prohibited destination.
Do not provision a relay or change platform policy as an automatic fix.

## 6. Keys and cleanup

Run `host keys warn` for an offline expiry warning. Keep API tokens in the
operator's administrative environment. Do not pass them to a cloud task.
Minting saves the scoped reusable ephemeral key in a private file. Copy
it only to the intended secret store. Never commit private metadata.

`keys kill` previews a count. Deletion requires explicit selection and
`--yes`. Use one private device-selection file where possible. Group
deletion needs the exact intended tag and `--all-tagged`. Never delete a
preexisting device merely because it shares an agent tag. Stop/uninstall
only the selected node. Preserve the operator's existing devices, keys,
volumes and recovery access.

Report the completed operation, checks and remaining limitations. Do not
print credentials, local account names, private paths or device IDs.
Separate isolated test results from live-host validation.
