#!/bin/sh

set -e

# Fix permissions on /data if needed (requires sudo permissions from Dockerfile)
if [ ! -w "/data" ]; then
    echo "Fixing /data permissions..."
    sudo chown -R hytale:hytale /data
    sudo chmod -R 755 /data
fi

SOURCE_PATH=""

# Resolve server directory and handle zip vs directory
SERVER_DIR="${SERVER_DIR:-/data/server}"
SERVER_JAR="$SERVER_DIR/Server/HytaleServer.jar"

download_server() {
    DLPATH="/data/game.zip"
    echo "Downloading to hardcoded path: $DLPATH"

    # Build command arguments based on environment variables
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

    # Execute the hytale-downloader with constructed arguments
    echo "Starting Hytale Downloader with arguments: $ARGS"
    /usr/local/bin/hytale-downloader $ARGS

    SOURCE_PATH="$DLPATH"
}

if [ "$UPDATE_ON_START" = "true" ]; then
    download_server
elif [ -f "$SERVER_JAR" ]; then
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

# Defaults to reduce parsing complexity
: "${AUTH_STORE_TYPE:=Encrypted}"
: "${BOOT_COMMAND:="auth login device"}"

if [ -d "$SOURCE_PATH" ]; then
    echo "SOURCE_PATH is a directory; assuming already extracted."
    SERVER_DIR="$SOURCE_PATH"
elif [ -f "$SOURCE_PATH" ]; then
    echo "Download complete: $SOURCE_PATH"
    
    # Check if already extracted to avoid re-extraction
    if [ -d "$SERVER_DIR" ] && [ -f "$SERVER_DIR/Server/HytaleServer.jar" ] && [ -f "$SERVER_DIR/Assets.zip" ]; then
        echo "Server already extracted at $SERVER_DIR; skipping extraction."
    # Test if file is a valid zip
    elif unzip -t "$SOURCE_PATH" >/dev/null 2>&1; then
        mkdir -p "$SERVER_DIR"
        echo "Extracting to $SERVER_DIR..."
        unzip -q -o "$SOURCE_PATH" -d "$SERVER_DIR"
        echo "Extraction complete!"
    else
        echo "WARNING: $SOURCE_PATH is not a valid zip archive."
        if [ -d "$SERVER_DIR" ] && [ -f "$SERVER_DIR/Server/HytaleServer.jar" ] && [ -f "$SERVER_DIR/Assets.zip" ]; then
            echo "Found existing extracted server at $SERVER_DIR; using it."
        else
            echo "ERROR: No valid extracted server found at $SERVER_DIR."
            echo "Set DOWNLOAD_PATH to the extracted directory (containing 'Server' and 'Assets.zip'),"
            echo "or set UPDATE_ON_START=true to re-download a valid zip."
            exit 1
        fi
    fi
else
    echo "Source path not found: $SOURCE_PATH"
    exit 1
fi

echo "Contents of server dir: $SERVER_DIR"
ls -lh "$SERVER_DIR" || true

# Apply config overrides from environment (post-extract, pre-launch)
CONFIG_FILE="$SERVER_DIR/Server/config.json"
if [ -f "$CONFIG_FILE" ]; then
    echo "Applying config overrides to $CONFIG_FILE"
    JQ_FILTER="."

    [ -n "$SERVER_NAME" ] && JQ_FILTER="$JQ_FILTER | .ServerName=\"$SERVER_NAME\""
    [ -n "$MOTD" ] && JQ_FILTER="$JQ_FILTER | .MOTD=\"$MOTD\""
    [ -n "$SERVER_PASSWORD" ] && JQ_FILTER="$JQ_FILTER | .Password=\"$SERVER_PASSWORD\""
    [ -n "$MAX_PLAYERS" ] && JQ_FILTER="$JQ_FILTER | .MaxPlayers=$MAX_PLAYERS"
    [ -n "$MAX_VIEW_RADIUS" ] && JQ_FILTER="$JQ_FILTER | .MaxViewRadius=$MAX_VIEW_RADIUS"
    [ -n "$DEFAULT_WORLD" ] && JQ_FILTER="$JQ_FILTER | .Defaults.World=\"$DEFAULT_WORLD\""
    [ -n "$DEFAULT_GAMEMODE" ] && JQ_FILTER="$JQ_FILTER | .Defaults.GameMode=\"$DEFAULT_GAMEMODE\""
    [ -n "$PLAYER_STORAGE_TYPE" ] && JQ_FILTER="$JQ_FILTER | .PlayerStorage.Type=\"$PLAYER_STORAGE_TYPE\""
    [ -n "$AUTH_STORE_TYPE" ] && JQ_FILTER="$JQ_FILTER | .AuthCredentialStore.Type=\"$AUTH_STORE_TYPE\""
    [ -n "$AUTH_STORE_PATH" ] && JQ_FILTER="$JQ_FILTER | .AuthCredentialStore.Path=\"$AUTH_STORE_PATH\""
    [ -n "$DISPLAY_TMP_TAGS" ] && JQ_FILTER="$JQ_FILTER | .DisplayTmpTagsInStrings=$DISPLAY_TMP_TAGS"

    if [ "$JQ_FILTER" != "." ]; then
        tmp_cfg="${CONFIG_FILE}.tmp"
        jq "$JQ_FILTER" "$CONFIG_FILE" > "$tmp_cfg" && mv "$tmp_cfg" "$CONFIG_FILE"
    fi
else
    echo "WARNING: config.json not found at $CONFIG_FILE; skipping overrides"
fi

# Validate required server files
if [ ! -f "$SERVER_DIR/Server/HytaleServer.jar" ]; then
    echo "ERROR: Missing $SERVER_DIR/Server/HytaleServer.jar"
    exit 1
fi
if [ ! -f "$SERVER_DIR/Assets.zip" ]; then
    echo "ERROR: Missing $SERVER_DIR/Assets.zip"
    exit 1
fi

# Install modpack (optional, before server start)
if [ -x "/scripts/modpack.sh" ]; then
    /scripts/modpack.sh
fi

# Change to server directory
cd "$SERVER_DIR/Server"

# Merge optional GC_OPTS into JAVA_OPTS
if [ -n "$GC_OPTS" ]; then
    JAVA_OPTS="$JAVA_OPTS $GC_OPTS"
fi

# Ensure native access flag for Netty (Java 24+ warning)
case " $JAVA_OPTS " in
    *" --enable-native-access=ALL-UNNAMED "*) : ;;
    *) JAVA_OPTS="$JAVA_OPTS --enable-native-access=ALL-UNNAMED" ;;
esac

# Build Java command with options
# Only use AOT cache if a valid file is present (or explicitly provided)
AOT_CACHE_PATH="${AOT_CACHE_PATH:-}"
if [ -z "$AOT_CACHE_PATH" ]; then
    if [ -f "./HytaleServer.aot" ]; then
        AOT_CACHE_PATH="./HytaleServer.aot"
    elif [ -f "../HytaleServer.aot" ]; then
        AOT_CACHE_PATH="../HytaleServer.aot"
    fi
fi

AOT_ARG=""
if [ -n "$AOT_CACHE_PATH" ]; then
    AOT_ARG="-XX:AOTCache=$AOT_CACHE_PATH"
else
    echo "AOT cache not found; starting without -XX:AOTCache"
fi

JAVA_CMD="java $JAVA_OPTS $AOT_ARG -jar HytaleServer.jar"

# Add assets path
JAVA_CMD="$JAVA_CMD --assets ../Assets.zip"

# Add bind address and port
JAVA_CMD="$JAVA_CMD --bind ${SERVER_BIND}:${SERVER_PORT}"

# Add disable-sentry flag if enabled
if [ "$DISABLE_SENTRY" = "true" ]; then
    JAVA_CMD="$JAVA_CMD --disable-sentry"
fi

# Optional CLI flags from environment
add_flag() {
    if [ -n "$2" ]; then
        JAVA_CMD="$JAVA_CMD $1 \"$2\""
    fi
}

add_bool() {
    if [ "$2" = "true" ]; then
        JAVA_CMD="$JAVA_CMD $1"
    fi
}

add_kv() {
    if [ -n "$2" ]; then
        JAVA_CMD="$JAVA_CMD $1 $2"
    fi
}

add_flag "--auth-mode" "$AUTH_MODE"
add_flag "--transport" "$TRANSPORT"
add_flag "--universe" "$UNIVERSE_PATH"
add_flag "--mods" "$MODS_PATH"
add_flag "--early-plugins" "$EARLY_PLUGINS_PATH"
add_flag "--prefab-cache" "$PREFAB_CACHE_PATH"
add_flag "--world-gen" "$WORLD_GEN_PATH"
add_flag "--boot-command" "$BOOT_COMMAND"
add_flag "--owner-name" "$OWNER_NAME"
add_flag "--owner-uuid" "$OWNER_UUID"
add_flag "--identity-token" "$IDENTITY_TOKEN"
add_flag "--session-token" "$SESSION_TOKEN"
add_flag "--backup-dir" "$BACKUP_DIR"

add_kv "--backup-frequency" "$BACKUP_FREQUENCY"
add_kv "--backup-max-count" "$BACKUP_MAX_COUNT"
add_kv "--client-pid" "$CLIENT_PID"
add_kv "--force-network-flush" "$FORCE_NETWORK_FLUSH"
add_kv "--log" "$LOG_LEVEL"

add_bool "--backup" "$BACKUP"
add_bool "--allow-op" "$ALLOW_OP"
add_bool "--accept-early-plugins" "$ACCEPT_EARLY_PLUGINS"
add_bool "--disable-asset-compare" "$DISABLE_ASSET_COMPARE"
add_bool "--disable-cpb-build" "$DISABLE_CPB_BUILD"
add_bool "--disable-file-watcher" "$DISABLE_FILE_WATCHER"
add_bool "--event-debug" "$EVENT_DEBUG"
add_bool "--shutdown-after-validate" "$SHUTDOWN_AFTER_VALIDATE"
add_bool "--singleplayer" "$SINGLEPLAYER"
add_bool "--bare" "$BARE"

if [ -n "$VALIDATE_PREFABS" ]; then
    if [ "$VALIDATE_PREFABS" = "true" ]; then
        JAVA_CMD="$JAVA_CMD --validate-prefabs"
    else
        JAVA_CMD="$JAVA_CMD --validate-prefabs \"$VALIDATE_PREFABS\""
    fi
fi

add_bool "--validate-assets" "$VALIDATE_ASSETS"
add_bool "--validate-world-gen" "$VALIDATE_WORLD_GEN"

echo "Starting Hytale Server..."
echo "Command: $JAVA_CMD"
echo ""

start_server() {
    # Set up a FIFO and remote socket to multiplex inputs to the server
    FIFO_PATH="$SERVER_DIR/console_in"
    if [ ! -p "$FIFO_PATH" ]; then
        mkfifo "$FIFO_PATH"
    fi
    # Open FIFO for read/write to avoid blocking writers when no reader yet
    exec 3<> "$FIFO_PATH"

    # Prepare logs with daily rotation (symlink server.log -> server-YYYYMMDD.log)
    LOG_DIR="/data/logs"
    mkdir -p "$LOG_DIR"
    LOG_FILE="$LOG_DIR/server-$(date +%Y%m%d).log"
    ln -sf "$LOG_FILE" "$LOG_DIR/server.log"
    if [ ! -f "$LOG_FILE" ]; then
        touch "$LOG_FILE"
    fi

    # Forward interactive stdin to FIFO
    socat -u - OPEN:"$FIFO_PATH",append &

    # Optional: remote TCP console socket to write commands into FIFO
    if [ -n "$REMOTE_CONSOLE_PORT" ]; then
        echo "Remote console listening on TCP port $REMOTE_CONSOLE_PORT"
        socat -u TCP-LISTEN:"$REMOTE_CONSOLE_PORT",fork,reuseaddr OPEN:"$FIFO_PATH",append &
    fi

    # Run server under a pseudo-TTY so it accepts console input
    RUN_SCRIPT="/tmp/run-server.sh"
    cat > "$RUN_SCRIPT" <<EOF
#!/bin/sh
exec $JAVA_CMD
EOF
    chmod +x "$RUN_SCRIPT"
    sh -c "socat -u OPEN:'$FIFO_PATH',rdonly EXEC:'$RUN_SCRIPT',pty,stderr,setsid,sigint,sane | stdbuf -oL tee -a '$LOG_FILE'" &
    SERVER_PID=$!

    # Graceful shutdown on stop/interrupt
    trap 'echo "/stop" > "$FIFO_PATH"; wait "$SERVER_PID"' INT TERM
    wait "$SERVER_PID"
}

# Check if server authentication exists
AUTH_FILE="/data/server/Server/universe/.auth"
DOWNLOADER_CREDS="/data/.hytale-downloader-credentials.json"

if [ ! -f "$AUTH_FILE" ]; then
    echo "=================================================================="
    echo "  FIRST TIME SETUP: Server needs authentication"
    
    # Check if downloader credentials exist (they might be compatible)
    if [ -f "$DOWNLOADER_CREDS" ]; then
        echo "  Found downloader credentials at: $DOWNLOADER_CREDS"
        echo "  Server may reuse these credentials automatically"
    fi
    
    echo ""
    echo "=================================================================="
    echo ""
    start_server
else
    echo "=================================================================="
    echo "  Server already authenticated"
    echo "=================================================================="
    start_server
fi