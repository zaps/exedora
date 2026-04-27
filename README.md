# exedora

`exedora` is a Fedora-based analogue of [`exeuntu`](https://github.com/boldsoftware/exeuntu) for `exe.dev` VMs.

It keeps the same high-level contract as the upstream Ubuntu image:

- `systemd` boots as PID 1 through `/usr/local/bin/init`
- the login user is `exedev` and is advertised with `exe.dev/login-user`
- Shelley socket activation stays on `127.0.0.1:9999`
- `/exe.dev/setup` still runs once on first boot
- nginx still provides a default page on port `8000`

The base image is pinned to `fedora:43`. As of 2026-04-27, Docker Hub lists `43` as the current stable Fedora tag and `latest`.

## Build

```sh
docker build -t exedora .
```

## Use on exe.dev

Push the built image to a registry, then create a VM with it:

```sh
ssh exe.dev new --image ghcr.io/your-org/exedora:latest
```

## Notes

- This is a Fedora translation of the current `exeuntu` definition, not a byte-for-byte port.
- Package names and a few service toggles differ because Fedora and Ubuntu structure their base images differently.
- I preserved the upstream agent/runtime helpers so the image should behave similarly once exe.dev injects its usual `/exe.dev` files.
