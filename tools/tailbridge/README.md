# tailbridge source

The shipped entry point is `scripts/tailbridge`. It contains all runtime
helpers and operator manuals. It needs no source checkout after copying.

| Files | Purpose |
| --- | --- |
| `cloud-*.sh` | Verified payloads, private node lifecycle and recovery. |
| `host-*.sh` | Explicit host profiles, remote commands and optional tools. |
| `json.awk`, `sha256.awk` | Portable parsing and hashing fallbacks. |
| `dispatch.sh` | Portable command selection. |
| `build.sh` | Deterministic standalone-file generation. |

Edit the source module or canonical document. Then run:

```sh
sh tools/tailbridge/build.sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```

Each editable source file stays below 500 lines. The generated distribution
contains those sources and can exceed that limit. Never edit the generated
file directly. A stale distribution fails the generation check.

Canonical operator documents are in `docs/tailbridge*.md`. The canonical
skill is `skills/tailbridge/SKILL.md`. Keep each feature and fallback in
the feature map. Keep shim removal checks in the upstream contract.

## Check platform SSH on Linux

Use an ordinary account with a writable home, Python 3, libseccomp2 and
OpenSSH client and server binaries. The test runs its own loopback server
on an ephemeral port. It uses a private key directory and removes it on
exit. A process filter denies Unix sockets to the test client. The test
also changes the host and user keys while an SSH master stays connected.

```sh
python3 -B tests/tailbridge/platform_ssh.py
python3 -B tests/tailbridge/platform_ssh.py --trials 15 --mib 16
```

The second command also measures raw SSH and tailbridge. Add
`--baseline FILE` for a standalone copy from before port selection.
The test supplies its port through the old private configuration.
Each trial checks the exact length, SHA-256 and exit status. JSON gives
the median, p95 and samples. First-byte time includes connection setup.
Stream rate excludes it. These measurements cover the loopback path.

## Check native startup on Linux

Use a trusted bundle prepared for the local CPU. The test uses the real
binaries with memory state, no login and no systemd unit. It denies each
socket family in a separate process. Run the positive control on a host
that permits both families.

```sh
python3 -B tests/tailbridge/native_startup.py "$BUNDLE"
```
