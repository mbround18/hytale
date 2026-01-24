#!/bin/sh

set -e

# Source constants
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/constants.sh"

SOURCE_PATH=""

# Download the server zip using hytale-downloader
download_server() {
    DLPATH="/data/game.zip"
    echo "Downloading to hardcoded path: $DLPATH"

    # Ensure credentials directory exists and change to it
    # The downloader stores credentials relative to its working directory
    mkdir -p "$DOWNLOADER_STORE_DIR"
    ORIGINAL_DIR="$(pwd)"
    cd "$DOWNLOADER_STORE_DIR"

    ARGS="-download-path $DLPATH"

    # Add patchline if specified and not default
    if [ -n "$PATCHLINE" ] && [ "$PATCHLINE" != "release" ]; then
        ARGS="$ARGS -patchline $PATCHLINE"
    fi

    # Add skip-update-check flag if enabled
    if [ "$SKIP_UPDATE_CHECK" = "true" ]; then
        ARGS="$ARGS -skip-update-check"
    fi

    # Add print-version flag if specified
    if [ "$PRINT_VERSION" = "true" ]; then
        ARGS="$ARGS -print-version"
    fi

    # Add check-update flag if specified
    if [ "$CHECK_UPDATE" = "true" ]; then
        ARGS="$ARGS -check-update"
    fi

    echo "Starting Hytale Downloader with arguments: $ARGS"
    /usr/local/bin/hytale-downloader $ARGS

    # Return to original directory
    cd "$ORIGINAL_DIR"

    SOURCE_PATH="$DLPATH"
}

# Extract a zip archive into the target directory
extract_zip() {
    ZIP_PATH="$1"
    DEST_PATH="$2"

    mkdir -p "$DEST_PATH"
    echo "Extracting to $DEST_PATH..."
    unzip -q -o "$ZIP_PATH" -d "$DEST_PATH"
    echo "Extraction complete!"
}

# Stage an update and sync into SERVER_DIR, preserving existing universe and json configs
# Two-pass rsync: first updates all files except universe/json, then adds universe/json if missing
apply_staged_update() {
    EXTRACTED_PATH="$1"

    mkdir -p "$SERVER_DIR"
    mkdir -p "$STAGING_ROOT"

    STAGING_DIR="$(mktemp -d "$STAGING_ROOT/update-XXXXXX")"
    echo "Staging update in $STAGING_DIR"

    rsync -a --delete "$EXTRACTED_PATH/" "$STAGING_DIR/"

    echo "Applying staged update to $SERVER_DIR (overwriting app files)"
    rsync -a --delete \
        --exclude "Server/universe/" \
        --exclude "Server/universe/**" \
        --exclude "Server/*.json" \
        --exclude ".staging/" \
        --exclude ".staging/**" \
        "$STAGING_DIR/" "$SERVER_DIR/"

    echo "Syncing universe folder and configs (only if missing)"
    rsync -a --ignore-existing \
        --include "Server/universe/" \
        --include "Server/universe/**" \
        --include "Server/*.json" \
        --exclude "*" \
        "$STAGING_DIR/" "$SERVER_DIR/"

    rm -rf "$STAGING_DIR"
}

main() {
    EXISTS="false"
    if [ -f "$SERVER_JAR_PATH" ]; then
        EXISTS="true"
    fi

    # Determine source path
    if [ "$UPDATE_ON_START" = "true" ]; then
        download_server
    elif [ "$EXISTS" = "true" ]; then
        echo "Found existing server at $SERVER_DIR; skipping download."
        SOURCE_PATH="$SERVER_DIR"
    elif [ -n "$DOWNLOAD_PATH" ]; then
        if [ ! -f "$DOWNLOAD_PATH" ] && [ ! -d "$DOWNLOAD_PATH" ]; then
            echo "WARNING: DOWNLOAD_PATH not found; downloading instead."
            download_server
        else
            echo "Using existing source: $DOWNLOAD_PATH"
            SOURCE_PATH="$DOWNLOAD_PATH"
        fi
    else
        download_server
    fi

    if [ -z "$SOURCE_PATH" ]; then
        echo "ERROR: No source path determined for server install."
        exit 1
    fi

    ACTION="install"
    if [ "$EXISTS" = "true" ] && [ "$UPDATE_ON_START" = "true" ]; then
        ACTION="update"
    elif [ "$EXISTS" = "true" ]; then
        ACTION="reuse"
    fi

    if [ "$ACTION" = "reuse" ]; then
        echo "Reusing existing server at $SERVER_DIR"
        return 0
    fi

    if [ "$ACTION" = "install" ]; then
        mkdir -p "$SERVER_DIR"
        if [ -d "$SOURCE_PATH" ]; then
            echo "SOURCE_PATH is a directory; assuming already extracted."
            if [ "$SOURCE_PATH" != "$SERVER_DIR" ]; then
                rsync -a --delete "$SOURCE_PATH/" "$SERVER_DIR/"
            fi
        elif [ -f "$SOURCE_PATH" ]; then
            echo "Download complete: $SOURCE_PATH"
            extract_zip "$SOURCE_PATH" "$SERVER_DIR"
        else
            echo "Source path not found: $SOURCE_PATH"
            exit 1
        fi
        return 0
    fi

    # Update path (ACTION == update)
    if [ -d "$SOURCE_PATH" ]; then
        echo "Staging update from directory: $SOURCE_PATH"
        apply_staged_update "$SOURCE_PATH"
    elif [ -f "$SOURCE_PATH" ]; then
        echo "Download complete: $SOURCE_PATH"
        if ! unzip -t "$SOURCE_PATH" >/dev/null 2>&1; then
            echo "ERROR: $SOURCE_PATH is not a valid zip archive."
            exit 1
        fi
        mkdir -p "$STAGING_ROOT"
        TMP_EXTRACT="$(mktemp -d "$STAGING_ROOT/unzip-XXXXXX")"
        extract_zip "$SOURCE_PATH" "$TMP_EXTRACT"
        apply_staged_update "$TMP_EXTRACT"
        rm -rf "$TMP_EXTRACT"
    else
        echo "Source path not found: $SOURCE_PATH"
        exit 1
    fi
}

main "$@"
