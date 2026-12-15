#!/bin/sh
# CachyOS's Easy Anti-Cheat kernel on Artix, next to your Artix kernels, booted through
# CachyOS's signed systemd-boot (only its EFI file: Artix keeps its own bootloader).
# Run as root; re-run to update the EAC kernel (it is not in your repos, so pacman -Syu won't).
#   sudo sh install-kernel.sh
#   sudo sh install-kernel.sh --remove
# Never sign these files with your own key: EAC only accepts the CachyOS signature.
set -eu

MIRROR=${MIRROR:-https://mirror.cachyos.org/repo/x86_64/cachyos}
# CachyOS package signing key (https://wiki.cachyos.org)
CACHYOS_KEY=882DCFE48E2051D48E2562ABF3B607488DB35A47
EAC_OPTIONS="lockdown=integrity lsm=landlock,lockdown,yama,integrity,bpf iommu.passthrough=0 intel_iommu=on module.sig_enforce=1 sysctl.kernel.kexec_load_disabled=1"
PACKAGES="linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-signing-key"
WORK=${WORK:-/var/cache/easyanticheat-artix}   # downloads (set WORK=... to change)

# The EFI system partition: the vfat filesystem mounted at /efi, /boot/efi or /boot
find_esp() {
  for dir in /efi /boot/efi /boot; do
    [ "$(findmnt -no FSTYPE "$dir" 2>/dev/null)" = vfat ] && { echo "$dir"; return; }
  done
  echo "No EFI system partition mounted at /efi, /boot/efi or /boot" >&2; exit 1
}

say() { printf '\n==> %s\n' "$*"; }

if [ "${1:-}" = --remove ]; then
  [ "$(id -u)" = 0 ] || { echo "Run as root (sudo)." >&2; exit 1; }
  ESP=$(find_esp)
  num=$(efibootmgr | sed -n 's/^Boot\([0-9A-F]\{4\}\)\* CachyOS EAC.*/\1/p')
  [ -n "$num" ] && efibootmgr -b "$num" -B >/dev/null
  rm -rf "$ESP/loader/entries/cachyos-eac.conf" "$ESP/EFI/cachyos-eac"
  pacman -R --noconfirm linux-cachyos-eac || true
  echo "Removed (the CachyOS EAC CA stays in the db, harmless)."
  exit 0
fi
[ -z "${1:-}" ] || { echo "unknown option: $1" >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo "Run as root (sudo)." >&2; exit 1; }
for tool in sbctl efibootmgr mkinitcpio gpg curl; do
  command -v $tool >/dev/null || { echo "Missing: $tool" >&2; exit 1; }
done

# --- 1. download and verify ---------------------------------------------------------------
say "Downloading the CachyOS EAC packages to $WORK"
mkdir -p "$WORK"
curl -fsSL -o "$WORK/cachyos.db" "$MIRROR/cachyos.db"
rm -rf "$WORK/db" && mkdir -p "$WORK/db"
tar -xf "$WORK/cachyos.db" -C "$WORK/db"
GNUPGHOME=$(mktemp -d); export GNUPGHOME
trap 'rm -rf "$GNUPGHOME"' EXIT
gpg -q --keyserver hkps://keyserver.ubuntu.com --recv-keys "$CACHYOS_KEY"
for pkg in $PACKAGES; do
  desc=$(ls -d "$WORK"/db/"$pkg"-[0-9]*/desc | sort -V | tail -n 1)
  file=$(sed -n '/%FILENAME%/{n;p}' "$desc")
  sum=$(sed -n '/%SHA256SUM%/{n;p}' "$desc")
  [ -f "$WORK/$file" ] || curl -fsSL -o "$WORK/$file" "$MIRROR/$file"
  curl -fsSL -o "$WORK/$file.sig" "$MIRROR/$file.sig"
  echo "$sum  $WORK/$file" | sha256sum -c - >/dev/null
  gpg -q --status-fd 1 --verify "$WORK/$file.sig" "$WORK/$file" 2>/dev/null \
    | grep -q "VALIDSIG $CACHYOS_KEY" || { echo "BAD SIGNATURE: $file" >&2; exit 1; }
  echo "   $file: checksum and CachyOS signature OK"
  ln -sf "$file" "$WORK/$pkg.pkg.tar.zst"
done

# --- 2. kernel with pacman (mkinitcpio makes the initramfs) ---------------------------------
# Only the kernel package: CachyOS's systemd-boot package depends on systemd, so step 3 takes
# just its EFI file from the package instead of installing it
say "Kernel: pacman -U linux-cachyos-eac"
pacman -U --noconfirm --needed "$WORK/linux-cachyos-eac.pkg.tar.zst"
ESP=$(find_esp)
DEST=$ESP/EFI/cachyos-eac
mkdir -p "$DEST"
install -m 644 /boot/vmlinuz-linux-cachyos-eac "$DEST/vmlinuz"
install -m 644 /boot/initramfs-linux-cachyos-eac.img "$DEST/initramfs.img"

# --- 3. CachyOS-signed systemd-boot ---------------------------------------------------------
say "CachyOS-signed systemd-boot in $DEST and firmware entry 'CachyOS EAC'"
tar --zstd -xOf "$WORK/systemd-boot-cachyos-signed.pkg.tar.zst" \
  usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed > "$DEST/systemd-bootx64.efi"
if ! efibootmgr | grep -q "CachyOS EAC"; then
  part=$(findmnt -no SOURCE "$ESP")
  disk=/dev/$(lsblk -no PKNAME "$part")
  num=$(cat /sys/class/block/"$(basename "$part")"/partition)
  efibootmgr --create-only --disk "$disk" --part "$num" --label "CachyOS EAC" \
    --loader '\EFI\cachyos-eac\systemd-bootx64.efi' >/dev/null
fi

# --- 4. boot entry ---------------------------------------------------------------------------
say "Boot entry $ESP/loader/entries/cachyos-eac.conf"
base=$(tr ' ' '\n' < /proc/cmdline | grep -vE '^(BOOT_IMAGE|initrd|lsm|lockdown|module\.sig_enforce|iommu\.passthrough|intel_iommu|sysctl\.kernel\.kexec_load_disabled)=' | tr '\n' ' ')
mkdir -p "$ESP/loader/entries"
cat > "$ESP/loader/entries/cachyos-eac.conf" <<ENTRY
title   Artix Linux (CachyOS EAC kernel)
linux   /EFI/cachyos-eac/vmlinuz
initrd  /EFI/cachyos-eac/initramfs.img
options ${base}${EAC_OPTIONS}
ENTRY
cat "$ESP/loader/entries/cachyos-eac.conf"

# --- 5. CachyOS EAC CA in the Secure Boot db -------------------------------------------------
say "CachyOS EAC CA certificate in the Secure Boot db (your keys stay)"
mkdir -p /var/lib/sbctl/keys/custom/db
tar --zstd -xOf "$WORK/cachyos-eac-signing-key.pkg.tar.zst" \
  var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der > /var/lib/sbctl/keys/custom/db/cachyos-eac-ca.der
if sbctl list-enrolled-keys | grep -q "CachyOS EAC CA"; then
  echo "   already enrolled"
else
  cat /sys/firmware/efi/efivars/db-d719b2cb-3d3a-4596-a3bc-dad00e67656f > "$WORK/db-before-eac.efivar"
  sbctl enroll-keys --append --partial db --custom --ignore-immutable
fi

say "Done. Next: Secure Boot ON (custom keys, NOT 'Standard'/factory keys), TPM and IOMMU on,"
echo "    then pick 'CachyOS EAC' in the firmware boot menu (F8/F11/F12)."
echo "    Check with: sudo python3 eac-check.py"
