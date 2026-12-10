#!/bin/sh
set -eu
: "${BOOK_ALPINE_DIR:?Set BOOK_ALPINE_DIR to the Alpine kernel, rootfs and Valgrind package directory}"
fixture=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
alpine=$(CDPATH='' cd -- "$BOOK_ALPINE_DIR" && pwd)
kernel=$alpine/vmlinuz-virt
rootfs=$alpine/alpine-minirootfs-3.22.8-aarch64.tar.gz
package=$alpine/valgrind-3.25.1-r1.apk
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
nm=${LLVM_NM:-llvm-nm}

sw_vers
uname -m
qemu-system-aarch64 --version | head -1
clang --version | head -1
ld.lld --version
printf 'QEMU accelerator=hvf guest=arm64 network=none\n'
cd "$alpine"
shasum -a 256 -c "${rootfs##*/}.sha256"
shasum -a 256 "${kernel##*/}" "${package##*/}"

mkdir "$scratch/root"
tar -xf "$rootfs" -C "$scratch/root"
mkdir "$scratch/root/lab"
cp "$fixture/init.sh" "$scratch/root/lab/init"
chmod +x "$scratch/root/lab/init"
cp "$package" "$scratch/root/lab/valgrind.apk"
clang --target=aarch64-linux-gnu -nostdlib -static -fuse-ld=lld \
    -Wl,-e,_start "$fixture/fixture.S" -o "$scratch/root/lab/fixture"
cd "$scratch/root"
"$nm" lab/fixture > "$scratch/symbols"
for name in score sibling; do
    awk -v symbol="book_${name}_cell" '
        $NF == symbol { sub(/^0+/, "", $1); print $1; found++ }
        END { if (found != 1) exit 1 }
    ' "$scratch/symbols" > "lab/$name-address"
    printf '%s_cell=%s\n' "$name" "$(cat "lab/$name-address")"
done
find . -print > "$scratch/archive-inputs"
cpio -o -H newc < "$scratch/archive-inputs" > "$scratch/initramfs.cpio" 2> "$scratch/cpio-log"

python3 - "$kernel" "$scratch/initramfs.cpio" <<'PY'
import subprocess
import sys

kernel, ramfs = sys.argv[1:]
result = subprocess.run(
    ["qemu-system-aarch64", "-machine", "virt,accel=hvf", "-cpu", "host",
     "-m", "512", "-display", "none", "-serial", "stdio", "-monitor", "none",
     "-nic", "none", "-kernel", kernel, "-initrd", ramfs,
     "-append", "console=ttyAMA0 rdinit=/lab/init quiet", "-no-reboot"],
    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=90,
)
print(result.stdout.strip())
if result.returncode or "Application results and selected data stores verified." not in result.stdout:
    raise SystemExit(1)
PY
