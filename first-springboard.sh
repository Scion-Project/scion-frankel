#!/bin/bash
# SPDX-License-Identifier: MIT-0
# The first run of iOS itself on a Pixel 10: its root served by this computer over the USB cable, everything it writes kept in the phone's
# memory, the image run from RAM. Nothing is written to the phone's storage, by this script or by what it starts. One command:
#
#   first-springboard.sh [-n] [-y] [-r ROOT] [-d RUNS] [look|springboard]
#
#   look          10 minutes: does the root come over the cable, does launchd start (SECOND-TEST.md, step 5)
#   springboard   30 minutes, the default: how far iOS gets, SpringBoard on the panel (step 6)
#   -n            only check the files and say what state the phone is in; nothing is sent
#   -y            "the first evening's images 5, 9 and 10 were good": the log came over the USB cable, the temperatures settled, two
#                 cores rested. Without it nothing is sent
#   -r ROOT       the root's file, beside this script (default: root-frankel.img); root-started.img, if there is one, has its apps
#                 registered already and draws the Lock Screen many times sooner (SECOND-TEST.md)
#   -d RUNS       where the logs go (default: runs beside this script)
#
# The folder it lies in holds what it needs: ROOT, look.img, springboard.img, usb-disk.py, run.sh, last-kmsg.py, SHA256SUMS. It
# checks the sums (the root is 32 GB: a minute or two), serves the root (usb-disk.py, read only), saves the kernel's log from the serial
# port, and gives the image to run.sh, which sends it with `fastboot boot`, waits for Android and fetches the log RAM kept.
#
# STOP: if it is hot to the hand, hold Power at once until the screen goes black. Otherwise the run ends by itself, a hang too (the chip's
# watchdog), and Power costs the log in RAM: only when the screen has stood still for long. Put the phone straight into the computer, no
# hub, and leave the cable in until Android is back.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
PATH=$PATH:/opt/homebrew/bin:/usr/local/bin
RUNS=$HERE/runs SEEN= LOOK= ROOT=root-frankel.img
say() { echo "first-springboard: $*"; }
die() { echo "first-springboard: $*" >&2; exit 1; }
usage() { sed -n 3,22p "$0" | cut -c3-; exit 2; }
while getopts nyr:d: opt; do
	case $opt in n) LOOK=1 ;; y) SEEN=1 ;; r) ROOT=$OPTARG ;; d) RUNS=$OPTARG ;; *) usage ;; esac
done
shift $((OPTIND - 1))
case "${1:-springboard}" in
look) IMG=look WAIT=1500 ;;
springboard) IMG=springboard WAIT=2700 ;;
*) usage ;;
esac
[ $# -le 1 ] || usage

cd "$HERE" || exit 1
for f in "$ROOT" "$IMG.img" usb-disk.py run.sh last-kmsg.py SHA256SUMS; do
	[ -f "$f" ] || die "$f is missing beside this script"
	[ "$f" = SHA256SUMS ] || grep -q "  $f\$" SHA256SUMS || die "SHA256SUMS does not name $f"
done
say "checking the sums (32 GB: a minute or two)"
(shasum -a 256 -c SHA256SUMS 2>/dev/null || sha256sum -c SHA256SUMS 2>/dev/null) | grep -v ': OK$' | sed 's/^/  /'
[ "${PIPESTATUS[0]}" -eq 0 ] || die "a sum is wrong: nothing sent"
say "the sums are right"
if [ -n "$LOOK" ]; then exec bash run.sh -n "$IMG.img"; fi
if [ -z "$SEEN" ]; then
	say "nothing sent. Were the first evening's 5 (the log over the cable), 9 (temperatures that settle) and 10 (two cores) good? Then: $0 -y ${1:-}"
	exit 2
fi

DIR=$RUNS/$(date -u +%Y%m%d-%H%M%S)-ios-$IMG
mkdir -p "$DIR" || exit 1
KIDS=
trap 'for p in $KIDS; do kill "$p" 2>/dev/null; done; wait 2>/dev/null' EXIT
trap 'exit 130' INT TERM
# this computer has to stay awake: the phone's programs are on it
if command -v caffeinate >/dev/null; then caffeinate -i -s & KIDS="$KIDS $!"; fi

python3 -u usb-disk.py "$ROOT" > "$DIR/usb-disk.txt" 2>&1 & DISK=$!
KIDS="$KIDS $DISK"
sleep 2
kill -0 "$DISK" 2>/dev/null || { cat "$DIR/usb-disk.txt" >&2; die "the server of the root did not stay up: nothing sent"; }
grep -q 'read only' "$DIR/usb-disk.txt" || die "the server of the root said nothing: nothing sent"

# the kernel's log: any serial port that was not there before. Raw at once, or the port would echo the log back into the kernel's console
python3 -u - "$DIR/serial.txt" "${TTYS:-/dev/cu.usbmodem*}" <<'PY' &
import glob, os, select, sys, time, tty
out, ports = open(sys.argv[1], 'ab', buffering=0), sys.argv[2]
before = set(glob.glob(ports))
while True:
    new = sorted(p for p in glob.glob(ports) if p not in before)
    if not new:
        before &= set(glob.glob(ports))
        time.sleep(0.2)
        continue
    try:
        fd = os.open(new[0], os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
        tty.setraw(fd)
        while True:
            if select.select([fd], [], [], 1)[0]:
                data = os.read(fd, 65536)
                if not data:
                    break
                out.write(data)
            elif not os.path.exists(new[0]):
                break
    except OSError:
        pass
    try:
        os.close(fd)
    except (OSError, NameError):
        pass
    time.sleep(0.2)
PY
KIDS="$KIDS $!"
sleep 1

say "serving the root; logs in $DIR (follow it: tail -f $DIR/serial.txt)"
bash run.sh -d "$DIR" -w "$WAIT" "$IMG.img"
rc=$?
kill -0 "$DISK" 2>/dev/null || say "the server of the root ENDED during the run: $DIR/usb-disk.txt"

say "what the logs have:"
for mark in 'CNTFRQ=' 'usb disk: an image' 'overlay: the root is' 'exec launchd' 'exec backboardd' 'exec SpringBoard' 'asked again' 'lga_thermal:' 'panic('; do
	n=$(cat "$DIR/serial.txt" "$DIR"/*/console-ramoops.txt 2>/dev/null | grep -a -c -F "$mark")
	say "  $n line(s) with \"$mark\""
done
f=$(cat "$DIR"/*/console-ramoops.txt "$DIR/serial.txt" 2>/dev/null | grep -a -o 'CNTFRQ=[0-9]*' | head -1)
[ -z "$f" ] || [ "$f" = CNTFRQ=38400000 ] || say "  $f, not 38400000: every clock in iOS ran wrong; the root has to be built again with TIMEBASE_HZ=${f#CNTFRQ=}"
say "  $(tail -1 "$DIR/usb-disk.txt")"
exit $rc
