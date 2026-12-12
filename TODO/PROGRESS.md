# Progress

`TODO/INDEX.md` holds 12 entries: 5 open, 1 partial, 0 blocked, 6 done.

This page has the counts, the state, the work order and the questions for
the owner. `docs/HANDOFF.md` has the pins and upstream crate notes. Write
the current state only; git keeps the history.

## State

- Independent tailbridge beta QA is active against an immutable baseline
  (T-010). The owner selected GitHub issues for coordination.
- Native startup and platform SSH pass the restricted-host tests (T-011).
- Switching profiles, offline planning and Windows setup checks are
  covered by T-012.
- The Rust workspace, static build checks, shared host-class labs and
  release tooling pass CI and dry-run verification (T-001).
- Vendor archive and private-input boundaries are fixed (T-009).
- The standalone bridge, host commands, skill and embedded manuals pass
  isolated, constrained-host and blind checks (T-008).
- The installer design and proposed lock schema exist (T-002).
- GitHub issues `#1` through `#6` are mapped in `TODO/issues.md` and
  `TODO/github.txt`.
- Runtime crate dependencies use `PodUtils/podcrates` `v0.93.0`.
- `.github/workflows/issue-sync.yml` and `scripts/session-start.sh` are
  pinned to `PodUtils/podcrates` `v0.86.0`.

## Work order

Finish each entry, close it in place, update this page in the same commit,
then take the next one.

1. T-010 (P1): Coordinate independent beta testers. Reproduce, fix and
   retest confirmed tailbridge findings before the remaining core work.
2. T-003 (P1): Implement umbrella installer commands `install`, `pin`,
   `update`, `rollback` and `list --json` (GitHub #1).
3. T-004 (P1): Implement hermetic `pods.lock` lockfile schema and
   `pods sync --lockfile` (GitHub #2).
4. T-005 (P1): Implement offline airgapped `pods bundle create` and
   `pods bundle install` with keyless Sigstore verification (GitHub #2).
5. T-006 (P1): Implement signed minimum-version rollback floor and atomic
   multi-tool trial-exec upgrade rollback (GitHub #2).
6. T-007 (P2): Implement `pods verify --json` integrity audit (GitHub #2).

## Questions for the owner

None blocking. Non-blocking call C1 (`docs/decisions.md`)
uses `pods` as the binary name until the owner rules otherwise.
