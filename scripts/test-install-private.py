#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Check private URL transport with local fake downloaders and harmless canaries."""
from pathlib import Path
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
FAKE = '''#!/usr/bin/python3
import os, pathlib, sys
name = pathlib.Path(sys.argv[0]).name
if "--help" in sys.argv:
    print("GNU Wget --no-config")
    sys.exit(0)
if name == "python3" and sys.argv[-1] == "import urllib.request":
    sys.exit(0)
url = os.environ["CANARY_URL"]
if os.environ.get("PRIVATE") == "1":
    assert not any("canary-" in arg for arg in sys.argv[1:])
    incoming = sys.stdin.read()
    assert url in incoming
else:
    assert url in sys.argv
pathlib.Path(os.environ["MARKER"]).write_text(name)
print(url, file=sys.stderr)
sys.exit(1)
'''
DRIVER = '''
INST_NAME=pods INST_ENV=PODS INST_VERSION=0.1.0
. scripts/install/core.sh
. scripts/install/core-net.sh
inst_check_mirror
inst_proxy
inst_detect_downloader
inst_say "source: $(inst_url_label "$PODS_MIRROR")"
inst_fetch "$PODS_MIRROR" "$DEST" || inst_die "download from $(inst_url_label "$PODS_MIRROR") failed"
'''


def main():
    os.chdir(ROOT)
    checks = 0
    with tempfile.TemporaryDirectory(prefix="pods-private-check-") as scratch:
        temp = Path(scratch)
        for name in ("curl", "wget", "python3", "busybox"):
            program = temp / name
            program.write_text(FAKE)
            program.chmod(0o755)
        for shell in (["dash"], ["busybox", "sh"], ["bash", "--posix"]):
            # Resolve the shell before the fake tools enter PATH.
            import shutil
            command = [shutil.which(shell[0]), *shell[1:]]
            for tool in ("curl", "wget", "python3", "busybox"):
                marker = temp / "marker"
                marker.unlink(missing_ok=True)
                url = "http://canary-user:canary-pass@mirror.invalid/base?access=canary-query"
                environment = {**os.environ, "PATH": f"{temp}:{os.environ['PATH']}", "PODS_MIRROR": url,
                               "PODS_DOWNLOADER": tool, "CANARY_URL": url, "PRIVATE": "1",
                               "MARKER": str(marker), "DEST": str(temp / "output"),
                               "https_proxy": "http://canary-proxy:canary-secret@proxy.invalid/path?key=canary-value"}
                result = subprocess.run(command + ["-c", DRIVER], env=environment, capture_output=True, text=True, timeout=10)
                assert result.returncode == 1 and marker.exists(), (tool, result.stdout, result.stderr)
                assert "canary-" not in result.stdout + result.stderr, (tool, result.stdout, result.stderr)
                assert "proxy: http://proxy.invalid" in result.stdout
                if tool == "busybox":
                    assert marker.read_text() == "curl"
                checks += 1
            marker.unlink()
            url = "http://mirror.invalid/public"
            result = subprocess.run(command + ["-c", DRIVER], env={**environment, "PODS_DOWNLOADER": "busybox",
                                    "PODS_MIRROR": url, "CANARY_URL": url, "PRIVATE": "0"},
                                    capture_output=True, text=True, timeout=10)
            assert result.returncode == 1 and marker.read_text() == "busybox"
            assert "canary-" not in result.stdout + result.stderr
            checks += 1
            marker.unlink()
            no_safe = DRIVER.replace("inst_detect_downloader", '''
inst_have() { [ "$1" = busybox ]; }
python3() { return 1; }
busybox() { return 0; }
inst_detect_downloader''')
            result = subprocess.run(command + ["-c", no_safe], env=environment,
                                    capture_output=True, text=True, timeout=10)
            assert result.returncode == 1 and not marker.exists()
            assert "canary-" not in result.stdout + result.stderr
            assert "private URL input" in result.stderr
            checks += 1
            local = temp / "local-source"
            local.write_bytes(b"local mirror bytes")
            result = subprocess.run(command + ["-c", DRIVER], env={**environment, "PODS_MIRROR": f"file://{local}"},
                                    capture_output=True, text=True, timeout=10)
            assert result.returncode == 0 and (temp / "output").read_bytes() == local.read_bytes()
            assert "canary-" not in result.stdout + result.stderr
            checks += 1
        print(f"private installer checks: {checks} passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
