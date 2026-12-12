# SPDX-License-Identifier: 0BSD
"""Exercise the standalone against an isolated OpenSSH server on loopback."""
import argparse
from contextlib import contextmanager
import hashlib
import json
import math
import os
from pathlib import Path
import pwd
import secrets
import shutil
import socket
import statistics
import subprocess as sp
import tempfile
import time

from restrict_socket import restrict


BRIDGE = Path(__file__).resolve().parents[2] / "scripts/tailbridge"
SERVER = shutil.which("sshd") or "/usr/sbin/sshd"
USER = pwd.getpwuid(os.getuid())


def deny_unix():
    restrict(socket.AF_UNIX)


def run(*args, expected=0, **kwargs):
    p = sp.run(args, capture_output=True, timeout=15, **kwargs)
    if p.returncode != expected:
        raise RuntimeError(f"{Path(args[0]).name} returned {p.returncode}, expected {expected}")
    return p.stdout


@contextmanager
def endpoint(root, classical=False):
    for name in ("server", "client", "other"):
        run("ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", root / name)
    # OpenSSH checks all parents of authorized_keys up to the account home.
    with tempfile.TemporaryDirectory(dir=USER.pw_dir) as d:
        auth = Path(d) / "authorized_keys"
        auth.write_bytes(b"restrict " + (root / "client.pub").read_bytes())
        with socket.socket() as reservation:
            reservation.bind(("127.0.0.1", 0))
            port = reservation.getsockname()[1]
        cfg = root / "server.conf"
        cfg.write_text(f"""ListenAddress 127.0.0.1
Port {port}
HostKey {root}/server
PidFile {root}/sshd.pid
AuthorizedKeysFile {auth}
AllowUsers {USER.pw_name}
StrictModes yes
AuthenticationMethods publickey
UsePAM no
PermitRootLogin no
DisableForwarding yes
PermitTTY no
LogLevel ERROR
""")
        if classical:
            with cfg.open("a") as stream:
                stream.write("KexAlgorithms curve25519-sha256\n")
        run(SERVER, "-t", "-f", cfg)
        with sp.Popen([SERVER, "-D", "-e", "-f", cfg], stderr=sp.DEVNULL) as server:
            try:
                for _ in range(100):
                    if server.poll() is not None:
                        raise RuntimeError("fixture sshd stopped before the test")
                    if (root / "sshd.pid").exists():
                        break
                    time.sleep(.05)
                else:
                    raise RuntimeError("fixture sshd startup timed out")
                yield port
            finally:
                server.terminate()
                try:
                    server.wait(timeout=5)
                except sp.TimeoutExpired:
                    server.kill()


class Client:
    def __init__(self, root, port, script=BRIDGE):
        self.root = root
        self.prefix = root / secrets.token_hex(3)
        self.config = self.prefix / "ssh_config"
        self.env = {"HOME": str(root), "PATH": os.environ["PATH"],
                    "TAILBRIDGE_HOST_PREFIX": str(self.prefix), "LC_ALL": "C"}
        self.port = str(port)
        self.command = ["sh", str(script), "host"]

    def setup(self, *options, pin="server", key="client", deny=False, legacy=False):
        opts = [] if legacy else ["--port", self.port]
        run(*self.command, "setup", "--transport", "platform", "--user", USER.pw_name,
            "--target", "127.0.0.1", "--no-pq", "--host-key-file", self.root / f"{pin}.pub",
            "--key-file", self.root / key, *opts, *options, env=self.env,
            preexec_fn=deny_unix if deny else None)
        if legacy:
            # An old standalone can use the same fixture via its private config.
            with self.config.open("a") as f:
                f.write(f"    Port {self.port}\n")
            hosts = self.prefix / "known_hosts"
            hosts.write_text(hosts.read_text().replace("127.0.0.1", f"[127.0.0.1]:{self.port}"))

    def execute(self, code, status, deny=False):
        return run(*self.command, "sh", "-", input=code.encode(), env=self.env,
                   expected=status, preexec_fn=deny_unix if deny else None)

    @contextmanager
    def shared(self):
        self.setup()
        try:
            yield
        finally:
            if any(path.is_socket() for path in self.prefix.iterdir()):
                run("ssh", "-F", self.config, "-O", "exit", "host", env=self.env)


def switch_profiles(root, port):
    first, wrong = Client(root, port), Client(root, port)
    first.setup("--no-ssh-mux")
    wrong.setup("--no-ssh-mux", pin="other")
    marker = root / "wrong-destination"
    # Source the generated exports, then change just the selected profile.
    for target, status in ((first.prefix, 17), (wrong.prefix, 255), (root / "missing", 1)):
        env = dict(first.env, NEXT=str(target), EXPORTS=str(first.prefix / "env"))
        shell = '. "$EXPORTS"; export TAILBRIDGE_HOST_PREFIX="$NEXT"; exec "$@"'
        command = ["sh", "-c", shell, "profile-test", *first.command]
        run(*command, "sh", "-", input=f"touch {marker}; exit 17\n".encode(),
            expected=status, env=env)
        if marker.exists() != (status == 17):
            raise RuntimeError("profile switch used the wrong destination")
        marker.unlink(missing_ok=True)
        run(*command, "doctor", expected=0 if status == 17 else 1, env=env)
    print("ok profile switching, wrong pin and missing profile")


def check(root, port):
    switch_profiles(root, port)
    c = Client(root, port)
    data = root / "source"
    data.write_bytes(bytes(range(256)) * 1024)
    marker = root / "marker"
    command = f"echo once >> {marker}\ncat {data}\nexit 19\n"
    for options, denied in ((["--no-ssh-mux"], False), ([], True)):
        c.setup(*options, deny=denied)
        if c.execute(command, 19, deny=True) != data.read_bytes():
            raise RuntimeError("binary payload changed")
        if marker.read_bytes() != b"once\n":
            raise RuntimeError("command ran more than once")
        marker.unlink()
        run(*c.command, "doctor", env=c.env, preexec_fn=deny_unix)
        c.setup(*options, pin="other", deny=denied)
        c.execute(command, 255, deny=True)
        if marker.exists():
            raise RuntimeError("wrong host key allowed a remote write")
    with c.shared():
        c.execute("exit 23", 23)
        run("ssh", "-F", c.config, "-O", "check", "host", env=c.env)
        # Keep the original master live across both profile changes.
        saved = root / "original.conf"
        shutil.copy(c.config, saved)
        try:
            c.setup(pin="other")
            c.execute(command, 255)
            c.setup(key="other")
            c.execute(command, 255)
            if marker.exists():
                raise RuntimeError("an old master bypassed identity verification")
        finally:
            shutil.copy(saved, c.config)
    print("ok real SSH, denied Unix sockets, binary output, status and live master isolation")


def measure(root, port, args):
    data = root / "source"
    payload = bytes(range(256)) * (4096 * args.mib)
    data.write_bytes(payload)
    digest = hashlib.sha256(payload).digest()
    code = f"cat {data}\nexit 19\n".encode()
    c = Client(root, port)
    c.setup("--no-ssh-mux")
    runners = {"openssh": (["ssh", "-F", c.config, "host", "sh -s"], c.env),
               "tailbridge": (c.command + ["sh", "-"], c.env)}
    if args.baseline:
        old = Client(root, port, args.baseline)
        old.setup(legacy=True)
        # Disable sharing for a like-for-like connection cost.
        old.config.write_text("ControlMaster no\nControlPath none\n" + old.config.read_text())
        runners["baseline"] = (old.command + ["sh", "-"], old.env)
    samples = {name: [] for name in runners}
    names = list(runners)
    for _ in range(args.trials):
        for name in names:
            cmd, env = runners[name]
            start = time.monotonic()
            with sp.Popen(["timeout", "-k", "2", "60", *cmd], stdin=sp.PIPE,
                          stdout=sp.PIPE, stderr=sp.DEVNULL, env=env) as p:
                p.stdin.write(code)
                p.stdin.close()
                first = p.stdout.read(1)
                received = time.monotonic()
                output = first + p.stdout.read()
                end = time.monotonic()
                if p.wait() != 19 or len(output) != len(payload) or hashlib.sha256(output).digest() != digest:
                    raise RuntimeError(f"{name}: payload or status mismatch")
            samples[name].append({"first_ms": (received - start) * 1000,
                                  "mib_per_s": args.mib / (end - received)})
        names = names[1:] + names[:1]
    for name, records in samples.items():
        times = sorted(x["first_ms"] for x in records)
        print(json.dumps(dict(client=name, mib=args.mib, median_ms=statistics.median(times),
                              p95_ms=times[math.ceil(.95 * len(times)) - 1], trials=records)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--trials", type=int, default=0)
    parser.add_argument("--mib", type=int, default=16)
    parser.add_argument("--baseline", type=Path)
    args = parser.parse_args()
    if os.geteuid() == 0 or not os.access(SERVER, os.X_OK):
        parser.error("run as an ordinary account with OpenSSH server installed")
    if args.trials < 0 or args.mib < 1:
        parser.error("use a positive payload size and a nonnegative trial count")
    os.umask(0o077)
    with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
        with endpoint(Path(tmp)) as selected:
            check(Path(tmp), selected)
            if args.trials:
                measure(Path(tmp), selected, args)
    with tempfile.TemporaryDirectory(dir="/tmp") as tmp:
        with endpoint(Path(tmp), classical=True) as selected:
            client = Client(Path(tmp), selected)
            client.setup("--no-ssh-mux")
            client.execute("exit 21", 21)
            print("ok classical-only SSH server with --no-pq")
