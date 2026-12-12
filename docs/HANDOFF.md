# Handoff

## Current state

- Rust workspace: pods-cli, pods-core, pods-todo and pods-lab. The CLI
  exposes help, version and generated manuals. Installer command work
  remains in T-003 through T-007.
- T-001, T-002, T-008 and T-009 are done. T-003 through T-007 remain open.
- Independent beta QA is active in T-010. GitHub issues carry the brief,
  reports, fixes and retest targets. Use tailbridge for coordination only
  after its endpoint is explicitly selected.
- Tailbridge is a self-contained script. Its skill, manual, platform
  guide, feature map and upstream contract are embedded.
- GitHub issues #1 through #6 and PRs #7 and #8 are mapped in TODO/issues.md
  and TODO/github.txt. T-011 covers startup and platform SSH. T-012
  covers profile switching, offline planning and Windows setup. The
  loopback and native daemon tests are in docs/tailbridge-validation.md.
- The beta release includes the standalone tailbridge asset.
  Release and publish workflows have
  separate dry-run paths. Crates.io publication is disabled.

## Pins

- Rust toolchain: 1.99. Workspace dependencies use podcrates v0.93.0,
  commit 086843651c287c8fa4301fa841af12ed305f2e7c.
- Tailbridge default podnet: v0.4.0-beta.25.
- Tailbridge default patched Tailscale: tailscale-ws-1.106.4.4.
- Watcher source pin: 22d1a7557c982b8eb5bef5b8c0e030f5ac54f6ef.
  Session startup verifies its source digests. Issue sync remains pinned
  to podcrates v0.86.0.
- Local shared-installer fixes remain in scripts/install. UPSTREAM.md
  records original hashes and patch removal checks. COORD-002 in GitHub
  #4 tracks shared adoption.

## Verification

- Native Windows tests and GNU/musl tests pass. Both musl release target
  headers have no PT_INTERP or DT_NEEDED.
- Shared strict lab profiles run the real CLI and offline installer.
  Unavailable mount profiles return 125 before running a payload.
- Vendor patch checks pass 59 archive/error cases and 24 private-input,
  fallback and signal cases. Independent installer QA passes 24 cases.
- Tailbridge passes isolated cloud, host, binary CONNECT, streaming,
  archive, portable and deterministic-generation checks.
- Live x86_64 tests pass ephemeral and persistent enrollment, unknown-UID
  SSH, separate-tailnet isolation, authorized relay selection/removal,
  final host shell/status/doctor, and binary HTTP/SOCKS5 transfers.
- Static OpenSSH 10.6p2 builds on Alpine. Stock Tailscale passes checksum,
  static ELF, and ordinary-user start/stop checks.
- Current proof and limits are in docs/tailbridge-validation.md.

## Work order

Continue T-010 in TODO/PROGRESS.md. Then take T-003.
The owner placed foundations and tailbridge before the remaining umbrella
installer commands. No owner ruling blocks that work.

## Coordination

COORD-001 in GitHub #3 proposes the pods.lock schema to podinit. Shared
parser acceptance is pending. Do not claim cross-project compatibility.
Runtime shim issues and release-removal checks are in
docs/tailbridge-upstream.md.
COORD-003 in GitHub #5 requests independent beta QA at the immutable
baseline. Keep implementation ownership here. Confirmed reports and
immutable fix/retest targets use GitHub issues. The restricted host
confirmed the early socket failure. The private mailbox exchange needs
a connected coordinator and its own SSH access.
