# tailbridge

`scripts/tailbridge` is a standalone POSIX shell tool. Copy that file to
another Linux machine and run it with `sh`. It does not need this checkout.
The source modules are in `tools/tailbridge`. Build the entry point with
`sh tools/tailbridge/build.sh`. Run `sh scripts/tailbridge --help` for the
cloud command reference. Run `sh scripts/tailbridge host --help` for the
host command reference. The portable agent procedure is
[skills/tailbridge/SKILL.md](../skills/tailbridge/SKILL.md).

`tailbridge skill` prints that complete skill from the standalone file.
`tailbridge man` prints this manual. These commands need no node, prefix,
Linux runtime or network. To install the skill in a selected project:

```sh
mkdir -p .agents/skills/tailbridge
sh "$TAILBRIDGE" skill > .agents/skills/tailbridge/SKILL.md
```

For personal installation, copy the same output to the current agent's
documented personal skills directory. For Codex, use
`$CODEX_HOME/skills/tailbridge/SKILL.md`, or `$HOME/.codex/skills/tailbridge/SKILL.md`
when `CODEX_HOME` is unset. For another agent, use its supported location.
Review an existing skill before replacement. The tool does not change a
global directory automatically. After installation, ask the agent to
`use tailbridge skill`. The skill requires an explicit local/remote role
and destination. It does not contain a fixed machine or credential.

## Select the role

| Role | Command namespace | Effect |
| --- | --- | --- |
| Linux cloud or remote node | `cloud` | Install and manage a private userspace node. |
| Linux client of an existing host | `host` | Configure one destination and run selected host operations. |
| Native Windows or macOS host | Native Tailscale and OpenSSH | Supply an authorized host endpoint. |
| Windows client | Native SSH/Tailscale, or an authorized Linux substrate | Select the target explicitly. |

`cloud` is optional for the original cloud command grammar. The two
namespaces keep host setup separate from node lifecycle. A cloud node can
also be a remote target. A host profile is a client configuration. It does
not install or change the remote host's SSH server.

Select the machine before each task. State whether the command runs
locally or remotely. State the destination account and operating system.
Use one private host profile for each independent destination. Set
`TAILBRIDGE_HOST_PREFIX` to select it. Never infer the target from a
hostname in task text, a process report or another session's environment.

## Install a cloud node

```sh
sh scripts/tailbridge cloud --ephemeral
```

The default uses reviewed version pins. Add `--latest` for explicit
current-release discovery. Approve the printed login URL through the permitted browser flow. The
operator needs the selected tag's ownership permission. Enrollment,
network grants and SSH rules are separate permissions. The tool does not
edit tailnet policy or approve itself.

The cloud runtime uses Linux, a POSIX shell, ordinary POSIX utilities and
curl or wget for online downloads. It does not require Bash, Python, jq,
a package manager, a compiler or a separate SHA-256 program. Its awk
fallback checks SHA-256 when native hash programs are absent. Podnet needs
a supported Linux architecture and permitted containment capabilities.
Userspace Tailscale needs no TUN or kernel route changes. If the daemon
stops before login, see `tailbridge man platforms` for the route and
management socket requirements.

Managed nodes can expose private loopback listeners with
`--http-proxy-listen 127.0.0.1:1056` and
`--socks5-listen 127.0.0.1:1055`. These are saved per node. The defaults
are disabled. `--no-http-proxy` and `--no-socks5` remove the selections.
Only loopback addresses and valid TCP ports are accepted. The selected
HTTP listener gives `host curl` a direct userspace fallback when podnet
containment is unavailable. Podnet and the stock-node fallback remain
available. No global application proxy setting changes.

Use `--prefix DIR` for durable storage. `--persistent-identity` keeps
enrollment across daemon restarts. `--ephemeral` uses memory state and
needs another browser approval after a daemon restart or binary update.
An unchanged install preserves the running daemon. `--no-login` installs
and starts it without claiming that enrollment completed.

A controller or saved-configuration change can restart the daemon even
when binary pins stay the same. An ephemeral node then needs a new browser
approval or an explicitly delegated auth-key workflow.

`--persistence auto` uses a usable systemd manager or the detached shell
supervisor. `required` requires systemd. `none` selects the detached
supervisor. User service survival after logout can require administrator
configured lingering. A provider that ends all session processes needs
its own documented daemon or start hook. A filesystem snapshot does not
keep a process alive.

Use `cloud status`, `start`, `stop`, `up`, `env`, `repair` and `uninstall`
through the installed controller. `stop` keeps autostart registration.
`uninstall` removes autostart and keeps private files. Stop and unregister
a node before moving its prefix. Run `repair` after the move. Never copy
one live node identity into two independent machines.

## Versions, checksums and offline use

| Mode | Behavior |
| --- | --- |
| Default | Use the selected reviewed pins, or retain the selected installed/bundle versions. |
| `--latest` | Resolve current published releases and fresh checksums. |
| `--refresh-checksums` | Keep selected versions and fetch fresh manifests. |
| `--redownload` | Fetch bytes even when installed bytes match. |
| `--bundle DIR --offline` | Verify the exact local payload without HTTP. |
| Adjacent prepared bundle | Use the portable pin unless an explicit refresh/latest choice overrides it. |

`cloud plan` reads online release metadata and prints the selected
versions. It does not install or start a node. Both `cloud plan` and
`cloud prepare` require network access. Neither accepts `--offline`.

Online resolution uses fresh metadata. It does not substitute stale
manifests after a fetch failure. `--latest` overrides component tags and
bundle selection. Refresh options conflict with offline mode and an
external lock digest. Podnet prereleases are included. Patched Tailscale
uses the published `tailscale-ws-*` namespace. It does not silently
substitute stock Tailscale.

Each asset must match `SHA256SUMS`. An API asset digest must agree when
present. Missing or duplicate checksum entries fail. Optional cosign
verification checks the publisher's workflow signature. A failed
signature never falls back to checksum-only installation. Select
`--require-signature` when a publisher signature is required. Checksum-only
verification establishes integrity against its HTTPS source. It is not an
independent publisher signature.

```sh
sh scripts/tailbridge cloud prepare --latest --output ./payload
sh ./payload/tailbridge cloud --offline --bundle ./payload --no-login
```

Preparation does not start a node. A payload contains no node identity or
credentials. Preserve the complete directory and its independent lock
digest during transport. Offline signature checks need local trusted-root
material. Offline installation does not make later enrollment possible
without permitted network access.

## Configure an explicit host

First obtain authorization for the host and account. Obtain its public
host key through a trusted channel. Store the private user key in a
private file. The examples use shell variables for operator-selected
values. They are not literal destination names.

For a private userspace node:

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/selected-host"
sh scripts/tailbridge host install --ephemeral
sh scripts/tailbridge host setup \
  --target "$TARGET" --user "$TARGET_USER" \
  --transport own --socket "$TAILBRIDGE_HOST_PREFIX/node/run/ts.sock" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
```

`host install` invokes the verified cloud installer with `--no-login` and
the profile's `node` subdirectory. Enroll that node with its installed
controller before setup. Alternatively, supply `--auth-key-file FILE` to
setup. The key must have the explicit enrollment tag permission. Setup
passes it to Tailscale through a private temporary file. It never puts the
key in argv. Use `--tag` when the key does not use `tag:cloud-agents`.

For a platform-managed tailnet or an already permitted local route:

```sh
sh scripts/tailbridge host setup \
  --target "$TARGET" --user "$TARGET_USER" --transport platform \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE"
```

Set `--port PORT` if the selected SSH service does not use port 22.
Setup pins the server key to that host and port. Setup checks whether
OpenSSH can create a local control socket in the profile. If it cannot,
each command opens a fresh SSH connection. No daemon or Unix socket is
required for direct platform SSH. If Python 3 is absent, setup also uses
fresh connections. Select `--no-ssh-mux` to use them without the check.
Run setup again to update an existing profile. This does not enroll a
Tailscale node or provide a network route to the server.

Add `--connect-proxy "$AUTHORIZED_CONNECT_PROXY"` only when that platform
requires and permits a CONNECT path. It must be `HOST:PORT`, without
credentials. CONNECT uses ncat, OpenBSD nc, or an optional Python 3 relay.
It preserves binary duplex traffic and the underlying SSH verification. A
platform route does not prove that every tailnet address is reachable.
Test the exact approved destination and service.

For Linux Tailscale SSH, select `--ssh-auth tailscale`. Setup can pin a
peer key from the private LocalAPI. When it has no trusted peer key,
supply `--host-key-file`. `--trust-on-first-use` explicitly permits the
first connection to pin a key. Repeated setup keeps that pin. A changed
server key requires a new trusted-key decision. Tailscale SSH is not a
Windows SSH server.

Key mode requires a supported post-quantum key exchange by default.
Setup queries the client's supported algorithms. It does not put unknown
algorithms in the SSH configuration. `--no-pq` explicitly permits the
client defaults when the operator accepts classical key exchange.
Post-quantum exchange does not imply a post-quantum host or user key.
ML-DSA key support must match at both ends. Compare client and server
OpenSSH versions when a supported key type still fails.

## Run a selected operation

```sh
sh scripts/tailbridge host sh 'uname -s'
sh scripts/tailbridge host sh -f ./task.sh
sh scripts/tailbridge host ps 'Get-Date'
sh scripts/tailbridge host ps -f ./task.ps1
sh scripts/tailbridge host curl --fail --max-time 15 "$AUTHORIZED_SERVICE_URL"
sh scripts/tailbridge host doctor
```

`sh` sends the script on stdin. It uses remote Bash when present and
remote POSIX sh otherwise. The script cannot also read data from stdin.
`ps` sends UTF-8 code as base64. Large scripts use a stdin transport to
avoid Windows command-line limits. It keeps stdout, stderr and exit
status separate. Output loses carriage returns. To return a native
program's code from PowerShell, end that script with `exit $LASTEXITCODE`.
PowerShell's native-program status variable is separate from an explicit
script exit status. PowerShell operations
require a PowerShell default SSH shell. Both commands return the remote
script's status. SSH errors use 255.

PowerShell output uses separate FIFO filters. With `stdbuf`, partial
output is available before the command ends. Minimal hosts without that
optional utility retain the original binary-safe `tr` path. That path
can buffer partial output when its destination is a pipe.

`curl` uses the selected local tailnet HTTP proxy first. If the TCP
connection fails before an application request, it can use podnet through
the selected private socket. Platform mode uses the explicit CONNECT
proxy, or the application's existing permitted network environment. It
does not replace global proxy variables. Pass a bounded request timeout.

`host env` prints the selected profile exports. Source the private `env`
file in a fresh shell when direct SSH, SFTP, SCP or rsync needs it:

```sh
. "$TAILBRIDGE_HOST_PREFIX/env"
"$BRIDGE_SSH" -F "$BRIDGE_SSH_CONFIG" host
sftp -F "$BRIDGE_SSH_CONFIG" host
scp -F "$BRIDGE_SSH_CONFIG" ./input host:input
rsync -e "$BRIDGE_SSH -F $BRIDGE_SSH_CONFIG" ./input host:input
```

Profile paths must be absolute and use safe POSIX path characters. Keep
the profile owned by the invoking uid with mode 700. Keys and metadata
use mode 600. Do not commit profile files. Optional `BRIDGE_ENV_FILE` and
`CLAUDE_ENV_FILE` receive only profile-selection exports. Normal commands
load the private profile again. They do not depend on a previous shell.

Use setup `--mount-path` and `--mount-dir` for read-only SSHFS access.
`host mount` checks for a stale configured mount and recovers it before
mounting. It needs SSHFS and permitted FUSE. `host unmount` acts only on
that configured mount point. When FUSE is unavailable, use SFTP or SCP.
Set `BRIDGE_MOUNT=0` to suppress automatic mount and mount checks.

## Optional clients and key administration

`host install-ssh --source system` retains an existing client.
`--source win32` maps the newest non-draft Win32 release to the upstream
portable version. If resolution fails, it tries the newest upstream
portable release. `--source upstream` selects that source directly.
`--version` pins an exact portable version.

The source path checks the SHA-256 from the exact portable release notes,
then the base release notes when needed, before
building. It needs a musl compiler, compatible static OpenSSL/zlib
libraries, make, readelf, base64 and 10 GB of free space. Use
`BRIDGE_BUILD_CPPFLAGS` and `BRIDGE_BUILD_LDFLAGS` for private static
dependency paths. An optional `--install-deps` uses apt-get from an
authorized root shell or passwordless sudo. Distribution development
libraries can target glibc. Supply musl-compatible static libraries when
needed. Every built client must have no `PT_INTERP` or `DT_NEEDED` before
installation. Select the resulting client with setup `--ssh`.

`host install-stock` preserves the checked stock Tailscale fallback. It
downloads the current stable architecture tarball and published SHA-256.
It checks static ELF linkage before installation. Platform transport skips
that download. Stock binaries are optional tools. They do not replace a
running managed patched node or its verification record. Use
`host start-stock` and `host stop-stock` for that private ephemeral node.
It uses userspace networking, a private socket, private state and
loopback-only HTTP/SOCKS listeners. Then pass its
socket and client path to host setup.

`host install-tools` lists the original optional jq, SSHFS, rsync and
Python prerequisites. `host install-tools --install-deps` installs them
with apt-get only from an authorized root shell or passwordless sudo.
The baseline runtime does not need these optional tools.

`host keys --help` gives the optional API commands. These need curl for
network requests. `warn` needs no network or token. `mint-key` creates a
reusable, ephemeral, preauthorized key with one selected tag. It accepts
1 to 90 days. `--clipboard` supports Windows clip, macOS pbcopy, Wayland
and X11. Keys remain in a private file when no clipboard is available.
`status --save` refreshes private API expiry metadata. API tokens stay in
the operator's administration environment. Do not send them to agents.
The helper refuses redirects and never prints keys or device identifiers.

`keys kill` only counts selected-tag devices by default. A deletion needs
`--yes` and either one private `--device-file`, or explicit
`--all-tagged --tag TAG`. The device must have that tag. Group deletion
removes every matching device. Scope the tag to the intended agents before
using it. Removing a device, revoking a reusable auth key and stopping a
daemon are different operations. For an emergency, the operator can revoke
the auth key, remove the agent devices and remove the precise network/SSH
grants in the administration console. Do not apply a blanket policy.

## Diagnostics and network rules

`host doctor` checks the private node, peer path, SSH login and configured
mount. Set `BRIDGE_LAN_URL` for one explicit LAN probe. Set
`TAILBRIDGE_INTERNET_CHECK_URL` for one explicit ordinary-egress probe.
It does not print credentials or raw server diagnostics. Use the private
node's logs for deeper investigation. Check the exact target, account,
host key, client version, tag ownership, network grant and SSH rule.

Keep upstream proxy and CA settings. Do not disable TLS validation. Do not
change a platform allowlist, bypass its egress proxy or turn off its
firewall. An optional control relay requires an explicit authorized URL
and a compatible operator-supplied service. It does not grant permission
to carry a blocked destination. No relay or policy is provisioned.
DERP-over-WebSocket alone does not establish control-plane compatibility.

Host setup returns 0 on completion, 1 on failure and 2 on invalid input.
Host curl can return 7 when no private transport is available. Node login
can return 2 when approval is pending. No command treats pending approval
as connected. Platform-specific procedures are in
[tailbridge-platforms.md](tailbridge-platforms.md). The feature map and
test limits are in [tailbridge-features.md](tailbridge-features.md).
