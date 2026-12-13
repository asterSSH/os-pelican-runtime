# Open Shen on Pelican

[`egg-open-shen.json`](egg-open-shen.json) runs Open Shen all-in-one on an x86-64 Linux Wings node.
The published Pelican image wraps the upstream `bin` image and stores SQLite data in the server's
volume. No node-side build, Compose, Postgres, or NATS is needed.

## Install

1. Import `egg-open-shen.json` in **Admin > Eggs**. The JSON currently lists only local images.
   In the egg's Docker image settings, add `ghcr.io/asterssh/os-pelican-runtime:alpha` without
   a leading `~`. The package is public, so Wings can pull it without GHCR credentials.
2. Create a server with the egg and select the GHCR image. Set the HTTP port (normally `8080`) as
   the **primary allocation**. Assign a second allocation for the gate (normally `22102`) and set
   `GATE_PORT` to that number. Use distinct ports from `1024` to `65535` on the same node IP. Allow
   the HTTP port on TCP and the gate port on UDP through the firewall and any NAT. Do not publish
   the loopback admin listener on `22400`.
3. Set `PUBLIC_IP` to the IPv4 address players can reach, not the container IP or a hostname.
   Generate a unique `OPEN_SHEN_ADMIN_TOKEN` with `openssl rand -hex 32` and set it in the server's
   startup variables. This token grants full admin access. A hidden Pelican variable is not a secret
   from anyone who can read the server process environment.
4. Leave `RESOURCE_PACK_VERSION` at `7.2.0` to download the newest resource pack build for game version
   7.2.0 on first start. For an existing or custom pack, set it to `manual` and upload the unpacked folder
   via SFTP so that `pack/pack.toml` exists. Managed downloads never replace the manual pack.
5. Start the server and wait for `game serving tunnels at` in the console. The first start writes
   `open-shen.toml` from the image's example if no config exists. The image overrides the ports, advertised address,
   pack and database paths, and admin settings through environment variables.

## Update

The [publish workflow](.github/workflows/publish.yml) checks upstream `bin:latest` every two hours,
on pushes that change wrapper files, and on manual runs. New builds use the example config from the
same upstream revision. CI publishes a `build-...` snapshot and points `:alpha` at it; it does not
restart running servers. Restart in Pelican to pick up the published image. No egg reimport is
needed, and existing `open-shen.toml` is preserved, so review new settings when upgrading.

Each start checks the [Autopatch manifest](https://autopatch.openshen.net/manifest/resources). A game
version such as `7.2.0` resolves to the newest build for that version, including `7.2.0+<build>` rebuilds.
`latest` uses the manifest's overall latest build, which may be for a different game version. An exact
build such as `7.2.0+202612132252` is used as-is. Downloaded ZIPs are cached under `pack/.autopatch/`
and reused when the resolved version is already cached. If the manifest check fails, a game version uses
the most recently downloaded cached build for that version; the server fails to start only when none is
cached. `latest` has no cache fallback, so pin an exact cached build if Autopatch is unreachable.

Before upgrading, stop the server and back up `data/`. To roll back, add the GHCR snapshot image
from an earlier successful workflow run's summary to the egg, select it on the server, and pin the
matching pack version. An older server may need the pre-upgrade SQLite backup if the newer release
migrated the databases.

## Local Build

To use the local image instead of GHCR, run `bash refresh-pelican-image.sh` on each Wings node
using the same Docker daemon as Wings, then select **Open Shen Alpha (local)**. The `~` tells Wings
not to pull the image. The script defaults to upstream `latest`; pass an exact upstream tag such
as `0.1.3` to build that release. Rerun the script and restart the server to update a local image.

## Create The First Account

Automatic account creation is disabled. On the Wings node, run the CLI inside the running server
container (set `container` to the server's full UUID). The CLI inherits the token from the
container's environment. The password is prompted without echo and passed only on stdin:

```bash
container='your-server-uuid'
read -rsp 'Admin password: ' password
printf '\n'
printf '%s\n' "$password" | docker exec -i "$container" open-shen-cli account create admin --permissions '*'
unset password
docker exec "$container" open-shen-cli server list
```

In the patched 7.2 client's `config.toml`, use the server's public IP or DNS name as `address`,
the primary HTTP allocation as `port`, and `https = false` for a direct connection. The client
gets the separate UDP gate address from the server.

Stop the server before backing up `data/`, which contains the two SQLite databases. The Panel's
Stop button sends `SIGTERM`; Wings versions with a short signal-stop timeout can force-kill a busy
instance before Open Shen finishes saving. Wait for shutdown before copying the databases.
