# Index

Each entry of the work record for pods, one row each, sorted by id.
The entry is in the area file that its row links. It closes there, with
its Prove run and the result written.

`TODO/PROGRESS.md` has the only work order. `TODO/RULES.md` gives the
rules of the record. `TODO/issues.md` maps each GitHub issue to its
entries.

`pod-todo set` and `pod-todo counts` derive the counts from the rows.
`pod-todo check` makes sure that the counts, the rows and the entries
agree.

## Values

**Priority.**

- **P0**: correctness fails, data is lost, or the process stops.
- **P1**: work on the path of the next milestone, or a check that the
  rules need.
- **P2**: worth doing; nothing is wrong without it.
- **P3**: worth recording, so that nobody must find it again.

**Effort.** S is less than one day. M is some days. L is one week. There
is no XL: make two entries.

**Status.** `open`, `partial`, `blocked` or `done` (`TODO/RULES.md`).

**Milestone.** As in `TODO/ROADMAP.md`: M0 Bootstrap and design, M1 Core umbrella installer, M2 Hermetic lockfiles and bundles, M3 Release and QA.

**Category.** `defect`, `feature`, `measurement`, `release`, `chore`,
`research` or `docs`.

## Entries

**12 entries: 5 open, 1 partial, 0 blocked, 6 done.**

| Priority | open | partial | blocked | done | total |
| --- | --- | --- | --- | --- | --- |
| P0 | 0 | 0 | 0 | 2 | 2 |
| P1 | 4 | 1 | 0 | 3 | 8 |
| P2 | 1 | 0 | 0 | 1 | 2 |
| P3 | 0 | 0 | 0 | 0 | 0 |
| **All** | 5 | 1 | 0 | 6 | 12 |

| ID | Priority | Effort | Milestone | Category | Status | Item |
| --- | --- | --- | --- | --- | --- | --- |
| [T-001](bootstrap.md) | P1 | M | M0 | chore | done | Bootstrap Rust workspace, static musl CI, pod-todo member and release workflow |
| [T-002](bootstrap.md) | P2 | S | M0 | docs | done | Write CLI, pods.lock schema and binary-name design document |
| [T-003](core.md) | P1 | L | M1 | feature | open | Umbrella installer commands install, pin, update, rollback and list --json (GitHub #1) |
| [T-004](core.md) | P1 | M | M2 | feature | open | Hermetic pods.lock lockfile schema and pods sync --lockfile (GitHub #2) |
| [T-005](core.md) | P1 | L | M2 | feature | open | Offline airgapped pods bundle create and install with keyless Sigstore verification (GitHub #2) |
| [T-006](core.md) | P1 | M | M2 | feature | open | Signed minimum-version rollback floor and atomic multi-tool trial-exec upgrade rollback (GitHub #2) |
| [T-007](core.md) | P2 | S | M2 | feature | open | Integrity audit command pods verify --json for hashes, mode, exec mount and SELinux (GitHub #2) |
| [T-008](tailbridge.md) | P1 | L | M1 | feature | done | Integrate the portable tailbridge script and skill |
| [T-009](installer-hardening.md) | P1 | S | M0 | defect | done | Harden the vendored installer input and archive boundaries |
| [T-010](beta-qa.md) | P1 | M | M3 | measurement | partial | Run independent tailbridge beta QA |
| [T-011](beta-qa.md) | P0 | S | M3 | defect | done | Handle native startup denial and platform SSH without Unix sockets (GitHub #6) |
| [T-012](beta-qa.md) | P0 | S | M3 | defect | done | Isolate host profiles and verify offline plans |
