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

    # Read previous metadata first
    prev=$(read_metadata_entry hosting "$repo")
    prev_url=$(printf "%s" "$prev" | jq -r '.url // empty')
    prev_tag=$(printf "%s" "$prev" | jq -r '.tag // empty')

    # Query GitHub for latest tag
    echo "Resolving latest jar for $repo (prerelease=$HOSTING_INCLUDE_PRERELEASE)"
    info=$(gh_latest_jar_info "$repo" "$HOSTING_INCLUDE_PRERELEASE") || { echo "Failed to query GitHub for $repo"; continue; }
    jar_url=$(printf "%s" "$info" | sed -n '1p')
    tag=$(printf "%s" "$info" | sed -n '2p')

    if [ -z "$jar_url" ]; then
        echo "No jar asset found for $repo latest release"
        continue
    fi

    # Check if tag is unchanged and file exists—if so, skip download
    base_name=$(basename "$jar_url" | sed 's/[?].*$//')
    jar_path="$SERVER_MODS_DIR/$base_name"
    
    if [ "$prev_tag" = "$tag" ] && [ -n "$prev_tag" ] && [ -f "$jar_path" ]; then
        echo "Hosting mod $repo is up-to-date (tag=$tag, file exists, no download needed)"
        continue
    fi
    
    if [ "$prev_tag" = "$tag" ] && [ -n "$prev_tag" ]; then
        echo "Hosting mod $repo tag matches but file missing, re-downloading..."
    fi

    # Tag changed or not in metadata—download and install
    echo "Installing/Updating $repo to tag=$tag"
    
    # Download the jar file
    staging_dir="$STAGING_ROOT/hosting/$repo"
    mkdir -p "$staging_dir"
    
    echo "Downloading $base_name..."
    if ! download_file "$jar_url" "$staging_dir/$base_name"; then
        echo "[WARN] Failed to download $jar_url" >&2
        continue
    fi
    
    # Compute checksum
    sha=$(sha256sum "$staging_dir/$base_name" | awk '{print $1}')
    
    # Remove old versions of this mod if present
    jar_base=$(jar_base_from_filename "$base_name")
    if [ -n "$jar_base" ]; then
        remove_old_mod_jars "$jar_base" "$jar_path"
    fi
    
    # Install jar to mods directory
    mkdir -p "$SERVER_MODS_DIR"
    cp -f "$staging_dir/$base_name" "$jar_path"
    chmod 644 "$jar_path"
    
    # Write metadata with repo name as key, track the installed file
    files_json=$(printf '["%s"]' "$jar_path" | jq -c '.')
    write_metadata_entry hosting "$repo" "$jar_url" "$sha" "$tag" "$files_json"
    echo "Successfully installed $base_name from $repo (tag=$tag)"
    
    # Cleanup staging
    rm -rf "$staging_dir"
done

