# tailbridge source

The shipped entry point is `scripts/tailbridge`. It contains all runtime
helpers and operator manuals. It needs no source checkout after copying.

| Files | Purpose |
| --- | --- |
| `cloud-*.sh` | Verified payloads, private node lifecycle and recovery. |
| `host-*.sh` | Explicit host profiles, remote commands and optional tools. |
| `json.awk`, `sha256.awk` | Portable parsing and hashing fallbacks. |
| `dispatch.sh` | Portable command selection. |
| `build.sh` | Deterministic standalone-file generation. |

Edit the source module or canonical document. Then run:

```sh
sh tools/tailbridge/build.sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```

Each editable source file stays below 500 lines. The generated distribution
contains those sources and can exceed that limit. Never edit the generated
file directly. A stale distribution fails the generation check.

Canonical operator documents are in `docs/tailbridge*.md`. The canonical
skill is `skills/tailbridge/SKILL.md`. Keep each feature and fallback in
the feature map. Keep shim removal checks in the upstream contract.
