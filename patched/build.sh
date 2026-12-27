#!/usr/bin/env bash
# Builds the runtime image and a resource pack from upstream main plus your open pull requests.
# Needs gh, cargo, docker or podman, and read access to the private Open-Shen repositories.
set -euo pipefail
cd "$(dirname "$0")"

pack_version=${1:-7.3.0}
image=ghcr.io/asterssh/os-pelican-runtime:patched
engine=$(command -v docker || command -v podman)

clone() {
    local repo=$1 dir=$2 prs pr
    prs=$(gh pr list -R "$repo" --author @me --json number --jq 'sort_by(.number)[].number')
    git clone -q --filter=blob:none "https://github.com/$repo" "$dir"
    # Markdown is not built, so a conflict there keeps the version already merged.
    git -C "$dir" config merge.ours.driver true
    echo '*.md merge=ours' > "$dir/.git/info/attributes"
    for pr in $prs; do
        echo "Merging $repo#$pr"
        git -C "$dir" fetch -q origin "pull/$pr/head"
        git -C "$dir" merge -q --no-edit FETCH_HEAD
    done
}

rm -rf build
clone KingRainbow44/Open-Shen build/server
git -C build/server submodule update -q --init --depth 1
clone Open-Shen/resources build/resources

(cd build/resources/tools && cargo build --release --locked -p open-shen-pack)
(cd build/resources && tools/target/release/open-shen-pack build --version "$pack_version" \
    --out "packs/$pack_version" --zip ../pack.zip)

"$engine" build -t localhost/open-shen:patched -f Dockerfile build/server
"$engine" build -t "$image" --build-arg SERVER=localhost/open-shen:patched ..

echo "Built $image and patched/build/pack.zip"
