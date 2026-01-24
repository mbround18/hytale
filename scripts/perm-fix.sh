#!/bin/sh

set -e

echo "Fixing permissions on /data and staging..."

# Ensure /data and staging are owned by hytale and have expected perms
sudo chown -R hytale:hytale /data || true
sudo chmod -R 755 /data || true

# Staging may be outside SERVER_DIR; ensure it matches permissions too
if [ -d "/data/.staging" ]; then
    sudo chown -R hytale:hytale /data/.staging || true
fi
