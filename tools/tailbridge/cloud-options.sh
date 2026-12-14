# The release transport and runtime controller use only POSIX shell utilities.
set -u
LC_ALL=C
export LC_ALL
umask 077
DEFAULT_PODNET_TAG=v0.4.0-beta.25
DEFAULT_TAILSCALE_TAG=tailscale-ws-1.106.5.6
PREFIX=
COMMAND=install
OPERAND=
BUNDLE=
OUTPUT=
PODNET_TAG=
TAILSCALE_TAG=
FORCE_LATEST=0
REFRESH_SUMS=0
OFFLINE=0
REDOWNLOAD=0
LOCK_SHA=
PERSISTENCE=auto
PERSIST_EXPLICIT=0
NO_LOGIN=0
AUTH_TIMEOUT=90
HASH_BACKEND=auto
ARCH_OPTION=
OPT_HOSTNAME=
OPT_TAGS=
OPT_SSH=
OPT_DNS=
OPT_EXIT=
REFRESH_ENV=0
OPT_WS=
OPT_REGION=
OPT_FALLBACK=
OPT_DERP_WS_STOCK=
AUTH_KEY_FILE=
OPT_CONTROL_RELAY=
OPT_EPHEMERAL=
OPT_HTTP_PROXY_LISTEN=
OPT_SOCKS5_LISTEN=
REQUIRE_SIGNATURE=0
WORK=
LOCKED=0
TRANSACTION=0
sr_stage=
HAD_INSTALL=0
WAS_RUNNING=0
CHILD=
SELF=
MARKER='# Managed by cloud-agent-bridge v2'

log(){
    printf '%s\n' "$*" | awk 'BEGIN{printf "cloud-agent: "}
        {if(NR>1)printf " ";gsub(/[[:cntrl:]]/," ");printf "%s",$0}
        END{printf "\n"}' >&2
}
die(){ log "$*"; exit 1; }
usage(){
cat <<'HELP'
Usage: sh tailbridge [cloud] [COMMAND] [OPTIONS]
       sh tailbridge host COMMAND [OPTIONS]
Host commands: setup, install, install-ssh, install-stock, up, sh, ps,
               start-stock, stop-stock, curl, doctor, mount, unmount,
               env, http-connect, keys
Use 'tailbridge host --help' for host options.

Cloud commands keep the install-cloud-agent.sh interface.
Fresh installs use podnet v0.4.0-beta.25 and tailscale-ws-1.106.5.6.
Installed and bundle versions stay selected. Use --latest to select new versions.
Commands: install (default), prepare, plan, repair, start, stop, up,
          status, env, uninstall, hash FILE, version, skill,
          man [platforms|features|patches]
  --prefix DIR              private node directory (root/rootless defaults)
  --latest                  force live latest releases, fresh checksum manifests
  --refresh-checksums        refresh manifests for selected/bundled/installed tags
  --redownload              bypass hash-verified installed binary reuse
  --podnet-tag TAG           select a published podnet version (betas supported)
  --tailscale-tag TAG        select a patched tailscale-ws numeric version
  --bundle DIR              use a pinned, relocatable payload bundle
  --offline                 no downloads. Use --bundle for install or plan.
  --lock-sha256 HEX          trusted SHA-256 pin of bundle/BUNDLE.sha256
  --output DIR              prepare destination (must not exist)
  --arch ARCH               prepare/plan architecture; install is native only
  --persistence auto|required|none
  --hostname NAME           stable DNS label (saved on first installation)
  --tags TAGS               default tag:cloud-agents
  --ssh / --no-ssh           default enabled; rootless serves its own uid only
  --accept-dns / --no-accept-dns   default false
  --exit-node / --no-exit-node     default false (advertisement only)
  --derp-ws-regions IDS --prefer-derp-region ID
  --derp-ws-fallback off|on|auto
  --derp-ws-stock / --no-derp-ws-stock   all DERP regions over WebSocket (saved)
  --control-relay HTTPS_URL  opt-in WebSocket/TCP relay for Tailscale transport
  --no-control-relay         remove that saved transport selection
  --ephemeral               memory-only node identity; auto-remove on shutdown
  --persistent-identity     durable node identity (default)
  --http-proxy-listen ADDR   optional loopback HTTP proxy (HOST:PORT)
  --socks5-listen ADDR       optional loopback SOCKS5 proxy (HOST:PORT)
  --no-http-proxy / --no-socks5   disable a saved local listener
  --refresh-environment      recapture proxy/CA variables for daemon persistence
  --no-login                install/start only; no browser enrollment request
  --auth-key-file FILE       install/up: enroll with a pre-authorized key, no browser
  --auth-timeout SECONDS     default 90; pending approval exits 2
  --require-signature        require an existing cosign verifier
  --hash-backend auto|awk    auto: native SHA-256 or portable POSIX awk fallback

Linux + POSIX utilities + curl OR wget. No Python, jq, package manager,
compiler, or external SHA-256 utility is required. A POSIX awk SHA-256
fallback is included; native hash tools are used when available.
Exit codes: 0 complete; 1 failure; 2 login approval pending or disconnected.
HELP
}
needarg(){ [ "$#" -ge 2 ] || die "missing argument for $1"; }
while [ "$#" -gt 0 ]; do
    case $1 in
        install|prepare|plan|repair|start|stop|up|status|env|uninstall|_daemon) COMMAND=$1;shift;;
        hash) COMMAND='hash';needarg "$@";OPERAND=$2;shift 2;;
        --prefix) needarg "$@";PREFIX=$2;shift 2;;
        --bundle) needarg "$@";BUNDLE=$2;shift 2;;
        --output) needarg "$@";OUTPUT=$2;shift 2;;
        --podnet-tag) needarg "$@";PODNET_TAG=$2;shift 2;;
        --tailscale-tag) needarg "$@";TAILSCALE_TAG=$2;shift 2;;
        --latest) FORCE_LATEST=1;shift;;
        --refresh-checksums) REFRESH_SUMS=1;shift;;
        --offline) OFFLINE=1;shift;;
        --redownload) REDOWNLOAD=1;shift;;
        --lock-sha256) needarg "$@";LOCK_SHA=$2;shift 2;;
        --persistence) needarg "$@";PERSISTENCE=$2;PERSIST_EXPLICIT=1;shift 2;;
        --hostname) needarg "$@";OPT_HOSTNAME=$2;shift 2;;
        --tags) needarg "$@";OPT_TAGS=$2;shift 2;;
        --ssh) OPT_SSH=true;shift;;
        --no-ssh) OPT_SSH=false;shift;;
        --accept-dns) OPT_DNS=true;shift;;
        --no-accept-dns) OPT_DNS=false;shift;;
        --exit-node) OPT_EXIT=true;shift;;
        --no-exit-node) OPT_EXIT=false;shift;;
        --no-login) NO_LOGIN=1;shift;;
        --auth-timeout) needarg "$@";AUTH_TIMEOUT=$2;shift 2;;
        --hash-backend) needarg "$@";HASH_BACKEND=$2;shift 2;;
        --arch) needarg "$@";ARCH_OPTION=$2;shift 2;;
        --refresh-environment) REFRESH_ENV=1;shift;;
        --derp-ws-regions) needarg "$@";OPT_WS=$2;shift 2;;
        --prefer-derp-region) needarg "$@";OPT_REGION=$2;shift 2;;
        --derp-ws-fallback) needarg "$@";OPT_FALLBACK=$2;shift 2;;
        --derp-ws-stock) OPT_DERP_WS_STOCK=true;shift;;
        --no-derp-ws-stock) OPT_DERP_WS_STOCK=false;shift;;
        --auth-key-file) needarg "$@";AUTH_KEY_FILE=$2;shift 2;;
        --control-relay) needarg "$@";OPT_CONTROL_RELAY=$2;shift 2;;
        --no-control-relay) OPT_CONTROL_RELAY=off;shift;;
        --ephemeral) OPT_EPHEMERAL=true;shift;;
        --persistent-identity) OPT_EPHEMERAL=false;shift;;
        --http-proxy-listen)
            needarg "$@";case $2 in ''|off) die 'HTTP proxy listener needs a loopback address';; esac
            OPT_HTTP_PROXY_LISTEN=$2;shift 2;;
        --socks5-listen)
            needarg "$@";case $2 in ''|off) die 'SOCKS5 listener needs a loopback address';; esac
            OPT_SOCKS5_LISTEN=$2;shift 2;;
        --no-http-proxy) OPT_HTTP_PROXY_LISTEN=off;shift;;
        --no-socks5) OPT_SOCKS5_LISTEN=off;shift;;
        --require-signature) REQUIRE_SIGNATURE=1;shift;;
        --help|-h) usage;exit 0;;
        *) die "unknown argument: $1";;
    esac
done
