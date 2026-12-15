# Easy Anti-Cheat on Devuan

Play Easy Anti-Cheat Linux v2 games (Fortnite) on **Devuan**, the Debian without systemd.

> ⚠️ **Not official. You could get banned.** Epic has tested Bazzite, CachyOS, Fedora, Omarchy
> and Ubuntu, not Debian or Devuan. Everything here uses official, unmodified binaries
> (Debian's signed shim and kernel, Epic's EAC service), but play at your own risk.

Steps 1–4 are verified on the author's machine: Secure Boot and kernel checks pass, Epic's
installer reports "Easy Anti-Cheat is installed and user 1000 is authorized", and the service
runs while Fortnite is open.

Tested on Devuan 6 "excalibur" (x86_64, GRUB, sysvinit, MATE on X11) with an AMD Ryzen 9 5950X
and a Radeon RX 5700 XT.

## Why it is easier than on other non-systemd distros

EAC Linux v2 wants a kernel signed by a key it knows. Devuan installs **Debian's kernel**, signed
by Debian, behind **Debian's shim**, signed by Microsoft. That chain is already trusted:

```
Microsoft UEFI CA 2011 → shimx64.efi (Debian) → Debian Secure Boot CA → vmlinuz
```

What Devuan lacks is systemd, which EAC's service installer expects (step 4).

## What EAC checks

From Epic's [announcement](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2)
and the [CachyOS wiki](https://wiki.cachyos.org/configuration/easy_anti_cheat/):
TPM 2.0, Secure Boot with well-known keys, measured boot, a signed kernel, lockdown in integrity
mode, kexec disabled, the BPF LSM, and IOMMU.

## 1. Check the firmware keys and the kernel signature

With Secure Boot still **off**:

```sh
sudo efibootmgr -v | grep -i shim           # a "debian" entry booting \EFI\DEBIAN\SHIMX64.EFI
sudo mokutil --db | grep -i 'UEFI CA 2011'  # Microsoft's key, which signs the shim
sudo apt install sbsigntool
sbverify --list /boot/vmlinuz-$(uname -r)   # "Debian Secure Boot Signer"
```

If the db has no Microsoft key (e.g. you enrolled your own keys with `sbctl` without `-m`), the
shim will not boot. Add Microsoft's keys before going on.

## 2. Kernel command line

Add to `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub`:

```
lockdown=integrity iommu.passthrough=0 sysctl.kernel.kexec_load_disabled=1
```

(`intel_iommu=on` too on Intel CPUs; AMD's IOMMU is on by default.) Then `sudo update-grub`.

Debian's kernel already lists `bpf` in its LSMs. If `cat /sys/kernel/security/lsm` does not show
it, add `lsm=<that list>,bpf`.

No MOK is needed: Debian signs the kernel and its modules. You only need one for DKMS modules
(`dkms status`), and a key of your own may not count as "well-known" for EAC.

## 3. Turn Secure Boot on

In the firmware setup, turn Secure Boot on **without resetting the keys**, and boot the
**shim** entry. The entry that loads `grubx64.efi` directly will not boot with Secure Boot on.

Without systemd there is no `systemctl reboot --firmware-setup`: use GRUB's
*UEFI Firmware Settings* entry or the firmware's boot key.

Check:

```sh
mokutil --sb-state                                       # SecureBoot enabled
cat /sys/kernel/security/lockdown                        # none [integrity] confidentiality
cat /proc/sys/kernel/kexec_load_disabled                 # 1
cat /sys/kernel/security/lsm                             # ...,bpf,...
ls /sys/class/iommu/                                     # ivhd0 (AMD) or dmar0 (Intel)
ls /dev/tpm0
sudo ls /sys/kernel/security/tpm0/binary_bios_measurements   # measured boot
```

## 4. The EAC service without systemd

Epic's installer (`easyanticheat_eos_setup`) asks systemd for a socket-activated service.
Devuan has `libsystemd.so.0` but no `systemctl` and no socket activation, so [`shim/`](shim)
imitates the little it needs (ported from
the [Void Linux](../voidlinux) runit version):

- [`eac-socket-activate.c`](shim/eac-socket-activate.c): listens on `@easyanticheat_eos` and
  starts the service with the socket when a game connects
- [`eac-loop`](shim/eac-loop): starts the activator again after each game (sysvinit does not
  restart services)
- [`easyanticheat_eos`](shim/easyanticheat_eos): the `/etc/init.d` script that runs the loop
- [`systemctl`](shim/systemctl): answers only Epic's installer, mapping its calls to the init script

🚧 Tested in a clean Devuan excalibur container with a stand-in service; the real EAC service
is not tested yet.

**With the package** (build it with `sh build-deb.sh`, needs `gcc dpkg-dev fakeroot`):

```sh
sudo apt install ./dist/easyanticheat-compat_0.1.1_amd64.deb
sudo eac-service install      # downloads Epic's installer and installs the service
```

Remove with `sudo apt purge easyanticheat-compat`.

**By hand**, the same files:

```sh
ldconfig -p | grep libsystemd.so.0        # must exist
sudo apt install gcc curl
sudo mkdir -p /usr/lib/eac-compat
sudo gcc -O2 -o /usr/lib/eac-compat/eac-socket-activate shim/eac-socket-activate.c
sudo install -m 755 shim/eac-loop /usr/lib/eac-compat/
sudo install -m 755 shim/easyanticheat_eos /etc/init.d/
sudo install -m 755 shim/systemctl shim/eac-service /usr/bin/
sudo update-rc.d easyanticheat_eos defaults
sudo eac-service install
```

Without the service, the first launch fails with *"error 127"*.

## 5. Play

Fortnite from Heroic (AppImage).

## Pitfalls seen

| Symptom | Cause / fix |
|---|---|
| Boot stops at a fixed `_` cursor after installing Plymouth | Plymouth hung the boot. At GRUB press `e`, remove `quiet splash`, add `plymouth.enable=0`; or remove Plymouth. |
| `reboot: command not found` as root | You used `su`, which keeps your user's PATH. Use `su -`. |
| gamescope (Heroic) crashes: *"sticky bit not set on /tmp/.X11-unix"* | `sudo chmod 1777 /tmp/.X11-unix`. Mounting `/tmp` as tmpfs recreates it clean on every boot. |
