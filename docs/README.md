# Hytale Server Docker

Run the Hytale dedicated server with a fully automated download, extract, config, and launch flow.

## Quick Start

1. Build the image

   ```sh
       docker compose build
   ```

2. Start the server

   ```sh
       docker compose up
   ```

On first boot, the server will print a device URL and code. Open the URL, authenticate, and the server will continue.

## What This Container Does

- Downloads the latest server build (unless you opt to skip the download)
- Extracts to /data/server
- Applies config overrides from environment variables
- Launches the server with optional CLI flags
- Persists data in the ./data directory

## Configuration

All configuration lives in docker-compose.yml. For the full list of options and examples, see [guides/server-hosting.md](guides/server-hosting.md).

| Option              | Default           | Description                                                |
| ------------------- | ----------------- | ---------------------------------------------------------- |
| DOWNLOAD_PATH       | /data/game.zip    | Source path when SKIP_DOWNLOAD=true (zip or extracted dir) |
| SKIP_DOWNLOAD       | false             | Skip download and use existing files                       |
| SERVER_DIR          | /data/server      | Extraction and runtime directory                           |
| SERVER_BIND         | 0.0.0.0           | Bind address                                               |
| SERVER_PORT         | 5520              | Server port                                                |
| JAVA_OPTS           | -Xmx4G -Xms2G     | JVM options                                                |
| BOOT_COMMAND        | auth login device | Command executed on boot                                   |
| AUTH_STORE_TYPE     | Encrypted         | Auth credential store type                                 |
| REMOTE_CONSOLE_PORT | (empty)           | Enable TCP console when set                                |

## Data and Logs

- ./data is mounted to /data
- Logs are written to /data/logs
- The downloaded archive is /data/game.zip

## Troubleshooting

Authentication loop

- Delete the credentials file and restart:
  ./data/.hytale-downloader-credentials.json

Permission issues

- Ensure ./data is writable by your user

## Requirements

- Docker 20.10+
- Docker Compose V2
- A valid Hytale account

## License

This image wraps the official Hytale downloader and server binaries. Refer to the official Hytale licensing terms.

## Roadmap

- Helm chart: [github.com/mbround18/helm-charts](https://github.com/mbround18/helm-charts)
