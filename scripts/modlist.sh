#!/bin/sh

set -e

# Source constants
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/constants.sh"

# Process MODPACK_URL first if set (legacy support), then MODS list
# MODPACK_URL gets special handling: extracted directly into mods folder (not a subfolder)
if [ -n "$MODPACK_URL" ]; then
    format="${MODPACK_FORMAT:-$(detect_archive_format "$MODPACK_URL")}"
    if [ -z "$format" ]; then
        echo "ERROR: Unable to determine modpack format from MODPACK_URL. Set MODPACK_FORMAT to zip, tar, or tar.gz."
        exit 1
    fi
    
    slug=$(slug_from_url "$MODPACK_URL")
    archive_path="$MODPACK_STAGING_DIR/${slug}.${format}"
    
    # Check metadata to see if we've already processed this URL
    prev=$(read_metadata_entry modpack "$slug")
    prev_url=$(printf "%s" "$prev" | jq -r '.url // empty')
    prev_files=$(printf "%s" "$prev" | jq -r '.files // []')
    
    # Verify all tracked files exist
    all_files_exist=true
    if [ "$prev_url" = "$MODPACK_URL" ] && [ "$prev_files" != "[]" ] && [ -n "$prev_files" ]; then
        echo "Validating modpack files..."
        missing_count=0
        for file in $(echo "$prev_files" | jq -r '.[]'); do
            if [ ! -e "$file" ]; then
                echo "Missing file: $file"
                missing_count=$((missing_count + 1))
                all_files_exist=false
            fi
        done
        if [ $missing_count -gt 0 ]; then
            echo "Found $missing_count missing files, will re-extract modpack"
        else
            echo "All $(echo "$prev_files" | jq 'length') modpack files verified"
        fi
    else
        all_files_exist=false
    fi
    
    if [ "$prev_url" = "$MODPACK_URL" ] && [ -f "$archive_path" ] && [ "$all_files_exist" = true ]; then
        echo "Modpack is up-to-date (URL unchanged, all files exist, skipping extraction)"
    else
        echo "Installing modpack from $MODPACK_URL (format=$format)"
        
        # Download only if archive doesn't exist
        if [ ! -f "$archive_path" ]; then
            echo "Downloading modpack to $archive_path"
            download_file "$MODPACK_URL" "$archive_path"
        else
            echo "Using existing archive at $archive_path (files need re-extraction)"
        fi
        
        # Checksum
        sha=$(sha256sum "$archive_path" | awk '{print $1}')
        
        # Extract to staging
        extract_dir="$MODPACK_STAGING_DIR/${slug}_extract"
        if [ -d "$extract_dir" ]; then
            chmod -R u+rwX "$extract_dir" 2>/dev/null || true
            rm -rf "$extract_dir"
        fi
        mkdir -p "$extract_dir"
        echo "Extracting modpack to $extract_dir"
        extract_archive_to "$format" "$archive_path" "$extract_dir"
        
        # Find the mods directory (Mods or mods subdirectory, or root)
        src_dir="$extract_dir"
        if [ -d "$extract_dir/Mods" ]; then
            src_dir="$extract_dir/Mods"
        elif [ -d "$extract_dir/mods" ]; then
            src_dir="$extract_dir/mods"
        fi
        
        # Sync contents DIRECTLY into SERVER_MODS_DIR (not into a subfolder)
        echo "Syncing modpack contents from $src_dir directly to $SERVER_MODS_DIR"
        mkdir -p "$SERVER_MODS_DIR"
        
        # Capture list of files before sync
        before_files=$(mktemp)
        find "$SERVER_MODS_DIR" -type f 2>/dev/null | sort > "$before_files" || touch "$before_files"
        
        sync_to_dest "$src_dir" "$SERVER_MODS_DIR"
        
        # Capture list of files after sync and compute diff
        after_files=$(mktemp)
        find "$SERVER_MODS_DIR" -type f 2>/dev/null | sort > "$after_files"
        
        # Get new files added
        new_files=$(comm -13 "$before_files" "$after_files")
        rm -f "$before_files" "$after_files"
        
        # Convert to JSON array
        files_json=$(echo "$new_files" | jq -R -s -c 'split("\n") | map(select(length > 0))')
        
        # Cleanup old jar versions in the mods folder
        if [ -d "$SERVER_MODS_DIR" ]; then
            find "$SERVER_MODS_DIR" -maxdepth 1 -type f -name "*.jar" | while read -r j; do
                bn=$(basename "$j")
                base_mod="$(jar_base_from_filename "$bn")"
                remove_old_mod_jars "$base_mod" "$j"
            done
        fi
        
        write_metadata_entry modpack "$slug" "$MODPACK_URL" "$sha" "" "$files_json"
        echo "Modpack install complete. Tracked $(echo "$files_json" | jq 'length') files."
    fi
fi

# Process custom mods list if present
if [ -z "$MODS" ]; then
    exit 0
fi

echo "Installing custom mods from MODS env..."

MODS_NORMALIZED=$(printf "%s" "$MODS" | tr '\n' ',')
# Split on commas; trim whitespace via POSIX character class
IFS=','
set -- $MODS_NORMALIZED
unset IFS

# Process each item
for raw in "$@"; do
    # Trim whitespace
    url=$(printf "%s" "$raw" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
    # Skip empty
    if [ -z "$url" ]; then
        continue
    fi
    # Basic URL validation (optional)
    case "$url" in
        http://*|https://*) : ;; 
        *) echo "Skipping non-URL entry: $url"; continue ;;
    esac

    # Check if already installed via metadata
    slug=$(slug_from_url "$url")
    prev=$(read_metadata_entry mods "$slug")
    prev_url=$(printf "%s" "$prev" | jq -r '.url // empty')
    
    # Determine expected destination (per-slug subfolder or jar in root)
    format=$(detect_archive_format "$url")
    if [ "$format" = "jar" ]; then
        # For jars, check if file exists directly in mods dir
        jar_name=$(filename_from_url "$url")
        dest_path="$SERVER_MODS_DIR/$jar_name"
    else
        # For archives, check if subfolder exists with content
        dest_path="$SERVER_MODS_DIR/$slug"
    fi
    
    # Skip if URL matches and destination exists
    if [ "$prev_url" = "$url" ] && [ -e "$dest_path" ]; then
        if [ -d "$dest_path" ] && [ -n "$(ls -A "$dest_path" 2>/dev/null)" ]; then
            echo "Mod $slug is up-to-date (URL unchanged, files exist)"
            continue
        elif [ -f "$dest_path" ]; then
            echo "Mod $slug is up-to-date (URL unchanged, file exists)"
            continue
        fi
    fi
    
    if [ "$prev_url" = "$url" ] && [ ! -e "$dest_path" ]; then
        echo "Mod $slug URL matches but files missing, re-downloading..."
    fi

    # Install this URL into per-slug directory under mods, channel 'mods'
    download_and_install "$url" "$SERVER_MODS_DIR" mods
done

echo "Custom mods install complete."
