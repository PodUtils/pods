# Handoff

Date: 2026-12-01.

## Current state

* Repository status: skeleton only; no Rust workspace or release binary
  exists (T-001).
* GitHub open issues: 2 (`#1`, `#2`). All are mapped in `TODO/issues.md`
  and `TODO/github.txt`.
* `PodUtils/podcrates` pin for watchers and `.github/workflows/issue-sync.yml`:
  `v0.86.0` (`22d1a7557c982b8eb5bef5b8c0e030f5ac54f6ef`).

## Open GitHub issues

| Issue | Kind | Summary | Entries |
| --- | --- | --- | --- |
| #1 | tracker | cfb ask A-X-24: umbrella installer (`install`, `pin`, `update`, `rollback`, `list --json`, signature verify, no root, Windows) | T-003 |
| #2 | report | Hermetic `pods.lock`, offline airgapped `pods bundle`, signed rollback floor (`PodUtils/podcrates@T-830`), atomic multi-tool upgrade rollback, `pods verify --json` | T-004, T-005, T-006, T-007 |

## Relevant upstream crates in `PodUtils/podcrates` (`v0.86.0`)

* Existing crates ready to consume on bootstrap: `pod-release` (Sigstore
  keyless verification and release index parsing), `pod-extract` (safe
  archive extraction), `pod-beneath` (`openat2`-confined path handling),
  `pod-hostprobe` (mount `noexec` and host capability checks), `pod-core`,
  `pod-manual`, `pod-lab`, `pod-todo`, `pod-testkit`, `pod-proxy`,
  `pod-tls`.
* Upstream work to watch: signed minimum-version rollback floor in
  `pod-release` (`PodUtils/podcrates@T-830`, `PodUtils/podcrates#277`).

## First steps for a fresh session

1. Run `sh scripts/session-start.sh` (or `--no-watchers` plus the two
   `--run-watcher` daemon tasks on Antigravity / Gemini Cloud; see
   `docs/hosted-sessions.md`).
2. Load `. ./scripts/cloud-env.sh`.
3. Read `TODO/PROGRESS.md` and start at `T-001` (workspace bootstrap),
   then `T-002` (CLI and `pods.lock` design), then `T-003` through
   `T-007`.

## Open blockers and questions

* No owner ruling blocks `T-001` or `T-002`.
* Non-blocking call C1 (`docs/decisions.md`): use `pods` as the binary
  name until the owner rules on `#1`.
* Before implementing `T-006`, confirm whether `PodUtils/podcrates@T-830`
  has landed in a tagged `PodUtils/podcrates` release; if not, send a
  COORD issue `(to podcrates)` and set `T-006` to `blocked`.
