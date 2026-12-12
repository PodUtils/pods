# shellcheck shell=sh
# Optional client builds must pass ELF checks before activation.
tb_host_fetch() {
    if command -v curl >/dev/null 2>&1; then
        curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 20 --max-time 180 "$1" --output "$2"
    elif command -v wget >/dev/null 2>&1; then
        # Refuse redirects when wget cannot prove an HTTPS-only redirect chain.
        wget -q -T 180 --max-redirect=0 -O "$2" "$1"
    else tb_host_error 'download requires curl or wget'; return 1; fi
}
tb_host_session_hostname() {
    tb_hsh_id=$(printf '%s' "${BRIDGE_SESSION_ID#cse_}" | LC_ALL=C tr -cd 'A-Za-z0-9' | tr 'A-Z' 'a-z' | cut -c1-20)
    printf 'agent-%s\n' "${tb_hsh_id:-x}"
}
tb_host_install_node() {
    tb_hin_hostname=0; tb_hin_podnet=0
    for tb_hin_arg in "$@"; do
        case $tb_hin_arg in --hostname|--hostname=*) tb_hin_hostname=1;; --podnet-tag|--podnet-tag=*) tb_hin_podnet=1;; esac
    done
    if [ "$tb_hin_hostname" -eq 0 ] && [ -n "${BRIDGE_SESSION_ID:-}" ]; then set -- "$@" --hostname "$(tb_host_session_hostname)"; fi
    if [ "$tb_hin_podnet" -eq 0 ] && [ -n "${PODNET_VERSION:-}" ]; then set -- "$@" --podnet-tag "$PODNET_VERSION"; fi
    sh "$0" cloud --no-login --prefix "$TBH_PREFIX/node" "$@"
}
tb_host_install_tools() {
    if [ "$#" -eq 0 ]; then printf '%s\n' 'Optional host tools: jq, sshfs, rsync, Python 3. Use --install-deps to install them with apt-get.'; return 0; fi
    [ "$#" -eq 1 ] && [ "$1" = --install-deps ] || return 2
    command -v apt-get >/dev/null 2>&1 || { tb_host_error 'no apt-get; install the selected optional tools manually'; return 1; }
    if [ "$(id -u)" -eq 0 ]; then
        DEBIAN_FRONTEND=noninteractive apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q jq sshfs rsync python3
    elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        sudo -n env DEBIAN_FRONTEND=noninteractive apt-get update -q && sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y -q jq sshfs rsync python3
    else tb_host_error 'optional tool installation needs root or passwordless sudo'; return 1; fi
}
tb_host_hash() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
    elif command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 "$1" | awk '{print $NF}'
    else od -An -v -tu1 "$1" | awk -f "$WORK/sha256.awk"; fi
}
tb_host_ssh_version() {
    if [ -n "$TBHI_VERSION" ]; then printf '%s\n' "$TBHI_VERSION"; return; fi
    if [ "$TBHI_SOURCE" = win32 ]; then
        if tb_host_fetch "https://api.github.com/repos/PowerShell/Win32-OpenSSH/releases?per_page=10&n=$(date +%s)-$$" "$WORK/win32.json" && awk -f "$WORK/json.awk" "$WORK/win32.json" > "$WORK/win32.tsv"; then
            tb_hiv_tag=$(awk -F '\t' '
                $1~/^\/[0-9]+\/tag_name$/{split($1,a,"/");tag[a[2]]=$3}
                $1~/^\/[0-9]+\/draft$/{split($1,a,"/");draft[a[2]]=$3}
                END{for(i=0;i<10;i++)if(draft[i]=="false"&&tag[i]!=""){print tag[i];exit}}' "$WORK/win32.tsv")
            tb_hiv_version=$(printf '%s\n' "$tb_hiv_tag" | sed -nE 's/^v?([0-9]+)\.([0-9]+)\.[0-9]+\.[0-9]+(p[0-9]+).*/\1.\2\3/p')
            if [ -n "$tb_hiv_version" ]; then printf '%s\n' "$tb_hiv_version"; return; fi
        fi
        printf '%s\n' 'tailbridge host: Win32 version lookup failed; try the upstream release' >&2
    fi
    tb_host_fetch "https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/?n=$(date +%s)-$$" "$WORK/openssh-index" || return 1
    grep -oE 'openssh-[0-9]+\.[0-9]+p[0-9]+\.tar\.gz' "$WORK/openssh-index" | sed 's/^openssh-//;s/\.tar\.gz$//' | awk '
        {split($0,a,"[.p]");if(a[1]+0>major||(a[1]+0==major&&a[2]+0>minor)||(a[1]+0==major&&a[2]+0==minor&&a[3]+0>patch)){major=a[1]+0;minor=a[2]+0;patch=a[3]+0;v=$0}}
        END{if(v=="")exit 1;print v}'
}
tb_host_static_elf() {
    readelf -h "$1" >/dev/null 2>&1 &&
        readelf -l "$1" > "$WORK/elf-program" && readelf -d "$1" > "$WORK/elf-dynamic" || return 1
    ! grep -q 'INTERP' "$WORK/elf-program" && ! grep -q '(NEEDED)' "$WORK/elf-dynamic"
}
tb_host_ssh_checksum() {
    tb_hsc_re=$(printf '%s' "$TBHI_VERSION" | sed 's/\./\\./g')
    for tb_hsc_note in "$TBHI_VERSION" "${TBHI_VERSION%p*}"; do
        if tb_host_fetch "https://www.openssh.org/txt/release-$tb_hsc_note?n=$(date +%s)-$$" "$WORK/openssh-notes" 2>/dev/null; then
            sed -nE "s/^[[:space:]]*-?[[:space:]]*SHA256 \(openssh-${tb_hsc_re}\.tar\.gz\) = ([A-Za-z0-9+\/=]+).*/\1/p" "$WORK/openssh-notes" > "$WORK/openssh-checksum"
            tb_hsc_count=$(wc -l < "$WORK/openssh-checksum" | tr -d ' ')
            [ "$tb_hsc_count" -le 1 ] || { tb_host_error 'release notes contain duplicate source checksums'; return 1; }
            if [ "$tb_hsc_count" -eq 1 ]; then cat "$WORK/openssh-checksum"; return 0; fi
        fi
    done
    tb_host_error 'release notes have no matching source checksum'; return 1
}
tb_host_archive_check() {
    tb_hac_archive=$1; tb_hac_root=$2
    tar -tzf "$tb_hac_archive" > "$WORK/archive-names" 2>/dev/null || { tb_host_error 'cannot read source archive names'; return 1; }
    awk -v root="$tb_hac_root" '
        $0!=root && index($0,root "/")!=1 {bad=1}
        {n=split($0,a,"/");for(i=1;i<=n;i++)if(a[i]==".."||a[i]==".")bad=1}
        END{exit bad}' "$WORK/archive-names" || { tb_host_error 'source archive has an unexpected or unsafe member name'; return 1; }
    tar -tvzf "$tb_hac_archive" > "$WORK/archive-types" 2>/dev/null || { tb_host_error 'cannot read source archive types'; return 1; }
    awk -v root="$tb_hac_root" '
        {type=substr($1,1,1);if(type!="d"&&type!="-")bad=1}
        ($NF==root||$NF==root "/") && type!="d" {bad=1}
        END{exit bad}' "$WORK/archive-types" || { tb_host_error 'source archive contains links or an invalid root type'; return 1; }
}
tb_host_install_deps() {
    command -v apt-get >/dev/null 2>&1 || { tb_host_error 'no apt-get; install compiler, static libraries, make, readelf and base64 manually'; return 1; }
    if [ "$(id -u)" -eq 0 ]; then
        DEBIAN_FRONTEND=noninteractive apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential musl-tools binutils zlib1g-dev libssl-dev
    elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
        sudo -n env DEBIAN_FRONTEND=noninteractive apt-get update -q && sudo -n env DEBIAN_FRONTEND=noninteractive apt-get install -y -q build-essential musl-tools binutils zlib1g-dev libssl-dev
    else tb_host_error 'dependency installation needs root or passwordless sudo'; return 1; fi
}
tb_host_install_ssh() {
    TBHI_SOURCE=${BRIDGE_OPENSSH_SOURCE:-win32}; TBHI_VERSION=${BRIDGE_OPENSSH_VERSION:-}
    TBHI_CC=${BRIDGE_BUILD_CC:-musl-gcc}; TBHI_DEPS=0
    while [ "$#" -gt 0 ]; do
        case $1 in
            --install-deps) TBHI_DEPS=1; shift; continue;;
            -h|--help) printf '%s\n' 'Usage: tailbridge host install-ssh [--source win32|upstream|system] [--version VERSION] [--prefix DIR] [--compiler BIN] [--install-deps]' 'Source builds require a musl compiler and compatible static OpenSSL/zlib libraries.'; return 0;;
        esac
        [ "$#" -ge 2 ] || return 2
        case $1 in --source) TBHI_SOURCE=$2;; --version) TBHI_VERSION=$2;; --prefix) TBH_PREFIX=$2;; --compiler) TBHI_CC=$2;; *) return 2;; esac
        shift 2
    done
    case $TBHI_SOURCE in system) command -v ssh >/dev/null 2>&1 || { tb_host_error 'system OpenSSH client is missing'; return 1; }; printf '%s\n' 'Use the existing system OpenSSH client.'; return 0;; win32|upstream) :;; *) tb_host_error 'unknown OpenSSH source'; return 2;; esac
    tb_host_path "$TBH_PREFIX" || { tb_host_error 'client prefix must be an absolute safe path'; return 2; }
    [ "$TBHI_DEPS" -eq 0 ] || tb_host_install_deps || return 1
    for tb_hi_tool in "$TBHI_CC" make readelf base64 tar; do command -v "$tb_hi_tool" >/dev/null 2>&1 || { tb_host_error 'source build dependency is missing'; return 1; }; done
    case $("$TBHI_CC" -dumpmachine 2>/dev/null):$TBHI_CC in *musl*) :;; *) tb_host_error 'source build requires a musl compiler'; return 1;; esac
    # A build can fit on a small temporary volume. Check actual build results.
    TBHI_VERSION=$(tb_host_ssh_version) || { tb_host_error 'cannot select an OpenSSH release'; return 1; }
    printf '%s\n' "$TBHI_VERSION" | grep -Eq '^[0-9]+\.[0-9]+p[0-9]+$' || { tb_host_error 'OpenSSH version is invalid'; return 1; }
    tb_hi_b64=$(tb_host_ssh_checksum) || return 1
    while [ "$(( ${#tb_hi_b64} % 4 ))" -ne 0 ]; do tb_hi_b64=$tb_hi_b64=; done
    tb_hi_sha=$(printf '%s' "$tb_hi_b64" | base64 -d 2>/dev/null | od -An -v -tx1 | tr -d ' \n')
    [ "${#tb_hi_sha}" -eq 64 ] || { tb_host_error 'release checksum is invalid'; return 1; }
    tb_host_fetch "https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-$TBHI_VERSION.tar.gz" "$WORK/openssh.tgz" || { tb_host_error 'cannot download the selected OpenSSH source'; return 1; }
    [ "$(tb_host_hash "$WORK/openssh.tgz")" = "$tb_hi_sha" ] || { tb_host_error 'OpenSSH source checksum mismatch'; return 1; }
    tb_host_archive_check "$WORK/openssh.tgz" "openssh-$TBHI_VERSION" || return 1
    tar -xzf "$WORK/openssh.tgz" -C "$WORK" || { tb_host_error 'cannot extract the checked OpenSSH source'; return 1; }
    tb_host_private "$TBH_PREFIX" && tb_host_private "$TBH_PREFIX/clients" || { tb_host_error 'cannot prepare private client directories'; return 1; }
    tb_hi_dest=$TBH_PREFIX/clients/openssh-$TBHI_VERSION
    [ ! -e "$tb_hi_dest" ] || { tb_host_error 'client version directory already exists; select it explicitly or use another prefix'; return 1; }
    if ! (
        cd "$WORK/openssh-$TBHI_VERSION" || exit 1
        CC="$TBHI_CC" CPPFLAGS="${BRIDGE_BUILD_CPPFLAGS:-}" LDFLAGS="${BRIDGE_BUILD_LDFLAGS:-} -static" \
            ./configure --prefix="$tb_hi_dest" --without-pam --without-systemd --without-selinux > "$WORK/build.log" 2>&1 &&
            tb_host_bounded 300 make -j4 ssh ssh-keygen sftp scp >> "$WORK/build.log" 2>&1
    ); then tb_host_error 'static OpenSSH build failed; supply musl-compatible static libraries'; return 1; fi
    for tb_hi_binary in ssh ssh-keygen sftp scp; do
        tb_host_static_elf "$WORK/openssh-$TBHI_VERSION/$tb_hi_binary" || { tb_host_error 'client has an ELF interpreter or shared dependency'; return 1; }
    done
    mkdir "$tb_hi_dest" || { tb_host_error 'cannot create the client version directory'; return 1; }
    for tb_hi_binary in ssh ssh-keygen sftp scp; do cp "$WORK/openssh-$TBHI_VERSION/$tb_hi_binary" "$tb_hi_dest/$tb_hi_binary" && chmod 755 "$tb_hi_dest/$tb_hi_binary" || { tb_host_error 'cannot install a verified static client'; return 1; }; done
    printf 'OpenSSH %s clients passed the static ELF checks.\n' "$TBHI_VERSION"
    printf '%s\n' 'Select the installed ssh path with host setup --ssh.'
}
tb_host_install_stock() {
    while [ "$#" -gt 0 ]; do
        [ "$#" -eq 2 ] && [ "$1" = --prefix ] || return 2
        TBH_PREFIX=$2; shift 2
    done
    [ "${BRIDGE_TAILNET:-own}" != platform ] || { printf '%s\n' 'Platform transport supplies Tailscale. No stock client was installed.'; return 0; }
    tb_host_path "$TBH_PREFIX" || return 2
    case $(uname -m) in x86_64|amd64) tb_hst_arch=amd64;; aarch64|arm64) tb_hst_arch=arm64;; armv7*|armv6*|arm) tb_hst_arch=arm;; i?86) tb_hst_arch=386;; *) tb_host_error 'stock Tailscale has no selected architecture mapping'; return 1;; esac
    tb_host_fetch "https://pkgs.tailscale.com/stable/?mode=json&n=$(date +%s)-$$" "$WORK/stock.json" || return 1
    awk -f "$WORK/json.awk" "$WORK/stock.json" > "$WORK/stock.tsv" || return 1
    tb_hst_version=$(tb_host_key_get "$WORK/stock.tsv" /TarballsVersion) || return 1
    tb_hst_tar=$(tb_host_key_get "$WORK/stock.tsv" "/Tarballs/$tb_hst_arch") || return 1
    case $tb_hst_version:$tb_hst_tar in *[!A-Za-z0-9_.:-]*) return 1;; esac
    [ -n "$tb_hst_version" ] && [ -n "$tb_hst_tar" ] || return 1
    tb_host_fetch "https://pkgs.tailscale.com/stable/$tb_hst_tar" "$WORK/stock.tgz" && tb_host_fetch "https://pkgs.tailscale.com/stable/$tb_hst_tar.sha256" "$WORK/stock.sha" || return 1
    tb_hst_sha=$(tr -d '[:space:]' < "$WORK/stock.sha")
    [ "${#tb_hst_sha}" -eq 64 ] && [ "$(tb_host_hash "$WORK/stock.tgz")" = "$tb_hst_sha" ] || { tb_host_error 'stock Tailscale checksum mismatch'; return 1; }
    tb_hst_root=${tb_hst_tar%.tgz}
    tb_host_archive_check "$WORK/stock.tgz" "$tb_hst_root" || return 1
    tar -xzf "$WORK/stock.tgz" -C "$WORK" || return 1
    command -v readelf >/dev/null 2>&1 || { tb_host_error 'stock clients require readelf for static ELF checks'; return 1; }
    for tb_hst_bin in tailscale tailscaled; do tb_host_static_elf "$WORK/$tb_hst_root/$tb_hst_bin" || { tb_host_error 'stock client is not statically linked'; return 1; }; done
    tb_host_private "$TBH_PREFIX" && tb_host_private "$TBH_PREFIX/stock" || return 1
    for tb_hst_bin in tailscale tailscaled; do cp "$WORK/$tb_hst_root/$tb_hst_bin" "$TBH_PREFIX/stock/$tb_hst_bin.new" && chmod 755 "$TBH_PREFIX/stock/$tb_hst_bin.new" && mv "$TBH_PREFIX/stock/$tb_hst_bin.new" "$TBH_PREFIX/stock/$tb_hst_bin" || return 1; done
    printf '%s\n' 'Stock Tailscale clients passed checksum and static ELF checks.'
}
tb_host_stock_identity() {
    [ -r "/proc/$1/stat" ] || return 1
    awk '{sub(/^.*\) /, "");print $20}' "/proc/$1/stat"
}
tb_host_stock_boot() { cat /proc/sys/kernel/random/boot_id; }
tb_host_start_stock() {
    [ "$#" -eq 0 ] || return 2
    tb_host_path "$TBH_PREFIX" && tb_host_private "$TBH_PREFIX" || return 1
    if [ -n "${BRIDGE_SESSION_ID:-}" ]; then tb_host_session_hostname > "$TBH_PREFIX/stock.hostname"; fi
    [ -x "$TBH_PREFIX/stock/tailscaled" ] || { tb_host_error 'run host install-stock first'; return 1; }
    if [ -f "$TBH_PREFIX/stock.pid" ]; then
        read -r tb_hss_pid tb_hss_ticks tb_hss_boot < "$TBH_PREFIX/stock.pid" || return 1
        case $tb_hss_pid:$tb_hss_ticks in *[!0-9:]*) return 1;; esac
        [ -n "$tb_hss_boot" ] && [ "$tb_hss_boot" = "$(tb_host_stock_boot)" ] || { tb_host_error 'saved stock record has no matching boot identity'; return 1; }
        [ "$(tb_host_stock_identity "$tb_hss_pid")" != "$tb_hss_ticks" ] || { printf '%s\n' 'Stock private node is already running.'; return 0; }
    fi
    tb_hss_socks=${BRIDGE_SOCKS_ADDR:-127.0.0.1:1055}; tb_hss_http=${BRIDGE_HTTP_ADDR:-127.0.0.1:1056}
    for tb_hss_addr in "$tb_hss_socks" "$tb_hss_http"; do
        tb_host_proxy_address "$tb_hss_addr" || return 2
        case $tb_hss_addr in 127.0.0.1:*|localhost:*|'[::1]:'*) :;; *) tb_host_error 'private proxies must use loopback'; return 2;; esac
    done
    mkdir -p "$TBH_PREFIX/stock-state" || return 1
    tb_hss_logs=--no-logs-no-support; [ "${BRIDGE_TS_NOLOGS:-1}" = 0 ] && tb_hss_logs=
    # An empty final argument is avoided when the operator permits log upload.
    set -- --tun=userspace-networking --state=mem: "--statedir=$TBH_PREFIX/stock-state" "--socket=$TBH_PREFIX/stock.sock" "--socks5-server=$tb_hss_socks" "--outbound-http-proxy-listen=$tb_hss_http"
    [ -z "$tb_hss_logs" ] || set -- "$@" "$tb_hss_logs"
    TS_FORCE_NOISE_443=true nohup "$TBH_PREFIX/stock/tailscaled" "$@" > "$TBH_PREFIX/stock.log" 2>&1 < /dev/null &
    tb_hss_pid=$!
    tb_hss_ticks=$(tb_host_stock_identity "$tb_hss_pid" 2>/dev/null || :)
    if [ -z "$tb_hss_ticks" ] || ! printf '%s %s %s\n' "$tb_hss_pid" "$tb_hss_ticks" "$(tb_host_stock_boot)" > "$TBH_PREFIX/stock.pid"; then
        kill -TERM "$tb_hss_pid" 2>/dev/null || :
        wait "$tb_hss_pid" 2>/dev/null || :
        rm -f "$TBH_PREFIX/stock.pid"
        tb_host_error 'cannot record the stock daemon process'; return 1
    fi
    tb_hss_wait=0
    while [ "$tb_hss_wait" -lt 30 ]; do
        if [ "$(tb_host_stock_identity "$tb_hss_pid" 2>/dev/null)" != "$tb_hss_ticks" ]; then
            wait "$tb_hss_pid" 2>/dev/null || :
            rm -f "$TBH_PREFIX/stock.pid"
            tb_host_error 'stock daemon exited before readiness; check stock.log for route or Unix socket errors'; return 1
        fi
        [ ! -S "$TBH_PREFIX/stock.sock" ] || { printf '%s\n' 'Stock private node started. Select its socket and client in host setup.'; return 0; }
        sleep 1; tb_hss_wait=$((tb_hss_wait+1))
    done
    tb_host_stop_stock || return 1
    tb_host_error 'stock daemon did not create its private socket'; return 1
}
tb_host_stop_stock() {
    [ "$#" -eq 0 ] || return 2
    tb_host_path "$TBH_PREFIX" || return 2
    [ -f "$TBH_PREFIX/stock.pid" ] || return 0
    tb_host_private "$TBH_PREFIX" || return 1
    read -r tb_hss_pid tb_hss_ticks tb_hss_boot < "$TBH_PREFIX/stock.pid" || return 1
    case $tb_hss_pid:$tb_hss_ticks in *[!0-9:]*) return 1;; esac
    [ -n "$tb_hss_boot" ] && [ "$tb_hss_boot" = "$(tb_host_stock_boot)" ] || { tb_host_error 'saved stock record has no matching boot identity'; return 1; }
    [ "$(tb_host_stock_identity "$tb_hss_pid")" = "$tb_hss_ticks" ] || { tb_host_error 'saved stock process identity no longer matches'; return 1; }
    tb_host_bounded 10 "$TBH_PREFIX/stock/tailscale" "--socket=$TBH_PREFIX/stock.sock" logout > /dev/null 2>&1 || :
    kill -TERM "$tb_hss_pid" || return 1
    tb_hss_wait=0
    while [ "$tb_hss_wait" -lt 5 ] && [ "$(tb_host_stock_identity "$tb_hss_pid" 2>/dev/null)" = "$tb_hss_ticks" ]; do sleep 1; tb_hss_wait=$((tb_hss_wait+1)); done
    if [ "$(tb_host_stock_identity "$tb_hss_pid" 2>/dev/null)" = "$tb_hss_ticks" ]; then kill -KILL "$tb_hss_pid" || return 1; fi
    rm -f "$TBH_PREFIX/stock.pid"
}
