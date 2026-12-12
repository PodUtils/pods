# Issues

Each GitHub issue of the record, with its kind and its entries. The State
starts with the state of the issue in the record: `open`, `closed` or
`deleted`; the sync workflow (`.github/workflows/issue-sync.yml`) makes
GitHub agree. `TODO/github.txt` lists the numbers. `TODO/RULES.md`,
section 4, gives the kinds and the rules.

| Issue | Kind | Subject | State | Entries |
| --- | --- | --- | --- | --- |
| #1 | tracker | cfb asks: tracker for the 1 asks of cfb owned by pods (from podcrates#35) | open | T-003 |
| #2 | report | Hermetic pods.lock lockfiles, offline airgapped pods bundle export/import, signed rollback-floor enforcement, atomic multi-tool upgrade rollback, and pods verify --json | open | T-004, T-005, T-006, T-007 |
| #3 | coord | COORD-001: Agree pods.lock schema and shared parser (to podinit) | open | T-002, T-004 |
| #4 | coord | COORD-002: Adopt installer validation and private-input patches (to podcrates) | open | T-009 |
| #5 | coord | COORD-003: Run independent tailbridge beta QA (to all) | open | T-010 |
| #6 | report | Tailbridge on the Dot cloud host stops before device approval when netlink and Unix sockets are denied | closed | T-011 |

The numbers listed here, #7 and #8, are pull requests.
