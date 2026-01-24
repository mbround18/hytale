#!/bin/sh

set -e

# Keep extracted files writable regardless of archive permissions
umask 022

if [ -z "$MODPACK_URL" ]; then
    exit 0
fi

STAGING_DIR="/data/.staging"
METADATA_FILE="$STAGING_DIR/metadata.json"
SERVER_DIR="${SERVER_DIR:-/data/server}"
MODS_DIR="$SERVER_DIR/Server/mods"

mkdir -p "$STAGING_DIR" "$MODS_DIR"

url_lower=$(printf "%s" "$MODPACK_URL" | tr 'A-Z' 'a-z')
format=""

case "$url_lower" in
    *.tar.gz*|*.tgz*)
        format="tar.gz"
        ;;
    *.tar*)
        format="tar"
        ;;
    *.zip*)
        format="zip"
        ;;
esac

if [ -z "$format" ] && [ -n "$MODPACK_FORMAT" ]; then
    case "$MODPACK_FORMAT" in
        tar|tar.gz|zip)
            format="$MODPACK_FORMAT"
            ;;
        tgz)
            format="tar.gz"
            ;;
        *)
            echo "ERROR: Unsupported MODPACK_FORMAT: $MODPACK_FORMAT"
            exit 1
            ;;
    esac
fi

if [ -z "$format" ]; then
    echo "ERROR: Unable to determine modpack format from MODPACK_URL. Set MODPACK_FORMAT to zip, tar, or tar.gz."
    exit 1
fi

ARCHIVE_PATH="$STAGING_DIR/modpack.$format"

prev_url=""
if [ -f "$METADATA_FILE" ]; then
    prev_url=$(jq -r '.url // empty' "$METADATA_FILE" 2>/dev/null || true)
fi

need_download="true"
if [ "$ALWAYS_DOWNLOAD_MODPACK" = "true" ]; then
    need_download="true"
elif [ "$prev_url" = "$MODPACK_URL" ] && [ -f "$ARCHIVE_PATH" ]; then
    need_download="false"
fi

if [ "$need_download" = "true" ]; then
    echo "Downloading modpack from $MODPACK_URL to $ARCHIVE_PATH"
    rm -f "$ARCHIVE_PATH"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$MODPACK_URL" -o "$ARCHIVE_PATH"
    else
        wget -O "$ARCHIVE_PATH" "$MODPACK_URL"
    fi
else
    echo "Modpack URL unchanged; skipping download."
fi

if [ ! -f "$ARCHIVE_PATH" ]; then
    echo "ERROR: Modpack archive not found at $ARCHIVE_PATH"
    exit 1
fi

echo "Computing modpack checksum (this may take a minute)..."
sha256=$(sha256sum "$ARCHIVE_PATH" | awk '{print $1}')

MARKER_URL="$MODS_DIR/.modpack.url"
MARKER_SHA="$MODS_DIR/.modpack.sha256"

if [ "$ALWAYS_DOWNLOAD_MODPACK" != "true" ] && [ -f "$MARKER_URL" ] && [ -f "$MARKER_SHA" ]; then
    prev_modpack_url=$(cat "$MARKER_URL" 2>/dev/null || true)
    prev_modpack_sha=$(cat "$MARKER_SHA" 2>/dev/null || true)
    if [ "$prev_modpack_url" = "$MODPACK_URL" ] && [ "$prev_modpack_sha" = "$sha256" ]; then
        echo "Modpack already extracted; skipping extraction."
        jq -n \
            --arg url "$MODPACK_URL" \
            --arg sha256 "$sha256" \
            '{url:$url, sha256:$sha256, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' > "$METADATA_FILE"
        exit 0
    fi
fi

jq -n \
    --arg url "$MODPACK_URL" \
    --arg sha256 "$sha256" \
    '{url:$url, sha256:$sha256, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' > "$METADATA_FILE"

EXTRACT_DIR="$STAGING_DIR/modpack_extract"
if [ -d "$EXTRACT_DIR" ]; then
    chmod -R u+rwX "$EXTRACT_DIR" 2>/dev/null || true
    rm -rf "$EXTRACT_DIR"
fi
mkdir -p "$EXTRACT_DIR"

echo "Extracting modpack to $EXTRACT_DIR"
case "$format" in
    zip)
        if command -v bsdtar >/dev/null 2>&1; then
            bsdtar -xf "$ARCHIVE_PATH" -C "$EXTRACT_DIR" --no-same-owner --no-same-permissions
        else
            unzip -q -o "$ARCHIVE_PATH" -d "$EXTRACT_DIR"
        fi
        ;;
    tar)
        tar --no-same-owner --no-same-permissions -xf "$ARCHIVE_PATH" -C "$EXTRACT_DIR"
        ;;
    tar.gz)
        tar --no-same-owner --no-same-permissions -xzf "$ARCHIVE_PATH" -C "$EXTRACT_DIR"
        ;;
esac

# Ensure extracted files have consistent ownership and permissions
chmod -R u+rwX,go+rX "$EXTRACT_DIR"
chown -R 1000:1000 "$EXTRACT_DIR" 2>/dev/null || true

SRC_DIR="$EXTRACT_DIR"
if [ -d "$EXTRACT_DIR/Mods" ]; then
    SRC_DIR="$EXTRACT_DIR/Mods"
elif [ -d "$EXTRACT_DIR/mods" ]; then
    SRC_DIR="$EXTRACT_DIR/mods"
fi

echo "Syncing modpack contents from $SRC_DIR to $MODS_DIR"
mkdir -p "$MODS_DIR"
if command -v rsync >/dev/null 2>&1; then
    rsync -a --no-perms --no-owner --no-group "$SRC_DIR/" "$MODS_DIR/"
else
    cp -R "$SRC_DIR/." "$MODS_DIR/"
fi

# Ensure synced files have consistent ownership and permissions
chmod -R u+rwX,go+rX "$MODS_DIR"
chown -R 1000:1000 "$MODS_DIR" 2>/dev/null || true

printf "%s" "$MODPACK_URL" > "$MARKER_URL"
printf "%s" "$sha256" > "$MARKER_SHA"

echo "Modpack install complete."