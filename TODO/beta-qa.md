Independent operator testing and confirmed findings for tailbridge.

# T-010: Run independent tailbridge beta QA

**Source:** Owner request (2026-12-11)
**Category:** measurement
**Milestone:** M3
**Priority:** P1
**Effort:** M
**Status:** partial

## Problem

The owner accepted independent QA and beta testers from the Dot support
pool. Testing must use an immutable baseline and the shipped operator
instructions. The core session keeps implementation ownership. Reports,
fixes and retest targets must use GitHub issues, or an explicitly selected
tailbridge endpoint after it is available.

## Premise

The baseline is commit 2d5a87fcce75870f507e98164905725727a6593c.
The standalone script emits its own skill and manuals. Independent
testers reported the native startup failure in GitHub #6. The full
first-use reports remain pending.
COORD-003 in GitHub #5 holds the confirmed request and acceptance criteria.

## Approach

1. Publish one confirmed COORD request with acceptance criteria.
2. Give first-use testers only the script and operator instructions.
3. Keep preservation auditing separate from the first-use test.
4. Require exact, sanitized reproductions and resource cleanup records.
5. Reproduce each finding before changing the implementation.
6. Record fixes and immutable retest commits in the coordination record.

## Prove

```sh
sh scripts/tailbridge --version
sh scripts/tailbridge skill
sh scripts/tailbridge man
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```

# T-011: Handle native startup denial and platform SSH without Unix sockets (GitHub #6)

**Source:** GitHub #6
**Category:** defect
**Milestone:** M3
**Priority:** P0
**Effort:** S
**Status:** done

## Problem

The host denies route netlink queries and Unix sockets. The userspace
daemon exits before device approval. The installer waits for readiness
and leaves launchers after failure. OpenSSH also tries to use a Unix
socket before TCP. A live master can let a new profile use the previous
trust decision.

## Premise

The baseline reproduces the failures under separate process filters.
A TCP route to an SSH service can work even if local sockets fail.
No local script can supply a route that the platform does not provide.

## Approach

Bound startup. Detect fatal failures from the current launch. Keep the
polling fallback and post-start supervision. Restore the previous files
on failure. Scope sharing to each setup. Support direct connections and
nondefault SSH ports. Test the shipped script with a private TCP server.

## Prove

```sh
sh tests/tailbridge/test.sh
python3 -B tests/tailbridge/platform_ssh.py
python3 -B tests/tailbridge/native_startup.py "$BUNDLE"
```

## Done

2026-12-12. The offline native checks pass separate netlink and Unix socket denials.
The unrestricted daemon starts and stops. The Linux client passes a
real SSH transfer with Unix sockets denied. The wrong host or user key
cannot reuse an existing master. A classical-only server accepts the
optional fallback. The service manager checks use a fixture. T-010
tracks the independent retest on the reporting host.
