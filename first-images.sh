#!/bin/bash
# SPDX-License-Identifier: MIT-0
# The set of images for a Pixel 10's first evening, iOS 27's kernel, all to run from RAM (run.sh IMAGE): each asks one
# question, in the order to run them, and restarts the phone by itself. None writes storage (only 6 reads its controller's
# registers), and the root is a small one in RAM whose process 1 (userland/hello) says hello and stays; there is no SpringBoard in these.
#
#   devices/frankel/first-images.sh KERNEL OUTDIR      KERNEL: MACHINE_CONFIG=FRANKEL OS_PROFILE=ios-27 make kernel
#
# Before it: make frankel_defconfig; make loader (the identity is from your own IPSW: the images are yours, never to be
# published); MKBOOTIMG= and AVBTOOL= as mkimage.sh says. macOS only: hdiutil makes the root. Nothing is sent to a phone.
#
#  1-probe        the shim alone: does fastboot boot start it, and does a picture reach the panel (one frame started)
#  2-xnu-1cpu     XNU on one core, the root in RAM; the log has to survive the restart (run.sh reads it)
#  3-xnu-8cpu     the same on all eight cores
#  4-cpm-look     the power controller asked for its state, nothing switched (lga_cpm=1)
#  5-usb          the USB port switched on: the log and a console on the computer's serial port, 5 minutes
#  6-storage-look the UFS host's registers read (ufs_native_step=1): did the boot loader leave it up; nothing is sent to it
#  7-buttons      the pads read, never written (lga_gpio=1 lga_keys=1): press volume up, volume down and power, 2 minutes
#
# hello_wait= keeps process 1 there until the timed restart: without it the run ends in the panic of its leaving.
# wdt=-1 in all: XNU's own limits on masked interrupts are a phone's to measure first, not to panic on in its first run.
set -eo pipefail
[ $# = 2 ] || { sed -n 3,22p "$0"; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=$(cd "$HERE/../.." && pwd)
abs() { case "$1" in /*) echo "$1" ;; *) echo "$PWD/$1" ;; esac; }
K=$(abs "$1") OUT=$(abs "$2") rc=
[ "$(uname)" = Darwin ] || { echo "first-images.sh: macOS only (hdiutil makes the root)" >&2; exit 2; }
[ -f "$K" ] || { echo "first-images.sh: no kernel at $K" >&2; exit 2; }
cd "$TOP"
grep -q '^CONFIG_DEVICE="frankel"' .config 2>/dev/null || { echo "first-images.sh: make frankel_defconfig first" >&2; exit 2; }
[ -f userland/hello ] || make hello
mkdir -p "$OUT"
R=$(mktemp -d "${TMPDIR:-/tmp}/frankel-root.XXXXXX")
trap 'hdiutil detach -quiet "$R/mnt" 2>/dev/null || true; rm -rf "$R"' EXIT
mkdir "$R/mnt"
hdiutil create -quiet -size 16m -fs HFSX -volname IOSROOT -layout NONE "$R/root.dmg"
hdiutil attach -quiet -nobrowse -mountpoint "$R/mnt" "$R/root.dmg"
mkdir -p "$R/mnt/sbin" "$R/mnt/dev"
cp userland/hello "$R/mnt/sbin/launchd"
hdiutil detach -quiet "$R/mnt"

"$HERE/mkimage.sh" -P 10 -K -o "$OUT/1-probe.img"
xnu() {         # xnu NAME SECS ARGS...: one image of the kernel
	name=$1 secs=$2
	shift 2
	"$HERE/mkimage.sh" -I -K -k "$K" -r "$R/root.dmg" -s "$secs" -o "$OUT/$name.img" rd=md0 wdt=-1 hello_wait=$((secs + 60)) "$@"
}
xnu 2-xnu-1cpu 60 cpus=1
xnu 3-xnu-8cpu 60 cpus=8
xnu 4-cpm-look 60 cpus=8 lga_cpm=1
xnu 5-usb 300 cpus=8 lga_cpm=3 lga_usb=5
xnu 7-buttons 120 cpus=8 lga_gpio=1 lga_keys=1
# the audit wants the configuration with the (read only) storage driver for this one; the usual one is put back after it
make -s frankel_ufs_defconfig >/dev/null
"$HERE/mkimage.sh" -I -K -U 1 -k "$K" -r "$R/root.dmg" -s 60 -o "$OUT/6-storage-look.img" rd=md0 wdt=-1 hello_wait=120 cpus=8 || rc=$?
make -s frankel_defconfig >/dev/null
[ -z "$rc" ] || exit "$rc"
(cd "$OUT" && shasum -a 256 ./*.img > SHA256SUMS)
echo "first-images.sh: $OUT: the images and SHA256SUMS; nothing was sent to a phone"
