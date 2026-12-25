#!/bin/bash
# SPDX-License-Identifier: MIT-0
# The Pixel 10's boot image for one run: the Tensor G5's boot shim (socs/lga/shim: no UEFI, it starts the loader itself)
# and a payload with everything in it -- the loader, the kernel, the small root, the command line -- in an Android boot
# image of header v4 with an AVB hash footer (test key), for `fastboot boot`: the phone runs it from RAM and nothing is
# written to it. The run ends by itself after SECS seconds: with -I the kernel restarts the phone (lga_restart_after=); what
# ends a run that hangs is a watchdog of the chip, below at scion.wdt=. (loader_return_after= only tells the kernel the time
# on this phone: the loader has no timer here.)
#
#   devices/frankel/mkimage.sh [-o xnu-frankel.img] [-k kernel] [-r root.apfs] [-s SECS] [-q] [-f BASE,W,H,STRIDE] [-K] [-P HOLD]
#                              [-U STEP [-H | -F FW]] [-C] [-I [-p safe|daily] [-R ROOT] [-j ROOT.inject]] [boot-args...]
#
# -K: the shim starts a frame of the command-mode panel at each stage and each console line (scion.kick=1: README.md, "Display"),
# and the kernel's frame kicker (lga_kick=30: a frame every 33 ms, each write logged, the frame counter read back) takes over from it.
# -U STEP: the system image off the phone's own UFS, READ ONLY (README.md, "Storage"): the kernel (make frankel_ufs_defconfig) takes
# Google's host as ABL left it (ufs_native_soc=lga), as far as STEP: 1 look, 2 the link, 3 NOP OUT, 4 READ CAPACITY, 5 the GPT and
# the partitions, with `userdata` mounted as the root (system_apfs=ufs_userdata); the root (-r) is `ALONE=1 RC=rc.launchd
# userland/build.sh`'s. -H: with ufs_native_h8exit=1, the link taken out of Hibern8 first (where ABL's shutdown left a Pixel 6a's).
# -F FW: with ufs_native_cold=1, the host brought up from nothing first: the M-PHY firmware FW (ufs-phy-fw.py, from your factory image, never committed)
# goes into the payload (README.md, "Storage"); for a phone whose ABL leaves the host down, after -U 1 and -H have said so.
# audit-image.py --ufs-ro refuses any image whose command line or configuration could write to the storage.
# -C: all eight cores (cpus=8 bootcpu=7 core0=2), through the shim's PSCI.
# -I: iOS 27 (FRANKEL, MACHINE_CONFIG=FRANKEL): adds adt_layer=s9, lga_restart_after=SECS and the time now (sweetepoch=), uses cpus=8 for -C, and with -U 5 uses rd=ufsroot0 ufs_root=userdata.
# -p PROFILE: with -I, the boot arguments of configs/boot_PROFILE.config: `safe` (two cores, the heat watched, drawn by the CPU, the log on
# USB, a watchdog) or `daily`. Without -p, those of the .config (make frankel_safe_defconfig, frankel_daily_defconfig). A word given
# after the options replaces the profile's of the same name; `name=` alone takes it out.
# -R ROOT: with -I, where iOS's root is, instead of `userdata`: `usb` (an image a computer serves on the cable, tools/usb-disk.py; no -U
# needed), `ram:NAME` (the partition NAME, with -U 5): both only read, iOS's writes in RAM and gone at the restart; or `own:NAME`
# (with -U 5), a partition of iOS's own, WRITTEN: only once the owner has split the storage (docs/dual-boot.md).
# -j FILE: the record tools/ios27/pixel/build-root.sh leaves beside the root (OUT.inject): the libraries for sweetinject=.
# audit-image.py refuses more than two cores without lga_thermal=2, whoever asked for them.
# -P HOLD: the display probe instead of the run: the shim alone, no loader, kernel or root; it paints four bands over about
# eight seconds, kicks one frame with -K, holds the picture HOLD seconds and restarts the phone (scion-soc-lga's README).
#
# -f: the boot loader's framebuffer, once known (scion.fb= on the boot image's command line, read by the shim); without it
# the shim looks for it in the display controller (README.md, "Display"). The kernel is the Pixel's own configuration
# (make frankel_defconfig && make kernel: hakios-kernel); the boot-arguments default to that configuration's
# (tools/hakios-config.py args), with -v (the kernel's log on the screen) unless -q. The loader is xnuloader/loader.efi,
# built with the iPhone identity from your own IPSW (make loader): the image is yours, never to be published.
# mkxnuimg.py needs mkbootimg (AOSP) and, for the AVB footer, avbtool (AOSP external/avb): MKBOOTIMG=, AVBTOOL= or on PATH.
#
# This makes a file. It does not touch a phone: README.md says what running it takes (an unlocked boot loader: a wipe).
set -e
START=$PWD
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
cd "$ROOT"
OUT= K=$ROOT/hakios-kernel RD=$ROOT/userland/root.apfs SECS=120 VERBOSE=-v FB=
PROBE= KICK= UFS= H8= CORES= FW= IOS27= PROFILE= WHERE= INJECT= OWN=
while getopts o:k:r:s:qf:KP:U:HCF:Ip:R:j: opt; do
	case $opt in
	o) OUT=$OPTARG ;; k) K=$OPTARG ;; r) RD=$OPTARG ;; s) SECS=$OPTARG ;; q) VERBOSE= ;; f) FB=$OPTARG ;; K) KICK=scion.kick=1 ;; P) PROBE=$OPTARG ;;
	U) UFS=$OPTARG ;; H) H8=ufs_native_h8exit=1 ;; C) CORES=1 ;; F) FW=$OPTARG ;; I) IOS27=1 ;;
	p) PROFILE=$OPTARG ;; R) WHERE=$OPTARG ;; j) INJECT=$OPTARG ;;
	*) sed -n 2,45p "$0" | grep '^#'; exit 2 ;;
	esac
done
if [ -n "$CORES" ]; then
	if [ -n "$IOS27" ]; then CORES="cpus=8"; else CORES="cpus=8 bootcpu=7 core0=2"; fi
fi
shift $((OPTIND - 1))
abs() { case "$1" in /*) echo "$1" ;; *) echo "$START/$1" ;; esac; }
[ -n "$OUT" ] || OUT=$ROOT/xnu-frankel${UFS:+-ufs}.img
OUT=$(abs "$OUT") K=$(abs "$K") RD=$(abs "$RD")
case "$UFS" in "" | [1-5]) ;; *) echo "mkimage.sh: -U takes a step from 1 to 5" >&2; exit 2 ;; esac
[ -z "$H8" ] || [ -n "$UFS" ] || { echo "mkimage.sh: -H goes with -U" >&2; exit 2; }
if [ -n "$FW" ]; then
	[ -n "$UFS" ] && [ -z "$H8" ] || { echo "mkimage.sh: -F goes with -U, and not with -H" >&2; exit 2; }
	FW=$(abs "$FW")
	[ -f "$FW" ] || { echo "mkimage.sh: $FW is missing (devices/frankel/ufs-phy-fw.py)" >&2; exit 1; }
fi
if [ -n "$PROFILE$WHERE$INJECT" ] && [ -z "$IOS27" ]; then echo "mkimage.sh: -p, -R and -j go with -I" >&2; exit 2; fi
case "$PROFILE" in "" | safe | daily) ;; *) echo "mkimage.sh: -p takes safe or daily" >&2; exit 2 ;; esac
AUDIT=${UFS:+--ufs-ro .}
case "$WHERE" in
"") ;;
usb) WHERE="rd=ufsroot0 usb_disk=1 ufs_root=usb rootrw=1"; [ -n "$AUDIT" ] || AUDIT=--usb-root ;;
ram:?*) [ "$UFS" = 5 ] || { echo "mkimage.sh: -R ram:NAME goes with -U 5" >&2; exit 2; }; WHERE="rd=ufsroot0 ufs_root=$WHERE rootrw=1" ;;
own:?*) [ "$UFS" = 5 ] || { echo "mkimage.sh: -R own:NAME goes with -U 5" >&2; exit 2; }
	OWN=${WHERE#own:}; AUDIT="--ufs-own .,$OWN"; WHERE="rd=ufsroot0 ufs_root=$OWN ufs_native_allow=$OWN rootrw=1" ;;
*) echo "mkimage.sh: -R takes usb, ram:NAME or own:NAME" >&2; exit 2 ;;
esac
if [ -n "$INJECT" ]; then
	INJECT=$(abs "$INJECT")
	# its lines are LIBRARY PROGRAM...; the kernel wants LIBRARY,PROGRAM,...;... (this phone's kernel has none built in)
	INJECT=$(sed -e '/^#/d' -e '/^$/d' -e 's/  */,/g' "$INJECT" | paste -sd';' -)
	[[ $INJECT =~ ^/[A-Za-z0-9_./,\;+-]+$ ]] && [ ${#INJECT} -le 511 ] || { echo "mkimage.sh: -j: not the record of a root build" >&2; exit 1; }
	INJECT="sweetinject=$INJECT"
fi
L=xnuloader/loader.efi
[ -f socs/lga/shim/Makefile ] || { echo "mkimage.sh: no socs/lga (tools/hakios-device.py sync lga)" >&2; exit 1; }
make -s -C socs/lga/shim shim.bin
CMDLINE="${FB:+scion.fb=$FB }${KICK:+$KICK }"
if [ -n "$PROBE" ]; then
	python3 "$HERE/audit-image.py" --shim socs/lga/shim --args "scion.probe=$PROBE $CMDLINE"
	BOOT_CMDLINE="scion.probe=$PROBE ${CMDLINE% }" UEFI_TARGET=frankel python3 mkxnuimg.py -o "$OUT"
	echo "mkimage.sh: $OUT: the display probe, held $PROBE s; nothing was sent to a phone."
	exit 0
fi
for f in "$L" "$K" "$RD"; do
	[ -f "$f" ] || { echo "mkimage.sh: $f is missing (make loader, make kernel, userland/build.sh)" >&2; exit 1; }
done
ARGS="$*"
if [ -n "$UFS" ]; then
	grep -q '^CONFIG_HAKIOS_UFS=y' .config 2>/dev/null || {
		echo "mkimage.sh: -U needs a kernel made with make frankel_ufs_defconfig (and -k for it)" >&2; exit 1; }
	RO=" ufs_native_ro=1"; [ -z "$OWN" ] || RO=
	ARGS="ufs_native=4 ufs_native_soc=lga$RO ufs_native_step=$UFS${H8:+ $H8}${FW:+ ufs_native_cold=1}${CORES:+ $CORES}${ARGS:+ $ARGS}"
	if [ "$UFS" -ge 5 ] && [ -z "$WHERE" ]; then
		if [ -n "$IOS27" ]; then ARGS="$ARGS rd=ufsroot0 ufs_root=userdata"
		else ARGS="$ARGS system_apfs=ufs_userdata"; fi
	fi
	[ -z "$KICK" ] || ARGS="$ARGS lga_kick=30"
elif [ -n "$CORES$KICK" ]; then
	ARGS="$CORES${KICK:+ lga_kick=30}${ARGS:+ $ARGS}"
fi
# iOS 27's kernel restarts the phone itself after SECS, and after a panic
if [ -n "$IOS27" ]; then
	ARGS="adt_layer=s9 lga_restart_after=$SECS sweetepoch=$(date +%s)${WHERE:+ $WHERE}${INJECT:+ $INJECT}${ARGS:+ $ARGS}"
	# the profile's arguments, or the .config's own, with this image's over them
	if [ -n "$PROFILE" ]; then set -- --defconfig "frankel_${PROFILE}_defconfig"; else set --; fi
	ARGS=$(python3 tools/hakios-config.py args "$@" --with "$ARGS")
elif [ -z "$*" ] && [ -z "$UFS" ]; then
	# the arguments of the configuration made here, which must be this phone's (make frankel_defconfig)
	grep -q '^CONFIG_DEVICE="frankel"' .config 2>/dev/null || {
		echo "mkimage.sh: .config is not the Pixel 10's: make frankel_defconfig first, or give the boot-arguments" >&2; exit 1; }
	ARGS="${ARGS:+$ARGS }$(python3 tools/hakios-config.py args)"
fi
ARGS="${VERBOSE:+$VERBOSE }$ARGS"
# the kernel's line holds 607 characters and loses its tail without a word; the loader adds a few of its own
[ ${#ARGS} -le 560 ] || { echo "mkimage.sh: ${#ARGS} characters of boot arguments: the kernel's line holds 607" >&2; exit 1; }
# What ends a run that hangs. The boot loader's two watchdogs are stopped by the shim, and lga_restart_after= needs a kernel whose
# timers still run. So the shim is told to start one again with 100 s, the most its counter holds (scion.wdt=100); a kernel with lga_wdt=N
# takes it over when its drivers start. Only where the run is then not cut: with lga_wdt=, or when it is over before that time.
HANGS=
case " $ARGS " in *" lga_wdt=0 "*) ;; *" lga_wdt="[1-9]*) HANGS=100 ;; esac
[ -n "$HANGS" ] || [ -z "$IOS27" ] || [ "$SECS" -gt 60 ] || HANGS=100
if [ -n "$HANGS" ]; then CMDLINE="scion.wdt=$HANGS $CMDLINE"
else echo "mkimage.sh: a run of $SECS s without lga_wdt=: if it hangs, only a hand on Power ends it, and that can cost the log"; fi
python3 "$HERE/audit-image.py" --shim socs/lga/shim --config .config $AUDIT ${FW:+--firmware "$FW"} --args "$ARGS $CMDLINE"
P=$(mktemp "${TMPDIR:-/tmp}/frankel-payload.XXXXXX")
trap 'rm -f "$P"' EXIT
python3 xnuloader/mkpayload.py -o "$P" loader.efi="$L" kernel="$K" ramdisk="$RD" ${FW:+ufsphyfw="$FW"} \
	--cmdline "loader_return_after=$SECS epoch=$(date +%s) $ARGS" >/dev/null
BOOT_CMDLINE="${CMDLINE% }" UEFI_TARGET=frankel python3 mkxnuimg.py -p "$P" -o "$OUT"
echo "mkimage.sh: $OUT; boot-args: $ARGS; the run returns after $SECS s"
echo "mkimage.sh: nothing was sent to a phone. Running it needs an unlocked boot loader, and unlocking wipes the phone (README.md)."
