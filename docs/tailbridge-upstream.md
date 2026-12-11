# tailbridge upstream contracts

Keep each shim until a tagged upstream release passes its removal checks.
Changing a release pin alone does not prove that a shim can be removed.
Use `--latest` to evaluate current releases in a separate test prefix.
Keep the reviewed pins for ordinary installations.

## Runtime integrations

| Integration | Tracking issue | Removal checks |
| --- | --- | --- |
| Private control relay and six scoped proxy variables | [static-pkgs #55](https://github.com/PodUtils/static-pkgs/issues/55), [podnet #1015](https://github.com/PodUtils/podnet/issues/1015) | The packaged transport owns readiness, reconnect and shutdown. Outer proxy and CA settings remain separate. Original target TLS and Noise validation remain enabled. Enrollment and SSH pass through an explicitly authorized relay. |
| Memory enrollment with durable service and SSH state | [static-pkgs #56](https://github.com/PodUtils/static-pkgs/issues/56) | Unchanged install retains the running ephemeral node. Graceful stop removes it. Restart needs a fresh delegated key or browser approval. Service and SSH state survive. |
| Compiler-free lookup for an absent passwd UID | [podnet #1014](https://github.com/PodUtils/podnet/issues/1014), [static-pkgs #57](https://github.com/PodUtils/static-pkgs/issues/57) | An unprivileged UID with no passwd entry serves only its own UID over SSH. No compiler or system account edit is used. Lookup diagnostics remain truthful and bounded. |
| Layered network diagnosis | [podnet #1016](https://github.com/PodUtils/podnet/issues/1016) | Diagnosis distinguishes ordinary HTTPS, control Noise, peer/DERP transport, SSH policy and remote account failures. A successful HTTPS GET is insufficient. |

These issues track different contracts. A working external router does
not establish that a native control transport exists. Native memory-state
enrollment does not establish unattended re-enrollment after restart.

The test suite checks local lifecycle and fault behavior:

```sh
sh tools/tailbridge/build.sh --check
sh tests/tailbridge/test.sh
```

After a candidate update passes those checks, repeat the selected live
tests on owned temporary nodes. Test a root account and an absent-passwd
UID. Test same-tailnet SSH and separate-tailnet isolation. Verify identity
behavior on unchanged install, stop, restart and relocation. Keep public
records free of node identifiers and credentials. Remove every test node
and verify removal before dropping a shim.

## Shared installer patches

[COORD-002](https://github.com/PodUtils/pods/issues/4) tracks adoption of
the local installer boundary fixes by podcrates. The original source pin,
patch descriptions and exact removal commands are in
`scripts/install/UPSTREAM.md`.

The patches retain both bounded archive readers, private downloader input,
public BusyBox and file mirrors, one-line diagnostics, and child cleanup.
Do not replace them with an older shared core during a dependency update.
The commands below must pass against an unpatched candidate tag before
the corresponding local patch is removed:

```sh
python3 -I scripts/release-assets.py
python3 -I scripts/test-bundle.py
python3 -I scripts/test-install-private.py
sh scripts/check-install.sh
```

## Integrity and policy boundaries

Relay use stays explicit. The public relay addresses are documented
service choices. Use only the service selected by the operator. A relay does not
grant a host-policy exception or change tailnet grants. Keep destination
TLS validation and SSH host-key checks enabled.

Online checksum verification and publisher signature verification are
separate checks. Keep `--require-signature` for tasks that require an
independent publisher signature. Offline signature verification needs
trusted-root material that is already available locally.
