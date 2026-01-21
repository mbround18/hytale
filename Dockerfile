FROM alpine:latest AS downloader

# Install wget and unzip
RUN apk add --no-cache wget unzip

# Download and extract hytale-downloader
WORKDIR /tmp
RUN wget https://downloader.hytale.com/hytale-downloader.zip && \
  unzip hytale-downloader.zip && \
  chmod +x hytale-downloader-linux-amd64

# Final stage - Java 25 runtime image
FROM eclipse-temurin:25-jre

# Install unzip for extraction and socat for remote console
RUN apt-get update && apt-get install -y unzip socat sudo jq && rm -rf /var/lib/apt/lists/*

# Create hytale user and group with UID/GID 1000
# Remove existing user/group with these IDs if they exist
RUN (getent group 1000 && groupdel $(getent group 1000 | cut -d: -f1) || true) && \
  (getent passwd 1000 && userdel -r $(getent passwd 1000 | cut -d: -f1) || true) && \
  groupadd -g 1000 hytale && \
  useradd -u 1000 -g hytale -m -s /bin/bash hytale

# Configure sudoers to allow hytale user to chmod /data recursively without password
RUN echo "hytale ALL=(ALL) NOPASSWD: /bin/chmod -R * /data, /bin/chown -R hytale\\:hytale /data" > /etc/sudoers.d/hytale && \
  chmod 0440 /etc/sudoers.d/hytale

# Copy the binary from downloader stage
COPY --from=downloader /tmp/hytale-downloader-linux-amd64 /usr/local/bin/hytale-downloader

# Copy entrypoint script
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# Create data directory for downloads and credentials with proper ownership
RUN mkdir -p /data && chown -R hytale:hytale /data

# Set working directory
WORKDIR /data

# Default environment variables for downloader
ENV DOWNLOAD_PATH="/data/game.zip"
ENV PATCHLINE="release"
ENV SKIP_UPDATE_CHECK="false"
ENV SKIP_DOWNLOAD="false"

# Authentication / boot defaults
ENV BOOT_COMMAND="auth login device"

# Remote console (TCP) port. Empty disables listener.
ENV REMOTE_CONSOLE_PORT=""

# Server environment variables
ENV SERVER_PORT="5520"
ENV SERVER_BIND="0.0.0.0"
ENV DISABLE_SENTRY="false"
ENV JAVA_OPTS="-Xmx4G -Xms2G"
ENV SERVER_DIR="/data/server"

# Switch to non-root user
USER hytale

# Use entrypoint script
ENTRYPOINT ["/entrypoint.sh"]
