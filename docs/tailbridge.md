# tailbridge

Use `host` on the client to reach an SSH server or private service.
Use `cloud` on Linux to install or manage a userspace Tailscale node.
A Linux machine can have both roles.

| Starting point | Next step |
| --- | --- |
| A saved profile | [Run a command](#run-a-command). |
| An existing route or VPN | [Set up a client](#set-up-a-client) with `--transport platform`. |
| A client that needs a private node | [Use a private node](#use-a-private-node) with `--transport own`. |
| A Linux machine that will join the tailnet | [Install a cloud node](#install-a-cloud-node). |
| A Windows, macOS or Linux SSH server | See [platform setup](tailbridge-platforms.md). |

## Use the standalone file

Copy `scripts/tailbridge` to a machine with a POSIX shell. Set
`TAILBRIDGE=./tailbridge` in the directory with the copy. In a checkout,
set `TAILBRIDGE=scripts/tailbridge`. These commands work offline.

```sh
sh "$TAILBRIDGE" --version
sh "$TAILBRIDGE" --help
sh "$TAILBRIDGE" host --help
sh "$TAILBRIDGE" man
sh "$TAILBRIDGE" man platforms
sh "$TAILBRIDGE" man features
sh "$TAILBRIDGE" man patches
```

The standalone file contains all four pages. For a reference to
`tailbridge.md`, use `man`. For the platform, feature and upstream
pages, use `man platforms`, `man features` and `man patches`.

To install the [agent skill](../skills/tailbridge/SKILL.md) for a project,
run these commands in its root. The second command replaces the skill file.

```sh
mkdir -p .agents/skills/tailbridge
sh "$TAILBRIDGE" skill > .agents/skills/tailbridge/SKILL.md
```

For personal use in Codex, save the same output in
`${CODEX_HOME:-$HOME/.codex}/skills/tailbridge/SKILL.md`.
Other agents can use their own skill directories. Give the agent a task
such as "Use the tailbridge skill to check SSH with the current profile."

## Install a cloud node

```sh
sh "$TAILBRIDGE" cloud --ephemeral
```

Use the login URL in a private browser session. Keep it out of shared
logs and messages. The default tag is `tag:cloud-agents`. Use `--tags`
to select tags you can assign. Node enrollment, network grants and SSH
rules are separate. The installer leaves tailnet policy unchanged.
Tailscale SSH is enabled by default. Use `--no-ssh` for a client that
does not need to serve SSH.

The cloud runtime uses Linux, a POSIX shell, ordinary POSIX utilities and
curl or wget for online downloads. It does not require Bash, Python, jq,
a package manager, a compiler or a separate SHA-256 program. Its awk
fallback checks SHA-256 when native hash programs are absent. Podnet needs
a supported Linux architecture and permitted containment capabilities.
Userspace Tailscale needs no TUN device or kernel route changes.
The daemon still uses netlink and a local Unix socket. If the host
denies either operation, see [platform setup](tailbridge-platforms.md).

Managed nodes can expose private loopback listeners with
`--http-proxy-listen 127.0.0.1:1056` and
`--socks5-listen 127.0.0.1:1055`. These are saved per node. The defaults
are disabled. `--no-http-proxy` and `--no-socks5` remove the selections.
Only loopback addresses and valid TCP ports are accepted. The selected
HTTP listener gives `host curl` a direct userspace fallback when podnet
containment is unavailable. Podnet and the stock-node fallback remain
available. No global application proxy setting changes.

Use `--prefix DIR` to select the storage location. The default
`--persistent-identity` keeps enrollment across daemon restarts.
`--ephemeral` keeps identity in memory. An unchanged installation retains
the running daemon. Changes to binaries, the controller or saved settings
can restart it. After a restart, enroll an ephemeral node again.

`--no-login` installs and starts the daemon. Use `cloud up` to enroll
later. Check `cloud status` for `backend=Running`.

For enrollment without a browser, add `--auth-key-file FILE` to the
install command or to `cloud up`. Do not use it with `--no-login`. The
key must be pre-authorized and must permit the saved tags. The
controller copies the key to a private temporary file and gives only
that file to Tailscale. The key is never in argv or output. The
controller does not remove FILE; remove it after enrollment. A
single-use key enrolls an ephemeral node once. After a daemon restart,
enroll again with a new key.

The installed controller `$NODE_PREFIX/bridge.sh` manages its own node
when you give no `--prefix`. The wrappers in `$NODE_PREFIX/bin` also
select the node. `cloud env` prints `PATH` and `TS_SOCKET` for a shell.

Some proxies pass only WebSocket upgrades. Tailscale DERP then fails
with HTTP 426 on a plain upgrade. Use `--derp-ws-stock` to connect to
each DERP region, also the regions of Tailscale, over WebSocket. The
setting is saved with the node and stays through `repair`, `--latest`
and `--refresh-environment`. `--no-derp-ws-stock` removes it. Use
`--derp-ws-regions` only for private regions.

`--persistence auto` uses systemd when available. Otherwise it uses the
detached shell supervisor. The supervisor starts in a new session when
`setsid` is available. Some command runners end the session of a command
after it returns, also its background processes. Select `required` to require systemd or `none`
to use the supervisor. A user service can need systemd lingering to
survive logout. A provider that ends all session processes needs
its own documented daemon or start hook. A filesystem snapshot does not
keep a process alive.

Use `cloud status`, `start`, `stop`, `up`, `env`, `repair` and `uninstall`
through the installed controller. `stop` keeps autostart registration.
`uninstall` removes autostart and keeps private files. Stop and unregister
a node before moving its prefix. Run `repair` after the move. Give each
machine a distinct node identity.

## Versions, checksums and offline use

| Mode | Behavior |
| --- | --- |
| Default | Use the selected reviewed pins, or retain the selected installed/bundle versions. |
| `--latest` | Resolve current published releases and fresh checksums. |
| `--refresh-checksums` | Keep selected versions and fetch fresh manifests. |
| `--redownload` | Fetch bytes even when installed bytes match. |
| `--bundle DIR --offline` | Verify the exact local payload without HTTP. |
| Adjacent prepared bundle | Use the portable pin unless an explicit refresh/latest choice overrides it. |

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
sh "$TAILBRIDGE" cloud prepare --latest --output ./payload
sh "$TAILBRIDGE" cloud plan --offline --bundle ./payload
sh ./payload/tailbridge cloud --offline --bundle ./payload --no-login
```

The offline plan verifies the bundle and prints the selected architecture
and versions. It needs no download or node directory. Add
`--lock-sha256 HEX` to check an independent lock digest. Use the same
digest when installing.

Preparation does not start a node. A payload contains no node identity or
credentials. Preserve the complete directory and its independent lock
digest during transport. Offline signature checks need local trusted-root
material. Offline installation does not make later enrollment possible
without permitted network access.

## Set up a client

The profile stores the client configuration. Setup leaves the remote
SSH server unchanged. Use a separate directory for each destination.
Set these variables in the client shell.

| Variable | Value |
| --- | --- |
| `TARGET` | Server name or address reachable from the client |
| `TARGET_USER` | Login account on the server |
| `PRIVATE_KEY_FILE` | Path to an unencrypted SSH user key for batch login |
| `TRUSTED_HOST_KEY_FILE` | Path to one public host key from a trusted source, in OpenSSH public key format |

Setup copies the user key into the private profile. Keep the server's
private host key on the server. If an existing route or VPN reaches the
server, run this example. Platform mode starts no daemon.

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/bridge-work"
sh "$TAILBRIDGE" host setup --transport platform \
  --target "$TARGET" --user "$TARGET_USER" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
```

The default SSH port is 22. Use `--port PORT` to select another port.
For a client that cannot create Unix sockets, add `--no-ssh-mux`.
This opens a separate SSH connection for each command. Use `--ssh-mux`
to restore automatic connection sharing. A long control socket path
or a socket error can prevent sharing. Each setup selects a new control
path so a previous login cannot supply a different profile's connection.

If the platform uses a CONNECT proxy, add `--connect-proxy HOST:PORT`.
Omit credentials from the proxy address. CONNECT uses ncat, OpenBSD nc
or an optional Python 3 relay. SSH still verifies the server key.

## Use a private node

Set the client variables from [client setup](#set-up-a-client).
For an existing private node, go directly to setup. Supply the node's
`--socket PATH` and `--tailscale BIN` if it lives outside the profile.
For a new node, run these commands on the Linux client.

```sh
export TAILBRIDGE_HOST_PREFIX="$HOME/.local/share/bridge-work"
sh "$TAILBRIDGE" host install --ephemeral
```

`host install` starts a node under the profile's `node` directory with
`--no-login`. For browser login, run the installed controller.

```sh
"$TAILBRIDGE_HOST_PREFIX/node/bin/tailbridge" cloud up
```

For key enrollment, skip the browser step. Add `--auth-key-file FILE`
to the setup command below. The key must permit the enrollment tag.
Use `--tag TAG` for a tag other than `tag:cloud-agents`. Setup passes
the key to Tailscale through a private temporary file.

```sh
sh "$TAILBRIDGE" host setup --transport own \
  --target "$TARGET" --user "$TARGET_USER" \
  --ssh-auth key --key-file "$PRIVATE_KEY_FILE" \
  --host-key-file "$TRUSTED_HOST_KEY_FILE" --health
```

## Choose SSH authentication

For Linux Tailscale SSH, replace `--ssh-auth key --key-file FILE` with
`--ssh-auth tailscale`. With own transport and a peer IP address, setup
can pin a peer key from the private LocalAPI. When it has no trusted peer key,
supply `--host-key-file`. `--trust-on-first-use` explicitly permits the
first connection to pin a key. Repeated setup keeps that pin. A changed
server key requires a new trusted-key decision. Tailscale SSH is not a
Windows SSH server.

Key mode requires a supported post-quantum key exchange by default.
Setup queries the client's supported algorithms. It does not put unknown
algorithms in the SSH configuration. With `--no-pq`, the client prefers
post-quantum exchange but permits classical exchange.
Post-quantum exchange does not imply a post-quantum host or user key.
ML-DSA key support must match at both ends. Compare client and server
OpenSSH versions when a supported key type still fails.

## Run a command

Export `TAILBRIDGE_HOST_PREFIX` again in a new shell for a custom profile.
Select a command for the remote shell or service.

```sh
sh "$TAILBRIDGE" host sh 'uname -s'
sh "$TAILBRIDGE" host sh -f ./task.sh
sh "$TAILBRIDGE" host ps 'Get-Date'
sh "$TAILBRIDGE" host ps -f ./task.ps1
sh "$TAILBRIDGE" host curl --fail --max-time 15 "$SERVICE_URL"
sh "$TAILBRIDGE" host doctor
```

`sh` sends the script on stdin. It uses remote Bash when present and
remote POSIX sh otherwise. The script cannot also read data from stdin.
`ps` sends UTF-8 code as base64 on stdin to avoid Windows command-line
limits. It keeps stdout, stderr and exit
status separate. Output loses carriage returns. To return a native
program's code from PowerShell, end that script with `exit $LASTEXITCODE`.
`host ps` needs a PowerShell default SSH shell. Both commands return the remote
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

`host env` prints the selected profile exports. To switch profiles,
set `TAILBRIDGE_HOST_PREFIX` to the next profile and run `host doctor`.
Direct SSH programs read their own arguments. Load the exports in a
subshell to keep them local to one transfer. Choose the command you need.

```sh
(
  . "$TAILBRIDGE_HOST_PREFIX/env" || exit 1
  "$BRIDGE_SSH" -F "$BRIDGE_SSH_CONFIG" host
  sftp -F "$BRIDGE_SSH_CONFIG" host
  scp -F "$BRIDGE_SSH_CONFIG" ./input host:input
  rsync -e "$BRIDGE_SSH -F $BRIDGE_SSH_CONFIG" ./input host:input
)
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
libraries, make, readelf, base64 and tar. Set `TMPDIR` to an executable
volume with space for the build. Use
`BRIDGE_BUILD_CPPFLAGS` and `BRIDGE_BUILD_LDFLAGS` for private static
dependency paths. An optional `--install-deps` uses apt-get as
root or with passwordless sudo. Distribution development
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

`host install-tools` lists the optional jq, SSHFS, rsync and
Python prerequisites. `host install-tools --install-deps` installs them
with apt-get as root or with passwordless sudo.
The baseline runtime does not need these optional tools.

`host keys --help` gives the optional API commands. These need curl for
network requests. `warn` needs no network or token. `mint-key` creates a
reusable, ephemeral, preauthorized key with one selected tag. It accepts
1 to 90 days. `--clipboard` supports Windows clip, macOS pbcopy, Wayland
and X11. Keys remain in a private file when no clipboard is available.
`status --save` refreshes private API expiry metadata. Keep API tokens on
the administration machine.
The helper refuses redirects and never prints keys or device identifiers.

`keys kill` only counts selected-tag devices by default. A deletion needs
`--yes` and either one private `--device-file`, or explicit
`--all-tagged --tag TAG`. The device must have that tag. Group deletion
removes every matching device. Scope the tag to the intended agents before
using it. Removing a device, revoking a reusable auth key and stopping a
daemon are different operations. For an emergency, the operator can revoke
the auth key, remove the agent devices and remove the precise network/SSH
grants in the administration console.

## Diagnostics and network rules

`host doctor` checks the private node, peer path, SSH login and configured
mount. Set `BRIDGE_LAN_URL` for one explicit LAN probe. Set
`TAILBRIDGE_INTERNET_CHECK_URL` for one explicit ordinary-egress probe.
It does not print credentials or raw server diagnostics. Use the private
node's logs for deeper investigation. Check the exact target, account,
host key, client version, tag ownership, network grant and SSH rule.

The installer saves the upstream proxy and CA settings. TLS verification,
firewall rules and platform egress limits still apply. Use
`--control-relay HTTPS_URL` for a compatible transport. Test the control
connection and the peer path separately. DERP over WebSocket affects
the peer path.

For `--control-relay https://tcp.ssh.relay.ajam.dev`, Tailbridge checks
`tailscaled userspace --capabilities`. One trailing slash is optional.
If the output includes the word `daemon-relay-mint-v1`, the userspace
daemon obtains and renews relay access itself. It keeps the saved proxy
and CA settings. It starts no local podnet relay. Tailscale login and
device approval still apply.

A permanent native relay failure stops the supervisor. Check access and
certificate trust before you start it again. If activation fails for this
reason, Tailbridge restores any previous installation and leaves it stopped.
Older daemons and other relay URLs use the podnet transport.
No relay is selected by default.

Fresh installs use `tailscale-ws-1.106.5.6`. This release supports native
relay admission. Existing installations and bundles keep their pins.
For an online upgrade, run the new script with `install`, the existing
`--prefix` and `--tailscale-tag tailscale-ws-1.106.5.6`.
Use `--require-signature` with Cosign to verify the publisher.

See the public [Tailscale relay guide](https://tcp.ts.relay.ajam.dev/llms.txt)
and [SSH relay guide](https://tcp.ssh.relay.ajam.dev/llms.txt) for service
details. Pass the service base URL, without `/llms.txt`, to the controller.
Use `--no-control-relay` to restore the original transport.

Host setup returns 0 on completion, 1 on failure and 2 on invalid input.
Host curl can return 7 when no private transport is available. Node login
can return 2 when approval is pending. No command treats pending approval
as connected. Platform-specific procedures are in
[tailbridge-platforms.md](tailbridge-platforms.md). The feature map and
test limits are in [tailbridge-features.md](tailbridge-features.md).
