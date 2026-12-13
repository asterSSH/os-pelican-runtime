#!/usr/bin/env bash
set -euo pipefail

engine=${CONTAINER_ENGINE:-docker}
repo=ghcr.io/kingrainbow44/open-shen/bin
ref=${1:-latest}
if [[ $ref =~ ^sha256:[a-f0-9]{64}$ ]]; then
    image="$repo@$ref"
else
    image="$repo:$ref"
fi
"$engine" pull --platform linux/amd64 "$image"

read -r version revision < <("$engine" image inspect --format \
    '{{index .Config.Labels "org.opencontainers.image.version"}} {{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")
if [[ ! $version =~ ^[0-9][0-9A-Za-z._-]*$ || ! $revision =~ ^[a-f0-9]{40}$ ]]; then
    printf 'Missing or invalid Open Shen version or source revision on %s.\n' "$image" >&2
    exit 1
fi
base=$image
if [[ $image != *@* ]]; then
    base=
    while IFS= read -r digest; do
        if [[ $digest == "$repo"@sha256:* ]]; then
            base=$digest
            break
        fi
    done < <("$engine" image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$image")
    : "${base:?No GHCR digest found for the pulled image.}"
fi

here=$(dirname -- "${BASH_SOURCE[0]}")
labels=()
if [[ -n ${PELICAN_IMAGE_SOURCE:-} ]]; then
    labels+=(--label "org.opencontainers.image.source=$PELICAN_IMAGE_SOURCE")
fi
"$engine" build --platform linux/amd64 -f "$here/Dockerfile.pelican" \
    --build-arg "OPEN_SHEN_BASE=$base" --build-arg "OPEN_SHEN_REF=$revision" \
    "${labels[@]}" -t "open-shen-pelican:$version" -t open-shen-pelican:alpha "$here"
