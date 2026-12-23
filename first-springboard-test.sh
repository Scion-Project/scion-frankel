#!/bin/bash
# SPDX-License-Identifier: MIT-0
# first-springboard.sh without a phone: a folder with a small root, the real server of it, a made-up run.sh that writes down what it is
# asked, and a pseudo terminal in the place of the phone's serial port. Checks that nothing is sent when a sum is wrong, when the
# earlier runs were not confirmed or when the root is not served; that the logs are kept; that nothing keeps running; and that no
# command that changes a phone is in the script.
#   SCION_KERNEL=/path/to/scion-kernel devices/frankel/first-springboard-test.sh       (for tools/usb-disk.py; needs libusb 1.0)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
TOP=${SCION_KERNEL:-$(cd "$HERE/../.." && pwd)}
[ -f "$TOP/tools/usb-disk.py" ] || { echo "first-springboard-test: no tools/usb-disk.py at $TOP (SCION_KERNEL=)" >&2; exit 2; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0 checks=0
ok() { checks=$((checks + 1)); eval "$1" || { fails=$((fails + 1)); echo "first-springboard-test: FAILED: $2 [$1]"; }; }
sum() { (cd "$D" && { shasum -a 256 "$@" 2>/dev/null || sha256sum "$@"; } > SHA256SUMS); }

D=$T/set; mkdir "$D"
cp "$HERE/first-springboard.sh" "$HERE/last-kmsg.py" "$TOP/tools/usb-disk.py" "$D/"
head -c 1048576 /dev/zero > "$D/root-frankel.img"; echo look > "$D/look.img"; echo sb > "$D/springboard.img"
cat > "$D/run.sh" <<'FAKE'
echo "$*" >> calls
[ "$1" = -n ] && exit 0
python3 - "$T/tty" "$2" <<'PY'
import os, pty, sys, time
m, s = pty.openpty()
os.symlink(os.ttyname(s), sys.argv[1])          # the serial port appears
time.sleep(1.5)
os.write(m, b'CNTFRQ=19200000 \n' + b'usb disk: an image of 1 MB\nexec launchd\nexec SpringBoard\n')
time.sleep(1)
os.set_blocking(m, False)
try:
    back = os.read(m, 100)
except OSError:
    back = b''
open(sys.argv[2] + '/echo', 'wb').write(back)
os.unlink(sys.argv[1])
PY
mkdir "$2/x"; echo 'exec backboardd' > "$2/x/console-ramoops.txt"
exit 3
FAKE
ALL="root-frankel.img look.img springboard.img usb-disk.py run.sh last-kmsg.py"
sum $ALL
go() { rm -f "$D/calls" "$T/tty"; T=$T TTYS="$T/tt*" bash "$D/first-springboard.sh" "$@" > "$T/out" 2>&1; rc=$?; }

go; ok '[ $rc = 2 ] && [ ! -f "$D/calls" ]' "nothing is sent before the earlier runs are confirmed"
go -n look; ok '[ $rc = 0 ] && [ "$(cat "$D/calls")" = "-n look.img" ]' "-n only looks"
go flash; ok '[ $rc = 2 ] && [ ! -f "$D/calls" ]' "an unknown run"
echo x >> "$D/springboard.img"; go -y; ok '[ $rc = 1 ] && [ ! -f "$D/calls" ] && grep -q "springboard.img: FAILED" "$T/out"' "a wrong sum"
sum root-frankel.img look.img usb-disk.py run.sh last-kmsg.py; go -y; ok '[ $rc = 1 ] && [ ! -f "$D/calls" ]' "an image without a sum"
sum $ALL; go -y
R=$(ls -d "$D"/runs/*-ios-springboard)
ok '[ $rc = 3 ]' "run.sh's own answer is given on"
ok 'grep -q -- "-d $R -w 2700 springboard.img" "$D/calls" && [ "$(wc -l < "$D/calls")" -eq 1 ]' "the image goes to run.sh, once"
ok 'grep -q "exec SpringBoard" "$R/serial.txt"' "the serial port's log is kept"
ok '[ -f "$R/echo" ] && [ ! -s "$R/echo" ]' "nothing is echoed into the kernel's console"
ok 'grep -q "1 line(s) with \"exec SpringBoard\"" "$T/out" && grep -q "1 line(s) with \"exec backboardd\"" "$T/out"' "both logs are counted"
ok 'grep -q "TIMEBASE_HZ=19200000" "$T/out"' "another counter rate is said"
ok 'grep -q "read only" "$R/usb-disk.txt"' "the root was served"
ok '! ps -axo args 2>/dev/null | grep "$T/[s]et" | grep -v "$0"; ! ps -axo args | grep -q "[u]sb-disk.py root-frankel.img"' "nothing is left running"
ok 'grep -q "root-frankel.img" "$R/usb-disk.txt"' "the default root"
rm -rf "$D/runs"; go -y -r other.img; ok '[ $rc = 1 ] && [ ! -f "$D/calls" ]' "another root that is not there"
head -c 2097152 /dev/zero > "$D/other.img"; go -y -r other.img; ok '[ $rc = 1 ] && [ ! -f "$D/calls" ]' "another root without a sum"
sum $ALL other.img; go -y -r other.img; ok '[ $rc = 3 ] && grep -q "other.img" "$D"/runs/*/usb-disk.txt' "another root, served"
head -c 1000 /dev/zero > "$D/root-frankel.img"; sum $ALL; go -y; ok '[ $rc = 1 ] && [ ! -f "$D/calls" ]' "a root that is not served"
ok '! grep -v "^[[:space:]]*#" "$HERE/first-springboard.sh" | grep -n -i -w -E "flash|flashing|erase|format|wipe|set_active|oem|update|lock|unlock|sideload|push|install|remount|disable-verity|dd"' "no word of a command that changes the phone in the script's code"
echo "first-springboard-test: $checks checks, $fails failed"
[ "$fails" = 0 ]
