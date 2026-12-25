#!/bin/bash
# SPDX-License-Identifier: MIT-0
# The set of images for a Pixel 10's first runs, iOS 27's kernel, all to run from RAM (run.sh IMAGE): each asks one
# question, in the order to run them, and restarts the phone by itself. None writes storage (only 6 reads its controller's
# registers), none switches a supply on, and the root is a small one in RAM whose process 1 (userland/hello) says hello and
# stays; there is no SpringBoard in these.
#
#   devices/frankel/first-images.sh KERNEL OUTDIR      KERNEL: MACHINE_CONFIG=FRANKEL OS_PROFILE=ios-27 make kernel
#
# Before it: make frankel_defconfig; make loader (the identity is from your own IPSW: the images are yours, never to be
# published); MKBOOTIMG= and AVBTOOL= as mkimage.sh says. macOS only: hdiutil makes the root. Nothing is sent to a phone.
# KERNEL_COMMIT= is written into OUTDIR/README.txt, which lists what was made: the order, the questions, the arguments.
#
#  1-probe        the shim alone: does fastboot boot start it, and does a picture reach the panel (one frame started)
#  2-xnu-1cpu     XNU, the root in RAM; the log has to survive the restart (run.sh reads it)
#  2b-watchdog    a run that is made to look hung: the kernel arms the chip's watchdog and never feeds it (lga_wdt_test=1).
#                 The phone has to restart by itself about 20 seconds into the kernel, and the log has to survive that too.
#                 From 3 on every image has that watchdog, fed (lga_wdt=60): it is what ends a run that hangs
#  3-buttons      the pads read, never written (lga_gpio=1 lga_keys=1): press volume up, volume down and power, 2 minutes
#  4-cpm-look     the power controller asked for its state, nothing switched (lga_cpm=1)
#  5-usb          the USB port switched on: the log and a console on the computer's serial port, 5 minutes; the USB-C
#                 connector only read (lga_usbc=1), which says whether the data pins have a way out; the motor left alone.
#                 lga_gpio=2 is for the bus of the USB repeater: without it its two pads cannot be turned over to the bus
#  6-storage-look the UFS host's registers read (ufs_native_step=1): did the boot loader leave it up; nothing is sent to it
#  7-sensors-look do the motion chip and the compass have power, and do they answer; no supply is switched (lga_sensors=1)
#  8-thermal-look one question to each temperature sensor (lga_thermal=1)
#  9-thermal-1cpu the temperatures once a second, with the limits and the shutdown on (lga_thermal=2), one core, 1 minute
#  10-xnu-2cpu    two cores for 20 seconds, the temperatures still read
#  HOLD-11-xnu-8cpu   all eight for 20 seconds: not before 9 and 10 showed temperatures that settle
#
# One core in all but the last two, because of the heat. Nothing in this kernel protects the phone while lga_thermal is off,
# and this chip was measured from 40 to 103 degrees in two seconds with eight busy cores (docs/pixel10-thermal.md of
# scion-kernel). A core that spins where it should sleep is a busy one, and nobody has seen yet that ours sleep on this
# phone. So eight only with the driver that reads the temperatures and switches the phone off, and after its readings were
# seen. A kernel without it (before scion-kernel #1038) gets one last image, 8-xnu-2cpu: two cores for 20 seconds, no more.
#
# hello_wait= keeps process 1 there until the timed restart: without it the run ends in the panic of its leaving.
# wdt=-1 in all: XNU's own limits on masked interrupts are a phone's to measure first, not to panic on in its first run.
# lga_usb=0 where lga_cpm=3 is there for something else: the USB port would come up by itself. 9 to 11 leave it on (5 has been
# seen by then): their log comes over the cable too, and those are the ones to watch live.
# lga_panel= in all but the last three: the panel's driver would send it the commands for 120 Hz by itself. 0 in 2 and 2b, whose
# question is the kernel alone; 1 after that: the panel is asked who it is and told nothing.
set -eo pipefail
[ $# = 2 ] || { sed -n 3,40p "$0"; exit 2; }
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

cat > "$OUT/README.txt" <<EOF2
Pixel 10 (frankel), the first runs. One image at a time, in this order, each from RAM: devices/frankel/run.sh IMAGE
Never flash one. Stop at the first that fails and read its log; devices/frankel/FIRST-TEST.md says what is good.
These carry the builder's own iPhone identity: not to be published or sent to anybody.
kernel: ${KERNEL_COMMIT:-(KERNEL_COMMIT was not given)}, sha256 $(shasum -a 256 "$K" | cut -d' ' -f1)
EOF2
note() {        # note NAME SECS QUESTION ARGS...
	{ printf '\n%s.img (%s s)\n  %s\n' "$1" "$2" "$3"; shift 3; printf '  %s\n' "$*"; } >> "$OUT/README.txt"
}
COMMON="rd=md0 wdt=-1"
xnu() {         # xnu NAME SECS QUESTION ARGS...: one image of the kernel
	name=$1 secs=$2
	note "$1" "$2" "$3" $COMMON "${@:4}"
	shift 3
	"$HERE/mkimage.sh" -I -K -k "$K" -r "$R/root.dmg" -s "$secs" -o "$OUT/$name.img" $COMMON hello_wait=$((secs + 60)) "$@"
}

note 1-probe 20 "Does fastboot boot take our image, and does a picture reach the panel?" "(the shim alone, no kernel)"
"$HERE/mkimage.sh" -P 10 -K -o "$OUT/1-probe.img"
xnu 2-xnu-1cpu 60 "Does XNU start, and does its log live through the restart?" cpus=1 lga_panel=0
xnu 2b-watchdog 60 "Does the chip end a run that hangs, about 20 s into the kernel, and does the log live through that? Good: no lga_restart: line." \
	cpus=1 lga_panel=0 lga_wdt=20 lga_wdt_test=1
COMMON="$COMMON lga_wdt=60"
xnu 3-buttons 120 "Do the keys read right? Press volume up, volume down and power in turn, briefly." cpus=1 lga_panel=1 lga_gpio=1 lga_keys=1
xnu 4-cpm-look 60 "Does the power controller answer?" cpus=1 lga_panel=1 lga_cpm=1
xnu 5-usb 300 "Do the kernel's log and console come over the cable? Put it straight into the computer." \
	cpus=1 lga_panel=1 lga_cpm=3 lga_usb=5 lga_spmi=2 lga_gpio=2 lga_i2c=3 lga_usbc=1 lga_haptic=0
# the audit wants the configuration with the (read only) storage driver for this one; the usual one is put back after it
note 6-storage-look 60 "Did the boot loader leave the storage's controller running?" $COMMON cpus=1 lga_panel=1 ufs_native=4 ufs_native_soc=lga ufs_native_ro=1 ufs_native_step=1
make -s frankel_ufs_defconfig >/dev/null
"$HERE/mkimage.sh" -I -K -U 1 -k "$K" -r "$R/root.dmg" -s 60 -o "$OUT/6-storage-look.img" $COMMON hello_wait=120 cpus=1 lga_panel=1 || rc=$?
make -s frankel_defconfig >/dev/null
[ -z "$rc" ] || exit "$rc"
xnu 7-sensors-look 60 "Do the motion chip and the compass have power, and do they answer?" \
	cpus=1 lga_panel=1 lga_cpm=3 lga_usb=0 lga_gpio=2 lga_sensors=1 lga_sensors_chips=3
if grep -q lga_thermal_watch "$K"; then
	xnu 8-thermal-look 30 "Does every temperature sensor answer, with 25 to 60 degrees from a cool phone?" cpus=1 lga_panel=1 lga_cpm=3 lga_usb=0 lga_thermal=1
	xnu 9-thermal-1cpu 60 "Do the temperatures settle, and is the one core idle when it has nothing to do?" \
		cpus=1 lga_cpm=3 lga_thermal=2 lga_thermal_watch=1
	xnu 10-xnu-2cpu 20 "Does a second core start, and do both rest? Only if 9 settled." cpus=2 lga_cpm=3 lga_thermal=2 lga_thermal_watch=1
	xnu HOLD-11-xnu-8cpu 20 "Do all eight start? NOT before the logs of 9 and 10 were read: idle cores, and temperatures that settle." \
		cpus=8 lga_cpm=3 lga_thermal=2 lga_thermal_watch=1
else
	echo "first-images.sh: this kernel does not read the temperatures (no lga_thermal_watch): two cores for 20 s at most"
	xnu 8-xnu-2cpu 20 "Does a second core start? Only if the phone stayed cool to the hand in 2 to 7; nothing in this kernel watches the heat." cpus=2
fi
(cd "$OUT" && shasum -a 256 ./*.img > SHA256SUMS)
echo "first-images.sh: $OUT: the images, README.txt and SHA256SUMS; nothing was sent to a phone"
