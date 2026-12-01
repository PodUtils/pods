# Roadmap

The milestones of the work record for `pods`, in order. Open work is an
entry in `TODO/`.

## M0: Bootstrap and design

The Cargo workspace, `pods-todo` member, static musl CI, `publish.yml`
(`crates-io = false`), `pod-manual` CLI skeleton, `pod-lab` profile setup
and the CLI / `pods.lock` design document exist (T-001, T-002).

## M1: Core umbrella installer

`pods install`, `pods pin`, `pods update`, `pods rollback` and
`pods list --json` install and verify signed PodUtils releases in a user
prefix with no root privilege on Linux, macOS and Windows (T-003).

## M2: Hermetic lockfiles, offline bundles, rollback floor and audit

`pods.lock` (`schema = 1`) sync, offline airgapped `pods bundle create` /
`install` with offline keyless Sigstore verification, compiled-in signed
minimum-version rollback floor, atomic multi-tool trial-exec upgrade
rollback and `pods verify --json` pass offline and constrained-host tests
(T-004, T-005, T-006, T-007).

## M3: Release, blind QA and fleet integration

`pod-lab` lanes, POSIX `sh` installer, blind QA pass, `SHA256SUMS` with
`SHA256SUMS.sigstore.json`, `ghcr.io/podutils/pods` publication and
`podinit` lockfile interoperability are verified for the first beta tag.
