# Dionysus (Jellyfin)

## What This Repo Is

`Dionysus` is a self-hosted **Jellyfin** media server packaged with two installation modes:
1. **Standalone mode (`./install.sh`)**: Runs Jellyfin independently on an isolated `dionysus_net` Docker bridge network (automatically installing Docker/Compose and starting the daemon if needed).
2. **Parent integration mode (`./install-parent.sh`)**: Invoked by [`my-home-server`](https://github.com/christopher-strings-justine/my-home-server) to attach Jellyfin to the shared `homelab_net` network and register its mount path & settings redirect in Homepage.

Works on Linux from **`bash`, `zsh`, or `fish`** (`#!/usr/bin/env bash`).

---

## How to Install

### Option A: Standalone (Only Jellyfin)

```sh
git clone https://github.com/christopher-strings-justine/Dionysus.git
cd Dionysus
./install.sh
```

Or non-interactively:

```sh
./install.sh --non-interactive --media-dir "/mnt/media"
```

### Option B: With `my-home-server` (Parent Control Center)

Run `./install.sh` inside `my-home-server` — it clones `Dionysus` and calls `./install-parent.sh` automatically.

---

## What to Enter at Each Prompt

Ports (`8096`), `TZ`, `PUID`, and `PGID` are detected/defaulted automatically (override anytime with `--port`, `--tz`, `--puid`, `--pgid`).

| Prompt | Default | What to Enter |
|---|---|---|
| `Media mount disk path [default: ./media]` | `./media` | Enter your mounted Movies/TV drive path (e.g. `/mnt/mydrive`). Inside Jellyfin **Add Media Library**, select **`/media`**. |
| `Directory '...' does not exist. Create it? [Y/n]` | `Y` | Press `Enter` (`Y`) to create it, or `n` if you mistyped an existing mount path. |

---

## Manage & Verify

```sh
docker compose logs -f jellyfin
docker compose down
./tests/test_install.sh
```

---

## Advanced Configuration (`advanced.conf`)

On first run, `advanced.conf.example` is copied to `advanced.conf` (git-ignored). Uncomment settings in `advanced.conf` to override `PORT` (`8096`), `BIND_IP`, `TZ_VAL`, `PUID`, `PGID`, or `MEDIA_DIR`, then re-run `./install.sh` or `./install-parent.sh`. See [advanced.conf.example](./advanced.conf.example) for details.
