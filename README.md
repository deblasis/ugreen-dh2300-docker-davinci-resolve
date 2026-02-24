# DaVinci Resolve 20 — Network Project Database on UGREEN DH2300 NAS

Run a PostgreSQL 13 database server on a UGREEN DH2300 NAS via Docker, enabling shared/network projects in DaVinci Resolve 20.

## The Problem

The UGREEN DH2300 NAS presents two challenges for running Docker containers:

1. **Docker is not available in the UGOS App Center** on the DH2300 model. Unlike other UGREEN NAS devices, there is no Docker option to install.

2. **`apt install` is broken** out of the box. UGOS ships with a large number of `-dev` packages that have version mismatches against their runtime counterparts. Any `apt install` (including Docker's official install script) fails with:

   ```
   E: Unmet dependencies. Try 'apt --fix-broken install' with no packages
   ```

   And `apt --fix-broken install` itself fails:

   ```
   E: Error, pkgProblemResolver::Resolve generated breaks, this may be caused by held packages.
   E: Unable to correct dependencies
   ```

   The broken packages are all development headers (`libglib2.0-dev`, `libc6-dev`, `libicu-dev`, etc.) that were likely installed during UGOS firmware build and then the runtime libraries got updated but the dev packages didn't.

3. **UGOS already runs PostgreSQL 15** on ports 5432-5434 (bound to `127.0.0.1`), but **DaVinci Resolve 20 requires PostgreSQL 13** and has no port configuration option — it always connects on port 5432.

## The Solution

### Install Docker from static binaries

Since `apt` is broken, we bypass it entirely and install Docker from official static binaries. See [`scripts/install-docker.sh`](scripts/install-docker.sh).

This script:
- Downloads Docker CE and Docker Compose static binaries for `aarch64`
- Installs them to `/usr/bin/` and `/usr/local/lib/docker/cli-plugins/`
- Creates `systemd` unit files for `docker` and `containerd`
- Enables and starts the services

```bash
# SSH into your NAS
ssh <your-user>@<your-nas-ip>

# Download and run the install script
curl -fsSL https://raw.githubusercontent.com/deblasis/ugreen-dh2300-docker-davinci-resolve/main/scripts/install-docker.sh -o install-docker.sh
sudo bash install-docker.sh
```

### Run PostgreSQL 13 alongside the system PostgreSQL

The trick is binding the Docker container to the NAS's **LAN IP only**, while the system PostgreSQL stays on `127.0.0.1`. Both use port 5432, but on different interfaces — no conflict.

```
<NAS_LAN_IP>:5432   →  Docker container (Resolve DB, LAN accessible)
127.0.0.1:5432      →  UGOS system DB (localhost only, untouched)
127.0.0.1:5433      →  UGOS Photo app (localhost only)
127.0.0.1:5434      →  UGOS Video manager (localhost only)
```

## Setup

### 1. Install Docker

```bash
ssh <your-user>@<your-nas-ip>
sudo bash install-docker.sh
sudo usermod -aG docker <your-user>
```

### 2. Create the data directory

```bash
sudo mkdir -p /volume1/docker/resolve-db
sudo chown 999:999 /volume1/docker/resolve-db
```

### 3. Configure credentials

```bash
cp .env.example .env
# Edit .env with your desired PostgreSQL credentials
```

### 4. Start the container

Edit `docker-compose.yml` and replace `10.0.0.100` with your NAS's actual LAN IP, then:

```bash
sudo docker compose up -d
```

### 5. Verify

```bash
# Check container is running
sudo docker ps

# Check port binding (should show your LAN IP, not 127.0.0.1)
ss -tlnp | grep 5432

# From another machine on the LAN
nc -z <your-nas-ip> 5432 && echo "OK" || echo "UNREACHABLE"
```

## Connecting DaVinci Resolve

1. Open DaVinci Resolve 20
2. Go to **Project Manager** (house icon, bottom right)
3. Click the **Network** icon (top bar)
4. Click **Add Project Library** > select **PostgreSQL**
5. Enter your NAS IP and the credentials from your `.env` file
6. Click **Connect**

Resolve will create its required databases automatically on first connection.

> **Note:** DaVinci Resolve does not expose a port field — it always connects on port 5432.
> This is why we bind the container to port 5432 on the LAN interface rather than using
> an alternate port.

## NAS Environment Reference

For anyone troubleshooting a similar setup, here's what the DH2300 looks like:

| Property | Value |
|----------|-------|
| SoC | Rockchip RK3576 |
| Architecture | ARM64 (aarch64) |
| OS | UGOS (Debian 12 bookworm based) |
| RAM | 3.8 GB |
| Kernel | 6.1.x |
| System PostgreSQL | 15.x (ports 5432-5434, localhost only) |

## Backup

```bash
sudo docker exec resolve-db pg_dumpall -U postgres > resolve-db-backup-$(date +%Y%m%d).sql
```

## Troubleshooting

### Port not reachable from LAN

Check the container is running and bound to your LAN IP:
```bash
sudo docker ps
ss -tlnp | grep 5432
```
You should see two entries: one for your LAN IP (Docker) and one for `127.0.0.1` (system).

### Docker not starting after NAS reboot

The systemd services should auto-start. If not:
```bash
sudo systemctl start containerd docker
sudo docker compose up -d
```

### Wrong PostgreSQL version errors

DaVinci Resolve 20 requires PostgreSQL 13. Verify:
```bash
sudo docker inspect resolve-db --format='{{.Config.Image}}'
# Should show: postgres:13
```

### UGOS update resets Docker

Since Docker was installed from static binaries (not via the App Center), a UGOS firmware update may overwrite the binaries. Re-run the install script after updating:
```bash
sudo bash install-docker.sh
```
The container data on `/volume1/docker/resolve-db` will be preserved.

## License

MIT
