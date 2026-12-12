# SPDX-License-Identifier: 0BSD
"""Run the pinned daemon offline under separate Linux socket restrictions."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

from restrict_socket import restrict
from socket import AF_NETLINK, AF_UNIX


def check(bundle, family, error):
    with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
        prefix = Path(tmp) / "node"
        tool = Path(__file__).resolve().parents[2] / "scripts/tailbridge"
        command = ["sh", tool, "cloud", "install", "--offline", "--bundle", bundle,
                   "--prefix", prefix, "--persistence", "none", "--ephemeral",
                   "--no-ssh", "--no-login"]
        try:
            result = subprocess.run(["timeout", "-k", "10", "20", *command],
                                    preexec_fn=(lambda: restrict(family)) if family else None,
                                    capture_output=True, timeout=35)
            if error:
                if result.returncode != 1 or error not in result.stderr:
                    raise RuntimeError(f"{family.name}: expected a specific startup failure")
                for name in ("active", "installation", "bridge.sh", "bin/tailbridge",
                             "bin/cloud-agent", "run/child", "run/supervisor",
                             "run/operation.lock", "run/start-failure", "run/ts.sock"):
                    if os.path.lexists(prefix / name):
                        raise RuntimeError(f"{family.name}: leftover {name}")
                print(f"ok {family.name} denied, rollback and cleanup")
            elif result.returncode or not (prefix / "run/ts.sock").is_socket():
                raise RuntimeError("unrestricted native startup failed")
        finally:
            if (prefix / "installation").exists():
                subprocess.run(["sh", tool, "cloud", "stop", "--prefix", prefix],
                               check=True, capture_output=True, timeout=45)
        if (prefix / "run/child").exists() or (prefix / "run/supervisor").exists():
            raise RuntimeError("stop left active process records")
        if not error:
            print("ok unrestricted userspace daemon and stop")


if __name__ == "__main__":
    if len(sys.argv) != 2 or not (Path(sys.argv[1]) / "BUNDLE.sha256").is_file():
        sys.exit("Usage: native_startup.py PREPARED_BUNDLE_DIRECTORY")
    check(sys.argv[1], AF_NETLINK, b"route netlink")
    check(sys.argv[1], AF_UNIX, b"Unix socket")
    check(sys.argv[1], None, None)
