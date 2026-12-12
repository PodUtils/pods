#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Build the pinned installer and the offline release bundle."""
from hashlib import sha256
from pathlib import Path
import os
import subprocess
import sys
import tomllib

ROOT = Path(__file__).resolve().parent.parent
TARGETS = ("x86_64-unknown-linux-musl", "aarch64-unknown-linux-musl")


def main():
    os.chdir(ROOT)
    version = tomllib.loads(Path("Cargo.toml").read_text())["workspace"]["package"]["version"]
    files = [f"pods-{target}" for target in TARGETS]
    dist = Path("dist")
    for name in files:
        if not (dist / name).is_file():
            raise ValueError(f"missing release binary: {name}")
        (dist / name).chmod(0o755)
    pins = [sys.executable, "-I", "scripts/install/pins.py"]
    subprocess.run(pins + ["sums", "dist"] + files, check=True)
    subprocess.run(pins + ["stamp", "scripts/install/pods.sh", "--version", version,
                          "--assets", "dist", "--out", "dist/pods-install.sh"], check=True)
    subprocess.run(pins + ["bundle", f"dist/pods-{version}.tar.gz", f"pods-{version}",
                          "dist/pods-install.sh"] + [f"dist/{name}" for name in files], check=True)
    subprocess.run(["sh", "tools/tailbridge/build.sh", "--check"], check=True)
    bridge = dist / "tailbridge"
    bridge.write_bytes(Path("scripts/tailbridge").read_bytes())
    bridge.chmod(0o755)
    assets = sorted(p for p in dist.iterdir() if p.is_file() and p.name not in {"SHA256SUMS", "SHA256SUMS.sigstore.json"})
    (dist / "SHA256SUMS").write_text("".join(f"{sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in assets))
    return 0


if __name__ == "__main__":
    sys.exit(main())
