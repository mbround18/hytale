#!/bin/sh
# constants.sh - Centralized constants and default values for Hytale server scripts
# This file should be sourced by all other scripts to ensure consistency

# =============================================================================
# Directory Structure
# =============================================================================

# Main server directory (can be overridden by environment)
SERVER_DIR="${SERVER_DIR:-/data/server}"

# Staging directory for temporary operations
STAGING_ROOT="${STAGING_ROOT:-/data/.staging}"

# Specific server subdirectories
SERVER_JAR_DIR="$SERVER_DIR/Server"
SERVER_JAR_PATH="$SERVER_JAR_DIR/HytaleServer.jar"
SERVER_CONFIG_FILE="$SERVER_JAR_DIR/config.json"
SERVER_MODS_DIR="$SERVER_JAR_DIR/mods"
SERVER_UNIVERSE_DIR="$SERVER_JAR_DIR/universe"
SERVER_ASSETS_PATH="$SERVER_DIR/Assets.zip"

# Log directory
LOG_DIR="$SERVER_DIR/logs"

# Authentication file
AUTH_FILE="$SERVER_UNIVERSE_DIR/.auth"

# =============================================================================
# Hytale Downloader Configuration
# =============================================================================

# Directory where downloader stores its credentials file
DOWNLOADER_STORE_DIR="${DOWNLOADER_STORE_DIR:-$SERVER_DIR}"
DOWNLOADER_CREDS="$DOWNLOADER_STORE_DIR/.hytale-downloader-credentials.json"

# Download path for game files
DOWNLOAD_PATH="${DOWNLOAD_PATH:-}"

# Patchline (release, preview, etc.)
PATCHLINE="${PATCHLINE:-release}"

# Skip update check flag
SKIP_UPDATE_CHECK="${SKIP_UPDATE_CHECK:-false}"

# Update on start flag
UPDATE_ON_START="${UPDATE_ON_START:-false}"

# =============================================================================
# Modpack Configuration
# =============================================================================

# Modpack staging directory
MODPACK_STAGING_DIR="$STAGING_ROOT"
MODPACK_METADATA_FILE="$SERVER_DIR/metadata.json"
MODPACK_MARKER_URL="$SERVER_MODS_DIR/.modpack.url"
MODPACK_MARKER_SHA="$SERVER_MODS_DIR/.modpack.sha256"

# Modpack URL (empty by default, set via environment)
MODPACK_URL="${MODPACK_URL:-}"

# Modpack format override
MODPACK_FORMAT="${MODPACK_FORMAT:-}"

# Always download modpack flag
ALWAYS_DOWNLOAD_MODPACK="${ALWAYS_DOWNLOAD_MODPACK:-false}"

# =============================================================================
# Hosting Mods Automation
# =============================================================================

# Enable automated hosting mods installation
HOSTING_MODS="${HOSTING_MODS:-false}"

# Comma-separated list of GitHub repos (owner/repo) to install when HOSTING_MODS=true
# Defaults to commonly used hosting/monitoring plugins
HOSTING_REPOS="${HOSTING_REPOS:-nitrado/hytale-plugin-webserver,nitrado/hytale-plugin-query,nitrado/hytale-plugin-performance-saver,apexhosting/hytale-plugin-prometheus}"

# Include prereleases when fetching latest versions (false by default)
HOSTING_INCLUDE_PRERELEASE="${HOSTING_INCLUDE_PRERELEASE:-false}"

# Optional GitHub token to increase rate limits
GITHUB_TOKEN="${GITHUB_TOKEN:-}"

# =============================================================================
# Server Configuration Defaults
# =============================================================================

# Authentication store configuration
AUTH_STORE_TYPE="${AUTH_STORE_TYPE:-Encrypted}"

# Boot command
BOOT_COMMAND="${BOOT_COMMAND:-auth login device}"

# Server network configuration
SERVER_PORT="${SERVER_PORT:-5520}"
SERVER_BIND="${SERVER_BIND:-0.0.0.0}"

# Remote console port (empty disables)
REMOTE_CONSOLE_PORT="${REMOTE_CONSOLE_PORT:-}"

# Console input FIFO path
CONSOLE_FIFO="$SERVER_DIR/console_in"

# Disable Sentry error reporting
DISABLE_SENTRY="${DISABLE_SENTRY:-false}"

# =============================================================================
# Java Configuration
# =============================================================================

# Java options
JAVA_OPTS="${JAVA_OPTS:--Xmx4G -Xms2G}"

# Garbage collection options
GC_OPTS="${GC_OPTS:-}"

# AOT cache path (auto-detected if empty)
AOT_CACHE_PATH="${AOT_CACHE_PATH:-}"

# =============================================================================
# User/Group Configuration
# =============================================================================

# User ID and Group ID for file ownership
HYTALE_UID="${HYTALE_UID:-1000}"
HYTALE_GID="${HYTALE_GID:-1000}"

# =============================================================================
# Helper Functions
# =============================================================================

# Ensure a directory exists with proper ownership
ensure_dir() {
    dir_path="$1"
    mkdir -p "$dir_path"
    chown -R "${HYTALE_UID}:${HYTALE_GID}" "$dir_path" 2>/dev/null || true
}

# Set consistent permissions on a directory
set_permissions() {
    dir_path="$1"
    chmod -R u+rwX,go+rX "$dir_path" 2>/dev/null || true
    chown -R "${HYTALE_UID}:${HYTALE_GID}" "$dir_path" 2>/dev/null || true
}

# Extract filename from URL (strip query and path)
filename_from_url() {
    url="$1"
    printf "%s" "$url" | sed -E 's/[?].*$//; s#.*/##'
}

# Derive base mod name from a jar filename, stripping version suffixes
jar_base_from_filename() {
    name="$1"
    bare=$(printf "%s" "$name" | sed -E 's/\\.jar$//')
    # If pattern ModName-VERSION, return ModName; else return bare
    base=$(printf "%s" "$bare" | sed -E 's/^(.*?)-(v?[0-9].*)$/\\1/')
    printf "%s" "$base"
}

# Remove old jar versions matching a base name, excluding an optional keep path
remove_old_mod_jars() {
    base="$1"; keep_path="${2:-}"
    # Search recursively under SERVER_MODS_DIR for matching jars
    if [ -d "$SERVER_MODS_DIR" ]; then
        find "$SERVER_MODS_DIR" -type f \( -name "${base}-*.jar" -o -name "${base}.jar" \) | while read -r p; do
            if [ -n "$keep_path" ] && [ "$p" = "$keep_path" ]; then
                continue
            fi
            echo "Removing old mod jar: $p"
            rm -f "$p"
        done
    fi
}

# Determine archive format from URL or filename
detect_archive_format() {
    url_or_path="$1"
    lower=$(printf "%s" "$url_or_path" | tr 'A-Z' 'a-z')
    case "$lower" in
        *.jar*) echo "jar" ;;
        *.tar.gz*|*.tgz*) echo "tar.gz" ;;
        *.tar*) echo "tar" ;;
        *.zip*) echo "zip" ;;
        *) echo "" ;;
    esac
}

# Build a safe slug from URL for folder/file names
slug_from_url() {
    url="$1"
    # Remove scheme and query, keep path last segment
    base=$(printf "%s" "$url" | sed -E 's#^[a-z]+://##' | sed 's/[?].*$//')
    # Replace non-safe chars with dashes
    slug=$(printf "%s" "$base" | sed 's#[/\\ ]#-#g' | sed 's#[^A-Za-z0-9._-]#-#g')
    # Collapse repeated dashes
    printf "%s" "$slug" | sed -E 's/-{2,}/-/g'
}

# Ensure shared metadata file exists as JSON object
ensure_metadata() {
    file_path="$MODPACK_METADATA_FILE"
    mkdir -p "$MODPACK_STAGING_DIR"
    if [ ! -f "$file_path" ]; then
        printf '{}' > "$file_path"
    fi
}

# Read metadata entry for channel+key
read_metadata_entry() {
    channel="$1"; key="$2"
    ensure_metadata
    jq -r --arg channel "$channel" --arg key "$key" '.[$channel][$key] // empty' "$MODPACK_METADATA_FILE" 2>/dev/null || true
}

# Write metadata entry {url, sha256, updatedAt} with optional type and files
# Optional type: "pack" or "extracted" (default inferred)
write_metadata_entry() {
    channel="$1"; key="$2"; url="$3"; sha="$4"; tag="${5:-}"; files="${6:-}"; type="${7:-}"
    ensure_metadata
    tmp="$MODPACK_METADATA_FILE.tmp"
    
    # Build the entry object based on what parameters are provided
    if [ -n "$tag" ] && [ -n "$files" ] && [ -n "$type" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --arg tag "$tag" --argjson files "$files" --arg type "$type" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, tag:$tag, files:$files, type:$type, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    elif [ -n "$tag" ] && [ -n "$files" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --arg tag "$tag" --argjson files "$files" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, tag:$tag, files:$files, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    elif [ -n "$tag" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --arg tag "$tag" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, tag:$tag, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    elif [ -n "$files" ] && [ -n "$type" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --argjson files "$files" --arg type "$type" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, files:$files, type:$type, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    elif [ -n "$files" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --argjson files "$files" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, files:$files, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    elif [ -n "$type" ]; then
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" --arg type "$type" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, type:$type, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    else
        jq --arg channel "$channel" --arg key "$key" --arg url "$url" --arg sha "$sha" \
           '(.[$channel] //= {}) as $c | .[$channel][$key] = {url:$url, sha256:$sha, updatedAt:(now|strftime("%Y-%m-%dT%H:%M:%SZ"))}' \
           "$MODPACK_METADATA_FILE" > "$tmp" && mv "$tmp" "$MODPACK_METADATA_FILE"
    fi
}

# GitHub API request helper
gh_api_request() {
    path="$1"
    if [ -n "$GITHUB_TOKEN" ]; then
        curl -fsSL -H "Accept: application/vnd.github+json" -H "Authorization: Bearer $GITHUB_TOKEN" "https://api.github.com$path"
    else
        curl -fsSL -H "Accept: application/vnd.github+json" "https://api.github.com$path"
    fi
}

# Get latest release JSON for a repo; supports prerelease selection
gh_latest_release() {
    repo="$1"; include_pre="$2"
    if [ "$include_pre" = "true" ]; then
        gh_api_request "/repos/$repo/releases" | jq '[.[] | select(.draft==false)] | sort_by(.created_at) | reverse | .[0]'
    else
        gh_api_request "/repos/$repo/releases/latest"
    fi
}

# Get latest jar asset download URL and tag for a repo
gh_latest_jar_info() {
    repo="$1"; include_pre="$2"
    rel_json=$(gh_latest_release "$repo" "$include_pre")
    jar_url=$(printf "%s" "$rel_json" | jq -r '.assets[]? | select(.name|endswith(".jar")) | .browser_download_url' | head -n1)
    tag=$(printf "%s" "$rel_json" | jq -r '.tag_name // empty')
    printf "%s\n%s" "$jar_url" "$tag"
}

# Download file to target path using curl/wget
download_file() {
    url="$1"; out="$2"
    rm -f "$out"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$out"
    else
        wget -O "$out" "$url"
    fi
}

# Extract archive to directory
extract_archive_to() {
    format="$1"; archive="$2"; dest="$3"
    mkdir -p "$dest"
    case "$format" in
        zip)
            if command -v bsdtar >/dev/null 2>&1; then
                bsdtar -xf "$archive" -C "$dest" --no-same-owner --no-same-permissions
            else
                unzip -q -o "$archive" -d "$dest"
            fi
            ;;
        tar)
            tar --no-same-owner --no-same-permissions -xf "$archive" -C "$dest"
            ;;
        tar.gz)
            tar --no-same-owner --no-same-permissions -xzf "$archive" -C "$dest"
            ;;
        *)
            echo "ERROR: Unknown archive format: $format" >&2
            return 1
            ;;
    esac
}

# Sync extracted content into destination directory
sync_to_dest() {
    src="$1"; dest="$2"
    mkdir -p "$dest"
    if command -v rsync >/dev/null 2>&1; then
        rsync -a --no-perms --no-owner --no-group "$src/" "$dest/"
    else
        cp -R "$src/." "$dest/"
    fi
    set_permissions "$dest"
}

# High-level: download + checksum + extract to staging + sync to dest
# Arguments: URL, DEST_DIR, CHANNEL (defaults to 'mods'), OPTIONAL_FORMAT override
download_and_install() {
    url="$1"; dest_dir="$2"; channel="${3:-mods}"; override_format="${4:-}"

    ensure_dir "$MODPACK_STAGING_DIR"

    slug="$(slug_from_url "$url")"
    archive_format="${override_format:-$(detect_archive_format "$url")}" 
    if [ -z "$archive_format" ]; then
        echo "ERROR: Unable to determine archive format for $url" >&2
        return 1
    fi

    # Prefer original filename for jars; otherwise use slug-based name
    if [ "$archive_format" = "jar" ]; then
        fname="$(filename_from_url "$url")"
        [ -z "$fname" ] && fname="${slug}.jar"
        archive_path="$MODPACK_STAGING_DIR/$fname"
    else
        archive_path="$MODPACK_STAGING_DIR/${slug}.${archive_format}"
    fi
    extract_dir="$MODPACK_STAGING_DIR/${slug}_extract"

    prev_entry=$(read_metadata_entry "$channel" "$slug")
    prev_url=$(printf "%s" "$prev_entry" | jq -r '.url // empty')
    prev_sha=$(printf "%s" "$prev_entry" | jq -r '.sha256 // empty')

    need_download="true"
    if [ "$prev_url" = "$url" ] && [ -f "$archive_path" ]; then
        # If archive exists and URL unchanged, we can skip re-download
        need_download="false"
    fi

    if [ "$need_download" = "true" ]; then
        echo "Downloading $url to $archive_path"
        download_file "$url" "$archive_path"
    else
        echo "Archive for $url already present; skipping download"
    fi

    if [ ! -f "$archive_path" ]; then
        echo "ERROR: Archive not found at $archive_path" >&2
        return 1
    fi

    echo "Computing checksum for $archive_path"
    sha=$(sha256sum "$archive_path" | awk '{print $1}')

    # Handle direct JAR install without extraction
    if [ "$archive_format" = "jar" ]; then
        base_name=$(basename "$archive_path")
        base_mod="$(jar_base_from_filename "$base_name")"
        final_file="$dest_dir/$base_name"
        mkdir -p "$dest_dir"
        # Remove older versions of this mod before placing new one
        remove_old_mod_jars "$base_mod" "$final_file"
        cp -f "$archive_path" "$final_file"
        set_permissions "$final_file"
        files_json=$(printf '["%s"]' "$final_file" | jq -c '.')
        write_metadata_entry "$channel" "$base_name" "$url" "$sha" "" "$files_json"
        echo "Installed jar $base_name to $dest_dir"
        return 0
    fi

    # Check if this is a pack (zip with manifest.json) - if so, install as pack
    if [ "$archive_format" = "zip" ] && is_manifest_pack "$archive_path"; then
        echo "Detected manifest.json in zip - treating as pack (will be loaded by server without extraction)"
        fname="$(filename_from_url "$url")"
        [ -z "$fname" ] && fname="${slug}.zip"
        final_pack="$dest_dir/$fname"
        
        mkdir -p "$dest_dir"
        cp -f "$archive_path" "$final_pack"
        set_permissions "$final_pack"
        
        # Track as pack in metadata with type="pack"
        files_json=$(printf '["%s"]' "$final_pack" | jq -c '.')
        write_metadata_entry "$channel" "$slug" "$url" "$sha" "" "$files_json" "pack"
        
        echo "Installed pack $fname to $dest_dir (server will load zip as pack)"
        
        # Cleanup staging
        rm -f "$archive_path"
        return 0
    fi

    # Extract (clean previous)
    if [ -d "$extract_dir" ]; then
        chmod -R u+rwX "$extract_dir" 2>/dev/null || true
        rm -rf "$extract_dir"
    fi
    mkdir -p "$extract_dir"
    echo "Extracting $archive_path to $extract_dir"
    extract_archive_to "$archive_format" "$archive_path" "$extract_dir"

    # Choose subdir if needed (Mods or mods), otherwise root
    src_dir="$extract_dir"
    if [ -d "$extract_dir/Mods" ]; then
        src_dir="$extract_dir/Mods"
    elif [ -d "$extract_dir/mods" ]; then
        src_dir="$extract_dir/mods"
    fi

    # If installing multiple mods, use per-slug subfolder under dest
    final_dest="$dest_dir/$slug"
    echo "Syncing from $src_dir to $final_dest"
    
    # Capture files before sync
    before_files=$(mktemp)
    find "$final_dest" -type f 2>/dev/null | sort > "$before_files" 2>/dev/null || touch "$before_files"
    
    sync_to_dest "$src_dir" "$final_dest"

    # Capture files after sync and compute diff
    after_files=$(mktemp)
    find "$final_dest" -type f 2>/dev/null | sort > "$after_files"
    
    # Get new files added
    new_files=$(comm -13 "$before_files" "$after_files")
    rm -f "$before_files" "$after_files"
    
    # Convert to JSON array
    files_json=$(echo "$new_files" | jq -R -s -c 'split("\n") | map(select(length > 0))')

    # Cleanup older jar versions that conflict with newly installed jars in final_dest
    if [ -d "$final_dest" ]; then
        find "$final_dest" -type f -name "*.jar" | while read -r j; do
            bn=$(basename "$j")
            base_mod="$(jar_base_from_filename "$bn")"
            remove_old_mod_jars "$base_mod" "$j"
        done
    fi

    write_metadata_entry "$channel" "$slug" "$url" "$sha" "" "$files_json"
    echo "Install complete for $url. Tracked $(echo "$files_json" | jq 'length') files."
}

# Check if a zip archive contains manifest.json (indicating it's a pack)
# Returns 0 (true) if manifest.json exists at root or under Mods/mods subdirectory
is_manifest_pack() {
    archive_path="$1"
    
    # Create temporary extraction directory
    temp_check=$(mktemp -d)
    trap "rm -rf '$temp_check'" EXIT
    
    # Extract only manifest.json if it exists
    if command -v bsdtar >/dev/null 2>&1; then
        bsdtar -xf "$archive_path" -C "$temp_check" "manifest.json" 2>/dev/null && [ -f "$temp_check/manifest.json" ] && return 0
        bsdtar -xf "$archive_path" -C "$temp_check" "Mods/manifest.json" 2>/dev/null && [ -f "$temp_check/Mods/manifest.json" ] && return 0
        bsdtar -xf "$archive_path" -C "$temp_check" "mods/manifest.json" 2>/dev/null && [ -f "$temp_check/mods/manifest.json" ] && return 0
    else
        unzip -t "$archive_path" "manifest.json" >/dev/null 2>&1 && return 0
        unzip -t "$archive_path" "Mods/manifest.json" >/dev/null 2>&1 && return 0
        unzip -t "$archive_path" "mods/manifest.json" >/dev/null 2>&1 && return 0
    fi
    
    return 1
}

# Install a pack (zip with manifest.json) directly to mods folder without extraction
# The server loads it as a pack from the zip file
install_pack() {
    url="$1"; dest_dir="$2"; channel="${3:-mods}"
    
    ensure_dir "$MODPACK_STAGING_DIR"
    
    slug="$(slug_from_url "$url")"
    fname="$(filename_from_url "$url")"
    [ -z "$fname" ] && fname="${slug}.zip"
    
    archive_path="$MODPACK_STAGING_DIR/$fname"
    final_pack="$dest_dir/$fname"
    
    prev_entry=$(read_metadata_entry "$channel" "$slug")
    prev_url=$(printf "%s" "$prev_entry" | jq -r '.url // empty')
    
    need_download="true"
    if [ "$prev_url" = "$url" ] && [ -f "$final_pack" ]; then
        need_download="false"    
    fi
    
    if [ "$need_download" = "true" ]; then
        echo "Downloading pack $url to $archive_path"
        download_file "$url" "$archive_path"
    else
        echo "Pack for $url already present; skipping download"
    fi
    
    if [ ! -f "$archive_path" ]; then
        echo "ERROR: Pack not found at $archive_path" >&2
        return 1
    fi
    
    echo "Computing checksum for $archive_path"
    sha=$(sha256sum "$archive_path" | awk '{print $1}')
    
    # Move zip to final location in mods folder
    mkdir -p "$dest_dir"
    cp -f "$archive_path" "$final_pack"
    set_permissions "$final_pack"
    
    # Track as pack in metadata with type="pack"
    files_json=$(printf '["%s"]' "$final_pack" | jq -c '.')
    write_metadata_entry "$channel" "$slug" "$url" "$sha" "" "$files_json" "pack"
    
    echo "Installed pack $fname to $dest_dir (will be loaded as zip pack by server)"
    
    # Cleanup staging
    rm -f "$archive_path"
}
