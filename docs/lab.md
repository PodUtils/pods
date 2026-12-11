# Host-class checks

`pods-lab` uses `pod-lab` at the workspace's tagged `podcrates` pin. It
starts each lab through the shared dispatch API. The shared probe checks
the profile before the payload runs. No run uses a partial profile.

```sh
cargo build --locked -p pods-cli -p pods-lab
cargo lab list
sh scripts/check-lab.sh
```

The default lanes are `userns-off`, `inherited-fds` and `chroot-denied`.
Each lane runs the real CLI manual command. Release asset checks also run
the stamped installer and bundle twice, then run the installed CLI.
An ordinary user also runs `nonroot-nocaps` in the default check:

```sh
sh scripts/check-lab.sh dist/pods-install.sh dist/pods-0.1.0-beta.1.tar.gz
```

Run mount-dependent lanes on a host that permits their namespace and
mount operations. Run `nonroot-nocaps` as an ordinary user. A payload
under `/tmp` can be hidden by a tmpfs profile. Put built binaries and
release assets outside that mount before these checks.
Set `PODS_LAB_SCRATCH` to an existing executable directory outside the
restricted mount for the installer payload. It creates and removes only
its own temporary subdirectory there. The default is `TMPDIR`, or `/tmp`.

```sh
PODS_LAB_PROFILES='noexec-tmp noexec-home no-passwd-entry ro-etc-ssl' sh scripts/check-lab.sh
PODS_LAB_PROFILES=nonroot-nocaps sh scripts/check-lab.sh
```

Set `PODS_LAB_BIN` and `PODS_LAB_CLI` for explicit binary paths. Set
`PODS_LAB_PROFILES` for an explicit lane list. A profile that cannot hold
returns 125 and does not run the payload. A failed check is not a pass or
a skip. A payload returns its exit status. Invalid input returns 2. A
command start failure returns 126, or 127 when the command is absent.
