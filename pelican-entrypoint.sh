#!/usr/bin/env bash
set -euo pipefail

: "${PUBLIC_IP:?Set the public IPv4 address in Pelican.}"
: "${OPEN_SHEN_ADMIN_TOKEN:?Set the admin token in Pelican.}"
if (( ${#OPEN_SHEN_ADMIN_TOKEN} < 32 )); then
    printf '%s\n' 'The admin token must be at least 32 bytes long.' >&2
    exit 1
fi

for port in "${SERVER_PORT:-}" "${GATE_PORT:-}"; do
    if [[ ! $port =~ ^[1-9][0-9]{3,4}$ ]] || (( port < 1024 || port > 65535 )); then
        printf '%s\n' 'Use ports from 1024 to 65535 for the primary HTTP allocation and GATE_PORT.' >&2
        exit 1
    fi
done
if [[ $SERVER_PORT == "$GATE_PORT" ]]; then
    printf '%s\n' 'Assign a separate allocation for the UDP gate.' >&2
    exit 1
fi

version=${RESOURCE_PACK_VERSION:-manual}
if [[ $version == manual ]]; then
    if [[ ! -r pack/pack.toml ]]; then
        printf '%s\n' 'Upload the unpacked resource pack so pack/pack.toml is readable.' >&2
        exit 1
    fi
else
    autopatch=https://autopatch.openshen.net
    manifest=
    if [[ $version == latest ]]; then
        manifest=$(curl -fsSL --proto '=https' --connect-timeout 10 --max-time 30 "$autopatch/manifest/resources")
        version=$(jq -er 'select(.schema == 1) | .latest' <<< "$manifest")
    fi
    if [[ ! $version =~ ^[0-9][0-9A-Za-z.+-]{0,63}$ ]]; then
        printf 'Invalid resource pack version: %s\n' "$version" >&2
        exit 1
    fi
    mkdir -p pack/.autopatch
    archive="pack/.autopatch/${version}.zip"
    if [[ ! -s $archive ]]; then
        manifest=${manifest:-$(curl -fsSL --proto '=https' --connect-timeout 10 --max-time 30 "$autopatch/manifest/resources")}
        if ! sha256=$(jq -er --arg version "$version" '
            select(.schema == 1) | .versions[] | select(.version == $version)
            | .sha256 | select(type == "string" and test("^[a-f0-9]{64}$"))
        ' <<< "$manifest"); then
            printf 'No SHA-256 found in Autopatch for resource pack %s.\n' "$version" >&2
            exit 1
        fi
        temp=$(mktemp "${archive}.part.XXXXXX")
        trap 'rm -f -- "$temp"' EXIT
        printf 'Downloading Open Shen resource pack %s.\n' "$version"
        curl -fsSL --proto '=https' --connect-timeout 10 --max-time 900 --retry 2 \
            "$autopatch/resources/$version" -o "$temp"
        printf '%s  %s\n' "$sha256" "$temp" | sha256sum --check --status || {
            printf 'SHA-256 verification failed for resource pack %s.\n' "$version" >&2
            exit 1
        }
        mv -f -- "$temp" "$archive"
        trap - EXIT
    fi
    export OPEN_SHEN__RESOURCES__PATH="/home/container/$archive"
    printf 'Using Open Shen resource pack %s.\n' "$version"
fi

mkdir -p data
if [[ ! -e $OPEN_SHEN_CONFIG ]]; then
    cp /usr/share/open-shen/open-shen.example.toml "$OPEN_SHEN_CONFIG"
fi

export OPEN_SHEN__SDK__HTTP__LISTEN="0.0.0.0:${SERVER_PORT}"
export OPEN_SHEN__GATE__LISTEN="0.0.0.0:${GATE_PORT}"
export OPEN_SHEN__GATE__ADVERTISE_HOST="$PUBLIC_IP"
export OPEN_SHEN__GATE__ADVERTISE_PORT="$GATE_PORT"
export OPEN_SHEN__SDK__GATE_ADDRESS="${PUBLIC_IP}:${GATE_PORT}"

exec bash -c "exec ${STARTUP:-open-shen}"
