# tailbridge platform setup

## Choose a connection

Use `--transport platform` when the client already has a route to the
SSH server. This includes local TCP services and provider VPNs. Use
`--transport own` for a private userspace Tailscale node on Linux.

### Restricted Linux client

A missing TUN device does not prevent userspace networking. A denial of
netlink access can stop the native daemon during network discovery.
A denial of Unix sockets can prevent the daemon from creating its local
API socket. It can also prevent OpenSSH from sharing a connection.

If the client can reach the server over TCP, use direct platform SSH.
Set `PORT` to the SSH port in the range 1 to 65535. Use the file paths
and account from [client setup](tailbridge.md#set-up-a-client).

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/bridge-tcp"
sh "$TAILBRIDGE" host setup --transport platform \
  --target "$TARGET" --port "$PORT" --user "$TARGET_USER" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --no-ssh-mux --health
sh "$TAILBRIDGE" host sh 'uname -s'
```

The last command checks a POSIX server. For a Windows server with a
PowerShell default shell, use `host ps 'Get-Date'`. This setup starts
no local daemon and needs no SSH control socket. It cannot add a route
to an unreachable server.

## Linux node requirements

The node controller needs Linux `/proc`, `/dev/urandom`, Unix sockets and
executable private storage. A normal root account or ordinary uid can use
it. An unknown uid can use the cloud runtime's private account lookup
helpers. These do not edit `/etc/passwd`. Rootless Tailscale SSH can serve
only the daemon's uid. PTY restrictions and SSH policy still apply. A
rootless node reports the real groups of the daemon to Tailscale SSH. Thus
an empty group list from the sandbox does not stop a login.

Select the exact prefix on a durable provider volume when identity must
survive machine replacement. A detached process cannot survive a provider
that destroys its VM. Use a documented daemon terminal or startup hook.
The installer checks the systemd manager before it selects a unit.

## Provider interfaces

Install the tool once where the provider caches files. Use a start
hook for processes that end with the session. Keep credentials in the
provider's secret store. A script cannot read a proxy-only secret.

| Platform | Installation | Session start and limits |
| --- | --- | --- |
| Claude Code cloud | Supported setup hook | Use the session start hook. `CLAUDE_ENV_FILE` can carry nonsecret profile exports. Check the cloud egress policy. |
| Codex cloud | Environment install script | Use the start skill. A platform-managed Tailscale VPN and a CONNECT path can require `--transport platform`. This mode uses the provider VPN directly. |
| Codex legacy environment | Setup script or cached image | A maintenance/start script can run on resume. Setup exports and setup-only secrets need not survive into the agent phase. |
| Cursor cloud agent | `.cursor/environment.json` install/build interface | Use `start` or the documented background terminal. A disk snapshot keeps files, not processes or exports. |
| Copilot on Actions | `.github/workflows/copilot-setup-steps.yml` | Check the route from the agent. Its firewall can differ from the setup environment. |
| Copilot cloud sandbox | The selected sandbox's supported setup interface | Actions setup files can be inapplicable. Check which environment the session actually uses. |
| Codespaces or dev container | `postCreateCommand` or a supported feature | Use `postStartCommand` on each start. Native Tailscale features can need TUN/capabilities; this private userspace mode does not. |
| GitHub Actions | Workflow setup step or reviewed Tailscale action | Keep the node within the job. Use action cleanup or stop/logout explicitly. Use OIDC or an ephemeral scoped key when supported. |
| Antigravity remote agent | `.agents/environment.json` or project setup | Use supported terminals or daemon tasks. A fresh shell must reload the private host profile. Do not assume exports survive. |
| Jules or another service | Provider setup or export interface | Check that the setup runs in a new session. |
| Sealed command runner (a managed container driven by single commands) | Explicit install command with `--no-login` | The runner can end the session of each command after it returns. The supervisor starts in a new session. A proxy that passes only WebSocket upgrades needs `--derp-ws-stock`. Enroll with `--auth-key-file`. |
| Other Linux VM/container | Explicit setup command | Run the installed controller at each supported start. Check uid, private storage, egress and process lifetime. |

Use `host setup` in a start hook to load client settings or enroll a private node.
Use `--health` to check the selected target. A hook that must never block
the agent can explicitly use `host up --best-effort`. That mode prints a
failure and returns 0. Ordinary setup returns its true failure status.
`BRIDGE_MODE=off` disables the compatibility `host up` hook.

No platform row asserts live validation in that provider. In particular,
CONNECT reachability, tailnet-address routing, MagicDNS, inbound access,
UDP and Tailscale SSH differ between platform VPNs. Use a
literal address when the platform documents that requirement. A successful
HTTPS GET does not prove Tailscale control/Noise or SSH compatibility.

## Windows host

Use [Microsoft's OpenSSH setup guide](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_install_firstuse)
to install OpenSSH Server. Use native Tailscale for a tailnet route.
Keep a separate way to administer the server during setup. Limit firewall
rules and tailnet grants to the required sources and ports. Limit SSH
login to the intended accounts. For LAN access, advertise and approve
only the required subnet route and service grant. This tool does not
change routes, forwarding sysctls or policy.

### Verify the server

Use a trusted server console. Check the service and its executable
in PowerShell. The first service start generates missing default host
keys. Check the active configuration for custom paths. The default
configuration file is `%ProgramData%\ssh\sshd_config`.

```powershell
Get-Service sshd
(Get-CimInstance Win32_Service -Filter "Name='sshd'").PathName
ssh-keygen.exe -lf "$env:ProgramData\ssh\ssh_host_ed25519_key.pub" -E sha256
```

The example uses the default Ed25519 public host key. For another
`HostKey`, use its matching `.pub` file. Keep the private key on the
server. Transfer the public file to the client through a trusted channel.
Set `TRUSTED_HOST_KEY_FILE` to the client copy. In the client POSIX shell,
run this check.

```sh
ssh-keygen -lf "$TRUSTED_HOST_KEY_FILE" -E sha256
```

Compare the SHA256 fingerprint with the server console value. Stop on
a mismatch. Pass the file with one public key line to `--host-key-file`.
A fingerprint or a `known_hosts` record has the wrong format.

Windows inbox OpenSSH and Win32-OpenSSH can support different algorithms.
Check the selected versions. For ML-DSA, check `ssh -Q key` and
`ssh-keygen` support at both ends. Check the separate
[key exchange requirements](tailbridge.md#choose-ssh-authentication).

### Authorize the client

Prefer a dedicated standard account. Keep the private login key on the
client. Follow [Microsoft's key deployment instructions](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh_keymanagement)
to append its public key as one line. Preserve existing entries.
Check `AuthorizedKeysFile` and the applicable `Match` block first.

| Account | Default file on the server |
| --- | --- |
| Standard | `%USERPROFILE%\.ssh\authorized_keys` in the login account's profile |
| Member of Administrators | `%ProgramData%\ssh\administrators_authorized_keys` |

The administrator file is shared. A key there can grant access to other
administrator accounts. Check only the applicable file. For a standard
account, run these read-only checks as that user. Check the owner and
permissions. Other ordinary users must have no write access to the
directory or file.

```powershell
$dir = "$env:USERPROFILE\.ssh"
Get-Acl -LiteralPath $dir, "$dir\authorized_keys" | Format-List Owner,AccessToString
```

For the shared file, check the access control list (ACL) in elevated
PowerShell. Only SYSTEM and the local Administrators group can have
entries. SYSTEM needs full control. Check inherited entries too.

```powershell
icacls.exe "$env:ProgramData\ssh\administrators_authorized_keys"
```

### Set the shell for `host ps`

`host ps` sends PowerShell syntax to the default SSH shell. It cannot
select the shell on the server. If PowerShell is already the default,
go to the client test. Otherwise, review
[Microsoft's server configuration guide](https://learn.microsoft.com/en-us/windows-server/administration/openssh/openssh-server-configuration).
The change affects all users of the default SSH shell. It can break
commands that require `cmd.exe`. Schedule the restart with other users.
It can interrupt SSH access.

In elevated PowerShell on the server, record the old value or its absence.
Check that the Windows PowerShell executable exists.

```powershell
$reg = 'HKLM:\SOFTWARE\OpenSSH'
(Get-Item -LiteralPath $reg).GetValue('DefaultShell')
$shell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
Get-Item -LiteralPath $shell -ErrorAction Stop
```

Use the same console for the change. Check that the returned path
matches the executable and that the service reports `Running`.

```powershell
New-ItemProperty -Path $reg -Name DefaultShell -PropertyType String `
    -Value $shell -Force -ErrorAction Stop
Get-ItemPropertyValue -Path $reg -Name DefaultShell
Restart-Service sshd -ErrorAction Stop
Get-Service sshd
```

From a POSIX client, run [client setup](tailbridge.md#set-up-a-client)
with `--health` to start a new connection. A successful login alone
does not check the shell. Check for a PowerShell version and a date.

```sh
sh "$TAILBRIDGE" host ps '$PSVersionTable.PSVersion.ToString()'
sh "$TAILBRIDGE" host ps 'Get-Date'
```

To undo the change, restore the old string. If the value was absent,
remove only the `DefaultShell` property. Restart `sshd` from the console.

## Linux or macOS host

Choose either OpenSSH with a pinned public host key, or Linux Tailscale
SSH. For OpenSSH, use a dedicated task account, private authorized keys
and the intended server algorithms. For Tailscale SSH, the operator must
enable that server capability and supply an SSH policy rule for the exact
account. A network grant alone does not authorize login. macOS uses native
OpenSSH for host script operations.

A sealed Linux host can use the rootless cloud node as the endpoint.
Use `tailscale ssh`, `tailscale nc` or a supported podnet forward when
containment or FUSE is unavailable. Lack of a passwd entry, denied PTY
calls, a `noexec` mount and an unavailable systemd manager are distinct
faults. Check each fault directly.

## Local clients

### Windows client

For the standalone script, use a Linux shell in WSL or a Linux VM.
Check the route from that shell. Keep the private key and profile in
the Linux home directory. Use Linux paths. Git Bash can display the
manual and skill. It does not supply the Linux daemon runtime.

Set the [client variables](tailbridge.md#set-up-a-client) in that shell.
Set `TAILBRIDGE` to the standalone file. For an existing route, use
the following commands. Use the server's SSH port in place of 22.

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/bridge-work"
sh "$TAILBRIDGE" host setup --transport platform \
  --target "$TARGET" --port 22 --user "$TARGET_USER" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
sh "$TAILBRIDGE" host doctor
```

Check for `ok ssh`. For a POSIX server, try `sh "$TAILBRIDGE" host sh 'uname -s'`.
For Windows, use the [PowerShell test](#set-the-shell-for-host-ps).
For a private Linux node, follow [private node setup](tailbridge.md#use-a-private-node).

For a separate native OpenSSH check, use Windows PowerShell. Set
`$Target`, `$Port`, `$TargetUser` and `$KeyPath` there. Use a Windows
path for the private login key. This example checks the Ed25519 host
key. Compare the first fingerprint prompt with the trusted console
value before acceptance. Stop on any mismatch.

```powershell
ssh.exe -o StrictHostKeyChecking=ask -o HostKeyAlgorithms=ssh-ed25519 `
    -o PreferredAuthentications=publickey -o FingerprintHash=sha256 `
    -o IdentitiesOnly=yes -i "$KeyPath" -p $Port -l "$TargetUser" "$Target" exit
$LASTEXITCODE
```

Exit code 0 indicates a successful login and exit. Native OpenSSH uses
its own configuration and host key store. This test does not check the
WSL route or the tailbridge profile.

### macOS client

A macOS client can use native OpenSSH and platform transport. For bounded
health checks, install GNU `timeout` or `gtimeout` with `--kill-after`
support when Linux `/proc` is unavailable.

## References

See the
[Codex environment manual](https://learn.chatgpt.com/codex/environments/cloud-environments),
[Cursor setup manual](https://cursor.com/docs/cloud-agent/setup),
[Copilot environment manual](https://docs.github.com/en/copilot/customizing-copilot/customizing-the-development-environment-for-copilot-coding-agent),
[dev-container lifecycle reference](https://containers.dev/implementors/json_reference/),
[Tailscale Actions manual](https://tailscale.com/kb/1276/tailscale-github-action),
and [Antigravity remote-agent manual](https://antigravity.google/docs/remote-agents/).
