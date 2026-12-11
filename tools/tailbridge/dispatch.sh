# SPDX-License-Identifier: 0BSD
# The default command keeps the standalone cloud installer interface.
case ${1:-} in cloud|agent) shift;; esac
case ${1:-} in
    version|--version|-V)
        [ "$#" -eq 1 ] || { printf '%s\n' 'tailbridge: version takes no options' >&2;exit 2; }
        printf '%s\n' 'tailbridge 0.1.0';exit 0;;
    skill)
        if [ "$#" -ne 1 ];then
            printf '%s\n' 'tailbridge: skill takes no options' >&2;exit 2
        fi
        tailbridge_emit_skill
        exit $?;;
    man)
        page='man'
        case $#:${2:-} in
            1:) :;;
            2:platforms) page=platforms;;
            2:patches|2:upstream) page=patches;;
            2:features) page=features;;
            *) printf '%s\n' 'Usage: tailbridge man [platforms|patches|features]' >&2;exit 2;;
        esac
        command -v "tailbridge_emit_$page" >/dev/null 2>&1 || {
            printf '%s\n' 'tailbridge: this manual page is not in this copy' >&2;exit 1
        }
        "tailbridge_emit_$page"
        exit $?;;
    host)
        shift
        tailbridge_host_dispatch "$@"
        exit $?;;
esac
