# Changelog

## [2.1.5] - 2026-12-21

### VPN
- On a host whose kernel credits the packets WireGuard encrypts to the user whose traffic they carry, as reported with rootful Podman on Fedora, the kill switch refused qBittorrent's traffic through WireGuard in the kernel: the rule that keeps qBittorrent's user from reaching the VPN server outside the tunnel matched those packets too, so qBittorrent's connections and name lookups failed while root's worked. WireGuard now marks the packets it encrypts, with fwmark `0x5174`, and the kill switch lets marked packets reach the server ahead of that rule. qBittorrent runs with no capabilities, so it cannot mark a packet itself.

### Tests
- The end-to-end tests check that qBittorrent's user reaches the test target through the tunnel, as root does, with WireGuard and with OpenVPN. CI's kernel does not credit WireGuard's packets to that user, so there the check passes without the fix as well.

### Documentation
- The kill switch page explains the WireGuard mark.

## [2.1.4] - 2026-11-29

### qBittorrent
- A container stopped before qBittorrent finished saving left lock files in its profile, which could keep it from starting again until they were removed by hand. They are removed at start, before qBittorrent runs, and the log names them. Docker's default stop timeout of 10 s can be shorter than qBittorrent needs to save; give the container `--stop-timeout 150`, or `stop_grace_period: 150s` in Compose.

### Publishing
- Every Publish run re-enables the workflow, so GitHub's 60-day inactivity rule cannot switch off the daily release check and the weekly rebuild.

### Documentation
- The README and the wiki carry the qBittorrent logo, and the wiki has qBittorrent's favicons.
- The README lists the tests and the CVE scan every image passes, and rootless Docker and Podman support.

### Tests
- A `restart_after_hard_stop` scenario stops the container with no grace while qBittorrent's settings lock files exist, and checks that it starts again with them removed.

## [2.1.3] - 2026-11-26

### VPN
- OpenVPN connects in a rootless container on a kernel with OpenVPN's data channel offload: Linux 6.16 and later, or the `ovpn-dco` module. The kernel adds offload peers only for a process privileged in the host's user namespace, so in a user namespace OpenVPN set up the offload and then failed to add the server, which a server reports as `AUTH_FAILED`. In a user namespace the image now runs OpenVPN with `--disable-dco`, and the tun device carries the tunnel.

### Security
- Every package in the image is upgraded to the newest in the Alpine branch as it is built, those the Alpine base image ships included. Only the packages the image adds were current before, so the weekly rebuild missed fixes to the base image's own, such as zlib, busybox and OpenSSL's libraries, until Docker refreshed `alpine:3.24`; 2.1.2 shipped zlib 1.3.2-r1 with CVE-2026-4738, fixed in 1.4-r0.
- A CVE scan, `tests/run.sh cve`: Trivy lists every known vulnerability and secret in the image and fails on any vulnerability that has a fix, or any secret. CI runs it on amd64 and arm64, and Publish runs it before it pushes an image.

### Tests
- Rootless tests: `tests/run.sh rootless` runs the image under rootless Podman as an ordinary user, with OpenVPN, WireGuard in the kernel and `wireguard-go` in turn. Each must connect through the tunnel, use a tun device owned outside the container's user namespace, recover in place after its VPN process is killed or `wg0` is deleted, and stop cleanly. CI runs it on amd64 and arm64, and so does Publish before it pushes an image, so a change that breaks rootless Docker or Podman, as 2.0 did, fails before release. Release 2.1.1 fails it.

## [2.1.2] - 2026-11-26

### VPN
- The container starts under rootless Docker, rootless Podman and a daemon with `userns-remap`. There `/dev/net/tun` belongs to a host user the container does not map, and start-up stopped when it could not give the device to the vpn group; the device is now used as it is when the vpn user can open it, and start-up stops with the host command that fixes it when it cannot. Checked with OpenVPN, WireGuard in the kernel and `wireguard-go` under rootless Podman.
- WireGuard through `wireguard-go` recovers when `wireguard-go` is killed. The killed process left its control socket behind, so its replacement was configured through the kernel, which refuses a userspace interface, and `wg0` stayed up with no peer until `VPN_RECOVERY_TIMEOUT` stopped the container, or for good with `VPN_RECOVERY_TIMEOUT=0`. The old socket is removed first, and an interface left without its peer is created again at the next check.

### Logs
- A start-up failure is logged once. The exit handler logged the command that ended start-up a second time, as `command failed with status 1 at line 1`.
- `wireguard-go` no longer prints its boxed banner about the kernel module at every start, which said the kernel had WireGuard even on hosts without it.
- A killed OpenVPN or `wireguard-go` no longer adds a shell job notice, such as `line 14: 256 Killed env -i ...`, to the log; the supervisor's own line reports the exit.

### Documentation
- Rootless Docker and Podman: what differs there, and why `PUID=0` and `PGID=0` are your own user.

### Tests
- The end-to-end tests fail on any line bash itself writes to the container's log, after OpenVPN is killed and after each stop, and a new `start_failure` scenario checks that a start-up failure is logged once with exit status 1.
- A new `wireguard_userspace` scenario runs WireGuard through `wireguard-go`, kills it, and checks that traffic flows again through its replacement and that the container then stops cleanly.
- The kill switch check that deletes `wg0` pauses the supervisor while it probes. The supervisor recreates `wg0` within milliseconds of its next check, so a probe that started just after one occasionally reached the target through the new tunnel and failed the check; the packet capture showed nothing left outside the tunnel. A control shows the paused probe reaches the target while `wg0` exists.

## [2.1.1] - 2026-11-26

### Documentation
- A wiki at https://markusmcnugen.github.io/docker-qBittorrentvpn/, built from `wiki/` with Hugo: a getting-started tutorial, how-to guides, explanations, and a reference of every environment variable, command, file, log message, build argument and test, with output from real runs. The pages in `docs/` now point to it.

### Logs
- Start-up no longer repeats iptables' note that legacy tables are present, which most hosts showed six times.
- Stopping the container no longer logs a `Terminated` line from the port forwarding loop.

### Tests
- The end-to-end checks that traffic is refused never ran their commands: `timeout` cannot run the shell functions they called, so each passed without sending anything. They now run, and all pass; each scenario first proves the wrapper fails a command that succeeds, and the kill switch tests confirm each repair by the line the container logs.
- The end-to-end tests fail on a `Warning:` line from any tool in the container's log, and `E2E_LOG_DIR` keeps each scenario's log and status output.

## [2.1.0] - 2026-11-26

### VPN and firewall
- OpenVPN connects in a container with IPv6 switched off, as some NAS hosts run them: the IPv6 address and routes the server pushes are ignored instead of stopping OpenVPN.
- OpenVPN and WireGuard treat IPv6 as off when either `net.ipv6.conf.all.disable_ipv6` or `net.ipv6.conf.default.disable_ipv6` is set, since a new interface takes its setting from `default`.

### Privoxy
- Privoxy is in the image and off by default; `PRIVOXY_ENABLED=yes` starts it on `PRIVOXY_PORT` (8118) once the VPN is up.
- It runs as its own user with no capabilities. Its port is accepted from local networks only, and its own connections leave only through the tunnel: it cannot reach the LAN, the Docker networks or the container's loopback.
- `PRIVOXY_CONF_<option>` adds any Privoxy setting, and `user.action` and `user.filter` in `/config/privoxy` replace the package's samples.
- Privoxy is restarted if it exits, and `qbtvpn-status` shows it.

### Documentation and releases
- A guide to running other containers through the tunnel, with a Soulseek client as the example.
- Each new version gets a GitHub release whose notes are its changelog section.

## [2.0.0] - 2026-11-25

### Image
- Alpine Linux 3.24 base, about 190 MB.
- qBittorrent and libtorrent compiled from source for each release; the qBittorrent tarball is checked against its OpenPGP signature and both tarballs against GitHub's SHA-256 digests.
- libtorrent 2.1 by default, with WebTorrent support off; `LIBTORRENT_SERIES` builds 2.0 or 1.2.
- libtorrent's `FS_IOC_*` ioctl requests are cast to musl's `int` request type when the source still passes them bare.
- A Qt update recompiles qBittorrent, and a build fails rather than pair qBittorrent with a Qt other than the one it was compiled against.
- Published for linux/amd64 and linux/arm64 to Docker Hub and GHCR, automatically on each qBittorrent or libtorrent release and weekly for Alpine fixes.

### VPN and firewall
- WireGuard support beside OpenVPN 2.7, with `wireguard-go` when the kernel has no WireGuard module.
- OpenVPN sends IPv4, and IPv6 whenever the server assigns an IPv6 address, through the tunnel; the server's pushed redirect options are ignored.
- The firewall is closed before the VPN starts and allows traffic out only through the tunnel and to the resolved address and port of each VPN server; IPv6 leaves only through the tunnel.
- DNS goes only through the tunnel; Docker's resolver at 127.0.0.11 is blocked unless `VPN_BLOCK_DOCKER_DNS=no`.
- qBittorrent is bound to the tunnel interface and runs as PUID:PGID with no capabilities; OpenVPN runs as its own user with only `CAP_NET_ADMIN`.
- A dropped tunnel recovers in place; one down longer than `VPN_RECOVERY_TIMEOUT` stops the container for its restart policy.
- Port forwarding for ProtonVPN and other NAT-PMP providers and for Private Internet Access.
- A failed NAT-PMP mapping is logged with `natpmpc`'s reason, once per reason; an OpenVPN connect timeout logs the management interface's last reply.

### Configuration
- `WEBUI_USERNAME`, `WEBUI_PASSWORD`, `VPN_USERNAME` and `VPN_PASSWORD` accept `_FILE` variants for Docker secrets.
- `QBT_CONF_<Section>__<Key>` sets any qBittorrent.conf value on every start.
- `VPN_OPTIONS` is passed to OpenVPN.
- Without `PUID`/`PGID`, qBittorrent runs as 99:100 instead of root.
- New installs keep qBittorrent's WebUI CSRF protection on; `WEBUI_CSRF_PROTECTION` sets it.
