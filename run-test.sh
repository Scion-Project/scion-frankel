#!/bin/bash
# SPDX-License-Identifier: MIT-0
# run.sh against a made-up phone: an `adb` and a `fastboot` that keep a phone's state in files and write down every
# call. No phone is involved. Checks what run.sh sends in each case (and that it sends nothing when it must not), that
# the log comes back by each of its three ways, that nothing naming the phone is kept, that the words of the commands it
# may never use are not in it, and that copies of run.sh with one check taken out are caught.
# usage: devices/frankel/run-test.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
fails=0 checks=0
ok() { checks=$((checks + 1)); if ! eval "$1"; then fails=$((fails + 1)); echo "run-test: FAILED: $2 [$1]"; fi; }

cat > "$T/bin/adb" <<'FAKE'
#!/bin/bash
F=$FAKE; echo "adb $*" >> "$F/calls"; st=$(cat "$F/state")
[ -f "$F/others" ] && LOG='[    0.000000] Booting Linux on physical CPU 0x0000000000' ||
LOG='shim: hello
Darwin Kernel Version 25.5.0
lga_restart: restart (PSCI 84000009)'
case "$1" in
get-state) [ "$st" = android ] && echo device || { echo "error: no devices/emulators found" >&2; exit 1; } ;;
devices) echo "List of devices attached"; [ "$st" = android ] && printf 'SERIAL123\tdevice\n'; [ -f "$F/second" ] && printf 'OTHER9\tdevice\n'; true ;;
reboot) [ "$2" = bootloader ] && echo fastboot > "$F/state" ;;
shell)
	shift
	case "$*" in
	"getprop ro.product.device") cat "$F/device" ;;
	"getprop ro.build.id") echo CP3A.261005.005 ;;
	"getprop sys.boot_completed") echo 1 ;;
	"getprop ro.boot.slot_suffix") echo "_$(cat "$F/slot" 2>/dev/null || echo a)" ;;
	"dumpsys battery") printf 'Current Battery Service state:\r\n  level: %s\r\n  temperature: %s\r\n' "$(cat "$F/level" 2>/dev/null || echo 80)" "$(cat "$F/tenths" 2>/dev/null || echo 270)" ;;
	"cat /sys/fs/pstore/console-ramoops-0") [ "$(cat "$F/pstore")" = direct ] && echo "$LOG" || { echo "cat: Permission denied" >&2; exit 1; } ;;
	"su -c 'cat /sys/fs/pstore/console-ramoops-0'") [ "$(cat "$F/pstore")" = su ] && echo "$LOG" || { echo "/system/bin/sh: su: inaccessible or not found" >&2; exit 127; } ;;
	*) echo "fake adb: shell $*?" >&2; exit 9 ;;
	esac ;;
bugreport)
	d=$(mktemp -d)
	{ echo "== dumpstate: 2026-12-22 10:00:00"; echo "------ KERNEL LOG (dmesg) ------"; echo "[    0.000000] Booting Linux"; echo
	  if [ "$(cat "$F/pstore")" = bugreport ]; then echo "------ LAST KMSG (/sys/fs/pstore/console-ramoops-0) ------"; echo "$LOG"; echo
	  elif [ "$(cat "$F/pstore")" = empty ]; then echo "------ LAST KMSG (/sys/fs/pstore/console-ramoops-0) ------"; echo "*** /sys/fs/pstore/console-ramoops-0: No such file or directory"; echo; fi
	  echo "------ 0.004s was the duration of 'LAST KMSG' ------"; echo "------ LAST LOGCAT (logcat -L) ------"; echo "serial SERIAL123"; } > "$d/bugreport-frankel-x.txt"
	echo 2.0 > "$d/version.txt"
	(cd "$d" && python3 -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.write('bugreport-frankel-x.txt'); z.write('version.txt')" "$2")
	rm -rf "$d" ;;
*) echo "fake adb: $1?" >&2; exit 9 ;;
esac
FAKE
cat > "$T/bin/fastboot" <<'FAKE'
#!/bin/bash
F=$FAKE; echo "fastboot $*" >> "$F/calls"; st=$(cat "$F/state")
case "$1" in
devices) [ "$st" = leaving ] && { echo fastboot > "$F/state"; exit 0; }
	[ "$st" = fastboot ] && printf 'SERIAL123\tfastboot\n'; true ;;
getvar)
	[ "$st" = fastboot ] || { echo "< waiting for any device >" >&2; exit 1; }
	case "$2" in
	product) v=$(cat "$F/product") ;; unlocked) v=$(cat "$F/unlocked") ;; serialno) v=SERIAL123 ;;
	version-bootloader) v=frankel-16.0-1234 ;; current-slot) v=a ;; max-download-size) v=0x10000000 ;;
	slot-successful:b) v=$(cat "$F/b-good" 2>/dev/null || echo yes) ;; slot-successful:a) v=yes ;; slot-unbootable:*) v=no ;; slot-retry-count:*) v=3 ;;
	*) v= ;;
	esac
	echo "$2: $v" >&2; echo "Finished. Total time: 0.001s" >&2 ;;
boot)
	if [ "$(cat "$F/boot")" = ok ]; then echo "Sending 'boot.img' (65536 KB) OKAY" >&2; echo "Booting OKAY" >&2; echo android > "$F/state"
	elif [ "$(cat "$F/boot")" != refuse ]; then echo "Booting OKAY" >&2; echo leaving > "$F/state"     # once or always: it comes back here
	else echo "FAILED (remote: 'image verification failed')" >&2; exit 1; fi ;;
reboot) if [ "$(cat "$F/boot")" = always ]; then echo leaving > "$F/state"; else echo android > "$F/state"; fi ;;
*) echo "fake fastboot: $1?" >&2; exit 9 ;;
esac
FAKE
printf '#!/bin/sh\nexit 0\n' > "$T/bin/sleep"         # a made-up phone keeps nobody waiting
chmod +x "$T/bin/adb" "$T/bin/fastboot" "$T/bin/sleep"
export PATH="$T/bin:$PATH"

# an image as mkimage.sh makes them (the magic, 64 MiB), sparse
python3 - "$T/good.img" "$T/short.img" "$T/other.img" <<'PY'
import sys
for path, magic, size in ((sys.argv[1], b'ANDROID!', 67108864), (sys.argv[2], b'ANDROID!', 67108863), (sys.argv[3], b'NOTANDRO', 67108864)):
    with open(path, 'wb') as f:
        f.write(magic)
        f.truncate(size)
PY

phone() {       # phone STATE DEVICE PRODUCT UNLOCKED BOOT PSTORE: a new made-up phone
	export FAKE="$T/phone"
	rm -rf "$FAKE" "$T/runs"
	mkdir -p "$FAKE"
	echo "$1" > "$FAKE/state"; echo "$2" > "$FAKE/device"; echo "$3" > "$FAKE/product"; echo "$4" > "$FAKE/unlocked"
	echo "$5" > "$FAKE/boot"; echo "$6" > "$FAKE/pstore"; : > "$FAKE/calls"
}
run() { bash "${RUN:-$HERE/run.sh}" -d "$T/runs" -w 10 "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; }
rc() { cat "$T/rc"; }
sent() { grep -c "^$1" "$FAKE/calls"; }
logs() { cat "$T"/runs/*/console-ramoops.txt 2>/dev/null; }

suite() {
	# from Android, pstore readable: into fastboot, the image, the log
	phone android frankel frankel yes ok direct; run "$T/good.img"
	ok '[ "$(rc)" = 0 ]' "a run from Android ends well"
	ok '[ "$(sent "adb reboot bootloader")" = 1 ] && [ "$(sent "fastboot boot $T/good.img")" = 1 ]' "one restart into fastboot, one boot of the image"
	ok '[ "$(logs | wc -l | tr -d " ")" = 3 ] && logs | grep -q "lga_restart: restart"' "the log is the pstore file"
	ok 'grep -q "^read directly" "$T"/runs/*/how.txt' "how.txt says it was read directly"
	ok 'grep -q "  good.img$" "$T"/runs/*/image.sha256 && grep -q "^product: frankel" "$T"/runs/*/phone.txt' "the image's sum and the phone's facts are kept"
	ok '! grep -rq SERIAL123 "$T/runs" && ! grep -q "getvar serialno\|getvar all" "$FAKE/calls"' "the serial number is neither asked for nor kept"
	ok '! grep -v "^adb \(get-state\|devices\|reboot bootloader\|shell \)\|^fastboot \(devices\|getvar \|boot \)" "$FAKE/calls" | grep -q .' "nothing else was sent"

	# from fastboot, no root: the bug report's LAST KMSG
	phone fastboot frankel frankel yes ok bugreport; run "$T/good.img"
	ok '[ "$(rc)" = 0 ] && [ "$(sent "adb reboot")" = 0 ] && [ "$(sent "fastboot boot")" = 1 ]' "a run from fastboot: no restart first"
	ok '[ "$(logs | wc -l | tr -d " ")" = 3 ] && logs | grep -q "Darwin Kernel" && ! logs | grep -q "Booting Linux\|duration\|SERIAL"' "the log is the bug report's LAST KMSG section and nothing around it"
	ok 'grep -q "^out of adb bugreport" "$T"/runs/*/how.txt' "how.txt says it came out of the bug report"

	# su
	phone fastboot frankel frankel yes ok su; run "$T/good.img"
	ok '[ "$(rc)" = 0 ] && grep -q "^read with su" "$T"/runs/*/how.txt && [ "$(sent "adb bugreport")" = 0 ]' "with su there is no bug report"

	# no console anywhere: said, and told apart from both a success and an error (3)
	phone fastboot frankel frankel yes ok empty; run "$T/good.img"
	ok '[ "$(rc)" = 3 ] && grep -q "^no console" "$T"/runs/*/how.txt && [ ! -e "$(echo "$T"/runs/*/console-ramoops.txt)" ]' "no console is exit 3, with no empty log left"
	ok 'grep -q "does not mean the run failed" "$T/out"' "... and it says that is not a failed run"
	phone fastboot frankel frankel yes ok none; run "$T/good.img"
	ok '[ "$(rc)" = 3 ] && grep -q "^no console" "$T"/runs/*/how.txt' "a bug report without the section is exit 3"

	# not this phone, locked, two phones, no phone: nothing is sent
	phone android blazer frankel yes ok direct; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "adb reboot")" = 0 ] && [ "$(sent "fastboot boot")" = 0 ]' "another phone in Android: not even restarted"
	phone fastboot frankel blazer yes ok direct; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "fastboot boot")" = 0 ]' "another product in fastboot: no image"
	phone fastboot frankel frankel no ok direct; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "fastboot boot")" = 0 ] && grep -q "locked" "$T/out"' "a locked boot loader: no image, and it says why"
	ok '! grep -q "^fastboot \(flashing\|oem\)" "$FAKE/calls"' "... and no attempt to open it"
	phone android frankel frankel yes ok direct; touch "$FAKE/second"; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "adb reboot")" = 0 ]' "two phones: none is touched"
	phone gone frankel frankel yes ok direct; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "fastboot boot")" = 0 ]' "no phone: nothing"

	# not an image of ours: no call at all
	phone fastboot frankel frankel yes ok direct; run "$T/short.img"
	ok '[ "$(rc)" != 0 ] && [ ! -s "$FAKE/calls" ]' "an image a byte short: the phone is not even asked"
	phone fastboot frankel frankel yes ok direct; run "$T/other.img"
	ok '[ "$(rc)" != 0 ] && [ ! -s "$FAKE/calls" ]' "a file that is no boot image: the phone is not even asked"
	phone fastboot frankel frankel yes ok direct; run "$T/nothing-here.img"
	ok '[ "$(rc)" != 0 ] && [ ! -s "$FAKE/calls" ]' "no file: the phone is not even asked"

	# the boot loader refuses the image: back to Android, said
	phone fastboot frankel frankel yes refuse direct; run "$T/good.img"
	ok '[ "$(rc)" != 0 ] && [ "$(sent "fastboot reboot")" = 1 ] && grep -q "^refused" "$T"/runs/*/how.txt' "a refused image: one fastboot reboot, how.txt says refused"

	# it comes back into fastboot instead of Android: written down, restarted once, never twice
	phone fastboot frankel frankel yes once direct; run "$T/good.img"
	ok '[ "$(rc)" = 0 ] && [ "$(sent "fastboot reboot")" = 1 ] && grep -q "^slot-retry-count:a: 3" "$T"/runs/*/after.txt && [ "$(logs | wc -l | tr -d " ")" = 3 ]' "back in fastboot once: after.txt, one fastboot reboot, the log"
	phone fastboot frankel frankel yes always direct; run -w 60 "$T/good.img"
	ok '[ "$(rc)" = 1 ] && [ "$(sent "fastboot reboot")" = 1 ] && [ "$(sent "fastboot boot")" = 1 ] && grep -q "STOP" "$T/out"' "back in fastboot again: it stops there"

	# what the boot loader says of the slots is kept; another slot than before the run is said; one that is not good too
	phone android frankel frankel yes ok direct; run "$T/good.img"
	ok 'grep -q "^slot-successful:b: yes" "$T"/runs/*/phone.txt && ! grep -q "NOTE\|STOP" "$T/out"' "both slots are written down, and good"
	phone android frankel frankel yes ok direct; echo b > "$FAKE/slot"; run "$T/good.img"
	ok 'grep -q "STOP: Android came back from slot b" "$T/out"' "Android from the other slot is said"
	phone android frankel frankel yes ok direct; echo no > "$FAKE/b-good"; run "$T/good.img"
	ok '[ "$(rc)" = 0 ] && grep -q "does not call slot b good" "$T/out"' "a second slot that is not good is said"

	# a warm phone, an empty battery: not even restarted
	phone android frankel frankel yes ok direct; echo 401 > "$FAKE/tenths"; run "$T/good.img"
	ok '[ "$(rc)" = 1 ] && [ "$(sent "adb reboot")" = 0 ] && grep -q "warm" "$T/out"' "a warm phone: nothing sent"
	phone android frankel frankel yes ok direct; echo 29 > "$FAKE/level"; run "$T/good.img"
	ok '[ "$(rc)" = 1 ] && [ "$(sent "adb reboot")" = 0 ]' "a battery nearly empty: nothing sent"

	# the last start's log is Android's own: not taken for the run's
	phone android frankel frankel yes ok direct; touch "$FAKE/others"; run "$T/good.img"
	ok '[ "$(rc)" = 3 ] && [ -z "$(logs)" ] && ls "$T"/runs/*/other-start.txt >/dev/null' "somebody else's log: exit 3, kept under another name"

	# -n: looks, sends nothing
	phone android frankel frankel yes ok direct; run -n "$T/good.img"
	ok '[ "$(rc)" = 0 ] && [ "$(sent "adb reboot")" = 0 ] && [ "$(sent "fastboot boot")" = 0 ] && [ ! -d "$T/runs" ]' "-n from Android: nothing sent, nothing kept"
	phone fastboot frankel frankel yes ok direct; run -n "$T/good.img"
	ok '[ "$(rc)" = 0 ] && [ "$(sent "fastboot boot")" = 0 ]' "-n from fastboot: nothing sent"
}
suite

# the commands this script may never use are not in it (comments say what it does not do; code may not)
ok '! grep -v "^[[:space:]]*#" "$HERE/run.sh" | grep -n -i -w -E "flash|flashing|erase|format|wipe|set_active|oem|gsc|update|lock|unlock|sideload|push|install|root|remount|disable-verity"' "no word of a command that changes the phone in run.sh's code"

# copies of run.sh with one check taken out: the suite has to fail for each
base_fails=$fails
mistakes=0
mistake() {     # mistake <text as it is> <text with the mistake> <what it is>
	mistakes=$((mistakes + 1))
	python3 - "$HERE/run.sh" "$T/run-m.sh" "$1" "$2" <<'PY' || { fails=$((fails + 1)); return; }
import sys
src, dst, was, bad = sys.argv[1:]
text = open(src).read()
if text.count(was) != 1:
    sys.exit("run-test: the line of a mistake is not there exactly once: " + was)
open(dst, "w").write(text.replace(was, bad))
PY
	cp "$HERE/last-kmsg.py" "$T/last-kmsg.py"
	before=$fails
	RUN="$T/run-m.sh" suite > "$T/mout" 2>&1
	if [ $fails -eq $before ]; then
		echo "run-test: NOT CAUGHT: $3"
		uncaught=$((uncaught + 1))
	else
		echo "run-test: caught: $3"
	fi
	fails=$before
}
uncaught=0
if [ $base_fails -eq 0 ]; then
	mistake '[ "$dev" = frankel ] || die' '[ -n "$dev" ] || die' 'any phone in Android taken for a frankel'
	mistake '[ "$product" = frankel ] || die' '[ -n "$product" ] || die' 'any product in fastboot taken for a frankel'
	mistake 'if [ "$unlocked" != yes ]; then' 'if [ "$unlocked" = "" ]; then' 'an image sent to a locked boot loader'
	mistake '[ "$size" -eq 67108864 ] || die' '[ "$size" -gt 0 ] || die' 'an image of another size sent'
	mistake "[ \"\$(head -c 8 \"\$IMG\")\" = 'ANDROID!' ] || die" "[ -n \"\$(head -c 8 \"\$IMG\")\" ] || die" 'a file that is no boot image sent'
	mistake '[ "$n" -eq 1 ] || die' '[ "$n" -ge 1 ] || die' 'one of two phones picked'
	mistake '	for v in version-bootloader current-slot max-download-size; do' '	for v in version-bootloader current-slot max-download-size serialno; do' 'the serial number kept'
	mistake '	fastboot reboot >> "$DIR/fastboot.txt" 2>&1 || true
	echo "refused' '	true
	echo "refused' 'a phone left in fastboot after a refused image'
	mistake '		rm -f "$LOG"
		echo "no console' '		echo "no console' 'an empty log left when there is no console'
	mistake '		exit 3' '		exit 0' 'a run without a log taken for a good one'
	mistake '		if [ -n "$back" ]; then' '		if false; then' 'a phone that never leaves fastboot restarted again and again'
	mistake '	elif [ -n "$left" ] || [ $i -gt 60 ]; then' '	elif false; then' 'a phone back in fastboot not noticed'
	mistake '[ "$now" != "$SLOT" ]; then' 'false; then' 'the other slot not noticed'
	mistake "-e 'shim:' -e 'Darwin Kernel Version'" "-e 'shim:' -e ''" "Android's log taken for the run's"
	mistake '[ "${tenths:-0}" -le 400 ] || die' '[ "${tenths:-0}" -le 4000 ] || die' 'an image sent to a hot phone'
	mistake '[ "${level:-100}" -ge 30 ] || die' 'true || die' 'an image sent to a phone with an empty battery'
	mistake '	if [ -n "$LOOK" ]; then
		say "-n: would restart' '	if [ -z "$IMG" ]; then
		say "-n: would restart' '-n restarts the phone'
fi
fails=$((fails + uncaught))
echo "run-test: $checks checks, $fails failed; $mistakes mistakes tried, $uncaught not caught"
[ $fails -eq 0 ]
