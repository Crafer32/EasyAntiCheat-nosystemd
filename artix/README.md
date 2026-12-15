# Easy Anti-Cheat on Artix Linux (OpenRC)

Play Easy Anti-Cheat Linux v2 games (Fortnite) on **Artix Linux with OpenRC**, which Epic does
not support: Artix's kernels are not signed by a key Epic trusts, and Artix has no systemd.

> ⚠️ **Not official. You could get banned.** Epic has not approved this setup. It only uses
> official, unmodified binaries (CachyOS's signed kernel, Epic's EAC service), but play at your
> own risk, and not on an account you care about.

> 🚧 **Not tested on real hardware.** The service package is tested in a clean Artix OpenRC
> container with a stand-in for Epic's service (build, install, socket activation twice, the
> fake `systemctl`, removal), and the kernel package installs with `pacman -U` and builds its
> initramfs there. Secure Boot, the boot entry and a real match have not been tried on Artix.
> The same method works on Void: see [`../voidlinux`](../voidlinux).

## How

1. **Kernel**: [`install-kernel.sh`](install-kernel.sh) downloads CachyOS's EAC kernel, its
   signed systemd-boot and the CachyOS EAC CA, and checks their CachyOS GPG signatures. It
   installs the kernel with `pacman -U` (mkinitcpio makes the initramfs), copies kernel,
   initramfs and **only the EFI file** of CachyOS's systemd-boot to `ESP/EFI/cachyos-eac/`
   (the systemd-boot package itself depends on systemd), adds a firmware boot entry
   "CachyOS EAC" and adds the CA to your Secure Boot db next to your own keys. Your normal
   bootloader and kernels stay as they are.
2. **Service**: EAC's service expects systemd. The package built from [`PKGBUILD`](PKGBUILD)
   imitates the little it needs:
   - `libsystemd.so.0`: elogind's `libelogind.so.0` (a complete libsystemd) with only its
     SONAME renamed, made at install time in `/usr/lib/eac-compat/`
   - [`shim/eac-socket-activate.c`](shim/eac-socket-activate.c): listens on
     `@easyanticheat_eos` and starts the service when a game connects
   - [`shim/easyanticheat_eos`](shim/easyanticheat_eos): OpenRC service; `supervise-daemon`
     starts the activator again after each game
   - [`shim/systemctl`](shim/systemctl): answers only Epic's installer, mapping its calls to
     `rc-service` and `rc-update`; anything else gets "this system uses OpenRC"
   - [`shim/eac-service`](shim/eac-service): downloads Epic's installer and runs it

## Requirements

UEFI, TPM 2.0, IOMMU, Secure Boot with your own keys (`sbctl`), and
`pacman -S --needed base-devel sbctl efibootmgr mkinitcpio elogind libelogind curl gnupg python`.

## Install

```sh
sudo sh install-kernel.sh
makepkg -si                     # in this folder: builds and installs easyanticheat-compat
sudo eac-service install        # Epic's service, for the user who ran sudo
```

Then turn Secure Boot **on** in custom-keys mode (never "Standard" or factory keys: that wipes
your keys and CachyOS's), boot **"CachyOS EAC"** from the firmware boot menu and run
`sudo python3 eac-check.py` → `All checks passed.` Play from the Epic Games Launcher or Heroic
(AppImage, not Flatpak).

- `pacman -Syu` does not update the EAC kernel (it is not in your repos): re-run
  `install-kernel.sh`.
- Never sign the EAC kernel or its systemd-boot with `sbctl`: a second signature breaks EAC.
- CachyOS's EAC kernel follows the newest kernel series (7.3 at the time of writing). Some
  Radeon RX 5000 cards (Navi 10) hang on recent kernels.

## Uninstall

```sh
sudo pacman -R easyanticheat-compat    # also removes Epic's service
sudo sh install-kernel.sh --remove
```

Thanks to CachyOS for the signed EAC kernel and their [guide](https://wiki.cachyos.org/configuration/easy_anti_cheat/).
