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
to an unreachable server. Keep the provider's network policy in effect.

## Linux node requirements

The node controller needs Linux `/proc`, `/dev/urandom`, Unix sockets and
executable private storage. A normal root account or ordinary uid can use
it. An unknown uid can use the cloud runtime's private account lookup
helpers. These do not edit `/etc/passwd`. Rootless Tailscale SSH can serve
only the daemon's uid. PTY restrictions and SSH policy still apply.

Select the exact prefix on a durable provider volume when identity must
survive machine replacement. A detached process cannot survive a provider
that destroys its VM. Use a documented daemon terminal or startup hook.
Do not assume systemd is usable because a binary named systemctl exists.

## Provider interfaces

Install the tool once where the provider caches files. Use a start
hook for processes that end with the session. Keep credentials in the
provider's secret store. A script cannot read a proxy-only secret.

| Platform | Installation | Session start and limits |
| --- | --- | --- |
| Claude Code cloud | Supported setup hook | Use the session start hook. `CLAUDE_ENV_FILE` can carry nonsecret profile exports. Check the cloud egress policy. |
| Codex cloud | Environment install script | Use the start skill. A platform-managed Tailscale VPN and an authorized CONNECT path can require `--transport platform`. This mode uses the provider VPN directly. |
| Codex legacy environment | Setup script or cached image | A maintenance/start script can run on resume. Setup exports and setup-only secrets need not survive into the agent phase. |
| Cursor cloud agent | `.cursor/environment.json` install/build interface | Use `start` or the documented background terminal. A disk snapshot keeps files, not processes or exports. |
| Copilot on Actions | `.github/workflows/copilot-setup-steps.yml` | Setup steps and the agent firewall can have different boundaries. Use only destinations allowed for the agent. A setup process does not grant a policy exception. |
| Copilot cloud sandbox | The selected sandbox's supported setup interface | Actions setup files can be inapplicable. Check which environment the session actually uses. |
| Codespaces or dev container | `postCreateCommand` or a supported feature | Use `postStartCommand` on each start. Native Tailscale features can need TUN/capabilities; this private userspace mode does not. |
| GitHub Actions | Workflow setup step or reviewed Tailscale action | Keep the node within the job. Use action cleanup or stop/logout explicitly. Use OIDC or an ephemeral scoped key when supported. |
| Antigravity remote agent | `.agents/environment.json` or project setup | Use supported terminals or daemon tasks. A fresh shell must reload the private host profile. Do not assume exports survive. |
| Jules or another service | Provider-supported export/setup interface only | Confirm that new sessions are supported. Do not infer support from an old setup recipe. |
| Other Linux VM/container | Explicit setup command | Run the installed controller at each supported start. Check uid, private storage, egress and process lifetime. |

Use `host setup` in a start hook to load client settings or enroll a private node.
Use `--health` to check the selected target. A hook that must never block
the agent can explicitly use `host up --best-effort`. That mode prints a
failure and returns 0. Ordinary setup returns its true failure status.
`BRIDGE_MODE=off` disables the compatibility `host up` hook.

No platform row asserts live validation in that provider. In particular,
CONNECT reachability, tailnet-address routing, MagicDNS, inbound access,
UDP and Tailscale SSH differ between platform VPNs. Use an approved
literal address when the platform documents that requirement. A successful
HTTPS GET does not prove Tailscale control/Noise or SSH compatibility.

## Windows host

Use native Windows Tailscale and OpenSSH Server. Use a dedicated account
with the permissions needed by the remote task. Keep administrator
membership only when the task requires it. Install and configure these services on Windows.

Check `sshd` service status and the selected OpenSSH distribution. Windows
inbox OpenSSH and Win32-OpenSSH can have different algorithms. A client
must support the host's host-key type. For ML-DSA, verify support with
`ssh -Q key` and `ssh-keygen` on both machines. Match portable client and
Windows server versions when the chosen key format requires it.

Obtain the public host key from the administrator-controlled host key
directory. Copy only its public line to the trusted host-key file. Keep
the agent's private user key in a private secret file. Add its public key
to the intended account's authorized keys. Windows administrator accounts
can use the separate administrators authorized-keys file. Apply the
documented Windows ACLs. Do not give an agent the host's private host key.

For `host ps`, configure a supported PowerShell default shell for OpenSSH.
Check the shell with `host ps 'Get-Date'`. `host ps` assumes PowerShell command
syntax. It does not force PowerShell on an unknown server shell.

Restrict the host firewall and tailnet grants to the intended source tag,
destination account and TCP ports. If LAN service access is needed, the
operator must advertise and approve the exact subnet route and service
grant. This tool does not change routes, forwarding sysctls or policy.
Keep the host's existing remote administration recovery path.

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
faults. Check each fault directly. Do not change a sandbox policy to make
a test pass.

## Local clients

Use native `ssh.exe` or Tailscale on Windows to reach an existing host.
Use Linux, such as WSL or a Linux VM, to install a private Linux node.
Git Bash can display the standalone manual and skill. It does not supply
the Linux daemon runtime. Use paths from the system running the command.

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
These references do not replace the current access policy of the host.
