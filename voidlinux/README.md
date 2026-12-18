# Easy Anti-Cheat on Void

Play Easy Anti-Cheat Linux v2 games (Fortnite) on **Void**: its kernels are not signed by a key
Epic trusts, and it has no systemd.

> ⚠️ **Not official. You could get banned.** Epic has not approved this setup. It only uses
> official, unmodified binaries (CachyOS's signed kernel, Epic's EAC service), but Epic may
> treat it as an unsupported system. Play at your own risk, and not on an account you care about.

Tested on Void (glibc, x86_64) with a Radeon RX 5700 XT: EAC loads and Battle Royale matches work.

## How

1. **Kernel**: [`install-kernel.sh`](install-kernel.sh) installs CachyOS's EAC kernel and its
   signed systemd-boot (checked against the CachyOS GPG key) and adds the *CachyOS EAC CA* to
   your Secure Boot db next to your own keys.
2. **Service**: [`install-service.sh`](install-service.sh) fakes the bits of systemd it needs:
   - `libsystemd.so.0`: elogind's `libelogind.so.0` with its SONAME renamed
   - [`shim/eac-socket-activate.c`](shim/eac-socket-activate.c): listens on `@easyanticheat_eos`
     and starts the service when a game connects
   - [`shim/systemctl`](shim/systemctl): answers only Epic's installer, mapping its calls to runit

## Requirements

UEFI, TPM 2.0, IOMMU, Secure Boot with your own keys (`sbctl`), systemd-boot, and
`xbps-install sbctl efibootmgr dracut elogind gcc curl gnupg zstd python3`.

## Install

```sh
sudo sh install-kernel.sh --main   # --main: the EAC kernel appears in your normal boot menu
sudo sh install-service.sh 1000    # uid of the player
```

Then turn Secure Boot **on** in custom-keys mode (never "Standard" or factory keys: that wipes
your keys and CachyOS's), boot **"Void (CachyOS EAC kernel)"** and run
`sudo python3 eac-check.py` → `All checks passed.` Play from the Epic Games Launcher or Heroic
(AppImage, not Flatpak).

- To update the kernel, re-run `install-kernel.sh`. To make it the default: `default cachyos-eac.conf` in `loader/loader.conf`.
- With Secure Boot on, other unsigned OSes stop booting: `sbctl sign -s` them.
- Don't run `bootctl install/update` after `--main`, and never sign the EAC kernel or its systemd-boot with `sbctl`.

### Or as a package

Instead of `install-service.sh` (not both), `sh build-xbps.sh` builds
`dist/easyanticheat-compat-0.1.1_1.x86_64.xbps` with the service part (tested in a clean Void
container with a stand-in service):

```sh
xbps-rindex -a dist/*.xbps
sudo xbps-install -R dist easyanticheat-compat
sudo eac-service install      # downloads Epic's installer and installs the service
```

## Errors seen

| Message | Fix |
|---|---|
| *"…requiere que sysctl.kernel.kexec_load_disabled esté configurado en 1…"* | You booted the normal Void kernel. Boot the EAC entry. |
| *"La instalación del servicio Easy Anti-Cheat ha fallado con el error 127"* | No `libsystemd.so.0`: run `install-service.sh`. |

## Uninstall

`sudo sh install-service.sh --remove && sudo sh install-kernel.sh --remove`

Thanks to CachyOS for the signed EAC kernel and their [guide](https://wiki.cachyos.org/configuration/easy_anti_cheat/).
