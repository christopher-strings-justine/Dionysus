# Dionysus (Jellyfin)

## What This Repo Is

`Dionysus` is a self-hosted **Jellyfin** media server packaged with two installation modes:
1. **Standalone mode (`./install.sh`)**: Runs Jellyfin completely independently on its own isolated `dionysus_net` Docker bridge network and asks you for every setting individually.
2. **Parent integration mode (`./install-parent.sh`)**: Invoked automatically by [`my-home-server`](https://github.com/christopher-strings-justine/my-home-server) (or manually) to wire Jellyfin minimally onto the shared `homelab_net` network and emit a `.manifest` for the control-center dashboard.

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
./install.sh --non-interactive --media-dir "/mnt/media" --port 8096 --tz "UTC" --puid 1000 --pgid 1000
```

### Option B: With `my-home-server` (Parent Control Center)

Clone `my-home-server` and run `./install.sh` there — it will automatically clone `Dionysus` and run `./install-parent.sh`. To run parent integration manually:

```sh
./install-parent.sh --media-dir "/mnt/media" --port 8096 --bind-ip 127.0.0.1
docker compose -f docker-compose.yml -f compose.parent.yml up -d
```

---

## What to Enter at Each Prompt

### Standalone Installer (`./install.sh`)

| Prompt | Default | What to Enter |
|---|---|---|
| `Media mount disk path` | `./media` | Path to your mounted media drive/folder (e.g. `/mnt/drives/movies`). Mounted read-only into `/media`. |
| `Directory '...' does not exist. Create it?` | `Y` | `Y` to create a new local folder, or `n` if you mistyped an existing disk mount path. |
| `Jellyfin host port` | `8096` | Press `Enter` for `8096`, or enter another free port. |
| `Timezone (TZ)` | System TZ | Press `Enter` to keep detected timezone, or enter an IANA zone (e.g. `Asia/Kolkata`). |
| `PUID` | Current UID | Press `Enter` to match your user's file permissions. |
| `PGID` | Current GID | Press `Enter` to match your group's file permissions. |

### Parent Installer (`./install-parent.sh`)

When called by `my-home-server`, `TZ`, `PUID`, and `PGID` are inherited automatically, so it asks only for:

| Prompt | Default | What to Enter |
|---|---|---|
| `Media mount disk path` | `./media` | Path to your mounted media drive (also monitored on Homepage's storage health widget). |
| `Jellyfin host port` | `8096` | Press `Enter` for `8096` (or pick a free port). |

---

## Manage & Verify

```sh
docker compose logs -f jellyfin
docker compose down
./tests/test_install.sh
```
