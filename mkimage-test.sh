#!/bin/bash
# SPDX-License-Identifier: MIT-0
# What mkimage.sh and audit-image.py let through, without making an image: the two boot profiles, the ways to iOS's root, and the
# rule that no image runs more than two cores without the driver that watches the heat. The shim's build, the packers and the
# kernel are stand-ins; the configuration (tools/hakios-config.py) and the driver sources the audit reads are the common repository's.
# At the end both scripts with one check taken out, one at a time in the same small tree: each has to be caught.
# usage: devices/frankel/mkimage-test.sh     (in a checkout of scion-kernel with this repository at devices/frankel)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=${SCION_KERNEL:-$HERE/../..}
[ -f "$TOP/tools/hakios-config.py" ] || { echo "mkimage-test: no scion-kernel at $TOP (SCION_KERNEL=)" >&2; exit 2; }
TOP=$(cd "$TOP" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0 checks=0 ONLY=

# a tree like the common repository's, of links, with stand-ins for what builds and packs
tree() {        # tree DIR: with this repository's scripts copied, so that a mistake can be put into them
	mkdir -p "$1/devices/frankel" "$1/socs/lga/shim" "$1/socs/lga/configs" "$1/xnuloader" "$1/tools"
	# the configuration tool runs where it is: it reads the kernel's source, and would fetch 270 MB of it into this tree
	printf 'import os, sys\nos.execv(sys.executable, [sys.executable, "%s/tools/hakios-config.py", "--root", os.getcwd(), "--config", ".config"] + sys.argv[1:])\n' "$TOP" > "$1/tools/hakios-config.py"
	for d in configs drivers profiles docs; do [ ! -e "$TOP/$d" ] || ln -s "$TOP/$d" "$1/$d"; done
	cp "$HERE/mkimage.sh" "$HERE/audit-image.py" "$1/devices/frankel/"
	cp -R "$HERE/configs" "$1/devices/frankel/"
	cp "$HERE/device.conf" "$1/devices/frankel/"
	if [ -f "$TOP/socs/lga/soc.conf" ]; then cp -R "$TOP"/socs/lga/soc.conf "$TOP"/socs/lga/configs "$1/socs/lga/"; [ ! -d "$TOP/socs/lga/drivers" ] || cp -R "$TOP/socs/lga/drivers" "$1/socs/lga/"
	else printf 'soc lga\n' > "$1/socs/lga/soc.conf"; printf 'CONFIG_SOC="lga"\nCONFIG_HAKIOS_LGA_CPM=y\nCONFIG_HAKIOS_LGA_GPIO=y\nCONFIG_HAKIOS_LGA_SPI=y\nCONFIG_HAKIOS_LGA_I2C=y\nCONFIG_HAKIOS_LGA_SPMI=y\nCONFIG_HAKIOS_LGA_PCIE=y\nCONFIG_HAKIOS_TRUSTY=y\n' > "$1/socs/lga/configs/lga.config"; fi
	printf 'shim.bin:\n\t@true\n' > "$1/socs/lga/shim/Makefile"
	echo 'print("shim: a stand-in")' > "$1/socs/lga/shim/audit.py"
	: > "$1/xnuloader/loader.efi"; : > "$1/kernel"; : > "$1/root"
	echo 'import sys; open("line", "w").write(sys.argv[sys.argv.index("--cmdline") + 1])' > "$1/xnuloader/mkpayload.py"
	echo 'import os; open("bootline", "w").write(os.environ["BOOT_CMDLINE"])' > "$1/mkxnuimg.py"
}
config() { python3 "$TOP/tools/hakios-config.py" defconfig "$1" --root "$D" -o "$D/.config" > "$T/cfg" 2>&1 || { cat "$T/cfg"; exit 1; }; }
mk() { rm -f "$D/line" "$D/bootline"; (cd "$D" && bash devices/frankel/mkimage.sh -k kernel -r root -o out.img "$@") > "$T/out" 2>&1; }
good() {        # good WHAT "words the line has" "words it has not" -- mkimage's arguments
	what=$1 has=$2 hasnot=$3; shift 4; [[ -z $ONLY || $what == "$ONLY" ]] || return; checks=$((checks + 1)); bad=
	mk "$@" || bad="refused: $(grep -v '^mkimage.sh: nothing' "$T/out" | tail -2)"
	line=" $(cat "$D/line" 2>/dev/null) $(cat "$D/bootline" 2>/dev/null) "      # the kernel's words, then the shim's
	for w in $has; do [[ $line == *" $w "* ]] || bad="$bad; no $w"; done
	for w in $hasnot; do [[ $line != *" $w"* ]] || bad="$bad; has $w"; done
	[ -z "$bad" ] || { fails=$((fails + 1)); echo "mkimage-test: FAILED: $what: $bad"; }
}
refused() {     # refused WHAT "words of the reason" -- mkimage's arguments
	what=$1 why=$2; shift 3; [[ -z $ONLY || $what == "$ONLY" ]] || return; checks=$((checks + 1))
	if mk "$@"; then fails=$((fails + 1)); echo "mkimage-test: FAILED: $what: an image was made ($(cat "$D/line" 2>/dev/null))"
	elif ! grep -q -- "$why" "$T/out"; then fails=$((fails + 1)); echo "mkimage-test: FAILED: $what: refused, but not for \"$why\": $(tail -2 "$T/out")"
	elif [ -f "$D/line" ]; then fails=$((fails + 1)); echo "mkimage-test: FAILED: $what: refused after a payload was made"; fi
}
suite() {
	config frankel_ufs
	good "safe" "cpus=2 lga_thermal=2 lga_cpm=3 lga_usb=5 lga_wdt=60 lga_gpu=0 rd=ufsroot0 ufs_root=usb usb_disk=1 rootrw=1 adt_layer=s9" "ufs_native lga_cpufreq=3 lga_touch" -- -I -p safe -R usb
	good "daily" "cpus=8 lga_thermal=2 lga_cpm=3 lga_touch=3 lga_gpu=0 ufs_root=ram:ios ufs_native_ro=1 ufs_native_soc=lga ufs_native_step=5 rootrw=1" "ufs_native_allow ufs_root=userdata" -- -I -p daily -U 5 -R ram:ios
	good "a word over the profile's" "cpus=1 lga_touch=2" "cpus=8 lga_touch=3" -- -I -p daily -R usb cpus=1 lga_touch=2
	good "a word taken out of it" "cpus=2" "lga_sensors cpus=8" -- -I -p daily -R usb cpus=2 lga_sensors= lga_thermal=
	good "userdata, read only, as before" "ufs_root=userdata ufs_native_ro=1" "rootrw usb_disk ufs_native_allow" -- -I -U 5
	good "iOS's own partition" "ufs_root=ios ufs_native_allow=ios rootrw=1" "ufs_native_ro usb_disk" -- -I -p daily -U 5 -R own:ios
	good "USB with the phone's files at hand" "ufs_root=usb usb_disk=1 ufs_native_ro=1" "ufs_native_allow" -- -I -p safe -U 5 -R usb
	good "two cores without the temperatures" "cpus=2" "lga_thermal" -- -I -U 1 cpus=2
	printf '# a comment\n/usr/lib/cam.dylib cameracaptured\n/usr/lib/x.dylib a b\n' > "$T/inject"
	good "the root's libraries" "sweetinject=/usr/lib/cam.dylib,cameracaptured;/usr/lib/x.dylib,a,b" "" -- -I -p safe -R usb -j "$T/inject"
	good "a hang of a fed kernel" "lga_wdt=60 scion.wdt=100 scion.kick=1" "" -- -I -K -p safe -R usb -s 1800
	good "nor one whose watchdog is off" "lga_wdt=0" "scion.wdt" -- -I -p safe -R usb -s 1800 lga_wdt=0
	good "the display probe keeps the boot loader's own" "scion.probe=10" "scion.wdt" -- -P 10 -K
	config frankel_daily
	good "the profile out of the configuration" "cpus=8 lga_thermal=2 lga_touch=3" "" -- -I -R usb
	config frankel_ufs

	refused "eight cores and no temperatures" "nothing that watches the heat" -- -I -R usb cpus=8
	refused "-C and no temperatures" "nothing that watches the heat" -- -I -C -U 1
	refused "three cores and a look at the temperatures" "nothing that watches the heat" -- -I -R usb cpus=3 lga_cpm=3 lga_thermal=1
	refused "daily without its temperatures" "nothing that watches the heat" -- -I -p daily -R usb lga_thermal=
	refused "the temperatures without the power controller" "does nothing without lga_cpm=3" -- -I -p daily -R usb lga_cpm=2
	refused "eight cores in hex" "nothing that watches the heat" -- -I -R usb cpus=0x8
	refused "eight cores as a mask" "nothing that watches the heat" -- -I -R usb cpus=1 cpumask=0xff
	refused "a number of cores that is none" "cannot be said" -- -I -R usb cpus=all
	refused "a written root on userdata" "only with a root whose writes stay" -- -I -U 5 rootrw=1
	refused "writes allowed in a read-only image" "asks for storage" -- -I -U 5 -R ram:ios ufs_native_allow=userdata
	refused "the read-only mode taken off" "ufs_native_ro" -- -I -U 5 -R ram:ios ufs_native_ro=0
	refused "Android's data as iOS's own" "not a name of a partition of this port" -- -I -U 5 -R own:userdata
	refused "a slot as iOS's own" "not a name of a partition of this port" -- -I -U 5 -R own:ios_a
	refused "another name let through beside it" "this route takes ios" -- -I -U 5 -R own:ios ufs_native_allow=ios_data
	refused "a storage word beside the USB root" "asks for storage" -- -I -R usb ufs_native=4
	refused "own without storage" "goes with -U 5" -- -I -R own:ios
	refused "a profile nobody wrote" "safe or daily" -- -I -p fast -R usb
	refused "a record that is none" "not the record" -- -I -R usb -j /etc/hosts
	config frankel
	good "a hang of a short run" "scion.wdt=100" "lga_wdt" -- -I -K -s 60 cpus=1
	good "a long run nothing feeds is not cut" "lga_restart_after=300" "scion.wdt" -- -I -K -s 300 cpus=1
	refused "a USB root with the kernel that has none" "CONFIG_HAKIOS_RAM_ROOT" -- -I -R usb
}
mistake() {     # mistake FILE <text as it is> <text with the mistake> <what it is> <the check that has to catch it>
	mistakes=$((mistakes + 1))
	F=$D/devices/frankel/$1; cp "$F" "$T/was"
	python3 - "$F" "$2" "$3" <<'PY' || { uncaught=$((uncaught + 1)); return; }
import sys
path, was, bad = sys.argv[1:]
text = open(path).read()
if text.count(was) != 1:
    sys.exit("mkimage-test: the line of a mistake is not there exactly once: " + was)
open(path, "w").write(text.replace(was, bad))
PY
	before=$fails ONLY=$5; suite > "$T/mout" 2>&1; ONLY=
	if [ $fails -eq $before ]; then echo "mkimage-test: NOT CAUGHT: $4"; uncaught=$((uncaught + 1)); else echo "mkimage-test: caught: $4"; fi
	fails=$before; cp "$T/was" "$F"
}
D=$T/tree; tree "$D"; suite
n=$checks mistakes=0 uncaught=0
if [ $fails -eq 0 ]; then
	mistake audit-image.py 'CORES_WITHOUT_THERMAL = 2' 'CORES_WITHOUT_THERMAL = 8' 'eight cores with nothing that watches the heat' "eight cores and no temperatures"
	mistake audit-image.py "or 0) not in (2, 3):" "or 0) not in (1, 2, 3):" 'a look at the temperatures taken for the protection' "three cores and a look at the temperatures"
	mistake audit-image.py "    if (number(first(args, 'lga_cpm')) or 0) < 3:" "    if False:" 'a protection that cannot work' "the temperatures without the power controller"
	mistake audit-image.py "    if mask is not None:" "    if False:" 'a mask of cores not counted' "eight cores as a mask"
	mistake audit-image.py '(?!.*_[ab]$)(ios|scion|darwin)' '(?!.*_[ab]$)(ios|scion|darwin|userdata)' "Android's data written" "Android's data as iOS's own"
	mistake audit-image.py "    if first(args, 'rootrw') is not None and not" "    if False and not" 'a root mounted for writing on any partition' "a written root on userdata"
	mistake configs/boot_daily.config 'CONFIG_LGA_THERMAL=2' 'CONFIG_LGA_THERMAL=1' 'a daily profile that only looks at the heat' "daily"
	mistake configs/boot_safe.config 'CONFIG_CPUS=2' 'CONFIG_CPUS=8' 'a safe profile with eight cores' "safe"
	mistake mkimage.sh 'AUDIT="--ufs-own .,$OWN"' 'AUDIT=' "iOS's own partition not audited" "Android's data as iOS's own"
	mistake mkimage.sh '*" lga_wdt="[1-9]*) HANGS=100 ;;' '' 'a kernel that feeds the watchdog, and none started for it' "a hang of a fed kernel"
	mistake mkimage.sh '[ "$SECS" -gt 60 ] || HANGS=100' '[ "$SECS" -gt 60 ] || :' 'a short run that hangs for ever' "a hang of a short run"
	mistake mkimage.sh '[ "$SECS" -gt 60 ] || HANGS=100' 'HANGS=100' 'a long run cut after 100 s' "a long run nothing feeds is not cut"
	mistake mkimage.sh '" ufs_native_ro=1"; [' '; [' 'the read-only word left out' "daily"
fi
echo "mkimage-test: $n checks, $fails failed; $mistakes mistakes tried, $uncaught not caught"
[ $((fails + uncaught)) -eq 0 ]
