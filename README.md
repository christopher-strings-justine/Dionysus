# Dionysus (Jellyfin)

Dockerized Jellyfin media server with dual-mode installation support:
- **Standalone mode** (`install.sh`): runs Jellyfin on an isolated `dionysus_net` bridge network.
- **Parent integration mode** (`install-parent.sh`): attaches Jellyfin to an external `homelab_net` network via `compose.parent.yml` and generates a `.manifest` for a parent homelab orchestrator.

## Requirements

- Linux (`bash`, `zsh`, or `fish` shell supported; installers invoke `#!/usr/bin/env bash`)
- Docker Engine with Docker Compose v2+ (`docker compose`)

## Standalone Usage

Run the interactive installer:

```bash
./install.sh
```

Or run non-interactively with explicit options:

```bash
./install.sh \
  --non-interactive \
  --media-dir "/mnt/media" \
  --port 8096 \
  --tz "UTC" \
  --puid 1000 \
  --pgid 1000
```

Pass `--skip-up` to write `.env` and create directories without starting the container.

### Manage Standalone Stack

```bash
docker compose up -d
docker compose logs -f
docker compose down
```

## Parent Integration Usage

Run the parent installer (prompts only for media directory and port when interactive):

```bash
./install-parent.sh \
  --non-interactive \
  --media-dir "/mnt/media" \
  --port 8096 \
  --bind-ip 127.0.0.1 \
  --tz "UTC" \
  --puid 1000 \
  --pgid 1000 \
  --out-manifest "./.manifest"
```

Start the combined Compose stack (requires external `homelab_net` network):

```bash
docker compose -f docker-compose.yml -f compose.parent.yml up -d
```

## Testing

```bash
./tests/test_install.sh
```
