<!-- SPDX-License-Identifier: MIT-0 -->
# Pixel 10 first test: one page

> ## The decision (21 December 2026)
> The owner unlocks this phone himself, keeps Google's own Android on it, and iOS runs beside it. Android's partitions are never
> written: test images run from RAM with `fastboot boot`. The loop for one run, log included, is **`run.sh IMAGE`** (its head says
> what it sends to the phone, and that it never flashes, erases, locks or picks a slot). A run of the iOS 27 kernel ends by itself:
> after `-s` seconds (`lga_restart_after=`) or after a panic. Not seen on a phone yet.

## The first evening, iOS 27's kernel (`first-images.sh`)

**Stable Android first.** The phone runs an Android beta, and going from a beta to the public build wipes it. So: unlock, go straight
back to fastboot without setting Android up, flash Google's public build with the `flash-all` of its factory image (it wipes again and
does not check which phone it talks to: only this phone on the cable), and only then set Android up. Sideloading the full OTA of the
same build afterwards puts it in the other slot too. All of this is the owner's to do.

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
| `3-buttons.img` | do the power and volume keys read right; for 2 minutes press volume up, volume down and power in turn, briefly (hold none: a long Power press cuts the log) | `lga_keys: ... down` and `up` with the right name for each press, and no such lines while nothing is touched | `lga_keys:` lines say what each pad read at the start |
| `4-cpm-look.img` | does the power controller answer (reads only) | `lga_cpm:` lines with version 2 | stop here: 5, 7 and all after them need it |
| `5-usb.img` | the kernel's log and console over the cable, 5 minutes; the plug straight into the computer, no hub | the Mac shows a serial port, `1209:0001` | the log's `lga_usb:` lines name the step; its `lga_usbc:` lines say whether the data pins have a way out |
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
to the hand in any run, hold Power until it restarts.

They have a small root in RAM: process 1 says hello and waits. No iOS screen comes out of these. A picture is not needed for any of
them but the first if the log comes back: then the log is the result. Stop at the first one that fails and read its log before the next.
What each switches: every image starts frames of the display the boot loader set up; 5 has the power controller switch the USB
port's own power domains, clocks and resets; 7 pulls the two chips' own wires low and lets go, as
a bus does, and puts them back; the others read. No
supply is switched on, no voltage is set and nothing is written to storage by any of them.

**Read this before anything.** Nothing here has ever run on a Pixel 10. The images are made to run from RAM and write nothing to the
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
  anti-rollback version; after it, older Android 16 builds cannot be flashed and booted. Use only the factory image of the
  build the phone already runs, or a newer one ([developers.google.com/android/images](https://developers.google.com/android/images),
  or Google's [Android Flash Tool](https://flash.android.com)).

**What must never be done** on this route (two exceptions, both the owner's to do: Google's own `flash-all` of the public build
above, and `init_boot` of that same build if he chooses to root his Android): `fastboot flash` of anything except `userdata` (only if you chose to, below);
`fastboot erase`, `format` or `oem` commands (other than `oem uart enable` for the serial log); flashing `bootloader`, `radio`,
`boot`, `init_boot`, `vendor_boot`, `vbmeta` or any other partition; `fastboot flashing lock` with a non-stock image on the
phone; any tool that offers to bypass verified boot, root the phone, or "fix" Play Integrity.

## Files (on the build machine, `~/s9/p10/`; `SHA256SUMS`)

**State on 9 December:** these were built on 6 November from branches that have since been merged (scion-kernel
`p10/dc9x00-findings`), before the panel's brightness driver (8 December). On the build machine only the two probes and an
older `xnu-frankel.img` (`old/`) are still there. Rebuild all of them from main (`mkimages.sh` beside them) before this route
is used; none has been rebuilt for the decision above.

| File | What it is | Takes |
|---|---|---|
| `p10-probe-nokick.img` | the shim alone: reads the display controller, paints four bands over about 8 s, **starts no frame**, holds 10 s, restarts | ~20 s |
| `p10-probe.img` | the same, **with one frame started** (`scion.kick=1`) between the third and fourth band | ~20 s |
| `xnu-frankel.img` | the route without storage: shim, loader, XNU 8796 (iOS 16.5's kernel), a small RAM root (init, no SpringBoard); the shim starts a frame at each stage and console line and the kernel's frame kicker (`lga_kick=30`) at 30 a second; returns after 120 s | ~2 min |
| `xnu-frankel-ufs-look.img` | the same kernel with its UFS driver **only looking** (step 1): reads Google's host registers (state ABL left it in), writes none, sends nothing; needs nothing on the phone | ~2 min |
| `xnu-frankel-ufs.img` | the route to SpringBoard: the UFS driver takes the host as ABL left it, **read only**, reads the partition table and mounts `userdata` as the root; **needs the system image in `userdata`** (below) | 10 min |
| `xnu-frankel-ufs-h8.img` | the same with `ufs_native_h8exit=1`: the link taken out of Hibern8 first (for a phone whose ABL leaves it there); only if the log of the one above says the device did not answer NOP OUT | |
| `xnu-frankel-ufs-cold.img` | the same with `ufs_native_cold=1`: **the host brought up from nothing**: power domains through the CPM, device reset, reference clock, M-PHY firmware, link startup. Only if the look says the host is down, or `-h8` got no NOP IN. Below: "The cold image" | 10 min |

Run them in this order, stopping when one does not get through. All are boot images (header v4, 64 MiB, AVB footer made with a test key), for
`fastboot boot` only. **Never `fastboot flash` one.** The UFS images are built by `mkimage.sh -U` after an audit (`audit-image.py --ufs-ro`)
that refuses any command line or configuration that could write to the storage; the driver refuses every write for this SoC as well, and
there is no boot argument that turns that off.

## Commands (a computer with Android platform-tools; the phone on USB)

```
adb shell getprop ro.bootloader ; adb shell getprop ro.product.device     # write both down; "frankel"
adb reboot bootloader
fastboot getvar product ; fastboot getvar max-download-size ; fastboot getvar unlocked
fastboot flashing unlock                    # THE WIPE. Confirm on the phone (volume keys, power). It restarts into setup.
# the phone starts Android's setup: power it off, then hold Power + Volume-down to reach fastboot again
fastboot boot p10-probe-nokick.img          # 1. watch the bottom half of the screen and photograph it, 8 to 15 s in
fastboot boot p10-probe.img                 # 2. the same
fastboot boot xnu-frankel.img               # 3. photograph at about 10 s, 30 s, 60 s, 110 s
fastboot boot xnu-frankel-ufs-look.img      # 4. the same; the log (below) says what the UFS host looks like
# only if 4's log shows the host up (HCE 1, no "not used"): write the system image (next section), then
fastboot boot xnu-frankel-ufs.img           # 5. a long run: a minute for the mount, SpringBoard minutes after, if it gets that far
fastboot boot xnu-frankel-ufs-h8.img        # 6. only if 5 says the device did not answer NOP OUT
fastboot boot xnu-frankel-ufs-cold.img      # 7. only if 4 says the host is down, or 6 got no NOP IN; "The cold image" first
```
The order is always **look, then h8, then cold**, because each does more to the phone than the one before.

If `fastboot boot` says the image is too large, send `max-download-size`. If the phone **stays in fastboot** after the transfer, ABL refused the image
(see Recovery); send that and the two getvar lines.

## What you see

**Probe images** (text at the top: the shim's log, only when a frame reaches the panel; four bands in the lower half, top to bottom):
**blue** (painted at start), **yellow** (2 s later), **green** (2 s later, just before the kick), **white** (after the kick, never sent).
The panel shows the bands that were in memory when its last frame was sent:

| You see | It means |
|---|---|
| nothing new: the fastboot screen, or black | no frame arrived. The buffer address may be wrong, or the output needs more than the kick |
| blue, yellow and green; no white (`p10-probe.img`) | **the kick works, and was needed.** The one result that matters |
| blue, yellow, green and white, with `-nokick` too | frames flow without a kick: ABL left the output running |
| blue and yellow only | a frame was sent by itself between yellow and green |
| the phone restarts at once, or in about 10 s | the shim hit an exception reading the controller (the log says where): send the RAM log |

**`xnu-frankel.img`**: small bars at the top left, one per stage: **blue** the shim runs (MMU on, framebuffer found), **green** the payload is
in RAM, **yellow** the loader is about to start. Under them, text: the shim's lines, the loader's banner (`platform frankel, GICv3`, `CurrentEL=1`),
the kernel's start, then the kernel's own lines **if the kernel's display driver starts frames** (the log's `lga_dpu:` lines say who the
controller is and which layer was taken over; the `disp:` line every five seconds says how many frames were started, whether the frame counter
and the panel's pulse were seen, and at what rate). A stop shows where it stopped.
Honest odds of the whole picture the first time: **low, under one in ten**; the far end is mostly unknown (ABL's state, the SMMU, the kicker).
ARMv9.2 features were checked as far as QEMU can show (`-cpu max`: pointer authentication, BTI, MTE, SVE, SME on; XNU 8796 ran to SpringBoard
with no fix needed), which says nothing about Google's cores. **SpringBoard cannot come out of `xnu-frankel.img`**: the system image is 2.5 GB.

**The panel's brightness** (only once `xnu-frankel.img` shows the kernel's own lines; not in the files above). The panel's driver starts
by itself on the phone. For a first look that sends nothing but reads, make an image with `lga_panel=1` among its boot-arguments
(`mkimage.sh` takes them after its options): the log's `lga_panel:` lines give the DSI host's
identity, the panel's power mode, its identity bytes (0xDA, 0xDB, 0xDC: which panel and revision) and the brightness the boot loader set.
If the power mode has bits 4 and 2 set, a second image with `lga_panel_brightness=40`
should leave the screen visibly dimmer, and one with `=220` brighter, the log reading back the DBV it sent. A panel that
does not say which of the two it is stays inside the range both of Google's frankel panels take (DBV 184 to 3427) and at the boot loader's rate; one that
does is set to 120 Hz (`lga_panel_hz=0`: not). If the picture is wrong only once iOS draws, try `sweetfb_flip=0` (one buffer) first. Written and host-tested in scion-kernel
(`drivers/display/panel/lga/hakios.lga_panel.c`, docs/pixel10-bringup.md "The panel"), never run on a phone.

**`xnu-frankel-ufs-look.img`** and **`xnu-frankel-ufs.img`**: the same screen, and in the log the lines `ufs: own: lga:` (the host's top-level
registers, which M-PHY firmware ABL loaded, the multi circular queue bit), then either `not used: <why>` (the driver found the host down or
in a state it does not take: it stops there and nothing was sent) or NOP IN, the partition table (`ufs: own: userdata LUN 0 ...`) and, with
the system image in `userdata`, the lines of init mounting it. What QEMU cannot show: whether ABL leaves the host up at all (Google's kernel
assumes it does; PixOS found a Pixel 6a's shut down by ABL and Hibern8), whether DMA from RAM works (an S2MPU stopped PixOS's on the 6a),
whether the host really takes single-doorbell commands as written, and every timing.

## The cold image

`xnu-frankel-ufs-cold.img` is the first image here that **turns things on**. Read this first.

**What it does to the hardware.** Mails to the CPM (Google's power controller) for three power domains and the PHY's reset; an SMC to EL3 for two clock gates (on only); the reset pad low then high, a hardware reset of the UFS device; the `UFS_PWR_EN` pad high; firmware into the PHY's SRAM (gone at the next power off). It is the sequence Google's kernel runs when it resumes the host, from its source: nothing here has ever run on a phone.

**The rails: no voltage is set.** There is **no PMIC write in this image**, of any rail: not to the UFS's and not to any other. Google's kernel does not set these either: L1S, L24S, S11S and S13S are `google,monitor-only`, left at the PMIC's own values. What this image can do to a rail is what Google's does: drive `UFS_PWR_EN`, which switches VCC and VCCQ on at those values. It never drives it low, so it never cuts the flash's power. `audit-image.py` refuses an image whose code mentions a PMIC, OTP, fuses or the secure world.

**The risk.** Nothing non-volatile is written: no storage, no fuses, no OTP, no PMIC, no secure-world memory, and no signature is bypassed; a restart undoes all of it. What could go wrong: a mail the CPM dislikes, a read of a block that is not powered, or EL3 refusing the call can stop the phone: it then hangs or restarts (Recovery, below). That the CPM or the PMIC cannot be upset into something lasting is a reading of Google's source and not a test: **this is the one image here with a risk that is not zero and not fully known.** Use a phone you can lose.

**What the log says** (`ufs: cold:` lines; each failure ends with `GAVE UP:` and a dump, the host is disabled, the kernel goes on without storage):

| Last line | It means | Send |
|---|---|---|
| no `ufs: cold:` line, and the phone restarts or stops at `1` or `3` | a mailbox or a block's read took the core down | the log: this route needs another answer |
| `GAVE UP: the CPM did not take the mailbox's reset` or `no answer from the CPM` | the CPM does not serve this client now | the dump. No way round it from here |
| `EL3 refused the clock` | the secure firmware says no; **stop**: nothing here may change that | the a0, a1 line |
| `3 ... ABL's firmware is in` | the PHY was left running: **the softer path**, no firmware loaded | good news; the rest of the log |
| `the PHY's SRAM did not say...`, `the M-PHY did not come ready` | power or clock is not what the source says | the dump |
| `DME_LINKSTARTUP`: `no device`, three times | the PHY runs, the device does not answer: reset, VCC or calibration | the dump, whether `phy-cal-data` was found |
| `8 link up` | **the host is up from nothing** | the lines after it |
| then `NOP IN` | DMA works and the device answers | |
| then `not used: the device does not answer NOP OUT`, `IS` with a bus error | DMA does not reach RAM: `inf_smmu`, or an S2MPU as on the 6a | the host dump |
| then `ufs: own: userdata LUN 0` | the partition table was read through a host brought up here | |

The link stays in its slow gear (PWM-G1): the partition table and a mount, **not SpringBoard** in 600 s. The firmware comes from your factory image, for the phone's own build if you can, and is never committed: `python3 -I devices/frankel/ufs-phy-fw.py vendor_boot.img ufs-phy-fw.bin`; `~/s9/pixel10-fw/ufs-phy-fw.bin` here is `cp3a.261005.005`'s, the same bytes as Google's public source.

## Writing the system image to `userdata`: only if you choose to

`xnu-frankel-ufs.img` reads the system image (`userland/system.apfs`, 2.5 GB, made from **your own** IPSW: it never leaves your machine) from
the phone's `userdata` partition, from its first block, as raw bytes. Nothing in the test writes it; you do, once, before that image, from
the computer, and **it destroys what is in `userdata`**, which is already empty after the unlock's wipe. Nothing else is written. No script does
this: a script would do what one `fastboot` line does, with more to go wrong. The commands (not run on a Pixel 10 yet, so the exact wording of
fastboot's answers is not known):

```
fastboot getvar product                      # must say frankel; stop if it does not
fastboot getvar partition-size:userdata      # hex; system.apfs (ls -l) must be smaller
fastboot flash userdata system.apfs          # the one exception to "never fastboot flash"; names userdata only
fastboot reboot                              # Android finds no file system there and offers to reset: say yes, or stay in fastboot
```

To get Android's `userdata` back afterwards: "Wipe data/factory reset" in recovery (from fastboot: Recovery mode, then at the
"No command" screen hold Power and press Volume-up once), then restart; or Google's factory image for the phone's build
(Android Flash Tool), which wipes as well. Not `fastboot erase`: it is on the list of what this route never runs. Note the partition's name on the phone: it is `userdata`, with that spelling; the kernel's log lists the
partition table it read.

## Getting the log out

The shim writes its log to RAM (ramoops' console zone, 0x95200000) and the loader its own at the end (pmsg zone, 0x95400000). After the restart,
in Android, **as root**: `cat /sys/fs/pstore/console-ramoops-0` and `/sys/fs/pstore/pmsg-ramoops-0` (a phone without root: `adb bugreport` may
include them; unverified). Whether the RAM survives the restart is itself one of the things this tests. A UART on USB-C SBU (`fastboot oem uart enable`,
1.8 V) shows the same lines live; not needed.

## Recovery

- The probes restart the phone by themselves (~20 s); `xnu-frankel.img` returns after 120 s and the UFS images after 120 s (look) and 600 s (`-cold` too, unless it hangs: hold Power). A restart goes **back to Android**: nothing was written.
- Stuck, black or frozen: hold **Power** until it restarts; Google's help says at least 30 s. It starts Android.
- Still in fastboot after a `fastboot boot`: the image was refused. `fastboot reboot`. Nothing has changed on the phone.
- **Back to stock and locked**, when the tests are over: Google's factory image for the build the phone runs (or newer:
  anti-rollback, above), with [Android Flash Tool](https://flash.android.com) in Chrome on the Mac, which can also re-lock at
  the end; or by hand, the factory image's `flash-all.sh`, then `fastboot flashing lock` (**wipes again**) only after Android
  from that image has started once. Never lock with anything but Google's image on the phone.
- Do not run `fastboot flash`, `erase`, `format` or `oem` anything except what is above (`flash userdata` of the system image only if you chose to; recovery's wipe undoes it).
