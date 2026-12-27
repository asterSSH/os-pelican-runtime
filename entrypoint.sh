#!/usr/bin/env bash
set -euo pipefail

autopatch=https://autopatch.openshen.net
cache=pack/.autopatch

fail() {
    echo "$*" >&2
    exit 1
}

# Downloads the newest build of a game version, unless it is cached, and sets $pack to it.
fetch_pack() {
    local manifest version sha256
    if ! manifest=$(curl -fsSL --retry 3 --max-time 30 "$autopatch/manifest/resources"); then
        pack=$(find "$cache" -name "${1#latest}*.zip" -printf '%T@ %p\n' | sort -rn | head -n 1 | cut -d ' ' -f 2)
        [[ -n $pack ]] || fail "Autopatch is unreachable and no pack for $1 is cached."
        echo "Autopatch is unreachable, using the cached $pack."
        return
    fi

    read -r version sha256 < <(jq -r --arg want "$1" '
        (if $want == "latest" then .latest else $want end) as $want
        | [.versions[] | select(.version == $want or (.version | startswith($want + "+")))]
        | max_by(.released) // empty | "\(.version) \(.sha256)"' <<< "$manifest") \
        || fail "Autopatch has no resource pack $1."

    pack=$cache/$version.zip
    [[ ! -f $pack ]] || return 0
    echo "Downloading resource pack $version."
    curl -fsSL --retry 3 --max-time 900 -o "$cache/download" "$autopatch/resources/$version"
    sha256sum --check --quiet <<< "$sha256  $cache/download" || fail "Resource pack $version is corrupt."
    find "$cache" -name '*.zip' -delete
    mv "$cache/download" "$pack"
}

[[ $SERVER_PORT != "$GATE_PORT" ]] || fail "The gate needs its own allocation, not the primary one."

mkdir -p data "$cache"
[[ -f $OPEN_SHEN_CONFIG ]] || cp /usr/share/open-shen/open-shen.toml "$OPEN_SHEN_CONFIG"

if [[ $RESOURCE_PACK_VERSION != manual ]]; then
    fetch_pack "$RESOURCE_PACK_VERSION"
elif [[ -f pack.zip ]]; then
    pack=pack.zip
elif [[ -f pack/pack.toml ]]; then
    pack=pack
else
    fail "Upload the resource pack as pack.zip, or unpacked into pack/."
fi
echo "Using resource pack $pack."

export OPEN_SHEN__RESOURCES__PATH=$PWD/$pack
export OPEN_SHEN__SDK__HTTP__LISTEN=0.0.0.0:$SERVER_PORT
export OPEN_SHEN__SDK__GATE_ADDRESS=$PUBLIC_IP:$GATE_PORT
export OPEN_SHEN__GATE__LISTEN=0.0.0.0:$GATE_PORT
export OPEN_SHEN__GATE__ADVERTISE_HOST=$PUBLIC_IP
export OPEN_SHEN__GATE__ADVERTISE_PORT=$GATE_PORT

eval "exec ${STARTUP:-open-shen}"
