Local fixes for the pinned installer core and its release helpers.

# T-009: Harden the vendored installer input and archive boundaries

**Source:** Foundation blind QA (2026-12-11)
**Category:** defect
**Milestone:** M0
**Priority:** P1
**Effort:** S
**Status:** done

## Problem

The pinned installer extracts archive members before it validates their
names and types. Some invalid inputs produce raw terminal controls or a
Python traceback. Mirror URLs can contain credentials in diagnostics or
downloader arguments.

## Premise

Blind QA used the built static binary and owned temporary fixtures.
Existing plain directory bundles pass. Unsafe member handling and output
boundaries need local fixes before the installer can ship. No live
credential test or external archive extraction was used.

## Approach

1. Validate the exact archive inventory before writing fixed files.
2. Retain Python and POSIX tar paths with safe extraction boundaries.
3. Keep errors on one terminal-safe line.
4. Keep credentials out of process arguments and diagnostics.
5. Record each patch and its removal check beside the vendor pin.

## Prove

```sh
sh scripts/check-install.sh
python3 -I scripts/check-source.py
```

## Done

2026-12-11. `81f3650` and `95183f6` add the local boundary fixes and
removal checks. Fresh merged-tree checks pass 59 archive/error cases,
24 private-input/fallback/signal cases, and install/reinstall under three
shells. Independent QA passes 24 installer/CLI cases. COORD-002 in
GitHub #4 tracks shared adoption. Local patches remain pinned.
