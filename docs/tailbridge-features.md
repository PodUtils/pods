# tailbridge feature map

Use `host` on the client. Use `cloud` to manage a Linux node.
A client profile stores SSH settings. A node prefix stores the daemon,
binaries and state. Neither uses `pods.lock`.

## Client commands

| Source capability | tailbridge interface |
| --- | --- |
| Setup/install hook | `host install`, `host setup` or `host up`. |
| Hook never blocks a session | Explicit `host up --best-effort`. Ordinary setup returns true errors. |
| Disabled hook | `BRIDGE_MODE=off` with `host up`. |
| Own userspace tailnet | `host install` and selected private socket; stock fallback below. |
| Platform-owned VPN | `host setup --transport platform`; starts no daemon. |
| Ephemeral auth-key enrollment | Setup or cloud `--auth-key-file`, or `BRIDGE_TS_AUTHKEY` secret. |
| Browser approval without API key | `cloud --ephemeral`, or persistent enrollment. |
| Scoped tag and session hostname | `--tag` for key enrollment; cloud `--tags` and explicit `--hostname`. |
| Control protocol on port 443 | Managed and stock daemon `TS_FORCE_NOISE_443=true`. |
| Disable upstream log upload | Managed default; stock `BRIDGE_TS_NOLOGS`. |
| Private socket and transient state | Managed ephemeral state; stock `start-stock` uses `--state=mem:`. |
| Existing-daemon reuse | Managed unchanged rerun; stock boot ID, pid and process-start identity check. |
| Local SOCKS and HTTP listener | Cloud `--socks5-listen`/`--http-proxy-listen`, or stock `BRIDGE_SOCKS_ADDR`/`BRIDGE_HTTP_ADDR`; loopback only. |
| Accept approved subnet routes | Explicit setup `--accept-routes` for auth-key enrollment. Policy approval remains external. |
| OpenSSH user-key login | Setup `--ssh-auth key` with a private key file. |
| Tailscale SSH without user key | Setup `--ssh-auth tailscale` for a supported Linux host. |
| Trusted host key pin | `--host-key-file`, or `BRIDGE_SSH_HOSTKEY`. |
| Peer-key lookup | Tailscale SSH own transport reads private LocalAPI peer keys. |
| First-use key pin fallback | Explicit `--trust-on-first-use`; retain pin on rerun. |
| Client key-algorithm detection | Query `ssh -Q key` before key-mode setup. |
| User-key algorithm selection | Query the private key's public type; keep RSA negotiation defaults. |
| Supported PQ algorithm selection | Query `ssh -Q kex`; intersect preferred PQ algorithms. |
| PQ-only key-mode exchange | Key mode requires PQ by default. `--no-pq` keeps the PQ preference and permits classical exchange. |
| PQ preference with Tailscale SSH | Prefix the supported list to the client defaults. |
| ML-DSA version compatibility | Version check in `host doctor`; client/server guidance in the manual. |
| SSH port | `--port PORT` selects a TCP port from 1 to 65535. The default is 22. |
| SSH connection sharing | `--ssh-mux` uses a private control socket when available. `--no-ssh-mux` opens a connection per command. |
| Own-node TCP transport | Private `tailscale nc` ProxyCommand. |
| Platform CONNECT transport | Explicit proxy and ncat, OpenBSD nc, or optional embedded Python 3 relay. |
| Direct platform transport | Use the selected permitted network path without a ProxyCommand. |
| `host-sh` literal/file/stdin | `host sh CODE`, `-f FILE`, or `-`; Bash with POSIX sh fallback. |
| `host-ps` literal/file/stdin | `host ps CODE`, `-f FILE`, or `-`; UTF-8/base64 through stdin. |
| Windows long-script fallback | Stdin transfer for every size; no script payload in argv. |
| Windows plain separated output | Stream both outputs through private FIFO filters, remove CR, and retain SSH/remote status. |
| Host HTTP proxy first | `host curl` uses the selected loopback HTTP listener. |
| Podnet HTTP fallback | Retry only a connection failure, through the selected LocalAPI socket. |
| Platform proxy HTTP | Scoped curl `--proxytunnel` with the explicit proxy. |
| Ordinary internet preserved | No global proxy replacement; optional ordinary-egress probe. |
| HTTP CONNECT byte relay | Preserve binary bytes, buffered reply data and stdin half-close. |
| Read-only SSHFS | Setup mount options and `host mount`. |
| Stale mount recovery | Check configured mount table; unmount and retry that point only. |
| Missing-FUSE fallback | SFTP, SCP or rsync through the private SSH configuration. |
| Health check and latency | `--health`, `host doctor`; bounded node ping and SSH login. |
| Optional LAN health | Explicit `BRIDGE_LAN_URL`. |
| Optional ordinary-internet check | Explicit `TAILBRIDGE_INTERNET_CHECK_URL`. |
| Fresh-shell environment | Private profile loads on every host operation; `host env` exports selection. |
| Lazy setup when a hook is absent | `BRIDGE_MODE=on` lets a helper create a missing profile from explicit environment selections. |
| Shell and harness export files | Optional `BRIDGE_ENV_FILE` and `CLAUDE_ENV_FILE`; no secrets. |
| Stock Tailscale current stable | `host install-stock`, architecture mapping and upstream SHA-256. |
| Stock daemon start/stop | `host start-stock`, `host stop-stock`; selected private process only. |
| Win32 OpenSSH release mapping | `host install-ssh --source win32`. |
| Upstream OpenSSH fallback | Failed Win32 resolution falls back to the portable upstream listing. |
| Explicit portable version pin | `host install-ssh --version VERSION`. |
| Existing system SSH client | `host install-ssh --source system`, or setup `--ssh`. |
| Checked source build | Release-note SHA-256, musl/static dependencies, then ELF interpreter/dependency checks. |
| Optional package installation | Explicit `host install-tools --install-deps`, or source-build `--install-deps`, uses apt-get as root or with passwordless sudo. |
| Optional podnet installation | Cloud verified payload includes podnet; no unchecked installer download. |
| SSHFS/rsync prerequisites | Use the host package manager or `host install-tools --install-deps`. |
| Tailscale auth-key mint | `host keys mint-key`, selected tag, 1..90 days. |
| API token environment/file fallback | `TS_API_KEY`, then selected token file or private home token file. |
| Key clipboard fallback chain | clip.exe, pbcopy, wl-copy, xclip; private file remains. |
| Private key metadata | Selected `--meta` file, private by default; never commit it. |
| Live API-token expiry | `host keys status --save`. |
| Tagged-device inventory | `host keys status` or `kill`; count without identifiers. |
| Offline expiry warning | `host keys warn`, no API request or token. |
| Individual device removal | `kill --device-file FILE --yes`; verify selected tag. |
| Tag-group emergency removal | `kill --all-tagged --tag TAG --yes`; explicit group selection. |
| Redirect refusal for API keys | Fixed HTTPS API origin; no redirects. |

## Environment compatibility

| Source setting | Result |
| --- | --- |
| `BRIDGE_MODE` | `host up` hook enable/disable. Explicit `host setup` always runs. |
| `BRIDGE_TS_AUTHKEY` | Key enrollment through a private temporary file. Prefer `--auth-key-file`. |
| `BRIDGE_HOST_IP`, `BRIDGE_HOST_USER` | Explicit host/account defaults for setup. |
| `BRIDGE_SSH_PORT` | SSH port. The default is 22. |
| `BRIDGE_SSH_MUX` | Set 1 for automatic sharing or 0 for separate SSH connections. |
| `BRIDGE_SSH_AUTH` | Key or Tailscale SSH default. |
| `BRIDGE_SSH_KEY_B64`, `BRIDGE_SSH_HOSTKEY` | Secret user-key input and public host-key input. Prefer private/trusted files. |
| `BRIDGE_TAILNET` | Own or platform default. |
| `BRIDGE_CONNECT_PROXY` | Platform HTTP CONNECT proxy. |
| `BRIDGE_TAG` | Key enrollment and API tag default. New default is `tag:cloud-agents`. |
| `BRIDGE_SESSION_ID` | `host install` derives a sanitized hostname unless `--hostname` is explicit. Stock start saves it for key enrollment. |
| `BRIDGE_MOUNT_PATH`, `BRIDGE_MOUNT_DIR`, `BRIDGE_MOUNT` | Selected remote files, local mount and mount opt-out. |
| `BRIDGE_HEALTH` | Optional setup health check; `--health`/`--no-health` override it. |
| `BRIDGE_TS_NOLOGS` | Stock daemon log-upload choice. Managed daemon disables upload. |
| `BRIDGE_RUN_DIR` | Host profile directory fallback. Prefer `TAILBRIDGE_HOST_PREFIX`. |
| `BRIDGE_SOCKS_ADDR`, `BRIDGE_HTTP_ADDR` | Stock loopback listeners; HTTP address also supplies host-curl proxy default. |
| `BRIDGE_ENV_FILE` | Append nonsecret profile exports when explicitly selected. |
| `CLAUDE_ENV_FILE` | Append the same nonsecret profile exports. |
| `BRIDGE_SSH_BIN`, `BRIDGE_SSH` | Explicit OpenSSH client selection. |
| `BRIDGE_SOCKET` | Explicit own-node socket default. |
| `BRIDGE_HTTP_PROXY` | Explicit loopback own-node HTTP proxy. |
| `BRIDGE_SSH_CONFIG`, `BRIDGE_MNT` | Explicit external private SSH configuration and mount selection; `host env` exports the effective values. |
| `TAILBRIDGE_ENV_PREFIX` | Source profile of generated exports. Switching profiles clears stale generated SSH, socket and mount settings. |
| `BRIDGE_LAN_URL` | Service URL for the LAN health check. |
| `BRIDGE_OPENSSH_SOURCE`, `BRIDGE_OPENSSH_VERSION` | Optional static-client source and version. |
| `BRIDGE_PODNET`, `PODNET_VERSION` | The cloud payload supplies podnet. `host install` maps `PODNET_VERSION` unless `--podnet-tag` is explicit. No unchecked optional install script. |
| `TS_API_KEY`, `TS_BRIDGE_META` | Optional administrative token and private key-metadata path. |

Keep key metadata, device identifiers and credentials private.
Use `--tag tag:cloud-agent` if the policy uses the singular tag.
The default is `tag:cloud-agents`. Setup leaves policy unchanged.

## Linux node commands

The cloud namespace retains version selection, fresh manifests,
redownload, architecture selection, native/awk hashing, optional/required
cosign, asset-digest comparison, movable offline bundles, lock-digest
pins, root/rootless prefixes, unknown-uid helpers, userspace networking,
durable/ephemeral identity, unchanged-daemon reuse, system/user services,
detached supervision, relocation/repair, proxy/CA capture, environment
refresh, controller wrappers, tailnet-exec, explicit control relay,
private DERP WebSocket choices, trial activation and activation rollback.

Sealed rootless containers can give a process an empty supplementary
group list while the account database lists groups. A rootless daemon
cannot change its groups. The node's `id` helper reports the groups of
the daemon process to Tailscale SSH, so a login as the daemon's account
succeeds. `--derp-ws-stock` selects DERP over WebSocket for each region.
Cloud `--auth-key-file` enrolls a node with a pre-authorized key.

For the selected SSH relay origin, a daemon with `daemon-relay-mint-v1`
manages relay access and renewal. Other relay selections and older
daemons retain the private podnet proxy. A permanent native failure
stops retries and prevents a switch to the proxy.

Reviewed default pins replace an unbounded implicit newest selection.
`--latest` retains current-release discovery. Bundles retain both the
standalone name and the original cloud installer compatibility name.
The cloud release tests cover the retained state and failure paths.

## Proof limits

`tests/tailbridge/host-suite.sh` uses fake SSH, HTTP and API programs. It
does not enroll a node or modify a real host. `host-connect.py` uses a
loopback stand-in to check binary transport, buffered response bytes,
half-close, rejection and oversized responses. Python is optional for
the runtime CONNECT fallback. Its isolated test needs Python.

These tests do not prove live Windows PowerShell, real SSHFS/FUSE, real
systemd boot/logout, other architectures, source-build dependency
availability, clipboard desktop access or a provider's network policy.
The separate `platform_ssh.py` test uses a real loopback OpenSSH server
and a process filter. It checks both fresh TCP connections and sharing.
