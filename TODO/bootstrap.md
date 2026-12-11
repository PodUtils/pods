Workspace setup, build tooling, CI gates and initial design documents for
`pods`.

# T-001: Bootstrap Rust workspace, static musl CI, pod-todo member and release workflow

**Source:** Repository skeleton setup (2026-12-01)
**Category:** chore
**Milestone:** M0
**Priority:** P1
**Effort:** M
**Status:** done

## Problem

`PodUtils/pods` holds only the skeleton documents, agent hooks and work
record. It has no Rust workspace, no static musl CI pipeline, no local
`pods-todo` wrapper crate, no `pod-manual` CLI shell and no release or
publish workflow.

## Premise

Read `PodUtils/podcrates:docs/design.md` and `PodUtils/podrunner:AGENTS.md`
on 2026-12-01. `PodUtils/podcrates` `v0.86.0` provides `pod-todo`,
`pod-manual`, `pod-lab`, `pod-release`, `pod-extract`, `pod-beneath`,
`pod-hostprobe` and `pod-core`.

## Approach

1. Create a Rust 2024 Cargo workspace with crates `pods-cli`, `pods-core`
   and `pods-todo` (wrapping `pod_todo::main()`), plus rust-toolchain,
   rustfmt and cargo-deny configuration matching `PodUtils/podcrates`
   `v0.86.0`.
2. Add static musl build checks (`PT_INTERP` / `DT_NEEDED` absence),
   500-line file cap check, commit-msg check and workspace test CI.
3. Add a beta release workflow producing `SHA256SUMS`,
   `SHA256SUMS.sigstore.json`, `ghcr.io/podutils/pods` assets and a POSIX
   `sh` installer built on `PodUtils/podcrates`, plus a separate
   publish workflow with `crates-io = false`.

## Prove

```sh
cargo fmt --all --check
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace --all-features
cargo todo check
```

## Done

2026-12-11. `93acde1` provides the four-member Rust workspace, tagged
shared dependencies, native/static checks, strict shared labs, offline
installer, and separate release/publish workflows. GitHub CI
48821630040 passes Windows and both native musl target lanes. Release
dry run 48822009782 passes assets and image builds. Publish dry run
48822016765 confirms disabled publication. Local format, clippy, five
Rust tests, static ELF checks, installer checks and blind QA pass.

# T-002: Write CLI, pods.lock schema and binary-name design document

**Source:** Repository skeleton setup (2026-12-01)
**Category:** docs
**Milestone:** M0
**Priority:** P2
**Effort:** S
**Status:** done

## Problem

Before implementing installer commands and lockfiles, `pods` needs one
authoritative design document covering command grammar, exit codes,
on-disk prefix layout, `pods.lock` (`schema = 1`) fields shared with
`podinit` and the binary name call (`pods` vs `pod`).

## Premise

Read GitHub `#1` (A-X-24) and `#2` on 2026-12-01. No design document
exists yet in this repository (2026-12-01, T-002).

## Approach

1. Write the design document under `docs/` specifying subcommands
   (`install`, `pin`, `update`, `rollback`, `list`, `sync`, `bundle`,
   `verify`, `man`), JSON output schemas and documented exit codes.
2. Coordinate the `pods.lock` `schema = 1` field list with `podinit` via a
   COORD issue `(to podinit)` so both tools share one canonical parser.

## Prove

```sh
pod-todo check
```

## Done

2026-12-11. `bbb7146` and `68be949` specify the CLI, exit codes, prefix,
JSON, archive/directory bundles, and proposed schema. COORD-001 in
GitHub #3 requests shared parser agreement. Cross-project acceptance
remains pending. The current record passes `pod-todo check`.
