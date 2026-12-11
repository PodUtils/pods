# Installer core

The three shared files come from `PodUtils/podcrates` at
`v0.93.0`, commit `086843651c287c8fa4301fa841af12ed305f2e7c`.

| File | SHA-256 |
| --- | --- |
| `core.sh` | `9238e0410d58c2eeacfdd23ad7ba4c08f848ed9e41e7fc4a6383d3319bb704b6` |
| `core-net.sh` | `85bbaf3d4b8c4b6bee32a5b3de98e5eeb0ecc5375db30120e59cb7a824cd7f73` |
| `pins.py` | `7a3632c60494b4aace45db37e88b277a1353e8713d60c288430b452e16ea0205` |

All three shared files have local patches. The table gives the original
upstream hashes.

[COORD-002](https://github.com/PodUtils/pods/issues/4) tracks their shared
adoption. Keep each local patch until a later tag passes its removal check.

Use `python3 -I scripts/install/pins.py check scripts/install/pods.sh`
to check the source installer. Use
`python3 -I scripts/release-assets.py` to stamp the release installer.
Use `sh scripts/check-install.sh` to check the stamped installer in
`dash`, `busybox sh` and `bash --posix`.

## Archive validation patch

`core-bundle.sh` replaces archive path extraction in `core.sh`. It reads
only the expected release inventory. It rejects duplicate names, links,
special members and wrong sizes or hashes. It bounds the expanded input.
It writes binary bytes to fixed files in a private temporary directory.
The Python reader validates all members before it writes files. The tar
fallback checks both listings before it streams fixed members. Each
stream has a byte limit. No reader applies archive paths or modes.

Reproduce the guards with these commands:

```sh
python3 -I scripts/release-assets.py
python3 -I scripts/test-bundle.py
```

The test uses only benign members in an owned temporary directory. It
checks both readers with `dash`, `busybox sh` and `bash --posix`.
Keep this patch until a later upstream tag passes this same test without
the local archive reader. Preserve the no-Python reader on that update.

## Helper errors and target validation patch

`pins.py` catches file and value errors at the command boundary. It prints
one error line. `core.sh` validates target words before pin lookup. It
also maps installer output to one line of printable ASCII.

`python3 -I scripts/test-bundle.py` reproduces missing input, missing
output directory, bad source epoch, bad target and bad option cases.
Drop each patch only when a later upstream tag passes these checks
without that patch.

## Private URL transport patch

`core-net.sh` sends URLs to curl and GNU wget through standard input.
It sends URLs to Python through standard input. URLs with user data,
query data or fragments select one of these tools. BusyBox remains a
fallback for public URLs. When no tool has private input, the installer
fails before it creates the prefix. Local `file://` mirrors still use
the file-copy path.

Source and proxy messages show only the transport and host. Downloader
and Cosign error text is suppressed because it can contain private URLs.
Mirror controls are refused before download. Error text remains one line.

Reproduce these guards with `python3 -I scripts/test-install-private.py`.
The test uses local fake tools and harmless canaries. It checks URL input,
process arguments, proxy output and downloader errors in three shells.
It also checks that TERM stops and reaps the active downloader. The
private-input helper keeps the child PID in the main shell. Cleanup waits
for that child after it sends the stop signal.
Drop this patch only when a later upstream tag passes the same test
without the local changes.
