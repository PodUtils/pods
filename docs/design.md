# pods design

This document specifies the planned installer contract. It does not state that all
commands are implemented. Each command must reject unsupported operations
with a true error. The executable name is `pods`. Reserve `pod` for existing
tools. Do not install a `pod` alias.

## Command grammar

```text
pods [--prefix DIR] [--offline] [--json] COMMAND
pods install TOOL[@VERSION]... [--target TRIPLE]
pods pin TOOL VERSION
pods update [TOOL...] [--trial-command FILE]
pods rollback [TOOL...] [--generation ID]
pods list [--json]
pods sync --lockfile FILE [--trial-command FILE]
pods bundle create --lockfile FILE -o bundle.tar.gz
pods bundle create --lockfile FILE --output DIR
pods bundle install bundle.tar.gz [--lock-sha256 SHA256]
pods bundle install --bundle DIR [--lock-sha256 SHA256]
pods verify [TOOL...] [--json]
pods man [COMMAND]
pods --version
```

`--prefix` selects one installation. A command must use that selection for
all reads and writes. The default is a per-user data directory. A root
shell can select a system prefix explicitly. Do not call `sudo`. Windows
uses the current account's local application data directory. Linux uses
`$XDG_DATA_HOME/pods`, or `$HOME/.local/share/pods`. macOS uses the current
account's application support directory.

`install` selects releases from a signed index. A version after `@` selects
that exact version. A bare tool selects the newest permitted release for
the target. `pin` records an exact version. `update` preserves pins unless
the caller changes them. `rollback` selects a previous verified generation.
It must obey the signed rollback floor. `list` reports installed tools,
pins, target triples and the active generation.

`sync` installs the exact set in a lockfile. It must not resolve a newer
version or another target. `bundle create` collects every locked artifact
and its verification inputs. `bundle install` uses these inputs without
HTTP, DNS, Rekor or other network access. `verify` checks installed bytes
against verified installation records. It does not change an installation.

Options that conflict must fail. Unknown options must fail. A command must
complete checks before it changes the active generation. A diagnostic must
fit on one line. Progress and diagnostics use stderr. Machine output uses
stdout. A command must never put a secret in either stream.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | The requested operation completed. |
| 1 | An internal or operating system operation failed. |
| 2 | Command syntax or input format is invalid. |
| 3 | Integrity, publisher identity or signature verification failed. |
| 4 | The selected tool, version or generation does not exist. |
| 5 | The target or a required host capability is unsupported. |
| 6 | A pin, signed rollback floor or active lock prevents the operation. |
| 7 | A required permitted network request failed. |
| 8 | Recovery needs operator action after an interrupted transaction. |

An unsupported planned operation must return 5. An unknown command in the
bootstrap CLI can return the syntax code 2. This document does not add
these commands to that bootstrap. It must not return success. Signals
use the host's normal termination status. JSON errors must use the same
code as text errors.

## Installation layout

```text
PREFIX/
  bin/                    tool entry points
  active                  atomic active-generation selector
  generations/ID/         immutable installed set and verification records
  artifacts/SHA256/       verified artifact bytes
  pins.toml               exact operator pins
  transactions/ID/        staged files and recovery record
  locks/                  installation-wide writer lock
```

Use a process lock for each writer. Readers use the active generation.
Stage a complete generation in the same filesystem. Flush its files and
directory metadata before replacement. Switch the selector with one
atomic operation. Windows must use the corresponding atomic filesystem
operation. Detect unsupported filesystems before activation.

Keep previous generations for explicit rollback. Never overwrite a
verified artifact in place. A tool entry point must resolve through one
generation. It must not select each binary separately during an update.
Reject links, traversal, duplicate archive names and writes outside the
prefix. Check ownership, writable ancestors, executable storage and space
before extraction. Use `pod-beneath`, `pod-extract` and `pod-hostprobe` for
these checks where supported. No extracted hook runs during installation.

An interrupted transaction must recover from its private journal before a
new write. A read must report recovery state. It must not silently select
an incomplete generation.

## pods.lock schema 1

The proposed wire format is UTF-8 TOML. The root has `schema` and `tools`.
`schema` is the integer `1`. `tools` is an array of tables. Each table has
exactly these string fields:

| Field | Contract |
| --- | --- |
| `tool` | Canonical tool name from the signed release index. |
| `version` | Exact release version. No ranges, branches or `latest`. |
| `target_triple` | Exact published target triple. No host inference. |
| `sha256` | Lowercase hexadecimal SHA-256 of the binary artifact. |
| `sigstore_digest` | Lowercase hexadecimal SHA-256 of the Sigstore verification bundle. |
| `source_url` | Exact HTTPS artifact URL. No credentials or fragment. |

```toml
schema = 1

[[tools]]
tool = "example-tool"
version = "v1.2.3"
target_triple = "x86_64-unknown-linux-musl"
sha256 = "0000000000000000000000000000000000000000000000000000000000000000"
sigstore_digest = "1111111111111111111111111111111111111111111111111111111111111111"
source_url = "https://releases.example.invalid/example-tool-v1.2.3.tar.gz"
```

The example has placeholder digests. It is not an installable lockfile.
Sort tables by `(tool, target_triple)` when writing. Reject unknown root
or table fields, duplicate keys, duplicate `(tool, target_triple)` pairs,
empty names, invalid digests and unsupported schema values. Reject target
triples that cannot map to a published artifact. Do not repair invalid
input. A lockfile can include several targets. `sync` must select an
explicit target when more than one target can apply. It must not download
another target as a fallback.

The lockfile pins bytes. It does not create publisher trust. Verify its
artifact digest, signed release index, Sigstore identity and bundle digest
against the configured publisher trust root. A source URL cannot override
that trust. Keep minimum-version floors in the signed release index.
An older lockfile cannot lower a floor.

`podinit` must use the same canonical parser and validation rules.
[COORD-001](https://github.com/PodUtils/pods/issues/3) proposes this field
list and requests shared parser routing. Acceptance and parser ownership
are pending. Do not claim cross-project compatibility until both projects
accept and test the same contract. A schema change needs another COORD
agreement before implementation.

## Offline bundle contract

A bundle can be a directory or a canonical `.tar.gz` archive. The archive
uses relative member names, stable ordering and normalized metadata. Read
and validate its member table before safe extraction into private staging.
Reject links, traversal, duplicate names and writes outside staging. A
bundle contains the canonical lockfile, exact artifacts, signed release
indexes, Sigstore bundles and pinned trusted-root material needed by the
offline verifier. Use relative names. Include a canonical manifest with
the size and SHA-256 of every payload file. A separate lock digest can pin
the manifest during transport. The caller must obtain this digest through
an independent trusted channel when it needs that assurance.

Reject unknown required schemas, missing or duplicate files, digest
mismatches, extra executable payloads, links and traversal. Verification
must finish before activation. Keyless verification must check the
certificate identity, issuer, signature, signed transparency-log material
and trusted-root policy offline. Do not disable a verification stage when
the network is absent. A checksum alone is not a publisher signature.

`podinit` and `pods` must accept the same bundle verification inputs.
Coordinate this contract before implementation. Bundle format acceptance
is separate from CLI design acceptance.

## Multi-tool transactions and rollback floor

Resolve and verify the complete requested set first. Apply a signed
minimum-version floor before staging. Reject an index with an invalid
signature or an unorderable version. Never infer a floor from an unsigned
CLI value. Shared floor comparison belongs in `pod-release`.

Run trial commands only from an explicitly supplied file. Run them against
the staged generation with a bounded time and explicit environment. Do
not run a trial command embedded in an artifact or release index. A failed
trial discards the new generation. A failed activation restores the
previous complete generation and records recovery state. A multi-tool
failure must not leave a mixture of old and new tools.

Confirm a tagged `pod-release` floor API before implementation. Request an
extension through COORD when the needed shared API is absent.

## JSON contracts

Every JSON object has `schema: 1`. Emit one complete JSON document. Preserve
array ordering. Do not interleave progress output.

`list --json` returns `tools` and `generation`. Each tool has `tool`,
`version`, `target_triple`, `sha256`, `pinned` and `generation`.
`verify --json` returns `ok` and `tools`. Each result has `tool`, `version`,
`target_triple`, `status` and `reason`. Status is `verified`, `missing`,
`modified`, `untrusted` or `unreadable`. A failed audit returns 3. An
unreadable installation returns 1 when the audit cannot complete.

A write command returns `operation`, `changed`, `generation` and `tools`.
A failed command returns `error` with `code`, `kind` and `message`.
`kind` uses a stable lowercase identifier. Messages remain one line.
Do not emit local account names, host identities, private paths or secrets.

## Implementation boundaries and proof

Use Rust 2024 and the current tagged PodUtils toolchain. Take shared
crates from a git tag. Linux release binaries use musl. Verify absence of
`PT_INTERP` and `DT_NEEDED` on every Linux release asset. Keep each source
file at or below 500 lines.

Use `pod-manual` for CLI documentation and the manual. Use `pod-release`
for release and Sigstore verification. Use table-driven fault tests for
invalid schemas, publisher identity mismatch, stale floors, broken links,
traversal, interrupted activation, trial failure and full-set rollback.
Test Windows atomic replacement separately. Use constrained-host profiles
and blind QA before a release claim.

`tailbridge` is a separate POSIX shell tool. Its private node manifest is
not `pods.lock`. Its checksum-only mode must not be described as the
verified `pods` installer contract.
