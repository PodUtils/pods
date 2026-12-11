# Progress

`TODO/INDEX.md` holds 9 entries: 5 open, 2 partial, 0 blocked, 2 done.

This page has the counts, the state, the work order and the questions for
the owner. `docs/HANDOFF.md` has the pins and upstream crate notes. Write
the current state only; git keeps the history.

## State

- The Rust workspace, static build checks, shared host-class labs and
  release tooling exist. Final CI proof is in progress (T-001).
- Vendor archive and private-input boundaries are fixed (T-009).
- The standalone bridge, host commands, skill and embedded manuals exist.
  Final integration and cleanup proof is in progress (T-008).
- The installer design and proposed lock schema exist (T-002).
- Open GitHub issues `#1` through `#4` are mapped in `TODO/issues.md` and
  `TODO/github.txt`.
- Runtime crate dependencies use `PodUtils/podcrates` `v0.93.0`.
- `.github/workflows/issue-sync.yml` and `scripts/session-start.sh` are
  pinned to `PodUtils/podcrates` `v0.86.0`.

## Work order

Finish each entry, close it in place, update this page in the same commit,
then take the next one.

1. T-001 (P1): Bootstrap Rust workspace, static musl CI, `pods-todo`
   member and release workflow.
2. T-008 (P1): Integrate the portable tailbridge script and skill. The
   owner placed this work after foundations on 2026-12-11.
3. T-003 (P1): Implement umbrella installer commands `install`, `pin`,
   `update`, `rollback` and `list --json` (GitHub #1).
4. T-004 (P1): Implement hermetic `pods.lock` lockfile schema and
   `pods sync --lockfile` (GitHub #2).
5. T-005 (P1): Implement offline airgapped `pods bundle create` and
   `pods bundle install` with keyless Sigstore verification (GitHub #2).
6. T-006 (P1): Implement signed minimum-version rollback floor and atomic
   multi-tool trial-exec upgrade rollback (GitHub #2).
7. T-007 (P2): Implement `pods verify --json` integrity audit (GitHub #2).

## Questions for the owner

None blocking. Non-blocking call C1 (`docs/decisions.md`)
uses `pods` as the binary name until the owner rules otherwise.
