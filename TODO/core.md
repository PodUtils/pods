Core installer commands, hermetic lockfiles, offline bundles, rollback
floor enforcement, atomic upgrades and integrity verification for `pods`.

# T-003: Umbrella installer commands install, pin, update, rollback and list --json (GitHub #1)

**Source:** GitHub #1
**Category:** feature
**Milestone:** M1
**Priority:** P1
**Effort:** L
**Status:** open

## Problem

cfb ask A-X-24 requires one umbrella installer for all PodUtils tools,
like rustup: install, pin, verify signatures from the release index
(A-X-13 / `pod-release`), update and roll back each tool with no root
privilege for a user install, including Windows support. A changed binary
must be refused on `install`, and `rollback` must restore the previous
pin. Interface: `pods install|pin|update|rollback|list --json`.

## Premise

Read GitHub `#1` on 2026-12-01. `pod-release` and `pod-extract` exist in
`PodUtils/podcrates` `v0.86.0`. No `pods` code exists yet (2026-12-01,
T-003).

## Approach

1. Consume `pod-release` for release index parsing and keyless Sigstore
   signature verification (compiled roots by default per owner ruling
   "Sigstore roots", 2026-11-25).
2. Store installed tool versions and active pin symlinks/shims inside a
   user-writable prefix (`$XDG_DATA_HOME/pods` or `%LOCALAPPDATA%\pods`)
   with atomic pointer swaps and no root requirement.
3. Implement `install <tool>@<version>`, `pin`, `update`, `rollback` and
   `list --json` with table-driven tests covering tampered binaries,
   missing pins and cross-platform path layout.

## Prove

```sh
cargo test -p pods-core -p pods-cli -- --nocapture
```

# T-004: Hermetic pods.lock lockfile schema and pods sync --lockfile (GitHub #2)

**Source:** GitHub #2
**Category:** feature
**Milestone:** M2
**Priority:** P1
**Effort:** M
**Status:** open

## Problem

`podinit` and fleet operators need reproducible, hermetic tool
installations pinned by exact `(tool, version, target_triple, sha256,
sigstore_digest, source_url)` in a canonical `pods.lock` (`schema = 1`)
file, applied deterministically with `pods sync --lockfile pods.lock`.

## Premise

Read GitHub `#2` on 2026-12-01. `pods.lock` must be shared directly with
`podinit`. No lockfile implementation exists yet (2026-12-01, T-004).

## Approach

1. Define and version the `pods.lock` `schema = 1` parser and writer with
   strict unknown-field and digest validation.
2. Implement `pods sync --lockfile pods.lock` to verify every pinned
   artifact against both `sha256` and `sigstore_digest` before activating
   the tool set.
3. Add golden schema tests and failure tests for corrupted digests,
   mismatched target triples and unsupported schema versions.

## Prove

```sh
cargo test -p pods-core lockfile
```

# T-005: Offline airgapped pods bundle create and install with keyless Sigstore verification (GitHub #2)

**Source:** GitHub #2
**Category:** feature
**Milestone:** M2
**Priority:** P1
**Effort:** L
**Status:** open

## Problem

Remote zero-inbound and airgapped hosts cannot fetch releases online.
Operators need `pods bundle create --lockfile pods.lock -o bundle.tar.gz`
to pack verified static binaries, `pods.lock` and
`SHA256SUMS.sigstore.json`, and `pods bundle install bundle.tar.gz` to
perform offline keyless Sigstore verification before safe `openat2`
extraction with zero outbound network traffic.

## Premise

Read GitHub `#2` on 2026-12-01. `pod-release`, `pod-extract` and
`pod-beneath` exist in `PodUtils/podcrates` `v0.86.0`. No bundle code
exists yet (2026-12-01, T-005).

## Approach

1. Pack deterministic `.tar.gz` bundles containing verified binaries,
   `pods.lock` and `SHA256SUMS.sigstore.json`.
2. On `pods bundle install`, verify bundle hashes and keyless Sigstore
   signatures completely offline using compiled roots before extracting
   any file through `pod-extract` and `pod-beneath` (`openat2`).
3. Prove zero outbound network traffic in a network-disabled container
   test and fail closed on any 1-byte corruption leaving existing binaries
   untouched.

## Prove

```sh
cargo test -p pods-core -p pods-cli bundle
```

# T-006: Signed minimum-version rollback floor and atomic multi-tool trial-exec upgrade rollback (GitHub #2)

**Source:** GitHub #2
**Category:** feature
**Milestone:** M2
**Priority:** P1
**Effort:** M
**Status:** open

## Problem

Neither a compromised mirror nor a stale lockfile may downgrade a tool
below the compiled-in signed minimum-version rollback floor
(`PodUtils/podcrates@T-830`, `PodUtils/podcrates#277`). Furthermore,
multi-tool upgrades (`podssh` + `podnet` + `podvm`) must stage binaries in
the target `exec`-verified prefix, run each tool's `--version` / self-check
trial, atomically `rename(2)` into place, and roll back the entire set if
any tool fails verification or trial execution.

## Premise

Read GitHub `#2` on 2026-12-01. `pod-hostprobe` exists in
`PodUtils/podcrates` `v0.86.0`; verify `PodUtils/podcrates@T-830`
availability in `pod-release` before coding.

## Approach

1. Enforce `pod-release`'s signed minimum-version floor during `install`,
   `sync`, `update` and `bundle install`, failing closed on any downgrade
   attempt.
2. Stage multi-tool upgrades inside the target `exec`-verified directory,
   run `--version` trial execution per binary, commit with atomic
   `rename(2)` and restore prior binaries on any failure.
3. Add tests injecting an older validly-signed binary below the floor and
   a 3-tool upgrade where one binary fails its `--version` trial.

## Prove

```sh
cargo test -p pods-core rollback
```

# T-007: Integrity audit command pods verify --json for hashes, mode, exec mount and SELinux (GitHub #2)

**Source:** GitHub #2
**Category:** feature
**Milestone:** M2
**Priority:** P2
**Effort:** S
**Status:** open

## Problem

Operators need `pods verify --json` to re-hash every installed binary
against `pods.lock`, verify file permissions (`go-w`), confirm `exec`
mountability and inspect SELinux context, returning structured JSON and a
non-zero exit code on any drift.

## Premise

Read GitHub `#2` on 2026-12-01. `pod-hostprobe` provides host mount checks
in `PodUtils/podcrates` `v0.86.0`. No verifier code exists yet
(2026-12-01, T-007).

## Approach

1. Re-hash every installed binary listed in `pods.lock` and compare
   against pinned SHA-256 digests.
2. Check file mode bits (`mode & 0o022 == 0`), target mount `noexec`
   status via `pod-hostprobe` and SELinux security context where present.
3. Emit structured JSON with per-tool findings and exit non-zero on a
   1-byte binary mutation or a `0777` permission change.

## Prove

```sh
cargo test -p pods-cli verify
```
