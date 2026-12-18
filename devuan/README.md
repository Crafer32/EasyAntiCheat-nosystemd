# Easy Anti-Cheat on Devuan

Play Easy Anti-Cheat Linux v2 games (Fortnite) on **Devuan**, the Debian without systemd.

> ⚠️ **Not official. You could get banned.** Epic has tested Bazzite, CachyOS, Fedora, Omarchy
> and Ubuntu, not Debian or Devuan. Everything here uses official, unmodified binaries
> (Debian's signed shim and kernel, Epic's EAC service), but play at your own risk.

Tested on Devuan 6 "excalibur" (x86_64, GRUB, sysvinit, MATE on X11) with a Radeon RX 5700 XT:
Secure Boot and kernel checks pass, Epic's installer reports "Easy Anti-Cheat is installed and
user 1000 is authorized", and the service runs while Fortnite is open.

Devuan is the easy case: it already boots **Debian's kernel** behind **Debian's shim**, a chain
EAC trusts (`Microsoft UEFI CA 2011 → shimx64.efi → Debian Secure Boot CA → vmlinuz`). Only the
systemd part is missing (step 4).

EAC checks ([Epic](https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2),
[CachyOS wiki](https://wiki.cachyos.org/configuration/easy_anti_cheat/)): TPM 2.0, Secure Boot
with well-known keys, measured boot, a signed kernel, lockdown=integrity, kexec disabled, the BPF
LSM and IOMMU.

## 1. Check keys and kernel signature

With Secure Boot still **off**:

```sh
sudo efibootmgr -v | grep -i shim           # a "debian" entry booting \EFI\DEBIAN\SHIMX64.EFI
sudo mokutil --db | grep -i 'UEFI CA 2011'  # Microsoft's key, which signs the shim
sudo apt install sbsigntool
sbverify --list /boot/vmlinuz-$(uname -r)   # "Debian Secure Boot Signer"
```

No Microsoft key in the db (e.g. you enrolled your own with `sbctl` without `-m`) = the shim
won't boot. Add Microsoft's keys first.

## 2. Kernel command line

Add to `GRUB_CMDLINE_LINUX_DEFAULT` in `/etc/default/grub`, then `sudo update-grub`:

```
lockdown=integrity iommu.passthrough=0 sysctl.kernel.kexec_load_disabled=1
```

- Intel CPUs also need `intel_iommu=on` (AMD's IOMMU is on by default).
- `bpf` is already in Debian's LSMs; if `cat /sys/kernel/security/lsm` lacks it, add `lsm=<that list>,bpf`.
- No MOK needed (Debian signs kernel and modules), except for DKMS modules (`dkms status`), and
  your own key may not count as "well-known" for EAC.

## 3. Turn Secure Boot on

In the firmware, turn Secure Boot on **without resetting the keys** and boot the **shim** entry
(the one loading `grubx64.efi` directly won't boot). There is no `systemctl reboot
--firmware-setup`: use GRUB's *UEFI Firmware Settings* entry or the firmware's boot key.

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

Epic's installer wants a socket-activated systemd service. Devuan has `libsystemd.so.0` but no
`systemctl` or socket activation, so [`shim/`](shim) fakes them (ported from the
[Void](../voidlinux) version):

- [`eac-socket-activate.c`](shim/eac-socket-activate.c): listens on `@easyanticheat_eos` and
  starts the service when a game connects
- [`eac-loop`](shim/eac-loop): starts the activator again after each game
- [`easyanticheat_eos`](shim/easyanticheat_eos): the `/etc/init.d` script that runs the loop
- [`systemctl`](shim/systemctl): answers only Epic's installer, mapping its calls to the init script

**Package** (build with `sh build-deb.sh`, needs `gcc dpkg-dev fakeroot`; remove with
`sudo apt purge easyanticheat-compat`; 🚧 the package itself is only tested in a clean
container with a stand-in service):

```sh
sudo apt install ./dist/easyanticheat-compat_0.1.1_amd64.deb
sudo eac-service install      # downloads Epic's installer and installs the service
```

**Or by hand**, the same files:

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

| Symptom | Fix |
|---|---|
| Boot stops at a fixed `_` cursor after installing Plymouth | At GRUB press `e`, replace `quiet splash` with `plymouth.enable=0`; or remove Plymouth. |
| `reboot: command not found` as root | Use `su -`, not `su` (keeps your user's PATH). |
| gamescope (Heroic) crashes: *"sticky bit not set on /tmp/.X11-unix"* | `sudo chmod 1777 /tmp/.X11-unix`, or mount `/tmp` as tmpfs. |
