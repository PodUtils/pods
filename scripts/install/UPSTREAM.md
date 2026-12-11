# Installer core

The three shared files are unchanged from `PodUtils/podcrates` at
`v0.93.0`, commit `086843651c287c8fa4301fa841af12ed305f2e7c`.

| File | SHA-256 |
| --- | --- |
| `core.sh` | `9238e0410d58c2eeacfdd23ad7ba4c08f848ed9e41e7fc4a6383d3319bb704b6` |
| `core-net.sh` | `85bbaf3d4b8c4b6bee32a5b3de98e5eeb0ecc5375db30120e59cb7a824cd7f73` |
| `pins.py` | `7a3632c60494b4aace45db37e88b277a1353e8713d60c288430b452e16ea0205` |

No local patch is present. Use `python3 -I scripts/install/pins.py check
scripts/install/pods.sh` to check the source installer. Use
`python3 -I scripts/release-assets.py` to stamp the release installer.
Use `sh scripts/check-install.sh` to check the stamped installer in
`dash`, `busybox sh` and `bash --posix`.
