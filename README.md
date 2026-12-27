# os-pelican-runtime

Runs [Open Shen](https://github.com/KingRainbow44/Open-Shen) on a Pelican panel.

1. Import `egg-open-shen.json`.
2. Create a server with two allocations: the primary one for HTTP (TCP), another for the gate (UDP).
3. Set the public IP, the gate port and the admin token, then start it.

The resource pack downloads on start. Settings go in `open-shen.toml`, created on the first start.

## Patched build

`patched/build.sh` builds upstream `main` with your open Open Shen and resources pull requests merged in.

```sh
patched/build.sh
podman push ghcr.io/asterssh/os-pelican-runtime:patched
```

Upload `patched/build/pack.zip` to the server's root folder, set the resource pack version to `manual`
and pick the `Patched` image. Run it again when a pull request changes.
