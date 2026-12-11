# SPDX-License-Identifier: 0BSD
# The default command keeps the standalone cloud installer interface.
case ${1:-} in cloud|agent) shift;; esac
case ${1:-} in
    version|--version|-V) printf '%s\n' 'tailbridge 0.1.0';exit 0;;
    host)
        shift
        tailbridge_host_dispatch "$@"
        exit $?;;
esac
