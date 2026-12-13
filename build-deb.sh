#!/bin/sh
# Builds easyanticheat-compat_<version>_amd64.deb from shim/. Needs gcc, dpkg-deb and fakeroot.
#   sh build-deb.sh
set -eu
VERSION=0.1.0
NAME=easyanticheat-compat
SRC=$(dirname "$(readlink -f "$0")")
OUT=$SRC/dist
ROOT=$(mktemp -d)
chmod 755 "$ROOT"
trap 'rm -rf "$ROOT"' EXIT

install -d "$ROOT/DEBIAN" "$ROOT/usr/lib/eac-compat" "$ROOT/usr/bin" "$ROOT/etc/init.d" \
	"$ROOT/usr/share/doc/$NAME"
gcc -O2 -Wall -s -o "$ROOT/usr/lib/eac-compat/eac-socket-activate" "$SRC/shim/eac-socket-activate.c"
chmod 755 "$ROOT/usr/lib/eac-compat/eac-socket-activate"
install -m 755 "$SRC/shim/eac-loop" "$ROOT/usr/lib/eac-compat/"
install -m 755 "$SRC/shim/easyanticheat_eos" "$ROOT/etc/init.d/"
install -m 755 "$SRC/shim/systemctl" "$SRC/shim/eac-service" "$ROOT/usr/bin/"
install -m 644 "$SRC/README.md" "$ROOT/usr/share/doc/$NAME/"

cat > "$ROOT/DEBIAN/control" <<EOF
Package: $NAME
Version: $VERSION
Architecture: amd64
Maintainer: Crafer32
Depends: libc6, procps, curl, libsystemd0 | libelogind0
Conflicts: systemd, systemctl
Section: games
Priority: optional
Description: Easy Anti-Cheat Linux v2 service on sysvinit (Devuan)
 Lets Epic's Easy Anti-Cheat service run without systemd: a socket activator,
 an init script and a systemctl that only answers Epic's installer.
 After installing, run: sudo eac-service install
EOF
echo /etc/init.d/easyanticheat_eos > "$ROOT/DEBIAN/conffiles"

cat > "$ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
	update-rc.d easyanticheat_eos defaults >/dev/null
	echo "Now install Epic's service: sudo eac-service install"
fi
EOF
cat > "$ROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
	eac-service remove || true
	/etc/init.d/easyanticheat_eos stop || true
fi
EOF
cat > "$ROOT/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = purge ]; then
	update-rc.d easyanticheat_eos remove >/dev/null || true
fi
EOF
chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm" "$ROOT/DEBIAN/postrm"

mkdir -p "$OUT"
fakeroot dpkg-deb --build "$ROOT" "$OUT/${NAME}_${VERSION}_amd64.deb"
