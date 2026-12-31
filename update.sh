#!/usr/bin/env bash
# Updates WoW addons listed by CurseForge Project ID in addon-list.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# One run at a time (timer vs. manual), or concurrent installed.json writes get lost.
exec 9> "$DIR/.lock"
flock 9

if [[ ! -f "$DIR/config" ]]; then
    echo "Missing config file. Copy config.example to config and edit it." >&2
    exit 1
fi
source "$DIR/config"

API_KEY="$(tr -d '\n' < "$DIR/api-key")"
ADDONS_FILE="$DIR/addon-list"
if [[ ! -f "$ADDONS_FILE" ]]; then
    echo "Missing addon-list file. Copy addon-list.example to addon-list and edit it." >&2
    exit 1
fi
STATE_FILE="$DIR/installed.json"  # {"<project id>": {"file": "<file id>", "dirs": ["<AddOns folder>", ...]}}
case "${FLAVOR:-retail}" in
    retail)  GAME_VERSION_TYPE_ID=517 ;;
    forever) GAME_VERSION_TYPE_ID=88568 ;;
    classic) GAME_VERSION_TYPE_ID=67408 ;;
    tbc)     GAME_VERSION_TYPE_ID=73246 ;;
    wrath)   GAME_VERSION_TYPE_ID=73713 ;;
    wrath-titan) GAME_VERSION_TYPE_ID=81212 ;;
    cata)    GAME_VERSION_TYPE_ID=77522 ;;
    mop)     GAME_VERSION_TYPE_ID=79434 ;;
    *) echo "Unknown FLAVOR '$FLAVOR' in config (use retail, forever, classic, tbc, wrath, wrath-titan, cata or mop)" >&2; exit 1 ;;
esac
API="https://api.curseforge.com/v1"

if [[ ! -d "$ADDONS_DIR" ]]; then
    echo "ADDONS_DIR does not exist: $ADDONS_DIR (check config)" >&2
    exit 1
fi

[[ -f "$STATE_FILE" ]] || echo '{}' > "$STATE_FILE"

# Apply a jq filter to the state file in place. Reads stdin so callers can use --args.
update_state() {
    jq "$@" < "$STATE_FILE" > "$STATE_FILE.tmp"
    mv "$STATE_FILE.tmp" "$STATE_FILE"
}

# Delete the folders recorded for an addon, except ones another tracked addon also ships.
remove_dirs() {
    local id="$1" d
    while IFS= read -r d; do
        [[ -z "$d" ]] && continue
        jq -e --arg id "$id" --arg d "$d" \
            'any(to_entries[] | select(.key != $id) | .value.dirs // [] | .[]; . == $d)' "$STATE_FILE" > /dev/null && continue
        rm -rf -- "${ADDONS_DIR:?}/$d"
    done < <(jq -r --arg id "$id" '.[$id].dirs // [] | .[]' "$STATE_FILE")
}

# Replace (not overlay) the addon folders a zip contains, so files removed
# upstream don't linger and corrupt the addon. With a project id, also records
# which folders belong to it and drops folders an older version had.
install_zip() {
    local zip="$1" id="${2:-}" top tops
    unzip -tq "$zip" > /dev/null || { echo "corrupt zip: $zip" >&2; return 1; }
    mapfile -t tops < <(unzip -Z1 "$zip" | cut -d/ -f1 | sort -u | grep -vxE '\.{0,2}')
    if [[ -n "$id" ]]; then remove_dirs "$id"; fi
    for top in "${tops[@]}"; do
        rm -rf -- "${ADDONS_DIR:?}/$top"
    done
    unzip -oq "$zip" -d "$ADDONS_DIR"
    if [[ -n "$id" ]]; then
        update_state --arg id "$id" '.[$id].dirs = $ARGS.positional' --args "${tops[@]}"
    fi
}

record_version() {
    update_state --arg id "$1" --arg fid "$2" '.[$id].file = $fid'
}

# Auto-detect addons already installed (e.g. dropped in by hand) that aren't
# tracked yet, by reading the Project ID CurseForge stamps into their .toc.
# Zips dropped next to the script are scanned too, so they get tracked.
declare -A known_ids
while IFS= read -r line; do
    line="${line%%#*}"
    id="$(echo "$line" | xargs)"
    [[ -n "$id" ]] && known_ids["$id"]=1
done < "$ADDONS_FILE"

# Uninstall tracked addons no longer in addon-list. Must run before the
# auto-detect below, which would otherwise re-add them from their .toc.
# ponytail: only folders installed by this script are known; addons installed before
# folder tracking existed aren't removable until updated once.
if (( ${#known_ids[@]} )); then  # empty list is more likely a mistake than "delete everything"
    for id in $(jq -r 'to_entries[] | select(.value.dirs) | .key' "$STATE_FILE"); do
        [[ -n "${known_ids[$id]:-}" ]] && continue
        echo "[$(jq -r --arg id "$id" '.[$id].dirs | join(", ")' "$STATE_FILE")] removed"
        remove_dirs "$id"
        update_state --arg id "$id" 'del(.[$id])'
    done
fi

shopt -s nullglob
declare -A seen_new_ids
for pid in $( {
    grep -ihm1 "curse-project-id" "$ADDONS_DIR"/*/*.toc /dev/null || true
    for zip in "$DIR"/*.zip; do
        unzip -p "$zip" '*.toc' 2>/dev/null | grep -im1 "curse-project-id" || true
    done
} | grep -oE "[0-9]+" ); do
    [[ -n "${known_ids[$pid]:-}" || -n "${seen_new_ids[$pid]:-}" ]] && continue
    seen_new_ids["$pid"]=1
    new_name=$(curl -s -H "x-api-key: $API_KEY" "$API/mods/$pid" | jq -r '.data.name')
    echo "$pid # $new_name" >> "$ADDONS_FILE"
done

while IFS= read -r line; do
    line="${line%%#*}"
    id="$(echo "$line" | xargs)"
    [[ -z "$id" ]] && continue

    mod_info=$(curl -s -H "x-api-key: $API_KEY" "$API/mods/$id")
    mod_name=$(echo "$mod_info" | jq -r '.data.name')
    mod_url=$(echo "$mod_info" | jq -r '.data.links.websiteUrl')
    file=$(curl -s -H "x-api-key: $API_KEY" \
        "$API/mods/$id/files?gameVersionTypeId=$GAME_VERSION_TYPE_ID&pageSize=50" \
        | jq '.data | sort_by(.fileDate) | reverse | ([.[] | select(.releaseType == 1)][0] // .[0])')  # newest release; alpha/beta only if no release in last 50

    [[ "$file" == "null" || -z "$file" ]] && continue  # no file for this flavor

    file_id=$(echo "$file" | jq -r '.id')
    known_id=$(jq -r --arg id "$id" '.[$id].file // ""' "$STATE_FILE")
    [[ "$file_id" == "$known_id" ]] && continue  # up to date

    download_url=$(echo "$file" | jq -r '.downloadUrl')
    file_name=$(echo "$file" | jq -r '.fileName')

    if [[ "$download_url" == "null" || -z "$download_url" ]]; then
        # ponytail: matches the exact CurseForge fileName; renamed downloads (e.g. "foo (1).zip") are missed
        local_zip="$DIR/$file_name"
        [[ ! -f "$local_zip" && -n "${DOWNLOADS_DIR:-}" ]] && local_zip="$DOWNLOADS_DIR/$file_name"
        if [[ -f "$local_zip" ]]; then
            install_zip "$local_zip" "$id"
            rm -f "$local_zip"
            record_version "$id" "$file_id"
            echo "[$mod_name] updated"
        else
            echo "[$mod_name] manual download: $mod_url/download/$file_id"
        fi
        continue
    fi

    tmp_zip="$(mktemp --suffix=.zip)"
    curl -sf -L -o "$tmp_zip" "$download_url"
    install_zip "$tmp_zip" "$id"
    rm -f "$tmp_zip"
    record_version "$id" "$file_id"
    echo "[$mod_name] updated"
done < "$ADDONS_FILE"

# Drop a zip here for addons that can't be fetched via the API (e.g. distribution disabled).
shopt -s nullglob
for zip in "$DIR"/*.zip; do
    pid=$(unzip -p "$zip" '*.toc' 2>/dev/null | grep -im1 "curse-project-id" | grep -oE "[0-9]+" || true)
    install_zip "$zip" "$pid"  # no project id in toc = untracked, never auto-deleted
    rm -f "$zip"
    echo "[$(basename "$zip" .zip)] updated"
done
