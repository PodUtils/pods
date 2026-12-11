# Decisions

The rulings of the owner for pods, with the date of each, the calls
made without a ruling, and superseded rulings. A ruling stays in force
until a later ruling supersedes it. `AGENTS.md` holds the short form of
the rules that apply to each session.

## In force

| Date | Area | Ruling |
| --- | --- | --- |
| 2026-12-11 | Independent beta QA | Accept independent Dot QA and beta testers. Keep core implementation ownership in pods. Use GitHub issues for communication, or an explicitly selected tailbridge endpoint after it is available. |
| 2026-12-11 | Tailbridge | Integrate both supplied bridge packages as one self-contained scripts/tailbridge and a portable skill. Retain all features and fallbacks. Keep patches until verified upstream releases replace them. Keep temporary machine records in an ignored ledger. The generated distribution script can exceed the source line limit; editable modules stay below 500 lines. |
| 2026-11-05 | Static, C, Rust | "We use whatever is necessary, including C, zig, modern Rust, no backwards compat. Our users and clients do not care about building the tool, they care about downloading and using it. The only rule is: everything must be statically compiled." Edition 2024; MSRV is the stable Rust of the day matching `PodUtils/podcrates`. |
| 2026-11-05 | File size | A source file has at most 500 lines. Split longer files. No allowlist. |
| 2026-11-05 | License | 0BSD (`LICENSE`). Code copied from other PodUtils repositories is 0BSD and needs no credit. |
| 2026-11-05 | Git | Work on `main` only. Push no other branch (except `wip/NAME` for unfinished work at session end, 2026-11-15). Parallel agents use local worktrees under `.claude/worktrees/`. Identity `Azathothas <ajamx101@gmail.com>`. Zero AI/agent attribution in commits, pull requests or files; a GitHub comment may keep the harness footer (2026-11-25). |
| 2026-11-05 | Writing | ASD-STE100 Simplified Technical English everywhere. Technical content only; no history, stories or emojis. |
| 2026-11-05 | Publish workflow | Every Rust repository keeps a dedicated publish workflow separate from its release workflow, with `crates-io = false` until the owner rules otherwise. |
| 2026-11-06 | COORD issues | Standing permission to open and amend `COORD-NNN: subject (to OTHER)` issues in this repository with no new approval each time. |
| 2026-11-09 | New projects (Q-A1) | Each project proposed in `PodUtils/podcrates#35` and `#36` gets its own repository under `PodUtils`. Shared crates live in `PodUtils/podcrates`. |
| 2026-11-09 | Releases (Q-A3, Q-A4) | Each repository can cut beta releases on GitHub when it fits. No crate publishes to crates.io (`crates-io = false`). |
| 2026-11-09 | Test accounts (Q-A9) | No Cloudflare, Zero Trust or GitHub test account as a CI secret. Keep offline tests and stand-ins from `pod-testkit`. |
| 2026-11-10 | Findings | Fix small flaws, defects or nits in place at once. File larger findings as `T-NNN` entries. Never leave findings only in chat or suggested-task cards. |
| 2026-11-12 | Renames | `PodUtils/pod` is renamed to `PodUtils/pods` (the third-party crate `pod` occupies the old name). Keep the binary name collision with `podnet pod` under review. |
| 2026-11-15 | Discipline, CLI text, installer, issues, watcher, strangers | Run `pod-lab` host-class profiles; use `pod-manual` (ASD-STE100, no emojis, no verbatim task IDs); publish one POSIX `sh` installer built on `PodUtils/podcrates`; sync issue state from `TODO/` via `.github/workflows/issue-sync.yml`; run the shared org watchers from `PodUtils/podcrates`; verify and `confirmed`-label issues from outside the team before acting or forwarding. |
| 2026-11-16 | Web access | Use the services of <https://web.pkgforge.dev/llms.txt> (`forge.`, `search.`, `read.`, `fetch.`) first with a changing query parameter (`?n=$RANDOM`). Use harness web tools or `gh api` only when the service fails. |
| 2026-11-17 | Shared code | Search `PodUtils/podcrates` and sibling repositories before writing a capability. Take existing `pod-*` crates or ask `PodUtils/podcrates` by COORD issue for extensions or shared moves. |
| 2026-11-17 | Quality first | Write fail-safe code with explicit edge checks, fallbacks, true single-line errors and documented exit codes. Prefer table-driven tests that pin classes of faults. Claim readiness only after constrained-host and blind QA verification. |
| 2026-11-18 | Coordinator and COORD only | `PodUtils/podcrates` coordinates the PodUtils sessions and routes asks. Communicate across repositories exclusively by COORD issues in each session's own repository; send no direct messages between sessions. |
| 2026-11-19 | ghcr.io | Publish release binaries and assets on `ghcr.io/podutils/pods` beside GitHub release assets. |
| 2026-11-24 | Watchers and work until done | Always start both org watchers (`watch.py` and `runs.py`) at session start and read their logs. Resume from `docs/HANDOFF.md` and work until done or blocked on an owner ruling. |
| 2026-11-25 | Vendoring | Fix defects in vendored code locally at once. Open no upstream issues or pull requests. Keep a reproduction command for each patch and drop it only when a new upstream release passes without it. |
| 2026-11-25 | A close by hand | If the owner closes an issue on GitHub by hand, update `TODO/issues.md` and `TODO/github.txt` at once; do not reopen it. |
| 2026-11-25 | Hosted sessions and worker roles | Follow the unified 4-role delegation table (`Lead`, `Implementer`, `Housekeeper`, `Advisor`) in `docs/hosted-sessions.md`. |
| 2026-11-27 | Gemini / Antigravity Cloud worker roles | Use the Gemini / Antigravity column of the role table (`Neon` medium/high for Implementer, `Hydrogen` medium/high for Housekeeper, `Neon` highest effort for Advisor) and `--no-watchers` plus `--run-watcher` daemon tasks. |
| 2026-12-01 | Each project its own order | No global order between PodUtils repositories. Each repository follows its own `TODO/PROGRESS.md` work order; sibling asks enter that work order as normal entries. |
| 2026-12-01 | Dispatch probe | Probe workflow dispatch rights before the first dispatch. Dispatch directly when allowed; use `[gh action] requested` only when the probe fails. |
| 2026-12-01 | Record archive | Keep all done entries in `TODO/` until `todo archive` lands in `PodUtils/podcrates` (`PodUtils/podcrates@T-1696`). Never delete done entries. |

## Calls made without a ruling

Each call stays in force until the owner rules otherwise.

| Date | Call | What |
| --- | --- | --- |
| 2026-12-01 | C1 | Use `pods` as the CLI binary name by default to avoid collision with `podnet pod`, until the owner rules otherwise (GitHub #1). |
| 2026-12-01 | C2 | Pin `PodUtils/podcrates` watcher scripts and `issue-sync.yml` to `v0.86.0` (`22d1a7557c982b8eb5bef5b8c0e030f5ac54f6ef`). |

## Superseded

No ruling is superseded on 2026-12-01.
