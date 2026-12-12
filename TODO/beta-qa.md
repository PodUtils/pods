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

The first baseline is 2d5a87fcce75870f507e98164905725727a6593c.
Round two uses 58ecd0b87da2d5da12cbdc11488a7cf4ef46d994.
The standalone script emits its own skill and manuals. Independent
testers reported the native startup failure in GitHub #6. Local
blind tests found the profile and planning defects in T-012. The
independent cloud reports and private mailbox exchange remain pending.
COORD-003 in GitHub #5 holds the confirmed request and acceptance criteria.

## Approach

1. Publish one confirmed COORD request with acceptance criteria.
2. Give first-use testers only the script and operator instructions.
3. Keep preservation auditing separate from the first-use test.
4. Require exact, sanitized reproductions and resource cleanup records.
5. Reproduce each finding before changing the implementation.
6. Record fixes and immutable retest commits in the coordination record.
7. Test the explicit control relay with both daemon generations. Check
   the saved proxy settings, renewal and shutdown after a permanent denial.
   The offline fixtures check transport selection and shutdown. Live
   renewal needs a signed release with `daemon-relay-mint-v1`.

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

# T-012: Isolate host profiles and verify offline plans

**Source:** Independent QA in T-010
**Category:** defect
**Milestone:** M3
**Priority:** P0
**Effort:** S
**Status:** done

## Problem

After a shell loads the exports of profile A, selecting B can still
send a command to A. Even a missing B or a wrong pin can look healthy.
Offline planning rejects a complete bundle. First-use Windows setup
instructions lack key locations and default shell checks.

## Premise

The shell keeps the old SSH configuration and mount exports. Client
commands combine those values with a new profile. Independent Windows
and Linux checks reproduce the wrong destination.

## Approach

Bind generated exports to one profile. Keep direct use of external
private SSH configurations. Test a change of selection under live SSH.
Verify the offline inventory before reporting the plan. Give the
operator the Windows paths and the checks for a PowerShell endpoint.

## Prove

```sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
python3 -B tests/tailbridge/platform_ssh.py
```

## Done

2026-12-12. Independent SSH retests pass with both old and new exports.
A wrong pin returns 255. A missing profile returns 1. Neither command
runs. The selected profile passes a 131073-byte SCP round trip. Offline
planning verifies the pinned bundle with GNU and BusyBox tools. A plan
does not start a node. The Windows examples pass syntax checks. No
Windows SSH server setting was changed.
