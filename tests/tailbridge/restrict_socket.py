# SPDX-License-Identifier: 0BSD
"""Apply a socket restriction to this test process and its children."""
import ctypes as c
import errno
import os
import socket
import sys


class Comparison(c.Structure):
    _fields_ = [("arg", c.c_uint), ("op", c.c_int),
                ("value", c.c_uint64), ("mask", c.c_uint64)]


def restrict(family):
    lib = c.CDLL("libseccomp.so.2")
    lib.seccomp_init.restype = c.c_void_p
    ctx = c.c_void_p(lib.seccomp_init(0x7fff0000))  # SCMP_ACT_ALLOW
    if not ctx:
        raise RuntimeError("cannot allocate test filter")
    try:
        syscall = lib.seccomp_syscall_resolve_name(b"socket")
        match = Comparison(0, 4, family, 0)  # SCMP_CMP_EQ
        deny = 0x50000 | errno.EPERM
        if syscall < 0 or lib.seccomp_rule_add_array(ctx, deny, syscall, 1, c.byref(match)):
            raise RuntimeError("cannot add socket rule")
        if lib.seccomp_load(ctx):
            raise RuntimeError("cannot apply test filter")
    finally:
        lib.seccomp_release(ctx)
    try:
        with socket.socket(family, socket.SOCK_RAW if family == socket.AF_NETLINK else socket.SOCK_STREAM):
            raise RuntimeError("socket was not restricted")
    except PermissionError as error:
        if error.errno != errno.EPERM:
            raise


if __name__ == "__main__":
    restrict({"unix": socket.AF_UNIX, "netlink": socket.AF_NETLINK}[sys.argv[1]])
    os.execvp(sys.argv[2], sys.argv[2:])
