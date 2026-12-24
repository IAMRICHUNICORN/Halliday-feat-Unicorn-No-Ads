#!/bin/bash
# The browser's ad blocking, made at build time (the app itself downloads nothing), into the
# folder of $1:
#   $1                    ad rules (WebKit content blocker JSON): EasyList, the Czech and Slovak
#                         list, uBlock Origin's and Brave's lists
#   adblock-privacy.json  tracker rules: EasyPrivacy and uBlock Origin's privacy list
#   youtube.js            the scriptlets uBlock Origin's and Brave's lists give YouTube (needs node)
# Everything downloaded is kept in reference/filters/ (git-ignored) and never committed: GPL-3.0,
# CC BY-SA, MPL-2.0. Lists are fetched again after a week; the scriptlets' code, which runs in
# pages, is pinned to a commit.
set -euo pipefail
cd "$(dirname "$0")/.."
# The converter goes into the app: no home folder in it.
export RUSTFLAGS="--remap-path-prefix=$HOME=~"
out="$1"
folder="$(dirname "$out")"
dir=reference/filters
mkdir -p "$dir" "$folder"
rm -f "$out" "$folder/adblock-privacy.json" "$folder/youtube.js" "$folder/sites.js" "$folder/popups.json"
rm -rf "$folder/adblock-update"

ublock_commit=2025c1699cb1dbdc317713e44b942db64af60143
resources_commit=70528df4d81c381d5b8073eabe52f3a9ef64489c
github=https://raw.githubusercontent.com
uassets=$github/uBlockOrigin/uAssets/master/filters
brave=$github/brave/adblock-lists/master

take() { # URL, the name to keep
    local file="$dir/$2"
    if [ ! -s "$file" ] || [ -n "$(find "$file" -mtime +7)" ]; then
        # A list begins with "[Adblock ...]" or a "!" comment; an error page does not.
        if curl -fsSL --max-time 60 -o "$file.new" "$1" && head -c 1 "$file.new" | grep -q '[[!]'; then
            mv "$file.new" "$file"
        else
            rm -f "$file.new"
            [ -s "$file" ] || { echo "ad blocker: could not download $2" >&2; return 1; }
        fi
    fi
}
take https://easylist.to/easylist/easylist.txt easylist.txt
take $github/tomasko126/easylistczechandslovak/master/filters.txt czech-slovak.txt
take https://easylist.to/easylist/easyprivacy.txt easyprivacy.txt
take $uassets/privacy.txt ubo-privacy.txt

ublock_lists=()
for name in filters filters-2020 filters-2021 filters-2022 filters-2023 filters-2024 filters-2025 \
    filters-2026 filters-general badware unbreak quick-fixes; do
    take "$uassets/$name.txt" "ubo-$name.txt"
    ublock_lists+=("$dir/ubo-$name.txt")
done
take $brave/brave-lists/brave-specific.txt brave-specific.txt
take $brave/brave-unbreak.txt brave-unbreak.txt
ublock_lists+=("$dir/brave-specific.txt" "$dir/brave-unbreak.txt")

rules() {
    cargo run -q --release --manifest-path tools/adblock-rules/Cargo.toml -- "$@"
}
rules "$out" "$dir/easylist.txt" "$dir/czech-slovak.txt" "${ublock_lists[@]}"
# A list of its own: together they are over WebKit's limit of 150 000 rules a list.
rules "$folder/adblock-privacy.json" "$dir/easyprivacy.txt" "$dir/ubo-privacy.txt"

if ! command -v node >/dev/null; then
    echo "ad blocker: node is not installed (brew install node): YouTube's ads are not blocked" >&2
    exit 1
fi
ublock="$dir/uBlock-$ublock_commit"
if [ ! -f "$ublock/src/js/resources/scriptlets.js" ]; then
    rm -rf "$ublock" "$ublock.new"
    git init -q "$ublock.new"
    git -C "$ublock.new" remote add origin https://github.com/gorhill/uBlock.git
    git -C "$ublock.new" sparse-checkout set src/js
    git -C "$ublock.new" fetch -q --depth 1 --filter=blob:none origin "$ublock_commit"
    git -C "$ublock.new" -c advice.detachedHead=false checkout -q FETCH_HEAD
    mv "$ublock.new" "$ublock"
fi
resources="$dir/brave-resources-$resources_commit.json"
if [ ! -s "$resources" ]; then
    curl -fsSL --max-time 60 -o "$resources.new" "$github/brave/adblock-resources/$resources_commit/dist/resources.json"
    mv "$resources.new" "$resources"
fi
node tools/adblock-rules/scriptlets.mjs "$ublock" "$dir/ubo-scriptlets.json"
# Only uBlock Origin's and Brave's lists: they may use scriptlets that need trust.
rules --scripts "$folder/youtube.js" "$dir/ubo-scriptlets.json,$resources" "${ublock_lists[@]}"

# The same lists' scriptlets for every other site, and the hosts they block as pop-ups.
node tools/adblock-rules/sites.mjs "$folder" "$dir/ubo-scriptlets.json,$resources" \
    "$dir/easylist.txt" "$dir/czech-slovak.txt" "$dir/easyprivacy.txt" "$dir/ubo-privacy.txt" "${ublock_lists[@]}"

# What the app needs to make all of this again from fresh lists (AdBlockUpdate.swift).
update="$folder/adblock-update"
mkdir -p "$update"
cp app/Resources/adblock-update/site-rules.js app/Resources/adblock-update/lists.json "$update/"
cp "$dir/ubo-scriptlets.json" "$update/"
cp "$resources" "$update/brave-resources.json"
cp tools/adblock-rules/target/release/adblock-rules "$update/"
