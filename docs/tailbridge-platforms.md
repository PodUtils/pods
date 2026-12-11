# tailbridge platform setup

Use the provider's current documented installation and start interfaces.
Do not assume that a saved filesystem keeps a daemon running. Install the
tool once where caching is supported. Start or repair the node at each
session start. Keep secrets in the provider's secret store. A network
secret that exists only at a proxy cannot be read by a shell script.

## Linux execution substrate

The node controller needs Linux `/proc`, `/dev/urandom`, Unix sockets and
executable private storage. A normal root account or ordinary uid can use
it. An unknown uid can use the cloud runtime's private account lookup
helpers. These do not edit `/etc/passwd`. Rootless Tailscale SSH can serve
only the daemon's uid. PTY restrictions and SSH policy still apply.

Select the exact prefix on a durable provider volume when identity must
survive machine replacement. A detached process cannot survive a provider
that destroys its VM. Use a documented daemon terminal or startup hook.
Do not assume systemd is usable because a binary named systemctl exists.

### If a private node stops before login

Userspace mode does not need `/dev/net/tun`. On Linux, the daemon still
needs to read route information through netlink. It also needs to bind a
pathname Unix socket so the local client can control it.

* A warning that route notifications failed and polling will start is not
  a startup failure by itself. A later `netlinkrib: operation not permitted`
  error means the daemon could not read the routes.
* A permission error when the daemon binds its management socket is a
  separate failure. A missing socket alone does not prove a bind error:
  the daemon can stop before it tries to create the socket.

If the daemon stops before login, there is no device approval URL. Do not
wait for approval or supply a different key. If the provider already
permits a route to the selected host, use `host setup --transport platform`
with the intended account and its trusted host key. Use `--health` to
check that destination. Platform transport does not enroll a private node.
Otherwise use an approved Linux environment that permits both operations.
Do not change the sandbox policy.

## Provider interfaces

The supplied guide distinguishes these interfaces. Check the linked
provider manual before deploying a new configuration. Platform access
policy can change independently of this tool.

| Platform | Installation | Session start and limits |
| --- | --- | --- |
| Claude Code cloud | Supported setup hook | Use the session start hook. `CLAUDE_ENV_FILE` can carry nonsecret profile exports. Check the cloud egress policy. |
| Codex cloud | Environment install script | Use the start skill. A platform-managed Tailscale VPN and an authorized CONNECT path can require `--transport platform`. Do not start another daemon when the provider owns that VPN. |
| Codex legacy environment | Setup script or cached image | A maintenance/start script can run on resume. Setup exports and setup-only secrets need not survive into the agent phase. |
| Cursor cloud agent | `.cursor/environment.json` install/build interface | Use `start` or the documented background terminal. A disk snapshot keeps files, not processes or exports. |
| Copilot on Actions | `.github/workflows/copilot-setup-steps.yml` | Setup steps and the agent firewall can have different boundaries. Use only destinations allowed for the agent. A setup process does not grant a policy exception. |
| Copilot cloud sandbox | The selected sandbox's supported setup interface | Actions setup files can be inapplicable. Check which environment the session actually uses. |
| Codespaces or dev container | `postCreateCommand` or a supported feature | Use `postStartCommand` on each start. Native Tailscale features can need TUN/capabilities; this private userspace mode does not. |
| GitHub Actions | Workflow setup step or reviewed Tailscale action | Keep the node within the job. Use action cleanup or stop/logout explicitly. Use OIDC or an ephemeral scoped key when supported. |
| Antigravity remote agent | `.agents/environment.json` or project setup | Use supported terminals or daemon tasks. A fresh shell must reload the private host profile. Do not assume exports survive. |
| Jules or another service | Provider-supported export/setup interface only | Confirm that new sessions are supported. Do not infer support from an old setup recipe. |
| Other Linux VM/container | Explicit setup command | Run the installed controller at each supported start. Check uid, private storage, egress and process lifetime. |

Use `host setup` in a start hook only after the intended node is connected.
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
membership only when the task requires it. The operator must install and
authorize these services. The Linux client does not change them remotely.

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
The operator must review that server change. Check the effective shell
with one harmless remote command. `host ps` assumes PowerShell command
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

Native Windows is a supported host and a native SSH/Tailscale client. The
POSIX node installer requires an explicit authorized Linux substrate,
such as WSL or a Linux VM. Git Bash does not provide Linux `/proc`, Unix
daemon sockets or the podnet Linux runtime. A Windows path and a Linux
path can refer to different machines or files. State the substrate before
running setup. Do not start WSL or a VM without task authorization.

Native Windows clients can use their existing `ssh.exe` or Tailscale
client directly with the selected target. They do not need the Linux
installer. A human can run the same harmless identity check and then the
authorized command. A macOS client can use the host helpers with native
OpenSSH and platform transport. The cloud node runtime remains Linux-only.

## References

The implementation integrates the supplied remote-host bridge guide and
cloud bridge v2. Provider procedures are described in the
[Codex environment manual](https://learn.chatgpt.com/codex/environments/cloud-environments),
[Cursor setup manual](https://cursor.com/docs/cloud-agent/setup),
[Copilot environment manual](https://docs.github.com/en/copilot/customizing-copilot/customizing-the-development-environment-for-copilot-coding-agent),
[dev-container lifecycle reference](https://containers.dev/implementors/json_reference/),
[Tailscale Actions manual](https://tailscale.com/kb/1276/tailscale-github-action),
and [Antigravity remote-agent manual](https://antigravity.google/docs/remote-agents/).
These references do not replace the current access policy of the host.
