Portable host access, private userspace networking, and release verification.

# T-008: Integrate the portable tailbridge script and skill

**Source:** Owner request (2026-12-11)
**Category:** feature
**Milestone:** M1
**Priority:** P1
**Effort:** L
**Status:** partial

## Problem

Operators need one script at scripts/tailbridge. It must retain the cloud
bridge installer and the remote-host guide features. A skill must explain
local, remote, and cloud host selection. Existing patches must stay until
verified upstream releases replace them.

## Premise

The supplied cloud bridge has a POSIX installer and 34 isolated checks.
The remote-host guide adds SSH, PowerShell, HTTP, mount, key lifecycle,
platform-tailnet, and proxy paths. The ToolKit repository defines the
requested command and skill style. The existing cloud bridge records
upstream reports in PodUtils/static-pkgs and PodUtils/podnet.

## Approach

1. Retain each feature and fallback in reviewed source modules.
2. Build one self-contained POSIX script from those modules.
3. Add explicit host commands and a portable skill.
4. Test fault classes, offline operation, and constrained hosts.
5. Record temporary machines in a private ignored resource ledger.
6. Track patches and removal checks against upstream issues.

## Prove

```sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```
