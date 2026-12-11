#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Check archive refusal with benign members in an owned temporary directory."""
from pathlib import Path
import copy
import gzip
import io
import os
import subprocess
import tarfile
import tempfile
import tomllib

ROOT = Path(__file__).resolve().parent.parent


def write_archive(path, members):
    with tarfile.open(path, "w:gz", format=tarfile.USTAR_FORMAT) as archive:
        for member, data in members:
            archive.addfile(member, io.BytesIO(data) if member.isreg() else None)


def main():
    os.chdir(ROOT)
    version = tomllib.loads(Path("Cargo.toml").read_text())["workspace"]["package"]["version"]
    source = Path(f"dist/pods-{version}.tar.gz")
    with tarfile.open(source, "r:gz") as archive:
        baseline = [(copy.copy(m), archive.extractfile(m).read() if m.isreg() else b"") for m in archive]
    binary = next(i for i, (m, _) in enumerate(baseline) if m.name.endswith("x86_64-unknown-linux-musl"))
    cases = {}
    extra = tarfile.TarInfo(f"pods-{version}/extra.txt")
    cases["extra"] = baseline + [(extra, b"")]
    cases["duplicate"] = baseline + [baseline[binary]]
    for name, kind in (("link", tarfile.SYMTYPE), ("hardlink", tarfile.LNKTYPE), ("special", tarfile.FIFOTYPE)):
        changed = copy.deepcopy(baseline)
        member = changed[binary][0]
        member.type, member.size = kind, 0
        if name != "special":
            member.linkname = "pods-install.sh"
        changed[binary] = (member, b"")
        cases[name] = changed
    changed = copy.deepcopy(baseline)
    member, body = changed[binary]
    member.size += 1
    changed[binary] = (member, body + b"x")
    cases["size"] = changed
    changed = copy.deepcopy(baseline)
    member, body = changed[binary]
    changed[binary] = (member, bytes([body[0] ^ 1]) + body[1:])
    cases["hash"] = changed
    cases["expanded"] = baseline
    with tempfile.TemporaryDirectory(prefix="pods-bundle-check-") as scratch:
        temp = Path(scratch)
        stamped = Path("dist/pods-install.sh").read_text()
        fallback = temp / "fallback.sh"
        override = 'inst_have() { [ "$1" != python3 ] && command -v "$1" > /dev/null 2>&1; }\n'
        fallback.write_text(stamped.rsplit('inst_main "$@"', 1)[0] + override + 'inst_main "$@"\n')
        checks = 0
        for shell in (["dash"], ["busybox", "sh"], ["bash", "--posix"]):
            for reader, installer in (("python", Path("dist/pods-install.sh")), ("tar", fallback)):
                for label, entries in {"valid": baseline, **cases}.items():
                    bundle = temp / f"{label}.tar.gz"
                    write_archive(bundle, entries)
                    if label == "expanded":
                        with gzip.open(bundle, "ab") as extra:
                            extra.write(bytes(2 * 1024 * 1024))
                    prefix = temp / f"{shell[0]}-{reader}-{label}"
                    result = subprocess.run(shell + [str(installer), "--prefix", str(prefix), "--offline", str(bundle)],
                                            capture_output=True, text=True, timeout=20)
                    expected = 0 if label == "valid" else 1
                    assert result.returncode == expected, (shell, reader, label, result.returncode, result.stdout, result.stderr)
                    assert (prefix / "pods").exists() == (label == "valid"), (reader, label)
                    checks += 1
        tool = ["python3", "-I", "scripts/install/pins.py", "bundle"]
        for arguments, environment in [
            ([str(temp / "missing" / "out.tar.gz"), "pods", str(source)], os.environ.copy()),
            ([str(temp / "out.tar.gz"), "pods", str(temp / "missing-input")], os.environ.copy()),
            ([str(temp / "out.tar.gz"), "pods", str(source)], {**os.environ, "SOURCE_DATE_EPOCH": "invalid"}),
        ]:
            result = subprocess.run(tool + arguments, capture_output=True, text=True, env=environment, timeout=10)
            assert result.returncode == 1 and len(result.stderr.splitlines()) == 1, result.stderr
            checks += 1
        for argument, target in [("--unknown\noption", ""), ("--dry-run", "bad\ntriple")]:
            result = subprocess.run(["sh", "dist/pods-install.sh", argument], env={**os.environ, "PODS_TARGET": target},
                                    capture_output=True, text=True, timeout=10)
            assert result.returncode in (1, 2) and len(result.stderr.splitlines()) == 1, result.stderr
            checks += 1
        print(f"bundle checks: {checks} passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
