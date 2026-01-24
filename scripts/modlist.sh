#!/bin/sh

set -e

# Source constants
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/constants.sh"

# If no MODS provided, exit
if [ -z "$MODS" ]; then
    exit 0
fi

"${MODS_NORMALIZED:=$(printf "%s" "$MODS" | tr '\n' ',')}"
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

# Done
