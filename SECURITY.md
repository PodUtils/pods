# Security

## Report a vulnerability

Do not open a public issue for a vulnerability. Use the private report of
GitHub: open <https://github.com/PodUtils/pods/security/advisories/new>
and write these items:

* the component and its version (or the commit);
* the steps that show the fault;
* what an attacker can do, and what the attacker must have first.

The maintainer replies in the report. A fix comes in a new version, and
the report becomes a public advisory after the release.

## Supported versions

Only the latest release and `main` get fixes.

## Dependencies

* Once CI is bootstrapped (T-001), a scheduled workflow runs cargo-deny on
  each push and each day for advisories, licences, bans and sources.
* An advisory stops CI. Update the dependency, or replace it. If no fixed
  version exists and no code uses the affected part, record the advisory
  ignore with the reason and the date it was read.
