# pods

`pods` is the umbrella installer for PodUtils tools. It installs, pins,
verifies, updates and rolls back released PodUtils binaries in a user
prefix with no root privilege.

## Status

The Rust workspace provides the CLI manual, static build checks, shared
host-class labs, and release tooling. Installer command implementation
remains in T-003 through T-007. See the
[beta notes](docs/releases/v0.1.0-beta.1.md) for downloads and verification.

## tailbridge

Copy [scripts/tailbridge](scripts/tailbridge) to a machine with a POSIX
shell. The file includes the commands, manuals and agent skill.

| Task | Command from a checkout |
| --- | --- |
| Run a command with an existing profile | `sh scripts/tailbridge host sh 'uname -s'` |
| Check the SSH connection | `sh scripts/tailbridge host doctor` |
| Configure a client | `sh scripts/tailbridge host --help` |
| Enroll a temporary Linux node | `sh scripts/tailbridge cloud --ephemeral` |
| Read the agent procedure | `sh scripts/tailbridge skill` |

For an existing route or VPN, use `host setup --transport platform`.
For a private Tailscale node, use `--transport own`. The Linux installer
uses reviewed release pins. Use `--latest` for current releases or a
prepared bundle for offline installation.

Run `sh scripts/tailbridge man` for the [manual](docs/tailbridge.md).
Add `platforms`, `features` or `patches` for a specific topic.
See the [skill](skills/tailbridge/SKILL.md), [feature map](docs/tailbridge-features.md)
and [verification record](docs/tailbridge-validation.md).

## Development checks

```sh
sh scripts/check.sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```

See [host-class checks](docs/lab.md) and the
[installer contract](docs/design.md).

## Planned capabilities

* Install, pin, update, roll back and list PodUtils tools from signed
  release indexes (`pods install`, `pods pin`, `pods update`,
  `pods rollback`, `pods list --json`) on Linux, macOS and Windows
  (GitHub #1, T-003).
* Pin deterministic fleet tool sets in hermetic `schema = 1` lockfiles
  (`pods.lock`) shared with `podinit`, applied with
  `pods sync --lockfile pods.lock` (GitHub #2, T-004).
* Export and install offline airgapped `.tar.gz` bundles
  (`pods bundle create` and `pods bundle install`) with offline keyless
  Sigstore verification before safe `openat2` extraction (GitHub #2,
  T-005).
* Enforce compiled-in signed minimum-version rollback floors from
  `pod-release` and perform atomic multi-tool upgrades with trial-exec
  verification and automatic rollback (GitHub #2, T-006).
* Audit installed binaries against `pods.lock` with `pods verify --json`
  for digest drift, write permissions (`go-w`), `exec` mountability and
  SELinux context (GitHub #2, T-007).

## Relationship to PodUtils

* `PodUtils/podcrates`: provides shared `pod-*` crates (`pod-release`,
  `pod-extract`, `pod-beneath`, `pod-hostprobe`, `pod-core`, `pod-manual`,
  `pod-lab`, `pod-todo`).
* `PodUtils/podinit`: shares the `pods.lock` schema and consumes offline
  bundles during zero-inbound host bootstrap.
* `PodUtils/podssh`, `PodUtils/podnet`, `PodUtils/podvm`,
  `PodUtils/podrunner` and `PodUtils/static-pkgs`: release targets that
  `pods` installs, verifies and rolls back.

## Documents

* [Agent rules](AGENTS.md)
* [Session handoff](docs/HANDOFF.md)
* [Owner decisions](docs/decisions.md)
* [Hosted sessions](docs/hosted-sessions.md)
* [Maintenance](docs/maintenance.md)
* [Work progress](TODO/PROGRESS.md)
* [Roadmap](TODO/ROADMAP.md)
* [Security](SECURITY.md)

## License

0BSD (`LICENSE`).
