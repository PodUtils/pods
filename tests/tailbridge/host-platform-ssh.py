#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Test the generated platform profile with OpenSSH on owned loopback only."""
import os
import pathlib
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
from contextlib import ExitStack

if os.name != "posix":
    print("SKIP real SSH fixture: a POSIX host is required")
    sys.exit(0)

import pwd

sshd = shutil.which("sshd") or "/usr/sbin/sshd"
if os.geteuid() == 0 or not os.access(sshd, os.X_OK) or not shutil.which("ssh-keygen") or not shutil.which("ssh"):
    print("SKIP real SSH fixture: unprivileged OpenSSH client and server are required")
    sys.exit(0)

tool = pathlib.Path(sys.argv[1]).resolve()
account = pwd.getpwuid(os.getuid())
user = account.pw_name


def run(args, env, data=b""):
    return subprocess.run(args, env=env, input=data, capture_output=True, timeout=15)


with ExitStack() as stack:
    work = stack.enter_context(tempfile.TemporaryDirectory(prefix="tb-ssh."))
    d = pathlib.Path(work)
    # StrictModes checks ancestors of an authorized-keys file outside the
    # account home. A sticky, world-writable /tmp is not an authorized path.
    try:
        auth = stack.enter_context(tempfile.TemporaryDirectory(prefix=".tb-ssh-", dir=account.pw_dir))
    except OSError:
        # A sandbox may not allow writes to the actual home. The fixture
        # can still work when the sandbox temporary tree has private ancestors.
        auth = work
    auth_file = pathlib.Path(auth) / "authorized"

    # A control socket under this directory cannot fit in sockaddr_un.
    profile = d / ("p" * 100)
    env = {"PATH": os.environ["PATH"], "HOME": work, "LC_ALL": "C",
           "TMPDIR": work, "TAILBRIDGE_HOST_PREFIX": str(profile)}
    for name in ("host", "client", "other"):
        run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", d / name],
            env).check_returncode()
    auth_file.write_bytes((d / "client.pub").read_bytes())
    auth_file.chmod(0o600)
    receiver = d / "receive"
    receiver.write_text('#!/bin/sh\ncat > "$1" && printf "%s\\n" delivered && exit 19\n')
    # The server can only run this receiver. It cannot run a requested command.
    receiver.chmod(0o700)
    config = d / "sshd_config"
    config.write_text(
        f"HostKey {d}/host\nAllowUsers {user}\nAuthorizedKeysFile {auth_file}\n"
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
            log = d / "sshd-fixture.log"

            def serve():
                try:
                    sock, _ = listener.accept()
                    with sock, log.open("wb") as diagnostic:
                        subprocess.run([sshd, "-i", "-e", "-f", config], stdin=sock,
                                       stdout=sock, stderr=diagnostic, timeout=12)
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
        if ok.returncode != 19 or ok.stdout != b"delivered\n":
            # Classify the private tool output. Never print its raw bytes.
            detail = ((d / "sshd-fixture.log").read_bytes() + b"\n" + ok.stderr).lower()
            classes = (
                (b"account is locked|not allowed because account", "fixture account is locked"),
                (b"no matching key exchange", "no matching key exchange"),
                (rb"permission denied \(publickey", "publickey authentication refused"),
                (b"setgroups|setresuid|setgid", "fixture process credential setup failed"),
                (b"re-exec|reexec", "server re-exec failed"),
                (b"bad ownership or modes", "private file ownership or mode refused"),
                (b"host key verification failed|host identification has changed", "host key refused"),
                (b"connection closed|connection reset", "connection closed"),
                (b"session opened|accepted publickey", "publickey accepted"),
            )
            reasons = [label for pattern, label in classes if re.search(pattern, detail)]
            raise AssertionError(f"valid pinned SSH failed (exit {ok.returncode}): "
                                 + (", ".join(reasons) or "unclassified SSH result"))
        assert (d / "receipt").read_bytes() == payload
        bad = exchange("other.pub", b"must never arrive\n")
        assert bad.returncode == 255, "a wrong server key must fail"
        assert (d / "receipt").read_bytes() == payload, "data reached the wrong host"

print("PASS real platform SSH: nondefault port, socket-free delivery, status and wrong-key refusal")
