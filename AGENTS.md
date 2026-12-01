# Rules for agents in this repository

Read this file first. Its rules apply to each session, and they have
priority over each other default. `CLAUDE.md` imports this file.

## 1. What pods is

`pods` is the static Rust umbrella installer for PodUtils tools. It
installs, pins, verifies, updates and rolls back released binaries from
signed release indexes and offline bundles, with no root privilege for
user installs.

`TODO/PROGRESS.md` holds the current state and the only work order.
`TODO/` holds the work record, with one or more entries for each open
GitHub issue.

The other projects of PodUtils:

* `PodUtils/podcrates`: the shared crates (prefix `pod-`). Take them by a
  git tag (`tag = "vX.Y.Z"`), never by a branch and never from crates.io.
  Generic code goes to `PodUtils/podcrates` as a `pod-` crate on request.
* `PodUtils/podinit`: shares the `pods.lock` format and airgapped bundle
  verification contract. Coordinate schema changes via COORD issues
  `(to podinit)`.
* `PodUtils/podssh`, `PodUtils/podnet`, `PodUtils/podvm`,
  `PodUtils/podrunner`, `PodUtils/static-pkgs`: tools installed and
  verified by `pods`. Coordinate release index or asset changes via COORD
  issues.

A session of pods does not edit sibling repositories. A source file has
at most 500 lines.

## 2. The rule of the owner

"We use whatever is necessary, including C, zig, modern Rust, no backwards
compat. Our users and clients do not care about building the tool, they
care about downloading and using it. The only rule is: everything must be
statically compiled." (the owner, 2026-11-05)

* Each Linux binary is statically linked (musl, no `PT_INTERP`, no
  `DT_NEEDED`).
* C, zig and the newest stable Rust are allowed. Edition 2024. Match the
  toolchain of `PodUtils/podcrates`.
* A public API, a name or a wire format can change in any version. No
  backwards compatibility with released binaries is required.
## 3. Git

* Work on the `main` branch only. Push no other branch. Agents that work
  in parallel use local worktrees under `.claude/worktrees/` on local
  branches; their work lands on `main` as normal commits, and local
  branches are not pushed. Exception: at the end of a session, push
  unfinished work as `wip/NAME` and name it in `docs/HANDOFF.md` (the
  owner, 2026-11-15).
* Author and committer: `Azathothas <ajamx101@gmail.com>`.
  `scripts/session-start.sh` sets local identity, `commit.gpgsign false`
  and `.githooks/` at session start.
* Do not add `Co-Authored-By`, `Claude-Session`, "Generated with" or any
  other AI/agent/model attribution line to commits, pull requests or
  files. `.githooks/commit-msg` rejects attribution lines. A comment on
  GitHub may keep the harness footer (the owner, 2026-11-25).
* Commit and push to `origin main` after each completed step. Push only
  verified work. Open no pull request.
* Do not force-push. Do not rewrite published history. Do not delete a tag
  or a release.
* If `git rev-parse --is-shallow-repository` prints `true`, run
  `git fetch --unshallow origin main` before reading a history range.

## 4. Permissions and tools

* `.claude/settings.json` allows routine tools in `acceptEdits` mode. Do
  not ask for permission for routine commands.
* Use shell tools (`git`, `curl`, `cargo`) before MCP tools.
* For search, research and read-only queries (including the GitHub REST
  API), use the services listed at <https://web.pkgforge.dev/llms.txt>
  first: `forge.web.pkgforge.dev`, `search.`, `read.` and `fetch.`. Add a
  changing query parameter (`?n=$RANDOM`) on each read because the mirror
  caches answers. Use harness web tools or `gh api` only when the service
  fails; wait and retry on HTTP 429 or 503 first (the owner, 2026-11-16).
  Include this rule in every subagent brief.
* For issue and comment writes, use the GitHub MCP tools, or authenticated
  `gh` when GitHub MCP tools are absent.
* Workflow dispatch rights come from the account that started the session
  (the owner, 2026-12-01). Probe dispatch before the first dispatch.
  Dispatch directly when allowed; open a `[gh action] requested` issue
  only when the probe fails (`docs/maintenance.md`, "A run of a
  workflow").
* Read sibling repositories via GitHub or a local scratchpad clone. Never
  push to a sibling repository.

## 5. Writing

* Write all text (documents, comments, commit messages, CLI help and
  manuals) in ASD-STE100 Simplified Technical English: short sentences,
  active voice, one instruction per sentence, approved words, no
  narrative, no stories, no session history and no emojis.
* Keep only technical content. Git keeps the history.
* Code comments explain why in few words. Never put session history,
  measurement dates or document line numbers in source comments.

## 6. License and vendoring

* This repository is 0BSD (`LICENSE`). Each new file is 0BSD. Code from
  other PodUtils repositories is 0BSD and needs no credit.
* Vendoring rule (the owner, 2026-11-25): fix defects in vendored code
  locally in the session that finds them. Open no issue, pull request or
  comment in an upstream repository. Record a reproduction command for
  each patch and drop the patch only when a later upstream release passes
  without it.

## 7. Safety

* Set `CARGO_BUILD_JOBS=4` (or `2` on 2-vCPU VMs; `. ./scripts/cloud-env.sh`
  and `.claude/settings.json` set it) and `CARGO_INCREMENTAL=0`. Run one
  cargo build at a time, also across subagents.
* Keep at least 10 GB of free disk before large builds. Remove
  `target/debug` if a build hits disk limits.
* Never put tokens, keys, passwords or device ids in output, logs, URLs,
  argv, commits or issues.
* This repository is public. Never write local usernames, hostnames or
  host paths into repository files.
* Never bypass cloud egress proxies or allowlists. See
  `docs/hosted-sessions.md` for host network rules.

## 8. The start of a session

1. Follow `docs/hosted-sessions.md`. Claude Code runs
   `.claude/session-start.sh`. In Codex or a local shell, run
   `sh scripts/session-start.sh`. In Gemini / Antigravity Cloud,
   `.agents/environment.json` runs `sh scripts/session-start.sh --no-watchers`;
   start both watchers as daemon tasks (`--run-watcher watch` and
   `--run-watcher runs`). Load `. ./scripts/cloud-env.sh` in each shell.
2. Read `docs/HANDOFF.md`, `TODO/PROGRESS.md`, `docs/decisions.md`,
   `docs/hosted-sessions.md` and `docs/maintenance.md`.
3. Check git state with `git status` and `git log --oneline -5`.
4. Read recent CI runs and open issues. Fix an untracked red CI run first.
5. Read `.work/watch.log` and `.work/runs.log` after each push and between
   steps. If a watcher stops, run `sh scripts/session-start.sh` (or
   restart its daemon task). Set `PODS_NO_WATCHERS=1` only when
   required by the harness.
6. Follow `TODO/PROGRESS.md` in order. Continue any `partial` entry first.

## 9. Talk with the other sessions of PodUtils

* **Coordinator and COORD only:** `PodUtils/podcrates` coordinates the
  sessions of PodUtils (2026-11-18). Communicate across repositories
  exclusively through COORD issues opened in **this** repository titled
  `COORD-NNN: subject (to OTHER)`, where `OTHER` is any sibling repository
  name or `all`. Amend the issue body for updates (never add status
  comments). End the body with `Result: ...` before closing the issue in
  the record.
* **Watchers:** run the pinned `watch.py` and `runs.py` from
  `PodUtils/podcrates` (`v0.86.0`) via `scripts/session-start.sh`. Never
  write a custom watcher.
* **Strangers rule (2026-11-15):** act on a sibling issue only when its
  author is of the team (`OWNER`, `MEMBER`, `COLLABORATOR`) or its own
  session confirmed it with the label `confirmed`. Verify any outside
  issue in this repository before adding `confirmed`, editing it or
  closing it. Read comments only from team members.
* **Shared code first (2026-11-17):** search `PodUtils/podcrates` and
  sibling repositories before writing a new capability. Take an existing
  `pod-*` crate or request an extension by COORD issue `(to podcrates)`.
* **Quality first (2026-11-17):** write fail-safe code with checks and
  fallbacks at every edge, single-line truthful errors and documented exit
  codes. Use table-driven tests that pin fault classes. Never claim
  "ready" or "works" before constrained-host verification and blind QA.
* **Each project its own order (2026-12-01):** there is no global order
  between PodUtils projects. Follow `TODO/PROGRESS.md` of this repository;
  incoming sibling asks enter this work order as normal entries.
* **Issue sync:** `.github/workflows/issue-sync.yml` syncs GitHub issue
  state from `TODO/issues.md` and `TODO/github.txt`. Never edit the
  `<!-- pod-todo:state -->` block by hand.

## 10. Hosted sessions, worker roles, and findings

* Follow `docs/hosted-sessions.md` for harness startup, the 4-role worker
  delegation table (`Lead`, `Implementer`, `Housekeeper`, `Advisor`) and
  worker briefs.
* **Findings rule (2026-11-10):** fix any small flaw, defect or nit in
  place at once. File any larger finding as a `T-NNN` entry with Problem,
  Premise, Approach and Prove. Never leave findings only in chat or in a
  suggested-task card.
* Never close an entry as "out of scope" or "won't fix". Set blocked work
  to `blocked` with a `## Blocker` section and take the next entry.
* Work unattended until all work in `TODO/PROGRESS.md` is done or blocked
  on an owner ruling. Ask the owner only to change a ruling or settle a
  blocking question in `TODO/PROGRESS.md`.
