#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Test the generated platform profile with OpenSSH on owned loopback only."""
import os
import pathlib
import shutil
import socket
import subprocess
import sys
import tempfile
import threading

if os.name != "posix":
    print("SKIP real SSH fixture: a POSIX host is required")
    sys.exit(0)

import pwd

sshd = shutil.which("sshd") or "/usr/sbin/sshd"
if os.geteuid() == 0 or not os.access(sshd, os.X_OK) or not shutil.which("ssh-keygen") or not shutil.which("ssh"):
    print("SKIP real SSH fixture: an unprivileged account, sshd and ssh-keygen are required")
    sys.exit(0)

tool = pathlib.Path(sys.argv[1]).resolve()
user = pwd.getpwuid(os.getuid()).pw_name


def run(args, env, data=b""):
    return subprocess.run(args, env=env, input=data, capture_output=True, timeout=15)


with tempfile.TemporaryDirectory(prefix="tb-ssh.") as work:
    d = pathlib.Path(work)
    # A control socket under this directory cannot fit in sockaddr_un.
    profile = d / ("p" * 100)
    env = {"PATH": os.environ["PATH"], "HOME": work, "LC_ALL": "C",
           "TMPDIR": work, "TAILBRIDGE_HOST_PREFIX": str(profile)}
    for name in ("host", "client", "other"):
        run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", d / name],
            env).check_returncode()
    receiver = d / "receive"
    receiver.write_text('#!/bin/sh\ncat > "$1" && printf "%s\\n" delivered && exit 19\n')
    # The server can only run this receiver. It cannot run a requested command.
    receiver.chmod(0o700)
    config = d / "sshd_config"
    config.write_text(
        f"HostKey {d}/host\nAllowUsers {user}\nAuthorizedKeysFile {d}/client.pub\n"
        f"ForceCommand {receiver} {d}/receipt\n"
        "UsePAM no\nPermitRootLogin no\nPasswordAuthentication no\n"
        "KbdInteractiveAuthentication no\nAuthenticationMethods publickey\n"
        "DisableForwarding yes\nPermitTTY no\nPermitUserRC no\n")
    run([sshd, "-t", "-f", config], env).check_returncode()

    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        listener.settimeout(8)
        port = str(listener.getsockname()[1])
        setup = ["sh", tool, "host", "setup", "--transport", "platform",
                 "--user", user, "--target", "127.0.0.1", "--port", port,
                 "--key-file", d / "client", "--host-key-file"]

        def exchange(pin, payload):
            run([*setup, d / pin], env).check_returncode()
            cfg = (profile / "ssh_config").read_text()
            assert "ControlPath none" in cfg and "StrictHostKeyChecking yes" in cfg
            assert (profile / "known_hosts").read_text().startswith("[127.0.0.1]:" + port + " ")
            errors = []

            def serve():
                try:
                    sock, _ = listener.accept()
                    with sock:
                        # Never log keys, account names, ports or fingerprints.
                        subprocess.run([sshd, "-i", "-e", "-f", config], stdin=sock,
                                       stdout=sock, stderr=subprocess.DEVNULL, timeout=12)
                except (OSError, subprocess.TimeoutExpired) as error:
                    errors.append(type(error).__name__)

            thread = threading.Thread(target=serve)
            thread.start()
            try:
                return run(["sh", tool, "host", "sh", "-"], env, payload)
            finally:
                thread.join(13)
                assert not thread.is_alive() and not errors, "loopback fixture did not finish"

        payload = b"approved fixture message\nsecond line\n"
        ok = exchange("host.pub", payload)
        assert ok.returncode == 19 and ok.stdout == b"delivered\n", "valid pinned SSH failed"
        assert (d / "receipt").read_bytes() == payload
        bad = exchange("other.pub", b"must never arrive\n")
        assert bad.returncode == 255, "a wrong server key must fail"
        assert (d / "receipt").read_bytes() == payload, "data reached the wrong host"

print("PASS real platform SSH: nondefault port, socket-free delivery, status and wrong-key refusal")
