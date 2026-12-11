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
first-use reports have not been received for this request.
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
