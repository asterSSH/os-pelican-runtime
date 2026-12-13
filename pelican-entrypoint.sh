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

# Print the build name of the most recently downloaded cached ZIP for a game version
# (e.g. "7.2.0" or "7.2.0+<build>"). Fails if none exists.
newest_cached_pack() {
    local game=$1 f best=
    local -a files=()
    shopt -s nullglob
    for f in "pack/.autopatch/${game}.zip" "pack/.autopatch/${game}+"*.zip; do
        [[ -s $f ]] && files+=("$f")
    done
    shopt -u nullglob
    (( ${#files[@]} )) || return 1
    best=${files[0]}
    for f in "${files[@]}"; do
        [[ $f -nt $best ]] && best=$f
    done
    best=${best##*/}
    printf '%s\n' "${best%.zip}"
}

version=${RESOURCE_PACK_VERSION:-manual}
if [[ $version == manual ]]; then
    if [[ ! -r pack/pack.toml ]]; then
        printf '%s\n' 'Upload the unpacked resource pack so pack/pack.toml is readable.' >&2
        exit 1
    fi
else
    autopatch=https://autopatch.openshen.net
    manifest=$(curl -fsSL --proto '=https' --connect-timeout 10 --max-time 30 "$autopatch/manifest/resources") || manifest=
    if [[ $version == latest ]]; then
        if [[ -z $manifest ]]; then
            printf '%s\n' 'Could not fetch the Autopatch manifest.' >&2
            exit 1
        fi
        version=$(jq -er 'select(.schema == 1) | .latest' <<< "$manifest")
    elif [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        game=$version
        if [[ -n $manifest ]]; then
            # A bare game version (e.g. 7.2.0) selects the newest build for that version:
            # either the plain release or a "7.2.0+<build>" rebuild, whichever was released last.
            if ! version=$(jq -er --arg game "$game" '
                select(.schema == 1) | [.versions[]
                    | select(.version == $game or (.version | startswith($game + "+")))]
                | sort_by(.released) | last | .version
            ' <<< "$manifest"); then
                printf 'No resource pack for game version %s in Autopatch.\n' "$game" >&2
                exit 1
            fi
        else
            # Autopatch is unreachable: fall back to the most recently downloaded cached build.
            if ! version=$(newest_cached_pack "$game"); then
                printf 'Autopatch is unreachable and no cached resource pack for %s exists.\n' "$game" >&2
                exit 1
            fi
            printf 'Autopatch is unreachable; using cached resource pack %s.\n' "$version" >&2
        fi
    fi
    if [[ ! $version =~ ^[0-9][0-9A-Za-z.+-]{0,63}$ ]]; then
        printf 'Invalid resource pack version: %s\n' "$version" >&2
        exit 1
    fi
    printf 'Resolved resource pack version: %s\n' "$version"
    mkdir -p pack/.autopatch
    archive="pack/.autopatch/${version}.zip"
    if [[ ! -s $archive ]]; then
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
