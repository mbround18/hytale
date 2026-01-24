FROM alpine:latest AS downloader

# Install wget and unzip
RUN apk add --no-cache wget unzip

# Download and extract hytale-downloader
WORKDIR /tmp

ADD https://downloader.hytale.com/hytale-downloader.zip /tmp/hytale-downloader.zip

RUN unzip /tmp/hytale-downloader.zip -d /tmp && \
  chmod +x /tmp/hytale-downloader-linux-amd64 && \
  rm -rf /tmp/hytale-downloader.zip

# Final stage - Java 25 runtime image
FROM eclipse-temurin:25-jre

# Install unzip for extraction and socat for remote console
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
  --mount=type=cache,target=/var/lib/apt,sharing=locked \
  apt-get update && apt-get install -y unzip socat sudo jq dbus curl wget ca-certificates rsync && rm -rf /var/lib/apt/lists/*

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

# Create data directory for downloads and credentials with proper ownership
RUN mkdir -p /data && chown -R hytale:hytale /data

# Ensure machine-id exists for encrypted credential storage
RUN rm -f /etc/machine-id && \
  dbus-uuidgen --ensure && \
  if ! [ -s /etc/machine-id ]; then dbus-uuidgen > /etc/machine-id; fi && \
  mkdir -p /var/lib/dbus && \
  ln -sf /etc/machine-id /var/lib/dbus/machine-id

# Set working directory
WORKDIR /data

# Default environment variables for downloader
ENV DOWNLOAD_PATH=""
ENV PATCHLINE="release"
ENV SKIP_UPDATE_CHECK="false"
ENV UPDATE_ON_START="false"

# Authentication / boot defaults
ENV BOOT_COMMAND="auth login device"

# Remote console (TCP) port. Empty disables listener.
ENV REMOTE_CONSOLE_PORT=""

# Server environment variables
ENV SERVER_PORT="5520"
ENV SERVER_BIND="0.0.0.0"
ENV DISABLE_SENTRY="false"
ENV JAVA_OPTS="-Xmx4G -Xms2G"
ENV GC_OPTS=""
ENV SERVER_DIR="/data/server"

# Copy scripts (last, as they change most frequently)
COPY --chmod=755 scripts/entrypoint.sh /scripts/entrypoint.sh
COPY --chmod=755 scripts/modpack.sh /scripts/modpack.sh
COPY --chmod=755 scripts/installer.sh /scripts/installer.sh

# Switch to non-root user
USER hytale

# Use entrypoint script
ENTRYPOINT ["/scripts/entrypoint.sh"]
