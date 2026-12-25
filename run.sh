#!/bin/bash
# SPDX-License-Identifier: MIT-0
# One run of an image on a Pixel 10, from RAM, and the run's log back: the loop for working on this port with a phone on
# a cable. Android on the phone is not touched: the image is sent with `fastboot boot`, which runs it from RAM; the run
# ends in a restart (the kernel's own: lga_restart_after=, or a panic's; the chip's watchdog's; last of all, you holding
# Power), the phone starts Android again, and this script takes the last run's console out of Android's pstore.
#
#   devices/frankel/run.sh [-d RUNS] [-w SECS] [-n] IMAGE
#
#   IMAGE     a boot image mkimage.sh made (64 MiB, "ANDROID!")
#   -d RUNS   where runs are kept (default ./runs): RUNS/<time>-<image>/ gets image.sha256, phone.txt, fastboot.txt and
#             console-ramoops.txt (the shim's lines, then the kernel's whole console), or how.txt saying why there is none
#   -w SECS   how long to wait for Android to come back after the image was sent (default 900)
#   -n        only look: say what state the phone is in and what would be sent; nothing is sent
#
# What this script sends to a phone, and nothing else: `adb reboot bootloader`, `fastboot getvar`, `fastboot boot IMAGE`,
# `fastboot reboot` (when the boot loader refused the image, and once if the phone comes back into fastboot instead of
# Android), and before and after the run `adb shell` reads and `adb bugreport`. It never unlocks, locks, flashes, erases or formats anything and never selects a slot: run-test.sh fails if
# one of those words gets into it. It refuses a phone that is not a frankel, and one whose boot loader is locked (it
# says so and stops: unlocking is yours to decide, and it wipes the phone: FIRST-TEST.md).
#
# The log: Android keeps the previous start's console (ramoops, the zone the shim and the kernel wrote) as
# /sys/fs/pstore/console-ramoops-0, which only root reads. So: read it directly if this adb can (a rooted phone, or
# `su`), else out of `adb bugreport`, whose "LAST KMSG" section is that file (a minute or two). Not run on a phone yet:
# whether the RAM survives the restart, and whether the boot loader leaves the zone alone, are what the first run says. On
# a Pixel 10 Pro it survives the kernel's own restart, a panic's and the watchdog's, and not the one of a long press of
# Power, which switches the chip's supplies off (Anders Madsen's port, from its logs): so Power is the last resort.
# A phone warmer than 40 degrees, or with less than 30 % in its battery, is told and nothing is sent.
# Exit: 0 the run and its log; 3 the image was sent and Android came back, but there is no log of it; anything else is an error.
set -eu
RUNS=runs WAIT=900 LOOK=
while getopts d:w:n opt; do
	case $opt in
	d) RUNS=$OPTARG ;; w) WAIT=$OPTARG ;; n) LOOK=1 ;;
	*) sed -n 2,26p "$0"; exit 2 ;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || { sed -n 2,26p "$0"; exit 2; }
IMG=$1
HERE=$(cd "$(dirname "$0")" && pwd)
say() { echo "run.sh: $*"; }
die() { echo "run.sh: $*" >&2; exit 1; }
command -v adb >/dev/null && command -v fastboot >/dev/null || die "adb and fastboot (Android platform-tools) have to be on PATH"

# the image: what mkimage.sh makes, and nothing else gets sent
[ -f "$IMG" ] || die "$IMG is not a file"
[ "$(head -c 8 "$IMG")" = 'ANDROID!' ] || die "$IMG is not an Android boot image (mkimage.sh makes one)"
size=$(wc -c < "$IMG" | tr -d ' ')
[ "$size" -eq 67108864 ] || die "$IMG is $size bytes: mkimage.sh's images are 67108864 (64 MiB, the phone's boot partition's size)"
sum=$( (shasum -a 256 "$IMG" 2>/dev/null || sha256sum "$IMG") | cut -d' ' -f1)

var() { fastboot getvar "$1" 2>&1 | sed -n "s/^$1: *//p" | head -1; }
in_fastboot() { [ "$(fastboot devices 2>/dev/null | grep -c 'fastboot$')" -eq 1 ]; }
# the boot loader's own book of the two slots: read, never set
slots() { for s in a b; do for v in slot-successful slot-unbootable slot-retry-count; do echo "$v:$s: $(var $v:$s)"; done; done; }
in_android() { [ "$(adb get-state 2>/dev/null)" = device ]; }
phones() { echo $(( $(fastboot devices 2>/dev/null | grep -c 'fastboot$') + $(adb devices 2>/dev/null | grep -c 'device$') )); }

n=$(phones)
[ "$n" -eq 1 ] || die "$n phones on USB: exactly one has to be there (in Android with USB debugging allowed, or in fastboot)"
if in_android; then
	dev=$(adb shell getprop ro.product.device | tr -d '\r')
	[ "$dev" = frankel ] || die "the phone says it is \"$dev\", not frankel: nothing sent"
	say "frankel in Android ($(adb shell getprop ro.build.id | tr -d '\r'))"
	# Android looks after the heat and the battery; our kernels do not yet. So start cool and charged
	battery=$(adb shell dumpsys battery 2>/dev/null | tr -d '\r')
	level=$(echo "$battery" | sed -n 's/^ *level: *\([0-9][0-9]*\)$/\1/p' | head -1)
	tenths=$(echo "$battery" | sed -n 's/^ *temperature: *\([0-9][0-9]*\)$/\1/p' | head -1)
	say "battery: ${level:-?} %, ${tenths:-?} tenths of a degree"
	[ "${tenths:-0}" -le 400 ] || die "the phone is warm: let it lie until it is under 40 degrees. Nothing sent"
	[ "${level:-100}" -ge 30 ] || die "the battery is under 30 %: charge it first. Nothing sent"
	if [ -n "$LOOK" ]; then
		say "-n: would restart it into fastboot and send $IMG (sha256 $sum); nothing sent"
		exit 0
	fi
	say "restarting it into fastboot"
	adb reboot bootloader
	i=0
	until in_fastboot; do
		i=$((i + 1))
		[ $i -le 60 ] || die "the phone did not come up in fastboot within 60 s"
		sleep 1
	done
fi
in_fastboot || die "the phone is neither in Android (adb) nor in fastboot"
product=$(var product)
[ "$product" = frankel ] || die "fastboot says the product is \"$product\", not frankel: nothing sent"
unlocked=$(var unlocked)
if [ "$unlocked" != yes ]; then
	die "the boot loader is locked (unlocked: $unlocked): it would refuse the image. This script never changes that: FIRST-TEST.md says what it costs"
fi
if [ -n "$LOOK" ]; then
	say "-n: frankel in fastboot, boot loader open; would send $IMG (sha256 $sum); nothing sent"
	exit 0
fi

DIR=$RUNS/$(date -u +%Y%m%d-%H%M%S)-$(basename "$IMG" .img)
mkdir -p "$DIR"
echo "$sum  $(basename "$IMG")" > "$DIR/image.sha256"
# (no serial number: nothing that names the phone is kept)
{
	echo "product: $product"
	echo "unlocked: $unlocked"
	for v in version-bootloader current-slot max-download-size; do echo "$v: $(var $v)"; done
	slots
} > "$DIR/phone.txt"
SLOT=$(sed -n 's/^current-slot: *_*//p' "$DIR/phone.txt")
other=b; [ "$SLOT" != b ] || other=a
if [ "$(var slot-successful:$other)" = no ] || [ "$(var slot-unbootable:$other)" = yes ]; then
	say "NOTE: the boot loader does not call slot $other good. If slot $SLOT ever stops starting, the phone has nothing to fall back on:"
	say "      FIRST-TEST.md, \"Both slots\", first"
fi
say "sending $IMG (sha256 $sum) to run from RAM"
if ! fastboot boot "$IMG" > "$DIR/fastboot.txt" 2>&1; then
	cat "$DIR/fastboot.txt" >&2
	say "the boot loader refused the image; nothing has changed on the phone. Restarting it into Android"
	fastboot reboot >> "$DIR/fastboot.txt" 2>&1 || true
	echo "refused by the boot loader: fastboot.txt" > "$DIR/how.txt"
	exit 1
fi
say "sent. The run ends by itself (mkimage.sh -s; a hang: the chip's watchdog, within two minutes). Hot to the hand: hold Power at once."
say "Otherwise hands off: only when the screen has stood still for 5 minutes longer than the run was to last, hold Power until it goes black, then let go."
say "That kind of restart loses the log in RAM: photograph the screen first"
say "waiting up to $WAIT s for Android"
i=0 left= back=
until in_android && [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; do
	i=$((i + 5))
	if ! in_fastboot; then
		left=1
	elif [ -n "$left" ] || [ $i -gt 60 ]; then
		# not Android but fastboot: the boot loader has given up on something. Written down, then one try, no more
		if [ -n "$back" ]; then
			echo "the phone came back into fastboot, twice: after.txt" > "$DIR/how.txt"
			die "the phone came back into fastboot again. STOP: send nothing more, change nothing; $DIR/after.txt and a photograph of the screen say why"
		fi
		back=1 left=
		{ echo "current-slot: $(var current-slot)"; slots; } > "$DIR/after.txt"
		say "the phone is in fastboot, not in Android (its book of the slots: $DIR/after.txt). Restarting it into Android, once"
		fastboot reboot >> "$DIR/fastboot.txt" 2>&1 || true
	fi
	if [ $i -gt "$WAIT" ]; then
		echo "Android did not come back within $WAIT s" > "$DIR/how.txt"
		die "Android did not come back within $WAIT s. Photograph the screen, then hold Power until it goes black and let go. If it asks to \"Try again\" or to reset: Try again. The log by hand, once Android is there: adb bugreport"
	fi
	sleep 5
done
now=$(adb shell getprop ro.boot.slot_suffix 2>/dev/null | tr -d '\r_')
if [ -n "$now" ] && [ -n "$SLOT" ] && [ "$now" != "$SLOT" ]; then
	echo "slot after the run: $now, before it: $SLOT" >> "$DIR/phone.txt"
	say "STOP: Android came back from slot $now, before the run it was $SLOT: the boot loader has given up on $SLOT. No more images until that is understood"
fi

LOG=$DIR/console-ramoops.txt
P=/sys/fs/pstore/console-ramoops-0
if adb shell "cat $P" > "$LOG" 2>/dev/null && [ -s "$LOG" ]; then
	echo "read directly: adb shell cat $P" > "$DIR/how.txt"
elif adb shell "su -c 'cat $P'" > "$LOG" 2>/dev/null && [ -s "$LOG" ]; then
	echo "read with su: adb shell su -c 'cat $P'" > "$DIR/how.txt"
else
	say "this adb may not read pstore: taking a bug report for its LAST KMSG section, a minute or two"
	rm -f "$LOG"
	if adb bugreport "$DIR/bugreport.zip" > "$DIR/bugreport.txt" 2>&1 && python3 "$HERE/last-kmsg.py" "$DIR/bugreport.zip" > "$LOG"; then
		echo "out of adb bugreport's LAST KMSG section (bugreport.zip is kept beside this file: it holds much else of the phone's; delete it when done)" > "$DIR/how.txt"
	else
		rm -f "$LOG"
		echo "no console: neither pstore nor the bug report had the last start's (bugreport.txt)" > "$DIR/how.txt"
		say "the image was sent and Android came back, but there is no log of the run: $(cat "$DIR/how.txt")"
		say "that alone does not mean the run failed: this phone is not known to keep its log through a restart. Go by the screen (photographs)"
		exit 3
	fi
fi
if ! grep -a -q -F -e 'shim:' -e 'Darwin Kernel Version' "$LOG"; then
	mv "$LOG" "$DIR/other-start.txt"
	echo "no console of the run: the last start's is another's (other-start.txt), Android's own if it started twice" > "$DIR/how.txt"
	say "Android came back, but the log it kept is not our image's: $DIR/other-start.txt. That says nothing about the run: go by the screen (photographs)"
	exit 3
fi
say "$(wc -l < "$LOG" | tr -d ' ') lines in $LOG ($(cat "$DIR/how.txt" | cut -d: -f1))"
for mark in 'shim:' 'xnuloader' 'Darwin Kernel Version' 'lga_wdt:' 'lga_restart:' 'panic('; do
	c=$(grep -a -c -F "$mark" "$LOG" || true)
	say "  $c line(s) with \"$mark\""
done
