#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Catch binary corruption, lost buffered bytes and half-close failures."""
import pathlib
import socket
import subprocess
import sys
import threading

root = pathlib.Path(sys.argv[1])
shell = """
. "$1/tools/tailbridge/host-common.sh"
. "$1/tools/tailbridge/host-ops.sh"
command() { [ "$2" = python3 ]; }
tb_host_connect "$2" target.example.invalid 22
"""


def run_case(response, payload, expected, expected_status):
    errors = []
    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(1)
    listener.settimeout(10)

    def serve():
        try:
            with listener.accept()[0] as connection:
                connection.settimeout(10)
                request = b""
                while b"\r\n\r\n" not in request:
                    request += connection.recv(4096)
                assert request.startswith(b"CONNECT target.example.invalid:22 HTTP/1.1\r\n")
                connection.sendall(response)
                if expected_status == 0:
                    received = b""
                    while True:
                        chunk = connection.recv(4096)
                        if not chunk:
                            break
                        received += chunk
                    assert received == payload
                    connection.sendall(received)
        except Exception as error:
            errors.append(error)
        finally:
            listener.close()

    thread = threading.Thread(target=serve)
    thread.start()
    port = listener.getsockname()[1]
    result = subprocess.run(
        ["sh", "-c", shell, "sh", str(root), f"127.0.0.1:{port}"],
        input=payload, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=15,
    )
    thread.join(timeout=10)
    assert not thread.is_alive()
    assert not errors, errors
    assert result.returncode == expected_status, result.stderr
    assert result.stdout == expected
    if expected_status:
        assert result.stderr.count(b"\n") == 1


binary = bytes(range(256)) * 64
banner = b"SSH-2.0-fixture\r\n"
run_case(b"HTTP/1.1 200 Connection established\r\n\r\n" + banner,
         binary, banner + binary, 0)
run_case(b"HTTP/1.1 403 Refused\r\n\r\n", b"", b"", 1)
run_case(b"HTTP/1.1 200 Connection established\r\n" + b"X" * 70000,
         b"", b"", 1)
print("PASS 3 binary CONNECT checks")
