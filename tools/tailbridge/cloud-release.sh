quote(){ printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }
valid_sha(){ printf '%s\n' "$1" | awk 'length($0)==64&&$0!~/[^0-9a-f]/{ok=1}END{exit !ok}'; }
valid_tag(){ case $1 in ''|*[!A-Za-z0-9._-]*) return 1;; esac; }
valid_ts_tag(){ printf '%s\n' "$1" | awk '/^tailscale-ws-[0-9]+(\.[0-9]+)*$/{ok=1}END{exit !ok}'; }
uptime_seconds(){ IFS=' ' read -r clock_up _clock_rest < /proc/uptime || return 1;printf '%s\n' "${clock_up%%.*}"; }
identity(){
    [ -r "/proc/$1/stat" ] || return 1
    pi_start=$(sed 's/.*) //' "/proc/$1/stat" 2>/dev/null | awk '$1!="Z"{print $20}')
    [ -n "$pi_start" ] || return 1
    IFS= read -r pi_boot < /proc/sys/kernel/random/boot_id || return 1
    printf '%s %s %s\n' "$1" "$pi_start" "$pi_boot"
}
alive(){
    case $1 in ''|*[!0-9a-fA-F\ -]*) return 1;; esac
    set -- $1
    [ "$#" -eq 3 ] || return 1
    [ "$(identity "$1" 2>/dev/null || :)" = "$1 $2 $3" ]
}
owned_dir(){
    [ ! -L "$1" ] || die "symlink directory refused: $1"
    [ -d "$1" ] || mkdir -p "$1" || die "cannot create $1"
    od_info=$(ls -ldn "$1") || die "cannot inspect $1"
    set -- $od_info
    [ "$3" = "$UID_NUM" ] || die 'directory belongs to another uid'
    od_mode=$1
    [ "$(printf '%s' "$od_mode" | cut -c6,9)" = '--' ] || die 'directory is group/world writable'
}
check_ancestors(){
    ca_path=$1
    while [ "$ca_path" != / ]; do
        [ ! -L "$ca_path" ] || die "symlink path refused: $ca_path"
        if [ -d "$ca_path" ]; then
            ca_info=$(ls -ldn "$ca_path") || die 'cannot inspect prefix ancestors'
            set -- $ca_info
            if [ "$(printf '%s' "$1" | cut -c6,9)" != '--' ]; then
                case $1:$3 in ?????????t*:0|?????????T*:0) :;; *) die "writable ancestor refused: $ca_path";; esac
            fi
        fi
        ca_path=$(dirname "$ca_path")
    done
}
absolute_dir(){
    case $1 in /*) ad_path=$1;; *) ad_path=$PWD/$1;; esac
    ad_cr=$(printf '\r')
    case $ad_path in *'
'*|*"$ad_cr"*) die 'newlines are not supported in paths';; esac
    # Avoid symlink aliases and dot components in the private state path.
    printf '%s\n' "$ad_path" | awk 'BEGIN{FS="/"}{for(i=1;i<=NF;i++)if($i==".."||$i==".")exit 1}' || die 'use a normalized absolute path (no . or .. components)'
    printf '%s\n' "${ad_path%/}"
}

sha256(){
    [ -f "$1" ] && [ -r "$1" ] || die "cannot hash $1"
    case $HASH_TOOL in
        sha256sum) sha256sum "$1" | awk '{print $1}';;
        shasum) shasum -a 256 "$1" | awk '{print $1}';;
        openssl) openssl dgst -sha256 "$1" | awk '{print $NF}';;
        awk) od -An -v -tu1 "$1" | awk -f "$WORK/sha256.awk";;
    esac
}
verify(){ valid_sha "$2" || die "invalid SHA-256 for $1"; [ "$(sha256 "$1")" = "$2" ] || die "SHA-256 mismatch: $1"; }
json_parse(){ awk -f "$WORK/json.awk" "$1" > "$2" || die "invalid JSON in $1"; }
jget(){ awk -F '\t' -v p="$2" '$1==p{n++;v=$3}END{if(n==1)print v;else exit 1}' "$1"; }
download(){
    [ "$OFFLINE" -eq 0 ] || die 'offline mode prohibits downloads'
    dl_url=$1;dl_original=$1;dl_file=$2;dl_optional=${3:-0}
    case $dl_url in https://*) :;; *) die 'only HTTPS is permitted';; esac
    case $dl_url in *\?*) dl_sep='&';; *) dl_sep='?';; esac
    dl_url="${dl_url}${dl_sep}bridge_fresh=$(date -u +%Y%m%d%H%M%S)-$$-$FETCH_COUNT"
    FETCH_COUNT=$((FETCH_COUNT+1))
    rm -f "$dl_file.part"
    if [ "$TRANSPORT" = curl ]; then
        if dl_http=$(curl --fail --location --silent --show-error --retry 2 --connect-timeout 20 --max-time 180 \
            --proto '=https' --proto-redir '=https' \
            -H 'Cache-Control: no-cache, no-store' -H 'Pragma: no-cache' \
            -H 'User-Agent: cloud-agent-bridge/2' -w '%{http_code}' -o "$dl_file.part" "$dl_url");then :
        else
            [ "$dl_optional" -ne 1 ] || [ "$dl_http" != 404 ] || return 3
            die "download failed: ${1%%\?*} (HTTP $dl_http)"
        fi
    else
        # HTTPS entry points and GitHub's HTTPS asset redirects. Certificate checking stays enabled.
        # Short flags are shared by GNU wget and BusyBox wget. The server
        # response log is private and is inspected for HTTPS downgrade redirects.
        set -- wget -q -S -T 60 --header='Cache-Control: no-cache, no-store' \
            --header='Pragma: no-cache' --header='User-Agent: cloud-agent-bridge/2'
        if [ -n "${SSL_CERT_FILE:-}" ];then
            dl_wget_help=$(wget --help 2>&1 || :)
            case $dl_wget_help in *--ca-certificate*) set -- "$@" "--ca-certificate=$SSL_CERT_FILE";; esac
        fi
        if "$@" -O "$dl_file.part" "$dl_url" 2> "$WORK/wget-response";then :
        else
            dl_http=$(awk '/^[[:space:]]*HTTP\/[0-9.]+ /{s=$2}END{print s}' "$WORK/wget-response")
            [ "$dl_optional" -ne 1 ] || [ "$dl_http" != 404 ] || return 3
            if [ -z "$dl_http" ] && [ -n "${HTTPS_PROXY:-${https_proxy:-${HTTP_PROXY:-${http_proxy:-}}}}" ];then
                log 'wget failed before HTTP headers; check proxy connectivity and CA trust (some BusyBox wget builds lack HTTPS CONNECT); a verified offline bundle is supported'
            fi
            die "download failed: ${dl_original%%\?*} (HTTP $dl_http)"
        fi
        awk 'tolower($1)=="location:"&&tolower($2)~/^http:\/\//{bad=1}END{exit bad}' "$WORK/wget-response" || die 'HTTPS downgrade redirect refused'
    fi
    mv "$dl_file.part" "$dl_file" || die 'cannot commit download'
}
api(){ download "https://api.github.com/repos/$1" "$2.json";json_parse "$2.json" "$2.tsv"; }
select_default_tags(){
    [ "$FORCE_LATEST" -eq 0 ] || return 0
    sd_pod=$DEFAULT_PODNET_TAG;sd_ts=$DEFAULT_TAILSCALE_TAG
    if [ -n "$PREFIX" ] && [ -f "$PREFIX/active" ];then
        sd_active=$(cat "$PREFIX/active")
        valid_sha "$sd_active" || die 'invalid installed release pointer'
        sd_pod=$(manifest_value "$PREFIX/releases/$sd_active" podnet) || die 'invalid installed podnet pin'
        sd_ts=$(manifest_value "$PREFIX/releases/$sd_active" tailscale) || die 'invalid installed Tailscale pin'
        valid_tag "$sd_pod" && valid_ts_tag "$sd_ts" || die 'invalid installed release pins'
    fi
    [ -n "$PODNET_TAG" ] || PODNET_TAG=$sd_pod
    [ -n "$TAILSCALE_TAG" ] || TAILSCALE_TAG=$sd_ts
}
resolve_podnet(){
    if [ -n "$PODNET_TAG" ]; then valid_tag "$PODNET_TAG" || die 'invalid podnet tag';return;fi
    api 'PodUtils/podnet/releases?per_page=100' "$WORK/pod-releases"
    PODNET_TAG=$(awk -F '\t' '
        $1~/^\/[0-9]+\/tag_name$/{split($1,a,"/");tag[a[2]]=$3}
        $1~/^\/[0-9]+\/draft$/{split($1,a,"/");draft[a[2]]=$3}
        $1~/^\/[0-9]+\/published_at$/&&$2=="string"{split($1,a,"/");pub[a[2]]=$3}
        END{for(i in tag)if(draft[i]=="false"&&pub[i]>newest&&tag[i]~/^v[0-9][A-Za-z0-9._-]*$/){newest=pub[i];best=tag[i]}if(best!="")print best;else exit 1}' "$WORK/pod-releases.tsv") || die 'no published podnet release'
}
resolve_tailscale(){
    if [ -n "$TAILSCALE_TAG" ]; then valid_ts_tag "$TAILSCALE_TAG" || die 'select a patched tailscale-ws numeric tag';return;fi
    api 'PodUtils/static-pkgs/git/matching-refs/tags/tailscale-ws-' "$WORK/ts-refs"
    awk -F '\t' '$1~/^\/[0-9]+\/ref$/&&$3~/^refs\/tags\/tailscale-ws-[0-9]+(\.[0-9]+)*$/{sub(/^refs\/tags\//,"",$3);print $3}' "$WORK/ts-refs.tsv" > "$WORK/ts-tags"
    # Numeric comparison including the package revision, without non-POSIX sort -V.
    awk 'function newer(a,b, A,B,n,m,i){n=split(a,A,".");m=split(b,B,".");for(i=1;i<=n||i<=m;i++){if((A[i]+0)>(B[i]+0))return 1;if((A[i]+0)<(B[i]+0))return 0}return 0}
        {x=$0;sub(/^tailscale-ws-/,"",x);tag[x]=$0}
        END{for(k in tag){best="";for(j in tag)if(tag[j]!=""&&(best==""||newer(j,best)))best=j;if(best!=""){print tag[best];tag[best]=""}}}' "$WORK/ts-tags" > "$WORK/ts-sorted"
    while IFS= read -r rt_tag; do
        # A tag can be pushed before its release is published. Only a 404 or a
        # positively identified draft is skipped; transport/policy errors fail.
        if download "https://api.github.com/repos/PodUtils/static-pkgs/releases/tags/$rt_tag" "$WORK/ts-candidate.json" 1;then
            json_parse "$WORK/ts-candidate.json" "$WORK/ts-candidate.tsv"
            rt_pub=$(jget "$WORK/ts-candidate.tsv" /published_at) || die 'candidate release has no publication field'
            if [ "$(jget "$WORK/ts-candidate.tsv" /draft)" = false ] && [ -n "$rt_pub" ] && [ "$rt_pub" != null ];then
                TAILSCALE_TAG=$rt_tag
                return
            fi
        fi
    done < "$WORK/ts-sorted"
    die 'no patched Tailscale tags found'
}
release_metadata(){
    rm_repo=$1;rm_tag=$2;rm_out=$3
    valid_tag "$rm_tag" || die 'invalid release tag'
    api "$rm_repo/releases/tags/$rm_tag" "$rm_out"
    [ "$(jget "$rm_out.tsv" /tag_name)" = "$rm_tag" ] || die 'release tag mismatch'
    [ "$(jget "$rm_out.tsv" /draft)" = false ] || die 'draft release refused'
    rm_pub=$(jget "$rm_out.tsv" /published_at) || die 'release has no publication field'
    [ -n "$rm_pub" ] && [ "$rm_pub" != null ] || die 'unpublished release refused'
}
asset_info(){
    awk -F '\t' -v name="$2" '
        $1~/^\/assets\/[0-9]+\/name$/{split($1,a,"/");names[a[3]]=$3}
        $1~/^\/assets\/[0-9]+\/browser_download_url$/{split($1,a,"/");urls[a[3]]=$3}
        $1~/^\/assets\/[0-9]+\/digest$/{split($1,a,"/");digests[a[3]]=$3}
        END{for(i in names)if(names[i]==name){n++;u=urls[i];d=digests[i]}if(n!=1||u=="")exit 1;print u;print d}' "$1" > "$WORK/asset-info" || die "missing/duplicate release asset: $2"
    ASSET_URL=$(sed -n '1p' "$WORK/asset-info")
    ASSET_DIGEST=$(sed -n '2p' "$WORK/asset-info")
    case $ASSET_URL in "https://github.com/$3/releases/download/$4/"*) :;; *) die 'unexpected asset URL';; esac
    case $ASSET_DIGEST in sha256:*) valid_sha "${ASSET_DIGEST#sha256:}" || die 'bad API asset digest';; ''|null) :;; *) die 'unknown API asset digest';; esac
}
checksum_entry(){
    awk -v name="$2" 'length($1)==64&&$1!~/[^0-9a-fA-F]/{x=$2;sub(/^\*/,"",x);if(NF==2&&x==name){n++;v=tolower($1)}}END{if(n==1)print v;else exit 1}' "$1"
}
check_signature(){
    if command -v cosign >/dev/null 2>&1; then
        if [ "$4" = offline ];then
            cosign verify-blob --offline --bundle "$1/SHA256SUMS.sigstore.json" \
                --certificate-identity "https://github.com/$2/.github/workflows/release.yml@refs/tags/$3" \
                --certificate-oidc-issuer https://token.actions.githubusercontent.com "$1/SHA256SUMS" >/dev/null || die 'signature verification failed'
        else
            cosign verify-blob --bundle "$1/SHA256SUMS.sigstore.json" \
                --certificate-identity "https://github.com/$2/.github/workflows/release.yml@refs/tags/$3" \
                --certificate-oidc-issuer https://token.actions.githubusercontent.com "$1/SHA256SUMS" >/dev/null || die 'signature verification failed'
        fi
    elif [ "$REQUIRE_SIGNATURE" -eq 1 ];then die '--require-signature needs cosign';fi
}
download_package(){
    dp_group=$1;dp_repo=$2;dp_tag=$3;shift 3
    dp_dir=$PAYLOAD/$dp_group
    mkdir "$dp_dir" || die 'cannot stage package'
    release_metadata "$dp_repo" "$dp_tag" "$WORK/$dp_group-release"
    cp "$WORK/$dp_group-release.json" "$dp_dir/release.json" || die 'cannot save metadata'
    for dp_aux in SHA256SUMS SHA256SUMS.sigstore.json; do
        asset_info "$WORK/$dp_group-release.tsv" "$dp_aux" "$dp_repo" "$dp_tag"
        download "$ASSET_URL" "$dp_dir/$dp_aux"
        case $ASSET_DIGEST in sha256:*) verify "$dp_dir/$dp_aux" "${ASSET_DIGEST#sha256:}";; esac
    done
    check_signature "$dp_dir" "$dp_repo" "$dp_tag" online
    for dp_pair do
        dp_binary=${dp_pair%%:*};dp_name=${dp_pair#*:}
        dp_sha=$(checksum_entry "$dp_dir/SHA256SUMS" "$dp_name") || die "missing/duplicate checksum: $dp_name"
        asset_info "$WORK/$dp_group-release.tsv" "$dp_name" "$dp_repo" "$dp_tag"
        case $ASSET_DIGEST in sha256:*) [ "${ASSET_DIGEST#sha256:}" = "$dp_sha" ] || die 'API digest and checksum manifest disagree';; esac
        dp_cached=
        if [ "$REDOWNLOAD" -eq 0 ] && [ -n "$PREFIX" ] && [ -f "$PREFIX/active" ];then
            dp_active=$(cat "$PREFIX/active")
            if valid_sha "$dp_active" && [ -f "$PREFIX/releases/$dp_active/bin/$dp_binary" ];then
                dp_candidate=$PREFIX/releases/$dp_active/bin/$dp_binary
                [ "$(sha256 "$dp_candidate")" != "$dp_sha" ] || dp_cached=$dp_candidate
            fi
        fi
        if [ -n "$dp_cached" ];then
            cp "$dp_cached" "$dp_dir/$dp_name" || die 'cannot reuse verified binary'
        else download "$ASSET_URL" "$dp_dir/$dp_name";fi
        verify "$dp_dir/$dp_name" "$dp_sha"
        printf 'binary\t%s\t%s/%s\t%s\n' "$dp_binary" "$dp_group" "$dp_name" "$dp_sha" >> "$PAYLOAD/manifest.tsv"
    done
}
write_bundle_lock(){
    (cd "$PAYLOAD" || exit 1
        printf '%s\n' manifest.tsv install-cloud-agent.sh tailbridge
        find podnet tailscale -type f -print
    ) > "$WORK/lock-input" || die 'cannot enumerate bundle'
    sort "$WORK/lock-input" > "$WORK/lock-names" || die 'cannot enumerate bundle'
    : > "$PAYLOAD/BUNDLE.sha256"
    while IFS= read -r wb_name;do
        wb_sha=$(sha256 "$PAYLOAD/$wb_name") || die 'cannot hash bundle'
        printf '%s  %s\n' "$wb_sha" "$wb_name" >> "$PAYLOAD/BUNDLE.sha256"
    done < "$WORK/lock-names"
}
prepare_payload(){
    resolve_podnet;resolve_tailscale
    mkdir "$PAYLOAD" || die 'cannot create payload directory'
    printf 'schema\t2\narch\t%s\npodnet\t%s\ntailscale\t%s\n' "$ARCH" "$PODNET_TAG" "$TAILSCALE_TAG" > "$PAYLOAD/manifest.tsv"
    download_package podnet PodUtils/podnet "$PODNET_TAG" "podnet:podnet-$RUST_ARCH"
    download_package tailscale PodUtils/static-pkgs "$TAILSCALE_TAG" "tailscale:tailscale-$ARCH-Linux-full" "tailscaled:tailscaled-$ARCH-Linux-full"
    cp "$SELF" "$PAYLOAD/install-cloud-agent.sh" || die 'cannot include bootstrap'
    cp "$SELF" "$PAYLOAD/tailbridge" || die 'cannot include tailbridge'
    write_bundle_lock
}
bundle_file(){
    [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ] || die "missing or unsafe bundle file: $1"
}
manifest_value(){
    bundle_file "$1/manifest.tsv"
    awk -F '\t' -v key="$2" '$1==key{n++;v=$2}END{if(n==1)print v;else exit 1}' "$1/manifest.tsv"
}
load_bundle_tags(){
    PODNET_TAG=$(manifest_value "$1" podnet) || die 'invalid podnet tag record'
    TAILSCALE_TAG=$(manifest_value "$1" tailscale) || die 'invalid Tailscale tag record'
    valid_tag "$PODNET_TAG" && valid_ts_tag "$TAILSCALE_TAG" || die 'invalid bundle version selection'
}
verify_bundle(){
    vb_dir=$1
    [ ! -L "$vb_dir" ] && [ -d "$vb_dir" ] || die 'bundle directory must not be a symlink'
    bundle_file "$vb_dir/manifest.tsv"
    bundle_file "$vb_dir/BUNDLE.sha256"
    for vb_group in podnet tailscale;do
        [ ! -L "$vb_dir/$vb_group" ] && [ -d "$vb_dir/$vb_group" ] || die 'missing or unsafe bundle directory'
    done
    [ -z "$LOCK_SHA" ] || verify "$vb_dir/BUNDLE.sha256" "$LOCK_SHA"
    [ "$(manifest_value "$vb_dir" arch)" = "$ARCH" ] || die 'bundle architecture mismatch'
    printf '%s\n' manifest.tsv install-cloud-agent.sh podnet/release.json podnet/SHA256SUMS podnet/SHA256SUMS.sigstore.json \
        "podnet/podnet-$RUST_ARCH" tailscale/release.json tailscale/SHA256SUMS tailscale/SHA256SUMS.sigstore.json \
        "tailscale/tailscale-$ARCH-Linux-full" "tailscale/tailscaled-$ARCH-Linux-full" > "$WORK/expected-list" || die 'cannot write bundle inventory'
    # Old bundles have only the compatibility name.
    if [ -e "$vb_dir/tailbridge" ] || [ -L "$vb_dir/tailbridge" ];then
        printf '%s\n' tailbridge >> "$WORK/expected-list" || die 'cannot write bundle inventory'
    fi
    # Print complete lines so read also checks a last digest without a newline.
    awk '
        NR==FNR {needed[$0]=1;left++;next}
        NF!=2 || length($1)!=64 || $1~/[^0-9a-f]/ || !needed[$2] {exit 1}
        {needed[$2]=0;left--;print $1,$2}
        END {if(left)exit 1}
    ' "$WORK/expected-list" "$vb_dir/BUNDLE.sha256" > "$WORK/lock-records" || die 'bundle file inventory mismatch'
    while read -r vb_sha vb_path;do
        bundle_file "$vb_dir/$vb_path"
        verify "$vb_dir/$vb_path" "$vb_sha"
    done < "$WORK/lock-records"
    awk -F '\t' '
        $1~/^(schema|arch|podnet|tailscale)$/ {
            if(NF!=2 || $2=="" || seen[$1]++)exit 1
            next
        }
        $1!="binary" || NF!=4 || $2=="" || $3=="" || ($2 $3) ~ /[[:space:]]/ || binary[$2]++ {exit 1}
        length($4)!=64 || $4~/[^0-9a-f]/ {exit 1}
        {print $2,$3,$4;bins++}
        END {if(bins!=3 || NR!=7)exit 1}
    ' "$vb_dir/manifest.tsv" > "$WORK/binary-records" || die 'invalid bundle manifest'
    [ "$(manifest_value "$vb_dir" schema)" = 2 ] || die 'bundle schema mismatch'
    load_bundle_tags "$vb_dir"
    for vb_group in podnet tailscale;do
        case $vb_group in podnet) vb_repo=PodUtils/podnet;vb_tag=$PODNET_TAG;; tailscale) vb_repo=PodUtils/static-pkgs;vb_tag=$TAILSCALE_TAG;; esac
        json_parse "$vb_dir/$vb_group/release.json" "$WORK/bundle-release.tsv"
        [ "$(jget "$WORK/bundle-release.tsv" /tag_name)" = "$vb_tag" ] && [ "$(jget "$WORK/bundle-release.tsv" /draft)" = false ] || die 'bundled release mismatch'
        vb_published=$(jget "$WORK/bundle-release.tsv" /published_at) || die 'bundled release has no publication field'
        [ -n "$vb_published" ] && [ "$vb_published" != null ] || die 'unpublished bundled release'
        if [ "$REQUIRE_SIGNATURE" -eq 1 ];then check_signature "$vb_dir/$vb_group" "$vb_repo" "$vb_tag" offline;fi
    done
    while read -r vb_bin vb_file vb_sha;do
        case $vb_bin:$vb_file in
            "podnet:podnet/podnet-$RUST_ARCH"|"tailscale:tailscale/tailscale-$ARCH-Linux-full"|"tailscaled:tailscale/tailscaled-$ARCH-Linux-full") :;;
            *) die 'unexpected bundle binary mapping';;
        esac
        verify "$vb_dir/$vb_file" "$vb_sha"
        vb_source_sha=$(checksum_entry "$vb_dir/${vb_file%%/*}/SHA256SUMS" "${vb_file#*/}") || die 'bundle source checksum missing'
        [ "$vb_source_sha" = "$vb_sha" ] || die 'bundle manifest/source checksum disagreement'
    done < "$WORK/binary-records"
}
