# EasyAntiCheat-nosystemd

Play Easy Anti-Cheat Linux v2 games (Fortnite) on distributions **without systemd**, which Epic
does not support.

> ⚠️ **Not official. You could get banned.** Epic has not approved these setups. They only use
> official, unmodified binaries (signed kernels, Epic's EAC service), but play at your own risk,
> and not on an account you care about.

EAC v2 needs two things these systems lack:

1. **A kernel signed by a key Epic trusts**, booted with Secure Boot.
2. **Epic's EAC service**, which its installer sets up as a socket-activated systemd service.
   Small shims fake just that: a socket activator, and a `systemctl` that only answers Epic's
   installer and passes its calls to the real init system.

| Distribution | Init | Signed kernel | Tested | Guide |
|---|---|---|---|---|
| Void (glibc) | runit | CachyOS's EAC kernel | ✅ Battle Royale matches work | [voidlinux/](voidlinux) |
| Devuan 6 "excalibur" | sysvinit | Debian's (shim + GRUB) | 🟡 checks pass, service runs with Fortnite open | [devuan/](devuan) |
| Artix (OpenRC) | OpenRC | CachyOS's EAC kernel | ❌ only in a container | [artix/](artix) |

Each folder has its own README, shims and package (`.xbps` for Void, `.deb` for Devuan,
`PKGBUILD` for Artix).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE). Epic's binaries are downloaded from Epic at install
time and are not part of this repository.
