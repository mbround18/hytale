# Server Hosting Guide

This guide walks through all available configuration options and common hosting patterns so you can tailor the server to your needs.

## Quick Start

- Build: `docker compose build`
- Run: `docker compose up`

On first boot, the server will emit a device login URL/code. Complete the login to authenticate.

## Core Layout

- Downloaded archive: /data/game.zip
- Extracted server: /data/server
- Logs: /data/logs
- Credentials: /data/server/.hytale-downloader-credentials.json
- Staging: /data/.staging

## Core Runtime Options

These control the download/extract behavior.

| Option          | Default      | Description                                                 |
| --------------- | ------------ | ----------------------------------------------------------- |
| DOWNLOAD_PATH   | (none)       | Local zip file or extracted directory to use as the source. |
| UPDATE_ON_START | false        | Force a re-download even if an existing server is present.  |
| SERVER_DIR      | /data/server | Where the server is extracted and launched from.            |

## Server Networking

| Option      | Default | Description   |
| ----------- | ------- | ------------- |
| SERVER_BIND | 0.0.0.0 | Bind address. |
| SERVER_PORT | 5520    | Server port.  |

## JVM Settings

| Option    | Default       | Description                          |
| --------- | ------------- | ------------------------------------ |
| JAVA_OPTS | -Xmx4G -Xms2G | JVM options.                         |
| GC_OPTS   | (none)        | Extra GC flags (e.g., -XX:+UseG1GC). |

## Config File Overrides (config.json)

These map to /data/server/Server/config.json and are applied after extract, before launch.

| Option              | Default   | Description                              |
| ------------------- | --------- | ---------------------------------------- |
| SERVER_NAME         | (none)    | ServerName in config.json.               |
| MOTD                | (none)    | MOTD in config.json.                     |
| SERVER_PASSWORD     | (none)    | Password in config.json.                 |
| MAX_PLAYERS         | (none)    | MaxPlayers in config.json.               |
| MAX_VIEW_RADIUS     | (none)    | MaxViewRadius in config.json.            |
| DEFAULT_WORLD       | (none)    | Defaults.World in config.json.           |
| DEFAULT_GAMEMODE    | (none)    | Defaults.GameMode in config.json.        |
| PLAYER_STORAGE_TYPE | (none)    | PlayerStorage.Type in config.json.       |
| AUTH_STORE_TYPE     | Encrypted | AuthCredentialStore.Type in config.json. |
| AUTH_STORE_PATH     | (none)    | AuthCredentialStore.Path in config.json. |
| DISPLAY_TMP_TAGS    | (none)    | DisplayTmpTagsInStrings in config.json.  |

## Server CLI Flags

These map directly to the Hytale server CLI flags and are appended at launch.

| Option                  | Default           | Description                                              |
| ----------------------- | ----------------- | -------------------------------------------------------- |
| BOOT_COMMAND            | auth login device | Runs on boot.                                            |
| AUTH_MODE               | (none)            | Maps to `--auth-mode`.                                   |
| TRANSPORT               | (none)            | Maps to `--transport`.                                   |
| UNIVERSE_PATH           | (none)            | Maps to `--universe`.                                    |
| MODS_PATH               | (none)            | Maps to `--mods`.                                        |
| EARLY_PLUGINS_PATH      | (none)            | Maps to `--early-plugins`.                               |
| PREFAB_CACHE_PATH       | (none)            | Maps to `--prefab-cache`.                                |
| WORLD_GEN_PATH          | (none)            | Maps to `--world-gen`.                                   |
| OWNER_NAME              | (none)            | Maps to `--owner-name`.                                  |
| OWNER_UUID              | (none)            | Maps to `--owner-uuid`.                                  |
| IDENTITY_TOKEN          | (none)            | Maps to `--identity-token`.                              |
| SESSION_TOKEN           | (none)            | Maps to `--session-token`.                               |
| BACKUP_DIR              | (none)            | Maps to `--backup-dir`.                                  |
| BACKUP_FREQUENCY        | (none)            | Maps to `--backup-frequency`.                            |
| BACKUP_MAX_COUNT        | (none)            | Maps to `--backup-max-count`.                            |
| CLIENT_PID              | (none)            | Maps to `--client-pid`.                                  |
| FORCE_NETWORK_FLUSH     | (none)            | Maps to `--force-network-flush`.                         |
| LOG_LEVEL               | (none)            | Maps to `--log`.                                         |
| BACKUP                  | false             | Maps to `--backup`.                                      |
| ALLOW_OP                | false             | Maps to `--allow-op`.                                    |
| ACCEPT_EARLY_PLUGINS    | false             | Maps to `--accept-early-plugins`.                        |
| DISABLE_ASSET_COMPARE   | false             | Maps to `--disable-asset-compare`.                       |
| DISABLE_CPB_BUILD       | false             | Maps to `--disable-cpb-build`.                           |
| DISABLE_FILE_WATCHER    | false             | Maps to `--disable-file-watcher`.                        |
| EVENT_DEBUG             | false             | Maps to `--event-debug`.                                 |
| SHUTDOWN_AFTER_VALIDATE | false             | Maps to `--shutdown-after-validate`.                     |
| SINGLEPLAYER            | false             | Maps to `--singleplayer`.                                |
| BARE                    | false             | Maps to `--bare`.                                        |
| VALIDATE_PREFABS        | (none)            | `true` for `--validate-prefabs`, or a validation option. |
| VALIDATE_ASSETS         | false             | Maps to `--validate-assets`.                             |
| VALIDATE_WORLD_GEN      | false             | Maps to `--validate-world-gen`.                          |

## Remote Console

Enable a TCP console for sending commands into the server:

| Option              | Default | Description                        |
| ------------------- | ------- | ---------------------------------- |
| REMOTE_CONSOLE_PORT | (none)  | TCP port to enable remote console. |

This opens a TCP listener inside the container and forwards any text sent to it into the server console.

## Hosting Mods Automation

Enable automatic installation of recommended hosting/monitoring plugins from their latest GitHub releases. On restart, updates are applied if a newer release is available.

| Option                     | Default | Description                                                                |
| -------------------------- | ------- | -------------------------------------------------------------------------- |
| HOSTING_MODS               | true    | When true, installs the recommended hosting mods automatically.            |
| HOSTING_REPOS              | preset  | Comma/newline list of `owner/repo` GitHub repos to install.                |
| HOSTING_INCLUDE_PRERELEASE | false   | When true, allows prerelease versions to be considered the latest.         |
| GITHUB_TOKEN               | (none)  | Optional; increases GitHub API rate limit for private/self-hosted runners. |

Default `HOSTING_REPOS`:

- `nitrado/hytale-plugin-webserver`
- `nitrado/hytale-plugin-query`
- `nitrado/hytale-plugin-performance-saver`
- `apexhosting/hytale-plugin-prometheus`

Each repo’s latest release is queried; the first `.jar` asset is downloaded and placed into `/data/server/Server/mods`. Metadata is stored at `/data/.staging/metadata.json` under the `hosting` channel to avoid redundant downloads and to track the last installed tag.

## Custom Mods List

Set `MODS` to a comma or newline-separated list of URLs (supports `.zip`, `.tar`, `.tar.gz`, `.jar`). On restart, mods are downloaded/extracted and installed into `/data/server/Server/mods/<slug>` (jars go directly into the mods folder). State is tracked in `/data/.staging/metadata.json` under the `mods` channel.

## Recommended Mods

The following mods are commonly used for hosting and monitoring and are listed as recommended plugins in the official Hytale Server Manual. Download the releases from their repositories and place them under `/data/server/Server/mods` (or mount them into the container).

- Web server API: [nitrado/hytale-plugin-webserver](https://github.com/nitrado/hytale-plugin-webserver)
- Server query protocol: [nitrado/hytale-plugin-query](https://github.com/nitrado/hytale-plugin-query)
- Performance saver: [nitrado/hytale-plugin-performance-saver](https://github.com/nitrado/hytale-plugin-performance-saver)
- Prometheus metrics exporter: [apexhosting/hytale-plugin-prometheus](https://github.com/apexhosting/hytale-plugin-prometheus)

Source: [Hytale Server Manual – Recommended Plugins](https://support.hytale.com/hc/en-us/articles/45326769420827-Hytale-Server-Manual#running-a-hytale-server)

## Authentication Flow

- Default boot command triggers `/auth login device`.
- The server will print a URL and device code.
- Complete the login in a browser.

## Common Recipes

### 1) Use a pre-downloaded archive

- Set `DOWNLOAD_PATH=/data/game.zip`

### 2) Use a pre-extracted server folder

- Set `DOWNLOAD_PATH=/data/server`

### 3) Force a fresh download

- Set `UPDATE_ON_START=true`

### 4) Set a custom server name and MOTD

- `SERVER_NAME=My Server`
- `MOTD=Welcome to Hytale`

### 5) Configure backups

- `BACKUP=true`
- `BACKUP_DIR=/data/backups`
- `BACKUP_FREQUENCY=30`
- `BACKUP_MAX_COUNT=5`

## Data Persistence

Mount ./data to /data to persist downloads, logs, and credentials.

## Troubleshooting

- If auth loops, delete /data/.hytale-downloader-credentials.json and restart.
- If permissions fail, ensure ./data is writable by your user.
