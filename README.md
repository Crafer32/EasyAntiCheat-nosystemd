# EasyAntiCheat-nosystemd

Play Easy Anti-Cheat Linux v2 games (Fortnite) on Linux distributions **without systemd**,
which Epic does not support.

> ⚠️ **Not official. You could get banned.** Epic has not approved these setups. They only use
> official, unmodified binaries (signed kernels, Epic's EAC service), but play at your own risk,
> and not on an account you care about.

EAC v2 needs two things these systems lack:

1. **A kernel signed by a key Epic trusts**, booted with Secure Boot.
2. **The EAC service**, which Epic's installer sets up as a socket-activated systemd service.
   Small shims imitate just that part: a socket activator, and a fake `systemctl` that only
   answers Epic's installer and maps its calls to the real init system.

| Distribution | Init | Kernel | Guide |
|---|---|---|---|
| Void Linux (glibc) | runit | CachyOS's signed EAC kernel | [voidlinux/](voidlinux) |
| Devuan 6 "excalibur" | sysvinit | Debian's signed kernel (shim + GRUB) | [devuan/](devuan) |
| Artix Linux (untested) | OpenRC | CachyOS's signed EAC kernel | [artix/](artix) |

Each folder is self-contained: its own README, shims and package build script
(`.xbps` for Void, `.deb` for Devuan, `PKGBUILD` for Artix).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE). Epic's binaries are downloaded from Epic at install
time and are not part of this repository.
