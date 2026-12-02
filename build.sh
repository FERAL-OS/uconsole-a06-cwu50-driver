#!/bin/bash
# Build panel-cwu50.ko for the uConsole A06 kernel 5.15.119-rockchip64.
# Run in WSL or any Debian/Ubuntu PC (uses sudo apt-get). Needs ./config-5.15.119-rockchip64 (copied from the uConsole's /boot) next to this script
# and the ./module folder (panel-cwu50.c + Makefile).
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$HOME/cwu50-build"
mkdir -p "$WORK"
cd "$WORK"

sudo apt-get update
sudo apt-get install -y build-essential bc flex bison libssl-dev libelf-dev gcc-aarch64-linux-gnu xz-utils wget

[ -f linux-5.15.119.tar.xz ] || wget https://cdn.kernel.org/pub/linux/kernel/v5.x/linux-5.15.119.tar.xz
[ -d linux-5.15.119 ] || tar xf linux-5.15.119.tar.xz

cp "$HERE/config-5.15.119-rockchip64" linux-5.15.119/.config
cd linux-5.15.119

export ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION=-rockchip64
export HOSTCC="gcc -std=gnu11"  # kernel 5.15 host tools fail with newer GCC defaults

# Module signing and BTF are not needed for this build and need extra keys/tools.
scripts/config --disable MODULE_SIG --disable MODULE_SIG_ALL \
               --disable DEBUG_INFO_BTF --disable DEBUG_INFO_BTF_MODULES \
               --set-str SYSTEM_TRUSTED_KEYS "" --set-str SYSTEM_REVOCATION_KEYS ""

make olddefconfig
make modules_prepare

echo "Kernel release this tree will stamp modules with:"
cat include/generated/utsrelease.h

rm -rf "$WORK/module"
cp -r "$HERE/module" "$WORK/module"
make -C "$WORK/linux-5.15.119" M="$WORK/module" modules

echo
modinfo "$WORK/module/panel-cwu50.ko" | grep -E "vermagic|filename|parm"
cp "$WORK/module/panel-cwu50.ko" "$HERE/panel-cwu50.ko"
echo "Built: $HERE/panel-cwu50.ko"
