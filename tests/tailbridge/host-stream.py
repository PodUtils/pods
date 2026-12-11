#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Catch buffered PowerShell output, mixed streams and unreaped child filters."""
import os
import pathlib
import selectors
import signal
import subprocess
import sys
import tempfile
import time

tool = pathlib.Path(sys.argv[1]).resolve()
with tempfile.TemporaryDirectory(prefix="tb-host-stream.") as directory:
    path = pathlib.Path(directory)
    path.chmod(0o700)
    config = path / "config"
    config.write_text("Host host\n    HostName fixture.example.invalid\n")
    config.chmod(0o600)
    ssh = path / "ssh"
    ssh.write_text("""#!/bin/sh
trap 'exit 143' TERM
cat > /dev/null
printf '%s' "$$" > "$STREAM_DIR/child"
printf 'first\\r\\n\\340\\244\\250\\346\\227\\245\\303\\251\\000\\377'
printf 'error-first\\r\\n' >&2
while [ ! -f "$STREAM_DIR/release" ]; do :; done
printf 'last\\r\\n'
printf 'error-last\\r\\n' >&2
exit 17
""")
    ssh.chmod(0o700)
    env = dict(os.environ, STREAM_DIR=str(path), BRIDGE_SSH=str(ssh),
               BRIDGE_SSH_CONFIG=str(config), BRIDGE_TAILNET="platform",
               TAILBRIDGE_HOST_PREFIX=str(path / "profile"))

    def start():
        process = subprocess.Popen(["sh", str(tool), "host", "ps", "fixture"],
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        selector = selectors.DefaultSelector()
        selector.register(process.stdout, selectors.EVENT_READ, "out")
        selector.register(process.stderr, selectors.EVENT_READ, "err")
        early = {"out": b"", "err": b""}
        deadline = time.monotonic() + 5
        try:
            while not all(early.values()):
                assert time.monotonic() < deadline, "output was buffered"
                for key, _ in selector.select(timeout=0.1):
                    early[key.data] += os.read(key.fd, 4096)
                assert process.poll() is None, "remote command ended before release"
        except Exception:
            process.terminate()
            process.communicate(timeout=5)
            raise
        selector.close()
        return process, early

    process, early = start()
    (path / "release").touch()
    out, err = process.communicate(timeout=5)
    assert process.returncode == 17
    assert early["out"] + out == b"first\n" + "न日é".encode() + b"\0\xfflast\n"
    assert early["err"] + err == b"error-first\nerror-last\n"
    (path / "release").unlink()
    process, _ = start()
    child = int((path / "child").read_text())
    process.send_signal(signal.SIGTERM)
    process.communicate(timeout=5)
    assert process.returncode != 0
    try:
        os.kill(child, 0)
    except ProcessLookupError:
        pass
    else:
        raise AssertionError("SSH child was not reaped")
print("PASS 2 streaming and child-cleanup checks")
