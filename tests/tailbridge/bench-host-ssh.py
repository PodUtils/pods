#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Compare host sh with raw SSH on a private TCP loopback endpoint. No tailnet."""
import argparse
import hashlib
import json
import math
import os
import pathlib
import pwd
import selectors
import shlex
import shutil
import signal
import socket
import statistics
import subprocess
import tempfile
import time
from contextlib import ExitStack, contextmanager

REMOTE_SHELL = 'if command -v bash >/dev/null 2>&1; then exec bash -s; else exec sh -s; fi'
MIB = 1024 * 1024


def checked(args, env=None):
    subprocess.run(args, check=True, env=env, stdin=subprocess.DEVNULL,
                   stdout=subprocess.DEVNULL, timeout=20)


@contextmanager
def server(directory, port, account, auth_file):
    config = directory / "sshd_config"
    config.write_text(f"""ListenAddress 127.0.0.1
Port {port}
HostKey {directory}/server
AuthorizedKeysFile {auth_file}
PidFile {directory}/sshd.pid
AllowUsers {account}
PubkeyAuthentication yes
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
DisableForwarding yes
PermitTTY no
PermitUserRC no
StrictModes yes
LogLevel ERROR
""")
    sshd = shutil.which("sshd") or "/usr/sbin/sshd"
    with subprocess.Popen([sshd, "-D", "-e", "-f", str(config)],
                          stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, start_new_session=True) as proc:
        try:
            for _ in range(100):
                if proc.poll() is not None:
                    raise RuntimeError("the private OpenSSH server failed to start")
                try:
                    with socket.create_connection(("127.0.0.1", port), timeout=.1):
                        break
                except OSError:
                    time.sleep(.025)
            else:
                raise TimeoutError("the private OpenSSH server did not listen")
            yield
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait(timeout=5)


def trial(argv, code, env, digest, size):
    with tempfile.TemporaryFile() as errs, selectors.DefaultSelector() as sel:
        start = time.monotonic_ns()
        with subprocess.Popen(argv, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=errs, bufsize=0, start_new_session=True) as proc:
            try:
                proc.stdin.write(code)
                proc.stdin.close()
                sel.register(proc.stdout, selectors.EVENT_READ)
                deadline = time.monotonic() + 45

                def read(count):
                    left = deadline - time.monotonic()
                    if left <= 0 or not sel.select(timeout=left):
                        raise TimeoutError("transfer timed out")
                    return os.read(proc.stdout.fileno(), count)

                marker = read(1)
                first = time.monotonic_ns()
                h = hashlib.sha256()
                count = 0
                while True:
                    block = read(64 * 1024)
                    if not block:
                        break
                    last = time.monotonic_ns()
                    h.update(block)
                    count += len(block)
                status = proc.wait(timeout=5)
                end = time.monotonic_ns()
                if marker != b"!" or count != size or h.digest() != digest or status != 23:
                    raise ValueError(f"invalid stream: marker={marker == b'!'}, bytes={count}, status={status}")
                return dict(first_ms=(first-start)/1e6,
                            stream_MiB_s=size/MIB/((last-first)/1e9),
                            total_ms=(end-start)/1e6)
            finally:
                if proc.poll() is None:
                    os.killpg(proc.pid, signal.SIGKILL)
                    proc.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    root = pathlib.Path(__file__).resolve().parents[2]
    parser.add_argument("--tool", type=pathlib.Path, default=root/"scripts/tailbridge")
    parser.add_argument("--baseline", type=pathlib.Path, help="unmodified standalone to compare")
    parser.add_argument("--trials", type=int, default=15)
    parser.add_argument("--mib", type=int, default=16)
    args = parser.parse_args()
    if not (3 <= args.trials <= 100 and 1 <= args.mib <= 256):
        parser.error("select 3–100 trials and 1–256 MiB")
    # Use only disposable key material and configuration. Do not read ambient agent settings.
    os.umask(0o077)
    with ExitStack() as stack:
        tmp = stack.enter_context(tempfile.TemporaryDirectory(prefix="tb-bench-"))
        path = pathlib.Path(tmp).resolve()
        user = pwd.getpwuid(os.getuid())
        # Keep StrictModes enabled even when the system temporary tree is sticky.
        try:
            auth = stack.enter_context(tempfile.TemporaryDirectory(prefix=".tb-bench-", dir=user.pw_dir))
        except OSError:
            auth = tmp
        auth_file = pathlib.Path(auth) / "authorized"
        env = {"PATH": os.defpath, "HOME": str(path), "LC_ALL": "C",
               "TAILBRIDGE_HOST_PREFIX": str(path/"profile"), "TMPDIR": str(path)}
        for key in ("server", "client"):
            checked(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", str(path/key)], env)
        auth_file.write_text("restrict " + (path/"client.pub").read_text())
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        account = user.pw_name
        tool = str(args.tool.resolve())
        with server(path, port, account, auth_file):
            checked(["sh", tool, "host", "setup", "--target", "127.0.0.1",
                     "--user", account, "--transport", "platform", "--ssh-auth", "key",
                     "--key-file", str(path/"client"), "--host-key-file", str(path/"server.pub")], env)
            config = path/"profile"/"ssh_config"
            # Each run starts a fresh SSH connection. Keep the generated key pins.
            config.write_text("Host host\n"
                              f"    Port {port}\n    HostKeyAlias 127.0.0.1\n"
                              "    ControlMaster no\n    ControlPath none\n    ControlPersist no\n"
                              "    GlobalKnownHostsFile /dev/null\n    UpdateHostKeys no\n"
                              + config.read_text())
            # The output is not compressible. Reuse it for every mode and trial.
            payload = os.urandom(args.mib * MIB)
            digest = hashlib.sha256(payload).digest()
            data = path/"payload"
            data.write_bytes(payload)
            del payload
            code = f"printf '!'; cat {shlex.quote(str(data))} || exit 1; exit 23\n".encode()
            modes = {"direct": ["ssh", "-F", str(config), "host", REMOTE_SHELL],
                     "candidate": ["sh", tool, "host", "sh", "-"]}
            if args.baseline:
                modes["baseline"] = ["sh", str(args.baseline.resolve()), "host", "sh", "-"]
            rows = {mode: [] for mode in modes}
            names = list(modes)
            # Discard the first round. Rotate the order to limit warm-cache bias.
            for i in range(args.trials+1):
                for name in names[i % len(names):] + names[:i % len(names)]:
                    row = trial(modes[name], code, env, digest, args.mib * MIB)
                    if i:
                        rows[name].append(row)
            summary = {}
            for name, measurements in rows.items():
                first = sorted(row["first_ms"] for row in measurements)
                summary[name] = {
                    "first_ms_p50": statistics.median(first),
                    "first_ms_p95": first[math.ceil(len(first)*.95)-1],
                    "stream_MiB_s_p50": statistics.median(row["stream_MiB_s"] for row in measurements),
                    "total_ms_p50": statistics.median(row["total_ms"] for row in measurements)}
            print(json.dumps(dict(transport="OpenSSH TCP loopback, new connection per trial",
                                  MiB=args.mib, trials=args.trials, summary=summary,
                                  measurements=rows), indent=2))


if __name__ == "__main__":
    main()
