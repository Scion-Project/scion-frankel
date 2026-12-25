<!-- SPDX-License-Identifier: MIT-0 -->
# Pixel 10: the day of the unlock and the first evening

> ## The decision (21 December 2026)
> The owner unlocks this phone himself, keeps Google's own Android on it, and iOS runs beside it. Android's partitions are never
> written: test images run from RAM with `fastboot boot`. The loop for one run, log included, is **`run.sh IMAGE`** (its head says
> what it sends to the phone, and that it never flashes, erases, locks or picks a slot). A run of the iOS 27 kernel ends by itself:
> after `-s` seconds (`lga_restart_after=`), after a panic, or, if it hangs, by the chip's own watchdog. Not seen on this phone yet.

## The day, in order

Everything before step 6 is the owner's to do, by hand. **One phone on the cable, this one, the whole day**: `flash-all` does not ask which phone it
talks to. "Stop" means: leave the phone as it is, on the cable, and ask. Most of what can go wrong here is made worse by a second command.

1. **Before the wipe.** What does not come back is listed under "Before you decide". Then, still in the old Android, write down:
   `adb shell getprop ro.bootloader` and `adb shell getprop ro.build.id`. The factory image's own boot loader is **deepspace-17.4-16433848**
   (build CP4A.261205.008.B3, December 2026). **Stop if the phone's number is higher than 17.4**: a beta can carry a newer boot loader, and an older one
   may be refused, or worse (anti-rollback, below). Then a newer factory image is needed first.
   Leave the beta programme (google.com/android/beta) and do **not** install the "downgrade" it then offers: step 3 does that.
2. **Unlock.** Settings > Developer options > OEM unlocking on; `adb reboot bootloader`; `fastboot getvar product` has to say `frankel`;
   `fastboot flashing unlock`, confirmed on the phone. **This wipes it.** It restarts; do not set Android up: hold Power + Volume-down for fastboot.
3. **Google's public build.** Battery over 60 %, a good cable straight into the Mac, no hub. `./flash-all.sh` of the factory image, in its folder. It writes the
   boot loader, the radio and Android, wipes again, and restarts three times: hands off until Android's welcome screen. If it ends
   with an error: **stop**, do not unplug, do not restart, do not lock; the text of the error decides. Never write a file named `gsc`, `ec` or `titan` by hand,
   whatever a guide says.
4. **Both slots.** This phone has two copies of its boot loader and Android, and `flash-all` writes one. The other may still hold an older
   boot loader. Google raised this family's anti-rollback number in May 2026: once the new one has started, the old one no longer may, and **a phone that then falls back to the
   old slot does not start at all**; owners have reported phones lost that way. So, before anything else is tried: start Android once, skip the
   setup, turn USB debugging on, `adb reboot sideload`, then `adb sideload` with the **full OTA of the same build**, and restart. It wipes nothing.
   Android now runs from the other slot. `run.sh -n` and `fastboot getvar slot-successful:a` and `:b` show the state. **No test image before this is done.**
5. **Keep Android as it is.** Developer options > **Automatic system updates: off**, and no update by hand on the test days: an update writes
   the other slot and changes which one starts, and a root made for this build (`init_boot-root.img`) fits no other. Set Android up; no data on the phone that
   would be missed: it is a test phone from now on.
6. **The images**, table below, one at a time with `run.sh`, each log read before the next. Stop at the first that fails.
7. **Splitting the storage is for another day**, and only with the owner's explicit yes: it wipes Android once more ([docs/dual-boot-order.md](docs/dual-boot-order.md)).

**Stop for the day** when: the phone is hot to the hand (hold Power at once); it comes back in fastboot instead of Android a second time; `run.sh` says Android
came back from the other slot; a temperature over 80 degrees is in a log; an image that worked before no longer does; the computer does not see the phone.

**If Android ever says "Can't load Android system"** or that the data may be corrupt: choose **Try again**. Not "Factory data reset", and ask.
It is what this family showed when a start image was not the one its keys belong to; the data was still there (Anders Madsen's port).

**Holding Power is the last resort.** On a Pixel 10 Pro the kernel's restart, a panic's and the watchdog's keep the RAM with the log; a
long press of Power switches the chip's supplies off and the log is gone. So: photograph the screen, hold Power only until the screen goes black, let go.

## The first evening, iOS 27's kernel (`first-images.sh`)

**The log may not come back.** The one stored start log read from this phone (21 December) held no kernel lines from the start before
it. Before the unlock, restart Android once and read `adb shell dumpsys dropbox --print SYSTEM_LAST_KMSG`. `run.sh` ends with 3 when
the image was sent and Android came back but there is no log: not a failed run by itself, go by photographs of the screen.

`devices/frankel/first-images.sh KERNEL OUTDIR` builds images that run from RAM and restart the phone by themselves, with a
`README.txt` that says which kernel they carry and each one's question and arguments. After Android's setup, with USB debugging on
and the phone on the Mac's cable, one line each, in this order:

| `devices/frankel/run.sh IMAGE` | The question | Good | If not |
|---|---|---|---|
| `1-probe.img` | does `fastboot boot` take our image, and does a picture reach the panel | bands in the lower half of the screen (the table below), Android back in half a minute | still in fastboot: the boot loader refused it; `phone.txt` and `fastboot.txt` say how |
| `2-xnu-1cpu.img` | does XNU start on Google's core, and does its log live through the restart | `run.sh` counts lines with "Darwin Kernel Version" and "lga_restart" | no log: photograph the screen at 10, 30 and 50 s |
| `2b-watchdog.img` | does the chip itself end a run that hangs: the kernel starts the watchdog and never feeds it | the phone restarts about 20 s into the kernel, well before a minute; `lga_wdt: armed` in the log and no `lga_restart:` line | it stands for more than 2 minutes: photograph it, Power. **No image after this one**: a hang would then have no end but a hand |
| `3-buttons.img` | do the power and volume keys read right; for 2 minutes press volume up, volume down and power in turn, briefly (hold none: a long Power press cuts the log) | `lga_keys: ... down` and `up` with the right name for each press, and no such lines while nothing is touched | `lga_keys:` lines say what each pad read at the start |
| `4-cpm-look.img` | does the power controller answer (reads only) | `lga_cpm:` lines with version 2 | stop here: 5, 7 and all after them need it |
| `5-usb.img` | the kernel's log and console over the cable, 5 minutes; the plug straight into the computer, no hub. In a second window first: `while :; do cat /dev/cu.usbmodem* 2>/dev/null; sleep 1; done \| tee usb.txt` | the Mac shows a serial port, `1209:0001`, and the log runs in that window | the log's `lga_usb:` lines name the step; its `lga_usbc:` lines say whether the data pins have a way out |
| `6-storage-look.img` | did the boot loader leave the storage's controller running (its registers are read, nothing is sent to it) | `ufs: own: lga:` lines without `not used:` | the same lines say what is down: the log decides how iOS's storage is started |
| `7-sensors-look.img` | do the motion chip and the compass have power, and do they answer (one read of each) | `lga_sensors:` lines with both chips' numbers | the same lines say which supply is off: nothing here switches one on |

What comes next depends on the kernel. With the driver that reads the chip's temperatures (`lga_thermal=`):

| `devices/frankel/run.sh IMAGE` | The question | Good | If not |
|---|---|---|---|
| `8-thermal-look.img` | does every temperature sensor answer (one question each) | a reading for each, 25 to 60 degrees on a cool phone | stop: no image with more cores without these |
| `9-thermal-1cpu.img` | do the temperatures settle on one core; a line a second for a minute | they stop rising in the first seconds | a steady climb: a core that never sleeps. No more cores until that is found |
| `10-xnu-2cpu.img` | does a second core start, 20 seconds | one "came alive" line more, temperatures that settle again | the log's last `SWEET CPU` line names the core |
| `HOLD-11-xnu-8cpu.img` | do all eight, 20 seconds; **not before the logs of 9 and 10 were read** and show settled temperatures | eight "came alive" lines | the same |

With a kernel that has no such driver there is one more only, `8-xnu-2cpu.img`: two cores for 20 seconds, and only if the phone
stayed cool to the hand in all the others. There is no eight-core image then.

**Why one core.** Heat. This chip went from 40 to 103 degrees in about two seconds with eight busy cores, measured under a mainline Linux on a Pixel 10 Pro Fold
([pixel10-thermal.md](https://github.com/Scion-Project/scion-kernel/blob/main/docs/pixel10-thermal.md)), and Android's
own protection is not there when our kernel runs: while `lga_thermal` is off, nothing in this kernel protects the phone. A core that
spins where it should sleep is a busy core, and nobody has seen yet that ours sleep on this phone. If the phone gets hot
to the hand in any run, hold Power until the screen goes black.

They have a small root in RAM: process 1 says hello and waits. No iOS screen comes out of these. A picture is not needed for any of
them but the first if the log comes back: then the log is the result. Stop at the first one that fails and read its log before the next.
What each switches: every image starts frames of the display the boot loader set up; all but 1 stop the boot loader's two watchdogs and start one again;
5 and 9 to 11 have the power controller switch the USB port's own power domains, clocks and resets (5 also the bus of the USB repeater, with its two pads);
7 pulls the two chips' own wires low and lets go, as a bus does, and puts them back; 9 to 11 send the panel its commands for 120 Hz, once it has
answered (3 to 8 only ask it who it is); the others read. No supply is switched on, no voltage is set and nothing is written to storage by any of them.
A look at a part of the chip that has no power can restart the phone at once (6 is the likeliest): then there is no answer, but also no harm.
Do not repeat it.

**What bounds the heat.** Up to 8 nothing in the kernel looks at the temperature: one core, a short run, and an end by the kernel's clock or by the watchdog
are the protection, and a hand on the phone in image 5, the long one. From 9 on the driver reads the sensors every second and switches the phone off at 115 degrees; a
sensor that stops answering is said, and is a reason to stop. `run.sh` sends nothing to a phone whose battery is over 40 degrees.

**Read this before anything.** Nothing here has ever run on this Pixel 10. The images are made to run from RAM and write nothing to the
phone (a build-time audit refuses any path to storage: `audit-image.py`, `socs/lga/shim/audit.py`), but they have not been seen on a phone,
and the phone needs an **unlocked boot loader.**

> ## Unlocking wipes the phone. Locking again wipes it again.
> `fastboot flashing unlock` erases all user data, apps and files, on this phone and for good. Use a phone whose data you do not need,
> or back up first and accept that what `adb` cannot copy is gone. OEM unlocking must be allowed first (Settings, Developer options);
> a carrier-locked phone may not offer it. An unlocked phone shows a warning screen at every start.

## Before you decide (what an unlock costs, from Google's documents and the phone's own behaviour)

**Can this phone be unlocked at all?** On the phone: Settings > System > Developer options > **OEM unlocking**. If the switch is
grey ("Connect to the internet or contact your carrier"), the phone cannot be unlocked: phones sold locked by some carriers (in
the US, Verizon's above all) never allow it. With `adb`: `adb shell getprop ro.oem_unlock_supported` must be `1`, and
`adb shell getprop sys.oem_unlock_allowed` is `1` once the switch is on. Turning the switch on only allows the unlock: it unlocks and wipes nothing by itself (turn it off again if you decide against).

**What the unlock wipes, and what does not come back.** `fastboot flashing unlock` makes the phone do a factory reset
(AOSP, "Lock and unlock the bootloader": the device "should perform a factory data reset to prevent unauthorized data access").
- Back up first: photos and videos (Google Photos backup finished, or copied to the Mac), WhatsApp/Signal chats (their own
  backups; Signal's needs its passphrase written down), files in Downloads and Documents, the Scion app's VMs (`files/vm`,
  `files/ios165`: rebuilt from your IPSW rather than copied).
- **Gone unless moved first:** authenticator apps' codes (Google Authenticator: export to another phone; others: their own
  transfer, or the recovery codes of every account they protect); **eSIM profiles** (the carrier must issue a new one, or move
  it in Settings to another phone first); passkeys stored only on this phone (Google Password Manager's synced ones come back
  after sign-in); Google Wallet's cards (re-added and re-verified by each bank); app data of apps that do not back up.
- **Changed while it is unlocked:** a yellow warning screen at every start ("The bootloader is unlocked and software integrity
  cannot be guaranteed"); Play Integrity's strong verdict fails, so **Google Wallet's tap-to-pay stops**, and many banking,
  some streaming (Widevine L3, lower resolution) and some game apps refuse to run or work less; nothing about this is
  fixable by this project, which does not spoof integrity.
- **Locking again** (`fastboot flashing lock`) wipes once more. Lock only with Google's own factory image on the phone
  (below, Recovery): locking with anything else on it can leave a phone that does not start.
- **Anti-rollback.** Google's factory-image page: the May 2026 update for the Pixel 10 family raised the boot loader's
  anti-rollback version; after it, older Android 16 builds cannot be flashed and booted, and a slot that still holds an older boot loader
  cannot be fallen back to (the day, step 4). Use only the factory image of the
  build the phone already runs, or a newer one ([developers.google.com/android/images](https://developers.google.com/android/images),
  or Google's [Android Flash Tool](https://flash.android.com)).

**What must never be done** on this route: `fastboot flash` of anything, `erase`, `format`, `set_active` or `oem` commands; `fastboot flashing lock` with
anything but Google's own image on the phone; any tool that offers to bypass verified boot or "fix" Play Integrity. Two exceptions, both the
owner's to do: Google's own `flash-all` (step 3), and `init_boot` of that same build if he chooses to split the storage
([docs/dual-boot-order.md](docs/dual-boot-order.md)). Never `flash-all` again after the split: it can put Google's partition table back.

## What you see

**Probe images** (text at the top: the shim's log, only when a frame reaches the panel; four bands in the lower half, top to bottom):
**blue** (painted at start), **yellow** (2 s later), **green** (2 s later, just before the kick), **white** (after the kick, never sent).
The panel shows the bands that were in memory when its last frame was sent:

| You see | It means |
|---|---|
| nothing new: the fastboot screen, or black | no frame arrived. The buffer address may be wrong, or the output needs more than the kick |
| blue, yellow and green; no white | **the kick works, and was needed.** What this image is for |
| blue, yellow, green and white | frames flow without a kick: ABL left the output running |
| blue and yellow only | a frame was sent by itself between yellow and green |
| the phone restarts at once, or in about 10 s | the shim hit an exception reading the controller (the log says where): send the RAM log |

## Getting the log out

The shim writes its log to RAM (ramoops' console zone, 0x95200000) and the loader its own at the end (pmsg zone, 0x95400000). After the restart,
in Android, **as root**: `cat /sys/fs/pstore/console-ramoops-0` and `/sys/fs/pstore/pmsg-ramoops-0` (a phone without root: `adb bugreport` may
include them; unverified). Whether the RAM survives the restart is itself one of the things this tests. A UART on USB-C SBU (`fastboot oem uart enable`,
1.8 V) shows the same lines live; not needed.

## Recovery

- A run ends by itself and the phone goes **back to Android**: nothing was written.
- Stuck, black or frozen for 5 minutes longer than the run was to last: photograph it, hold **Power** until the screen goes black, let go. It starts
  Android; the log is probably gone. Nothing on the screen after a minute: hold Power again, up to 30 seconds (Google's help). Then stop for the day.
- Still in fastboot after a `fastboot boot`: the image was refused, `runs/*/fastboot.txt` says why. `fastboot reboot`. Nothing has changed on the phone.
- In fastboot after a run, or Android from the other slot: `run.sh` writes the boot loader's own words down and says so. Do not choose a slot by hand: ask.
- **Back to stock and locked**, when the tests are over: Google's factory image for the build the phone runs (or newer:
  anti-rollback, above) by its `flash-all.sh`, or [Android Flash Tool](https://flash.android.com) in Chrome on the Mac; then the OTA into the other
  slot as in step 4; then `fastboot flashing lock` (**wipes again**) only after Android from that image has started once. Never lock with
  anything but Google's image on the phone. With the storage split, put Google's table back first (docs/dual-boot-order.md).
