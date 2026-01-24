#!/bin/sh

set -e

# Source constants
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/constants.sh"

# Process MODPACK_URL first if set (legacy support), then MODS list
urls=""

# Add modpack if present
if [ -n "$MODPACK_URL" ]; then
    format="${MODPACK_FORMAT:-$(detect_archive_format "$MODPACK_URL")}"
    if [ -z "$format" ]; then
        echo "ERROR: Unable to determine modpack format from MODPACK_URL. Set MODPACK_FORMAT to zip, tar, or tar.gz."
        exit 1
    fi
    echo "Installing modpack from $MODPACK_URL (format=$format)"
    download_and_install "$MODPACK_URL" "$SERVER_MODS_DIR" modpack "$format"
    echo "Modpack install complete."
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

    # Install this URL into per-slug directory under mods, channel 'mods'
    download_and_install "$url" "$SERVER_MODS_DIR" mods
done

echo "Custom mods install complete."
