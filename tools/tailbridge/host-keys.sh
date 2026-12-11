# shellcheck shell=sh
# Keep API credentials and device identifiers in private files, never argv.
tb_host_key_help() {
    cat <<'HELP'
Usage: tailbridge host keys [OPTIONS] COMMAND [OPTIONS]
Commands:
  mint-key [--days 1..90] [--out FILE] [--clipboard]
  status [--save]     Check expiry and count tagged devices.
  warn               Check private metadata without network access.
  kill               Count tagged devices without deletion.
  kill --yes --device-file FILE   Delete one selected tagged device.
  kill --yes --all-tagged --tag TAG   Delete the explicitly selected group.
Options: --meta FILE --tag TAG --token-file FILE
The API token comes from TS_API_KEY or ~/.tailscale/TS_API_KEY.txt.
The default metadata and key files are private profile files.
No token, minted key or device identifier is printed. Do not commit metadata.
HELP
}
tb_host_key_get() {
    awk -F '\t' -v p="$2" '$1==p{n++;v=$3}END{if(n==1)print v;else exit 1}' "$1"
}
tb_host_key_id() { case $1 in ''|*[!A-Za-z0-9_-]*) return 1;; esac; }
tb_host_key_api() {
    tb_hk_method=$1; tb_hk_path=$2; tb_hk_body=${3:-}
    [ -n "$TBHK_TOKEN" ] || { tb_host_error 'API token is missing'; return 1; }
    tb_host_key_id "$TBHK_TOKEN" || { tb_host_error 'API token has invalid characters'; return 2; }
    command -v curl >/dev/null 2>&1 || { tb_host_error 'key API operations require curl'; return 1; }
    {
        printf 'url = "https://api.tailscale.com%s"\n' "$tb_hk_path"
        printf 'header = "Authorization: Bearer %s"\n' "$TBHK_TOKEN"
        printf 'header = "Accept: application/json"\nrequest = "%s"\n' "$tb_hk_method"
        printf 'output = "%s/key-response.json"\n' "$WORK"
        if [ -n "$tb_hk_body" ]; then printf 'header = "Content-Type: application/json"\ndata-binary = "@%s"\n' "$tb_hk_body"; fi
    } > "$WORK/key-curl.conf"
    if ! curl --config "$WORK/key-curl.conf" --silent --show-error --proto '=https' --connect-timeout 15 --max-time 30 --max-filesize 1048576 --write-out '%{http_code}' > "$WORK/key-http" 2> "$WORK/key-error"; then
        tb_host_error 'cannot reach the Tailscale API'; return 1
    fi
    case $(cat "$WORK/key-http") in 2??) :;; 3??) tb_host_error 'API redirects are refused'; return 1;; *) tb_host_error 'Tailscale API request failed'; return 1;; esac
    if [ -s "$WORK/key-response.json" ]; then
        awk -f "$WORK/json.awk" "$WORK/key-response.json" > "$WORK/key-response.tsv" || { tb_host_error 'API returned invalid JSON'; return 1; }
    else : > "$WORK/key-response.tsv"; fi
}
tb_host_key_meta() {
    {
        printf '{"auth_key":{"id":"%s","expires":"%s"},' "$TBHK_AUTH_ID" "$TBHK_AUTH_EXPIRES"
        printf '"api_key":{"id":"%s","expires":"%s"}}\n' "$TBHK_API_ID" "$TBHK_API_EXPIRES"
    } > "$WORK/keys-meta.json"
    tb_host_key_write "$WORK/keys-meta.json" "$TBHK_META"
}
tb_host_key_write() {
    tb_hkw_from=$1; tb_hkw_out=$2
    tb_host_path "$tb_hkw_out" || { tb_host_error 'key output needs an absolute safe path'; return 2; }
    tb_host_private "$(dirname "$tb_hkw_out")" || return 1
    [ ! -L "$tb_hkw_out" ] || { tb_host_error 'key output is a link'; return 1; }
    tb_hkw_tmp=$(mktemp "$(dirname "$tb_hkw_out")/.tailbridge-key.XXXXXXXX") || return 1
    if cp "$tb_hkw_from" "$tb_hkw_tmp" && chmod 600 "$tb_hkw_tmp" && mv "$tb_hkw_tmp" "$tb_hkw_out"; then return 0; fi
    rm -f "$tb_hkw_tmp"; return 1
}
tb_host_key_load_meta() {
    TBHK_AUTH_ID=; TBHK_AUTH_EXPIRES=; TBHK_API_ID=; TBHK_API_EXPIRES=
    [ -f "$TBHK_META" ] || return 0
    awk -f "$WORK/json.awk" "$TBHK_META" > "$WORK/key-meta.tsv" || { tb_host_error 'key metadata is invalid'; return 1; }
    TBHK_AUTH_ID=$(tb_host_key_get "$WORK/key-meta.tsv" /auth_key/id) || TBHK_AUTH_ID=
    TBHK_AUTH_EXPIRES=$(tb_host_key_get "$WORK/key-meta.tsv" /auth_key/expires) || TBHK_AUTH_EXPIRES=
    TBHK_API_ID=$(tb_host_key_get "$WORK/key-meta.tsv" /api_key/id) || TBHK_API_ID=
    TBHK_API_EXPIRES=$(tb_host_key_get "$WORK/key-meta.tsv" /api_key/expires) || TBHK_API_EXPIRES=
    for tb_hkm_id in "$TBHK_AUTH_ID" "$TBHK_API_ID"; do [ -z "$tb_hkm_id" ] || tb_host_key_id "$tb_hkm_id" || return 1; done
    for tb_hkm_date in "$TBHK_AUTH_EXPIRES" "$TBHK_API_EXPIRES"; do tb_host_key_date "$tb_hkm_date" || return 1; done
}
tb_host_key_date() {
    case $1 in ''|null) return 0;; esac
    printf '%s\n' "$1" | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}(T[0-9:.+-]+Z?)?$'
}
tb_host_key_warn() {
    awk -v today="$(date -u +%Y-%m-%d)" -v auth="$TBHK_AUTH_EXPIRES" -v api="$TBHK_API_EXPIRES" '
        function day(s,a,y,m,d,n,k) {
            split(s,a,"-");y=a[1]+0;m=a[2]+0;d=substr(a[3],1,2)+0
            if(y<1||m<1||m>12||d<1||d>31)return -1
            y--;n=y*365+int(y/4)-int(y/100)+int(y/400);y++
            for(k=1;k<m;k++)n+=k==2 ? 28+(y%4==0&&(y%100!=0||y%400==0)) : (k==4||k==6||k==9||k==11 ? 30 : 31)
            return n+d
        }
        function warn(label,s,left) {
            if(s==""||s=="null")return
            left=day(s)-day(today)
            if(left<0)print "WARNING: " label " expired. Replace it."
            else if(left<=14)print "WARNING: " label " expires within " left " days. Replace it."
        }
        BEGIN {warn("auth key",auth);warn("API token",api)}'
}
tb_host_key_api_expiry() {
    case $TBHK_TOKEN in tskey-api-*-*) TBHK_API_ID=${TBHK_TOKEN#tskey-api-}; TBHK_API_ID=${TBHK_API_ID%%-*};; *) return 0;; esac
    tb_host_key_id "$TBHK_API_ID" || return 1
    if tb_host_key_api GET "/api/v2/tailnet/-/keys/$TBHK_API_ID"; then
        TBHK_API_EXPIRES=$(tb_host_key_get "$WORK/key-response.tsv" /expires) || TBHK_API_EXPIRES=
        tb_host_key_date "$TBHK_API_EXPIRES" || return 1
    else printf '%s\n' 'tailbridge host: live token expiry is unavailable' >&2; fi
}
tb_host_key_devices() {
    tb_host_key_api GET /api/v2/tailnet/-/devices || return 1
    awk -F '\t' -v tag="$TBHK_TAG" '
        $1~/^\/devices\/[0-9]+\/tags\/[0-9]+$/ && $3==tag {split($1,a,"/");matchtag[a[3]]=1}
        $1~/^\/devices\/[0-9]+\/id$/ {split($1,a,"/");id[a[3]]=$3}
        $1~/^\/devices\/[0-9]+\/nodeId$/ {split($1,a,"/");node[a[3]]=$3}
        END {for(i in matchtag)print node[i]!="" ? node[i] : id[i]}' "$WORK/key-response.tsv" > "$WORK/key-devices"
    while IFS= read -r tb_hkd_id; do tb_host_key_id "$tb_hkd_id" || { tb_host_error 'API returned an invalid device identifier'; return 1; }; done < "$WORK/key-devices"
}
tb_host_keys() {
    TBHK_META=${TS_BRIDGE_META:-$TBH_PREFIX/keys.json}; TBHK_TAG=${BRIDGE_TAG:-tag:cloud-agents}
    TBHK_TOKEN=${TS_API_KEY:-}; TBHK_TOKEN_FILE=$HOME/.tailscale/TS_API_KEY.txt
    TBHK_DAYS=90; TBHK_OUT=$TBH_PREFIX/authkey; TBHK_CLIP=0; TBHK_SAVE=0
    TBHK_YES=0; TBHK_ALL=0; TBHK_DEVICE_FILE=; TBHK_TAG_SET=0; TBHK_COMMAND=
    while [ "$#" -gt 0 ]; do
        case $1 in
            -h|--help) tb_host_key_help; return 0;;
            mint-key|status|warn|kill) [ -z "$TBHK_COMMAND" ] || return 2; TBHK_COMMAND=$1; shift; continue;;
            --clipboard) TBHK_CLIP=1; shift; continue;; --save) TBHK_SAVE=1; shift; continue;;
            --yes) TBHK_YES=1; shift; continue;; --all-tagged) TBHK_ALL=1; shift; continue;;
        esac
        [ "$#" -ge 2 ] || return 2
        case $1 in
            --meta) TBHK_META=$2;; --tag) TBHK_TAG=$2; TBHK_TAG_SET=1;;
            --token-file) TBHK_TOKEN_FILE=$2;; --days) TBHK_DAYS=$2;;
            --out) TBHK_OUT=$2;; --device-file) TBHK_DEVICE_FILE=$2;;
            *) tb_host_error 'unknown key option'; return 2;;
        esac
        shift 2
    done
    case $TBHK_TAG in tag:[A-Za-z0-9]*) tb_host_safe "$TBHK_TAG" || return 2;; *) return 2;; esac
    tb_host_key_load_meta || return 1
    if [ "$TBHK_COMMAND" = warn ]; then tb_host_key_warn; return 0; fi
    if [ -z "$TBHK_TOKEN" ] && [ -f "$TBHK_TOKEN_FILE" ]; then TBHK_TOKEN=$(cat "$TBHK_TOKEN_FILE") || return 1; fi
    case $TBHK_COMMAND in
        mint-key)
            case $TBHK_DAYS in ''|*[!0-9]*) return 2;; esac
            [ "$TBHK_DAYS" -ge 1 ] && [ "$TBHK_DAYS" -le 90 ] || return 2
            printf '{"description":"tailbridge sessions","expirySeconds":%s,"capabilities":{"devices":{"create":{"reusable":true,"ephemeral":true,"preauthorized":true,"tags":["%s"]}}}}\n' "$((TBHK_DAYS * 86400))" "$TBHK_TAG" > "$WORK/key-request.json"
            tb_host_key_api POST /api/v2/tailnet/-/keys "$WORK/key-request.json" || return 1
            tb_hkm_key=$(tb_host_key_get "$WORK/key-response.tsv" /key) || return 1
            tb_host_key_id "$tb_hkm_key" || return 1
            printf '%s\n' "$tb_hkm_key" > "$WORK/minted-key"
            tb_host_key_write "$WORK/minted-key" "$TBHK_OUT" || return 1
            TBHK_AUTH_ID=$(tb_host_key_get "$WORK/key-response.tsv" /id) || return 1
            TBHK_AUTH_EXPIRES=$(tb_host_key_get "$WORK/key-response.tsv" /expires) || return 1
            tb_host_key_id "$TBHK_AUTH_ID" && tb_host_key_date "$TBHK_AUTH_EXPIRES" || return 1
            tb_host_key_api_expiry || return 1
            tb_host_key_meta || return 1
            if [ "$TBHK_CLIP" -eq 1 ]; then
                tb_hkm_clip=0
                for tb_hkm_tool in clip.exe pbcopy wl-copy; do
                    if command -v "$tb_hkm_tool" >/dev/null 2>&1 && "$tb_hkm_tool" < "$WORK/minted-key"; then tb_hkm_clip=1; break; fi
                done
                if [ "$tb_hkm_clip" -eq 0 ] && command -v xclip >/dev/null 2>&1 && xclip -selection clipboard < "$WORK/minted-key"; then tb_hkm_clip=1; fi
                [ "$tb_hkm_clip" -eq 1 ] || printf '%s\n' 'warn clipboard: unavailable; the private key file is retained' >&2
            fi
            printf '%s\n' 'Auth key saved to the selected private output file.';;
        status)
            printf 'Auth key expiry: %s\nAPI token expiry: %s\n' "${TBHK_AUTH_EXPIRES:-unknown}" "${TBHK_API_EXPIRES:-unknown}"
            if [ -n "$TBHK_TOKEN" ]; then
                tb_host_key_api_expiry || return 1
                tb_host_key_devices || return 1
                printf 'Tagged devices: %s\n' "$(wc -l < "$WORK/key-devices" | tr -d ' ')"
                [ "$TBHK_SAVE" -eq 0 ] || tb_host_key_meta || return 1
            else printf '%s\n' 'No API token here. Live checks are skipped.'; fi
            tb_host_key_warn;;
        kill)
            tb_host_key_devices || return 1
            printf 'Tagged devices: %s\n' "$(wc -l < "$WORK/key-devices" | tr -d ' ')"
            [ "$TBHK_YES" -eq 1 ] || { printf '%s\n' 'No device was deleted. Select --device-file, or --all-tagged with --tag, and --yes.'; return 0; }
            if [ "$TBHK_ALL" -eq 1 ]; then
                [ "$TBHK_TAG_SET" -eq 1 ] && [ -z "$TBHK_DEVICE_FILE" ] || return 2
                cp "$WORK/key-devices" "$WORK/key-selected"
            else
                [ -n "$TBHK_DEVICE_FILE" ] || return 2
                tb_hkk_device=$(cat "$TBHK_DEVICE_FILE") || return 1
                tb_host_key_id "$tb_hkk_device" || return 2
                grep -qxF "$tb_hkk_device" "$WORK/key-devices" || { tb_host_error 'selected device does not have the selected tag'; return 2; }
                printf '%s\n' "$tb_hkk_device" > "$WORK/key-selected"
            fi
            tb_hkk_failed=0; tb_hkk_count=0
            while IFS= read -r tb_hkk_device; do
                if tb_host_key_api DELETE "/api/v2/device/$tb_hkk_device"; then tb_hkk_count=$((tb_hkk_count + 1)); else tb_hkk_failed=1; fi
            done < "$WORK/key-selected"
            printf 'Deleted devices: %s\n' "$tb_hkk_count"; return "$tb_hkk_failed";;
        *) tb_host_key_help; return 2;;
    esac
}
