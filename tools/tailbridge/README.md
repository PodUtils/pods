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


## Measure host SSH

Run the optional benchmark on a POSIX host with Python 3, OpenSSH client
and server, and an account that permits key login. It starts a private
server on an ephemeral loopback port. It does not use a tailnet, DERP,
a proxy or an existing SSH connection.

```sh
python3 tests/tailbridge/bench-host-ssh.py --trials 21 --mib 16
```

Use `--baseline FILE` to include another standalone build. Each round
compares the same payload and SSH configuration against raw SSH. The
first-byte time includes a new SSH connection and shell startup. The
stream rate excludes startup. Each trial checks the byte count, SHA-256
and remote exit status. The JSON includes raw trials, p50, and nearest-rank
p95 first-byte latency. Do not treat loopback results as tailnet performance.
