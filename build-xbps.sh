#!/bin/sh
# Builds easyanticheat-compat-<version>.x86_64.xbps (the service part only; the kernel stays in
# install-kernel.sh). Needs gcc and xbps-create (from xbps, or Void's static xbps tools).
#   sh build-xbps.sh [path/to/xbps-create]
set -eu
VERSION=0.1.1
REVISION=1
NAME=easyanticheat-compat
XBPS_CREATE=${1:-xbps-create}
SRC=$(dirname "$(readlink -f "$0")")
OUT=$SRC/dist
ROOT=$(mktemp -d)
chmod 755 "$ROOT"
trap 'rm -rf "$ROOT"' EXIT

install -d "$ROOT/usr/lib/eac-compat" "$ROOT/usr/bin" "$ROOT/etc/sv/easyanticheat_eos" \
	"$ROOT/usr/share/doc/$NAME"
gcc -O2 -Wall -s -o "$ROOT/usr/lib/eac-compat/eac-socket-activate" "$SRC/shim/eac-socket-activate.c"
chmod 755 "$ROOT/usr/lib/eac-compat/eac-socket-activate"
install -m 755 "$SRC/shim/systemctl" "$SRC/shim/eac-service" "$ROOT/usr/bin/"
install -m 644 "$SRC/README.md" "$ROOT/usr/share/doc/$NAME/"

cat > "$ROOT/etc/sv/easyanticheat_eos/run" <<'EOF'
#!/bin/sh
exec 2>&1
[ -x /usr/local/bin/easyanticheat_eos ] || exec sv down easyanticheat_eos
exec /usr/lib/eac-compat/eac-socket-activate /usr/local/bin/easyanticheat_eos
EOF
chmod 755 "$ROOT/etc/sv/easyanticheat_eos/run"

# xbps runs INSTALL/REMOVE with $1 = pre or post.
# libsystemd.so.0 = elogind's libelogind.so.0 with only its SONAME renamed (both names have
# 15 characters), made on the user's system so it always matches their elogind.
cat > "$ROOT/INSTALL" <<'EOF'
case "$1" in
post)
	# the file itself, not ldconfig's cache: it may not be updated yet during the install
	lib=usr/lib/libelogind.so.0
	if [ ! -e "$lib" ]; then
		echo "easyanticheat-compat: /usr/lib/libelogind.so.0 not found (xbps-install libelogind)"
	else
		python3 -c 'import sys; d = open(sys.argv[1], "rb").read(); open(sys.argv[2], "wb").write(d.replace(b"libelogind.so.0\0", b"libsystemd.so.0\0", 1))' \
			"$(readlink -f "$lib")" usr/lib/eac-compat/libsystemd.so.0
		chmod 755 usr/lib/eac-compat/libsystemd.so.0
		echo /usr/lib/eac-compat > etc/ld.so.conf.d/eac-compat.conf
		ldconfig
	fi
	echo "Now install Epic's service: sudo eac-service install"
	;;
esac
EOF
cat > "$ROOT/REMOVE" <<'EOF'
case "$1" in
pre)
	eac-service remove || true
	rm -f var/service/easyanticheat_eos
	;;
post)
	rm -f usr/lib/eac-compat/libsystemd.so.0 etc/ld.so.conf.d/eac-compat.conf
	rmdir usr/lib/eac-compat 2>/dev/null || true
	ldconfig
	;;
esac
EOF
chmod 755 "$ROOT/INSTALL" "$ROOT/REMOVE"

mkdir -p "$OUT"
cd "$OUT"
"$XBPS_CREATE" -A x86_64 -n "$NAME-${VERSION}_$REVISION" \
	-s "Easy Anti-Cheat Linux v2 service on runit (Void)" \
	-D "glibc>=2.34 libelogind>=0 curl>=0 python3>=0" \
	-C "systemd>=0" \
	-H "https://github.com/Crafer32/EasyAntiCheat-voidlinux" \
	"$ROOT"
