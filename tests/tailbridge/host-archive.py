#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Pin archive root spelling and type checks for GNU and BusyBox tar."""
import gzip
import io
import pathlib
import shutil
import subprocess
import sys
import tarfile
import tempfile

root = pathlib.Path(sys.argv[1]).resolve()
shell = """
. "$1/tools/tailbridge/host-common.sh"
. "$1/tools/tailbridge/host-install.sh"
WORK=$2
if [ "$4" = busybox ]; then tar() { busybox tar "$@"; }; fi
tb_host_archive_check "$3" root
"""
cases = [("slash", True), ("bare", True), ("regular", False),
         ("traversal", False), ("link", False)]
engines = ["default"] + (["busybox"] if shutil.which("busybox") else [])
with tempfile.TemporaryDirectory(prefix="tb-host-archive.") as directory:
    work = pathlib.Path(directory)
    for name, valid in cases:
        data = io.BytesIO()
        with tarfile.open(fileobj=data, mode="w", format=tarfile.USTAR_FORMAT) as archive:
            member = tarfile.TarInfo("root")
            member.type = tarfile.REGTYPE if name == "regular" else tarfile.DIRTYPE
            archive.addfile(member)
            member = tarfile.TarInfo("root/../escape" if name == "traversal" else "root/file")
            if name == "link":
                member.type = tarfile.SYMTYPE
                member.linkname = "file"
            archive.addfile(member)
        content = bytearray(data.getvalue())
        if name == "bare":
            content[:100] = b"root" + bytes(96)
            content[148:156] = b" " * 8
            checksum = sum(content[:512])
            content[148:156] = f"{checksum:06o}\0 ".encode()
        fixture = work / (name + ".tgz")
        fixture.write_bytes(gzip.compress(content))
        for engine in engines:
            result = subprocess.run(["sh", "-c", shell, "sh", str(root), str(work),
                                     str(fixture), engine], stdout=subprocess.PIPE,
                                    stderr=subprocess.PIPE, timeout=10)
            assert (result.returncode == 0) == valid, (name, engine, result.stderr)
            if not valid:
                assert result.stderr.count(b"\n") == 1
print(f"PASS {len(cases) * len(engines)} source archive checks")
