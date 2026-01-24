#!/bin/sh

set -e

# Source constants
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/constants.sh"

# If disabled, exit
if [ "$HOSTING_MODS" != "true" ]; then
    exit 0
fi

# Normalize list: allow commas or newlines
HOSTING_NORMALIZED=$(printf "%s" "$HOSTING_REPOS" | tr '\n' ',')
IFS=','
set -- $HOSTING_NORMALIZED
unset IFS

for raw in "$@"; do
    repo=$(printf "%s" "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
    [ -z "$repo" ] && continue
    case "$repo" in
        */*) : ;; 
        *) echo "Skipping invalid repo identifier: $repo"; continue ;;
    esac

    echo "Resolving latest jar for $repo (prerelease=$HOSTING_INCLUDE_PRERELEASE)"
    info=$(gh_latest_jar_info "$repo" "$HOSTING_INCLUDE_PRERELEASE") || { echo "Failed to query GitHub for $repo"; continue; }
    jar_url=$(printf "%s" "$info" | sed -n '1p')
    tag=$(printf "%s" "$info" | sed -n '2p')

    if [ -z "$jar_url" ]; then
        echo "No jar asset found for $repo latest release"
        continue
    fi

    # Compute slug and expected archive path to read sha after download
    slug=$(slug_from_url "$jar_url")
    archive_format="jar"
    archive_path="$MODPACK_STAGING_DIR/${slug}.${archive_format}"

    # Read previous metadata
    prev=$(read_metadata_entry hosting "$repo")
    prev_url=$(printf "%s" "$prev" | jq -r '.url // empty')
    prev_tag=$(printf "%s" "$prev" | jq -r '.tag // empty')

    if [ "$prev_url" = "$jar_url" ] && [ -n "$prev_tag" ] && [ "$prev_tag" = "$tag" ] && [ -f "$archive_path" ]; then
        echo "Hosting mod $repo is up-to-date (tag=$tag)"
    else
        echo "Installing/Updating $repo to tag=$tag"
        download_and_install "$jar_url" "$SERVER_MODS_DIR" hosting jar
        # Compute sha from downloaded archive
        if [ -f "$archive_path" ]; then
            sha=$(sha256sum "$archive_path" | awk '{print $1}')
        else
            # Fallback: compute from jar in mods folder
            base_name=$(basename "$archive_path")
            if [ -f "$SERVER_MODS_DIR/$base_name" ]; then
                sha=$(sha256sum "$SERVER_MODS_DIR/$base_name" | awk '{print $1}')
            else
                sha=""
            fi
        fi
        write_metadata_entry hosting "$repo" "$jar_url" "$sha" "$tag"
    fi
done

